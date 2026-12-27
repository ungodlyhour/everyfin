// Stands in for Google's script, for browsers that lack what films need, and where nothing may be fetched from Google. It
// does what the real one was seen to do, down to what is awkward about it: tool/test_cast_page.sh --google tries the same
// with that. Films in pieces are fetched piece by piece and not decoded, while a clock says where they are.
(() => {
  const SYSTEM = 'urn:x-cast:com.google.cast.system';
  const MEDIA = 'urn:x-cast:com.google.cast.media';
  const names = (list) => list.split(' ').reduce((all, name) => Object.assign(all, { [name]: name }), {});
  const plain = (list) => list.split(' ').reduce((all, name) => Object.assign(all, { [name]: class {} }), {});
  const EventType = names('PLAYER_LOADING PLAYER_PRELOADING PLAYING PAUSE BUFFERING SEEKING SEEKED ERROR MEDIA_FINISHED');
  const MessageType = names('MEDIA_STATUS SESSION_STATE LOAD PRELOAD QUEUE_LOAD QUEUE_INSERT QUEUE_UPDATE EDIT_TRACKS_INFO SEEK');
  const ErrorType = names('LOAD_FAILED LOAD_CANCELLED INVALID_REQUEST');
  const PlayerState = names('IDLE PLAYING PAUSED BUFFERING');
  const [FAILED, LOAD_FAILED, NOT_FOUND] = [999, 905, 311];
  const CLOCK = 100;
  const CONNECTS = 10000;
  /** So many seconds are fetched ahead of where it plays. */
  const AHEAD = 10;

  const listeners = {};
  const on = (type, hear) => (listeners[type] = listeners[type] || []).push(hear);
  const tell = (type, more) => (listeners[type] || []).forEach((hear) => hear(Object.assign({ type }, more)));

  let line = null;
  let facts = {};
  const senders = new Set();
  let options = {};
  // Before the device has said that it is there this throws, as with the real one.
  const write = (namespace, senderId, data) => line.send(JSON.stringify({ namespace, senderId, data: JSON.stringify(data) }));

  // ----- The player -----

  let film = null;
  const interceptors = {};
  /** What is on, and what follows it. */
  let items = [];
  let current = null;
  let state = PlayerState.IDLE;
  let place = 0;
  let turn = 0;
  /** Each film has its own number, and orders with another are not followed. */
  let session = 0;
  /** What something is to be loaded for. While that takes its time, orders are only kept. */
  let loading = null;
  let kept = [];

  const intercept = async (type, data) => (interceptors[type] ? interceptors[type](data) : data);
  const isRefusal = (wish) => wish instanceof messages.ErrorData;
  const answer = ({ senderId, requestId }, words) => senderId && write(MEDIA, senderId, Object.assign({ requestId }, words));
  const config = () => options.playbackConfig || {};

  /** What the page has set for the player inside of it, called Shaka. */
  const deep = (...path) => path.reduce((all, name) => (all || {})[name], config().shakaConfig);

  /** The page may take its time before anything is asked. After that the server has ten seconds, twice, unless the page gives it more. */
  async function fetchPart(url, handler, as) {
    const request = { url, headers: {} };
    if (config()[handler]) await config()[handler](request);
    const patience = deep('streaming', 'retryParameters', 'connectionTimeout') || CONNECTS;
    const ask = async () => {
      const ending = new AbortController();
      const late = setTimeout(() => ending.abort(), patience);
      return fetch(request.url, { headers: request.headers, signal: ending.signal }).finally(() => clearTimeout(late));
    };
    const answer = await ask().catch(ask);
    if (!answer.ok) throw Object.assign(new Error(String(answer.status)), { code: NOT_FOUND });
    return answer[as]();
  }

  async function fetchPiece(url) {
    const piece = new Uint8Array(await fetchPart(url, 'segmentRequestHandler', 'arrayBuffer'));
    if (config().segmentHandler) config().segmentHandler(piece);
  }

  const canPlay = (codecs) => (facts.plays || ['avc1', 'mp4a', 'av01', 'vp09']).some((codec) => codecs.includes(codec));

  /** The pieces of a film, each with where it ends. */
  async function open({ contentUrl }) {
    const list = config().manifestHandler(await fetchPart(contentUrl, 'manifestRequestHandler', 'text')).split('\n');
    const streams = list
      .map((words, at) => ({ words, url: list[at + 1] }))
      .filter(({ words }) => words.startsWith('#EXT-X-STREAM-INF') && canPlay(words))
      // This one asks the browser about the screen, and leaves out what needs another.
      .filter(({ words }) => !/VIDEO-RANGE=(PQ|HLG)/.test(words) || matchMedia('(dynamic-range: high)').matches);
    // It asks for these at once, wanted or not, and in a way that nobody can say anything along with.
    const [, pictures] = list.join('\n').match(/#EXT-X-IMAGE-STREAM-INF.*URI="([^"]+)"/) || [];
    if (pictures) fetch(new URL(pictures, contentUrl).href).catch(() => {});
    if (!streams.length) throw Object.assign(new Error('Nothing in it can be played'), { code: 410 });
    const address = new URL(streams[0].url, contentUrl).href;
    let end = 0;
    let pieces = [];
    let length = 0;
    let header = null;
    (await fetchPart(address, 'manifestRequestHandler', 'text')).split('\n').forEach((words) => {
      const [, time] = words.match(/^#EXTINF:([\d.]+)/) || [];
      const [, start] = words.match(/^#EXT-X-MAP:.*URI="([^"]+)"/) || [];
      if (start) header = new URL(start, address).href;
      if (time) length = Number(time);
      else if (words && !words.startsWith('#')) pieces.push({ url: new URL(words, address).href, start: end, end: (end += length) });
    });
    // It looks into the first piece for captions, wherever the film is to begin.
    if (!deep('manifest', 'hls', 'disableClosedCaptionsDetection')) await Promise.all([header, pieces[0].url].filter(Boolean).map(fetchPiece));
    return { header, pieces, end, stream: streams[0].words };
  }

  function show(newState) {
    state = newState;
    broadcast();
  }

  /** Everybody in the network hears this, with all that the player knows. */
  async function broadcast({ requestId = 0, to = '*:*' } = {}) {
    const item = current && { itemId: current.itemId, media: current.media };
    const status = { mediaSessionId: session, playerState: state, currentTime: place, media: current ? current.media : undefined };
    const about = loading ? { playerState: 'LOADING', media: loading.media } : item;
    Object.assign(status, { items: items.map(({ itemId, media }) => ({ itemId, media })), extendedStatus: about || undefined });
    write(MEDIA, to, { type: 'MEDIA_STATUS', requestId, status: session ? [await intercept(MessageType.MEDIA_STATUS, status)] : [] });
  }

  function fail(code) {
    tell(EventType.ERROR, { detailedErrorCode: code });
    if (state === PlayerState.BUFFERING) tell(EventType.ERROR, { detailedErrorCode: LOAD_FAILED });
    const after = items[items.indexOf(current) + 1];
    end('ERROR');
    // It takes what comes next for as good as this.
    if (after) start(after, 0);
  }

  function end(endedReason) {
    if (!current) return;
    turn += 1;
    const { clock, media } = current;
    clearInterval(clock);
    film.onended = film.onerror = null;
    current = null;
    // By then it does not know any more where that was.
    place = 0;
    tell(EventType.MEDIA_FINISHED, { endedReason, media });
    show(PlayerState.IDLE);
  }

  /** What was asked meanwhile comes after what was loaded, or in its place. */
  function release() {
    loading = null;
    const orders = kept;
    kept = [];
    orders.forEach(obey);
  }

  /** The list goes on to have [item] as it was asked for. */
  const settle = (item, { media }) => Object.assign(item, { asked: item.asked || item.media, media });

  /** What was on ends before anybody can say no. [request] has who asks for it, and what they have said along with it. */
  async function start(item, from, request = {}) {
    const asked = Object.assign({ type: 'LOAD', autoplay: true }, request, { media: item.asked || item.media, currentTime: from });
    if (loading) answer(loading, { type: 'LOAD_CANCELLED' });
    const deciding = intercept(MessageType.LOAD, asked);
    loading = asked;
    end('INTERRUPTED');
    // Whoever hears that may have asked for another one at once.
    if (loading !== asked) return;
    const mine = ++turn;
    session += 1;
    broadcast({ requestId: asked.requestId });
    const wish = await deciding;
    // Without an answer the real one goes on waiting.
    if (mine !== turn || !wish) return;
    if (isRefusal(wish)) {
      tell(EventType.ERROR, { detailedErrorCode: LOAD_FAILED });
      answer(asked, { type: 'LOAD_FAILED', reason: wish.reason });
      release();
      return void broadcast();
    }
    current = settle(item, wish);
    items = items.slice(items.indexOf(item));
    place = wish.currentTime || 0;
    show(PlayerState.BUFFERING);
    tell(EventType.PLAYER_LOADING, { media: current.media });
    tell(EventType.BUFFERING, { isBuffering: true });
    try {
      if (/mpegurl/i.test(current.media.contentType)) await startPieces(current);
      else await startFile(current, place, wish);
      if (mine !== turn) return;
      tell(EventType.BUFFERING, { isBuffering: false });
      state = wish.autoplay === false ? PlayerState.PAUSED : PlayerState.PLAYING;
      broadcast({ requestId: asked.requestId });
      // It says nothing of one that stands from the start.
      if (state === PlayerState.PLAYING) tell(EventType.PLAYING);
      release();
    } catch (problem) {
      if (mine !== turn) return;
      loading = null;
      answer(asked, { type: 'LOAD_FAILED' });
      fail(problem.code || FAILED);
      if (!loading) release();
    }
  }

  const isFetched = ({ opened: { pieces } }) => pieces.every((piece) => piece.isThere || piece.start > place + AHEAD || piece.end <= place);

  async function fetchPieces(item) {
    if (item.isFetching) return;
    item.isFetching = true;
    try {
      const { pieces, header } = item.opened;
      const at = item === current ? place : 0;
      for (const piece of pieces.filter(({ isThere, start, end: over }) => !isThere && over > at && start <= at + AHEAD)) {
        // It asks for the header along with the first piece that it needs.
        await Promise.all([item.hasHeader || !header ? null : fetchPiece(header), fetchPiece(piece.url)]);
        item.hasHeader = piece.isThere = true;
      }
    } finally {
      item.isFetching = false;
    }
  }

  async function startPieces(item) {
    item.opened = item.opened || (await open(item.media));
    await fetchPieces(item);
    let last = Date.now();
    let misses = 0;
    item.clock = setInterval(() => {
      const passed = (Date.now() - last) / 1000;
      last = Date.now();
      if (item !== current) return clearInterval(item.clock);
      if (!isFetched(item)) {
        fetchPieces(item).then(() => (misses = 0), () => item === current && ++misses > 3 && fail(FAILED));
      }
      const isDry = item.opened.pieces.some((piece) => !piece.isThere && piece.start <= place && place < piece.end);
      if (state !== PlayerState.PLAYING || isDry) return;
      place += passed;
      const after = items[items.indexOf(item) + 1];
      if (after && item.opened.end - place <= after.preloadTime) prepare(after);
      if (place >= item.opened.end) finish();
    }, CLOCK);
  }

  async function prepare(item) {
    if (item.isPrepared) return;
    item.isPrepared = true;
    tell(EventType.PLAYER_PRELOADING, { media: item.media });
    settle(item, await intercept(MessageType.PRELOAD, { type: 'PRELOAD', itemId: item.itemId, media: item.media }));
    open(item.media).then((opened) => fetchPieces(Object.assign(item, { opened }))).catch(() => {});
  }

  function finish() {
    const after = items[items.indexOf(current) + 1];
    tell(EventType.PAUSE);
    end('END_OF_STREAM');
    if (after) start(after, 0);
  }

  function startFile(item, from, { autoplay }) {
    return new Promise((done, stop) => {
      film.onerror = () => stop(Object.assign(new Error(film.error && film.error.message), { code: 104 }));
      film.onplaying = film.onseeked = done;
      film.onended = finish;
      film.src = item.media.contentUrl;
      film.currentTime = from;
      if (autoplay !== false) film.play().catch(stop);
      item.clock = setInterval(() => item === current && (place = film.currentTime), CLOCK);
    });
  }

  const isFile = () => !!current && !current.opened;
  let count = 0;
  const player = {
    addEventListener: on,
    setMediaElement: (element) => (film = element),
    setMessageInterceptor: (type, change) => (interceptors[type] = change),
    getPlayerState: () => state,
    getCurrentTimeSec: () => place,
    load(request) {
      const item = { itemId: ++count, media: request.media, customData: request.customData };
      items = [item];
      return start(item, request.currentTime || 0, request);
    },
    broadcastStatus: (_, requestId) => broadcast({ requestId }),
    play() {
      if (!current || state !== PlayerState.PAUSED) return;
      if (isFile()) film.play();
      show(PlayerState.PLAYING);
      tell(EventType.PLAYING);
    },
    pause() {
      if (!current || state !== PlayerState.PLAYING) return;
      if (isFile()) film.pause();
      show(PlayerState.PAUSED);
      tell(EventType.PAUSE);
    },
    async seek(wanted) {
      const { currentTime: to } = await intercept(MessageType.SEEK, { type: 'SEEK', currentTime: wanted });
      if (!current) return;
      const item = current;
      place = to;
      tell(EventType.SEEKING);
      if (isFile()) film.currentTime = to;
      else await fetchPieces(item).catch(() => {});
      if (item === current) tell(EventType.SEEKED);
    },
    stop() {
      end('STOPPED');
      items = [];
      if (loading) release();
    },
    getQueueManager: () => ({
      getItems: () => items.slice(),
      async insertItems(added) {
        // What the page puts in goes the same way as what others do.
        const wish = await intercept(MessageType.QUEUE_INSERT, { type: 'QUEUE_INSERT', items: added });
        if (wish) items.push(...wish.items.map((item) => Object.assign(item, { itemId: ++count })));
      },
      removeItems: (gone) => (items = items.filter(({ itemId }) => !gone.includes(itemId))),
    }),
  };

  // ----- The device -----

  const hearers = {};
  /** Hears nothing from the player itself when the page has done it in its place. */
  const leave = async (request) => {
    const wish = await intercept(request.type, request);
    if (isRefusal(wish)) answer(request, { type: wish.type, reason: wish.reason });
    return isRefusal(wish) ? null : wish;
  };
  const orders = {
    PLAY: () => player.play(),
    PAUSE: () => player.pause(),
    STOP: () => player.stop(),
    SEEK: ({ currentTime }) => player.seek(currentTime),
    QUEUE_INSERT: leave,
    QUEUE_UPDATE: leave,
    EDIT_TRACKS_INFO(request) {
      const known = (current.media.tracks || []).map(({ trackId }) => trackId);
      if (request.activeTrackIds.every((id) => known.includes(id))) leave(request);
      else answer(request, { type: 'INVALID_REQUEST', reason: 'INVALID_PARAMS' });
    },
    async STORE_SESSION(request) {
      const sessionState = await intercept(MessageType.SESSION_STATE, { loadRequestData: { type: 'LOAD', media: current.media, currentTime: place } });
      answer(request, { type: 'SESSION_STATE', sessionState });
    },
    /** Nothing asks the page about this. */
    QUEUE_GET_ITEMS(request) {
      const wanted = items.filter(({ itemId }) => request.itemIds.includes(itemId));
      answer(request, { type: 'QUEUE_ITEMS', items: wanted.map(({ itemId, media, asked = media, customData }) => ({ itemId, media: asked, customData })) });
    },
    GET_STATUS: ({ requestId, senderId }) => broadcast({ requestId, to: senderId }),
  };
  /** What is on may have been loaded by somebody else since the order, or be over. */
  function obey(request) {
    if (loading) return void kept.push(request);
    const isMeant = request.type === 'GET_STATUS' || (current && request.mediaSessionId === session);
    if (isMeant) orders[request.type](request);
    else answer(request, { type: 'INVALID_REQUEST', reason: 'INVALID_MEDIA_SESSION_ID' });
  }
  function hear({ namespace, senderId, data }) {
    const words = JSON.parse(data);
    if (namespace === SYSTEM && words.type === 'ready') {
      facts = words.deviceCapabilities;
      tell('READY');
    }
    if (namespace === SYSTEM && words.type === 'senderconnected') senders.add(words.senderId);
    if (namespace === SYSTEM && words.type === 'senderdisconnected') {
      senders.delete(words.senderId);
      tell('SENDER_DISCONNECTED');
      if (!senders.size && words.reason === 'closed_by_peer') context.stop();
    }
    if (namespace === MEDIA) {
      const request = Object.assign(words, { senderId });
      if (words.type === 'LOAD') player.load(request);
      else if (orders[words.type]) obey(request);
    }
    if (hearers[namespace]) hearers[namespace]({ type: 'message', senderId, data: words });
  }

  const context = {
    addEventListener: on,
    setLoggerLevel() {},
    getPlayerManager: () => player,
    getDeviceCapabilities: () => facts,
    getSenders: () => [...senders].map((id) => ({ id })),
    canDisplayType: (type, codecs) => (/^audio/.test(type) ? !codecs || !/ac-3|ec-3/.test(codecs) : canPlay(codecs || '')),
    addCustomMessageListener: (namespace, listener) => (hearers[namespace] = listener),
    sendCustomMessage: (namespace, senderId, data) => write(namespace, senderId || '*:*', data),
    start(wanted) {
      options = wanted;
      line = new WebSocket('ws://localhost:8008/v2/ipc');
      line.onmessage = ({ data }) => hear(JSON.parse(data));
      line.onopen = () => write(SYSTEM, 'SystemSender', { type: 'ready' });
      return context;
    },
    stop() {
      line.close();
      window.close();
    },
  };
  const messages = Object.assign(plain('MediaInformation MusicTrackMediaMetadata GenericMediaMetadata LoadRequestData QueueItem'), {
    MessageType,
    PlayerState,
    ErrorType,
    ErrorReason: names('NOT_SUPPORTED'),
    ErrorData: class {
      constructor(type) {
        this.type = type;
      }
    },
    Track: class {
      constructor(trackId, type) {
        Object.assign(this, { trackId, type });
      }
    },
    TrackType: names('AUDIO TEXT'),
    StreamType: names('BUFFERED'),
    HlsSegmentFormat: names('FMP4'),
    HlsVideoSegmentFormat: names('FMP4'),
  });
  const framework = {
    CastReceiverContext: { getInstance: () => context },
    CastReceiverOptions: class {},
    PlaybackConfig: class {},
    LoggerLevel: names('NONE'),
    system: { EventType: names('READY SHUTDOWN SENDER_DISCONNECTED'), MessageType: names('JSON') },
    events: { EventType, EndedReason: names('END_OF_STREAM STOPPED INTERRUPTED ERROR'), DetailedErrorCode: { LOAD_FAILED } },
    messages,
  };
  window.cast = { framework };
})();
