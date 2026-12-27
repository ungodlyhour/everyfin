// Puts everything together: what phones say, what plays, and what the TV shows.
import { watchOffers } from './offers.js';
import { takePlayer } from './player.js';
import { reportTo } from './reports.js';
import { showOn } from './screen.js';
import { isServer, reach, Refused } from './server.js';
import { findNextTry, markWords, openTitle, rememberTracks } from './title.js';
import { speak } from './words.js';

/** The channel that this page and the app speak on. docs/design.md says what is said there. */
const LINE = 'urn:x-cast:org.everyfin.cast';
/** An app that knows another one takes Jellyfin's page instead, so this only changes when the old words mean something else. */
const VERSION = 2;
/** In bits per second, when nobody has said how much a title may have. */
const MOST = 1e8;
/** A server that cannot make 4K in time often manages the 1080p that it makes of so little. */
const LESS = 1e7;
/** The first piece in 4K is there 3 to 6 seconds after its first picture, so a server without that one by now is slow. */
const STRUGGLES = 8000;
const REPORTS = 10000;
const TELLS = 5000;
/** So many seconds before the end the server hears of the next title, and may begin with what it has to do for it. */
const READY = 45;
const STILL_ENDS = 20 * 60000;
const TRIES_AGAIN = 10000;
/** A jump that has not landed by then is no reason any more to keep quiet about where it plays. */
const JUMPS = 10000;

const context = cast.framework.CastReceiverContext.getInstance();
const screen = showOn(document);
const player = takePlayer(context, document.getElementById('film'), hear, {
  load: (request) => load(request),
  add: (request) => add(request),
  step: (request) => step(request),
  tracks: (ids) => choose(ids),
});

// All that this page knows. It is gone with the page: nothing is written down on the device.
let server = null;
let reports = null;
let wishes = { skip: {} };
let limit = MOST;
/** Names what one phone has sent, so that it knows its own again. */
let run = null;
let queue = [];
let index = 0;
let title = null;
/** What comes after it, once that is known. */
let next = null;
let phase = 'ready';
let trouble = null;
let offers = null;
let offer = {};
let aim = null;
let jump = null;
let turn = 0;
let stillSince = 0;
let reportedAt = 0;
let toldAt = 0;
let told = '';
let retry = null;
/** Whether anything of what is on was there already, and where it was then. */
let hasMoved = false;
let reached = 0;
/** Where it is to go on, while nothing is on. */
let goal = 0;
/** How what is on was asked for. */
let wanted = {};
/** Whether the device has said that it is there. Nobody can be told anything before. */
let isUp = false;
let isPreparing = false;
let preparedAt = 0;
/** How many titles are over here that the server has not heard of yet. */
let untold = 0;

const now = () => Date.now();
const whereItIs = () => {
  if (jump && now() < jump.until) return jump.to;
  return (hasMoved && player.place) || reached;
};

// ----- What the phones hear -----

const pack = (stream) => {
  const { Index, Type, Codec, Language, DisplayTitle, Title, IsDefault, IsForced, IsExternal, IsTextSubtitleStream, Channels } = stream;
  return { Index, Type, Codec, Language, DisplayTitle, Title, IsDefault, IsForced, IsExternal, IsTextSubtitleStream, Channels };
};

/** Everything but the place, in as many words as fit into a message. No address and no token are in it. */
function describe(isWhole) {
  const state = { type: 'state', version: VERSION, run, owner: server && server.user, phase, index, trouble, offer: offer.type || null, isTold: !untold, phones: context.getSenders().length };
  if (title) {
    Object.assign(state, { item: title.id, source: title.source.Id, audio: title.audio, subtitle: title.subtitle, end: title.end });
  }
  if (isWhole) {
    state.items = queue;
    state.streams = title ? title.source.MediaStreams.filter(({ Type }) => /Audio|Subtitle/.test(Type)).slice(0, 100).map(pack) : [];
  }
  return state;
}

/** Says how things are, when that has changed or was asked for. */
function tell({ isAsked = false } = {}) {
  if (!isUp) return;
  const words = JSON.stringify(describe(false));
  const isDue = phase === 'playing' && now() - toldAt >= TELLS;
  if (!isAsked && !isDue && words === told) return;
  const isWhole = isAsked || !told || JSON.parse(told).item !== (title && title.id) || JSON.parse(told).run !== run;
  told = words;
  toldAt = now();
  context.sendCustomMessage(LINE, undefined, Object.assign(describe(isWhole), { at: title ? whereItIs() : goal }));
}

// ----- What the server hears -----

function report() {
  if (!title || phase === 'opening') return;
  reportedAt = now();
  reports.tell(title, { at: whereItIs(), isPaused: phase === 'paused', queue });
}

/** Ends what is on for the server as well: where it is, or at its end when it [isOver]. The player does not know by then where that was. */
function close({ isOver = false } = {}) {
  const place = title && (isOver ? title.whole : whereItIs());
  const [ending, waiting] = [title, next];
  title = next = offers = null;
  offer = {};
  jump = null;
  if (waiting) reports.stop(waiting, { at: 0 });
  if (!ending) return;
  untold += 1;
  reports.stop(ending, { at: place, isOver }).then(() => {
    untold -= 1;
    tell();
  });
}

function onRefused(problem) {
  // Once nothing is on any more, whoever sent it may have ended the sign-in.
  if (title && problem instanceof Refused && problem.status === 401) fail('signedOut');
}

// ----- From one title to the next -----

const device = { can: (...kind) => context.canDisplayType(...kind) };

/** What is tried again after some trouble [isQuiet] until it comes to something, so that nothing goes back and forth. */
async function open(at, { from = 0, tracks, like, without, isQuiet, isPaused = false } = {}) {
  const mine = ++turn;
  clearTimeout(retry);
  close();
  index = at;
  goal = from;
  wanted = { tracks, like, without };
  const show = () => {
    phase = 'opening';
    trouble = null;
    screen.open({ from });
    tell();
  };
  if (!isQuiet) {
    player.expect();
    show();
  }
  const wish = { from, tracks, like, without, limit, device };
  try {
    const opened = await openTitle(server, queue[at], wish);
    if (mine !== turn) return reports.stop(opened, { at: 0 });
    if (isQuiet) show();
    begin(opened);
    player.load(opened, { at: from, isPaused, sign: server.sign });
    setTimeout(() => mine === turn && ease(() => open(at, Object.assign({}, wish, { isPaused, isQuiet: true }))), STRUGGLES);
  } catch (problem) {
    if (mine === turn) onTrouble(problem, () => open(at, Object.assign({}, wish, { isPaused, isQuiet: true })));
  }
}

/** Asks for less, and [again] for the film, where the server makes 4K with its processor and has not one picture of it yet. */
async function ease(again) {
  if (hasMoved || limit <= LESS) return;
  const mine = turn;
  const all = await server.ask(`/Sessions?deviceId=${server.id}`).catch(() => []);
  const { TranscodingInfo: made } = all.find((session) => session.TranscodingInfo) || {};
  if (mine !== turn || hasMoved || !made) return;
  if (made.IsVideoDirect || made.HardwareAccelerationType !== 'none' || made.Width <= 1920 || made.Framerate !== 0) return;
  limit = LESS;
  again();
}

/** [opened] is what is on from now on, whether it moves already or not. */
function begin(opened) {
  title = opened;
  hasMoved = false;
  reached = title.from;
  offers = watchOffers(title.segments, { actions: wishes.skip || {}, isEpisode: title.isEpisode });
  offer = {};
  screen.begin(title, { server });
  tell();
  if (opened.lateWords) opened.lateWords.then((words) => takeWords(opened, words));
}

/** The film is on already by then. What cannot be drawn here needs another one from the server, which is asked for that once. */
function takeWords(to, words) {
  if (!words || title !== to) return;
  const mark = markWords(to.subtitle);
  if (!words.isBeyond || to.without.includes(mark)) return void (to.words = words);
  to.without = to.without.concat(mark);
  openAgain();
}

/** Finds out about the next title while there is time. Its film is fetched beside the one that plays, where that can be. */
async function prepare() {
  if (next || !title || isPreparing || index + 1 >= queue.length) return;
  isPreparing = true;
  const mine = turn;
  const id = queue[index + 1];
  try {
    const opened = await openTitle(server, id, { like: rememberTracks(title), limit, device });
    // Somebody may have put another one before it meanwhile.
    if (mine !== turn || next || queue[index + 1] !== id) return void reports.stop(opened, { at: 0 });
    next = opened;
    screen.announce(next);
    player.lineUp(next);
  } catch (problem) {
    // Then it is opened when its turn comes, and that says what is wrong.
    preparedAt = now() + TRIES_AGAIN;
  } finally {
    isPreparing = false;
  }
}
function dropNext() {
  if (!next) return;
  reports.stop(next, { at: 0 });
  next = null;
  player.forgetNext();
  screen.announce(null);
}

/** What the next one is to sound like, also when this one was never there. */
const likeThis = () => (title ? rememberTracks(title) : wanted.like);

/** To the next title. The last one [isOver] when it has come to its end. */
function goOn({ isOver = false } = {}) {
  const like = likeThis();
  const opened = next;
  next = null;
  close({ isOver });
  if (index + 1 >= queue.length) return finish();
  if (!opened) return open(index + 1, { like });
  turn += 1;
  index += 1;
  wanted = { like };
  phase = 'opening';
  screen.open({ from: 0 });
  begin(opened);
  player.load(opened, { at: 0, sign: server.sign });
}

/** Nothing is left, or somebody has had enough. */
function finish() {
  turn += 1;
  clearTimeout(retry);
  close();
  player.stop();
  phase = 'ready';
  trouble = null;
  aim = null;
  goal = 0;
  screen.ready();
  tell();
}

// ----- What goes wrong -----

/** Says it in words, and tries [again] by itself where that may help. */
function fail(kind, again) {
  turn += 1;
  const mine = turn;
  if (title) goal = jump ? jump.to : reached;
  close();
  player.stop();
  phase = 'trouble';
  trouble = kind;
  screen.fail(kind, server);
  tell();
  clearTimeout(retry);
  if (again) retry = setTimeout(() => mine === turn && again(), TRIES_AGAIN);
}

function onTrouble(problem, again) {
  const { status } = problem;
  if (status === 401) return fail('signedOut');
  if (status === 403) return fail('notAllowed');
  // The last three come from what stands before a server that is not there.
  if ([0, 502, 503, 504].includes(status)) return fail('serverAway', again);
  return fail('cannotPlay');
}

/** The player has given up. It is asked for in another way, from where it was, as long as there is one. */
async function onFailed() {
  const mine = turn;
  const failed = title;
  const from = jump ? jump.to : reached;
  const tracks = { source: failed.source.Id, audio: failed.audio, subtitle: failed.subtitle };
  const isPaused = phase === 'paused';
  const again = (without, isQuiet) => open(index, { from, tracks, without, isQuiet, isPaused });
  try {
    await server.ask(`/Users/Me`);
  } catch (problem) {
    if (mine === turn) onTrouble(problem, () => again(failed.without, true));
    return;
  }
  if (mine !== turn) return;
  const without = findNextTry(failed);
  without ? again(without) : fail('cannotPlay');
}
// ----- What Google's player says -----

function hear(what, { key, isFollowed, to }) {
  if (next && key === next.key && what === 'begins') {
    // It has gone on by itself, with nothing in between.
    const opened = next;
    next = null;
    close({ isOver: true });
    turn += 1;
    index += 1;
    begin(opened);
  }
  if (!title || key !== title.key) return;
  switch (what) {
    case 'plays':
      phase = 'playing';
      hasMoved = true;
      stillSince = 0;
      screen.play();
      report();
      break;
    case 'stands':
      phase = 'paused';
      hasMoved = true;
      stillSince = now();
      screen.pause();
      report();
      break;
    case 'waits':
      if (phase === 'playing') phase = 'waiting';
      break;
    case 'jumps':
      goTo(to);
      break;
    case 'lands':
      jump = null;
      aim = null;
      screen.land();
      report();
      break;
    case 'fails':
      return void onFailed();
    case 'pushed':
      return openAgain();
    case 'stopped':
      return finish();
    case 'ends':
      // The player goes on with what was lined up. When it does not, it is told to.
      if (isFollowed && next) return void setTimeout(((mine) => () => mine === turn && next && goOn({ isOver: true }))(turn), 2000);
      return goOn({ isOver: true });
  }
  tell();
}

// ----- What the phones say -----

/** The film goes [to] another place. Until it has landed there, that is where it is. */
function goTo(to) {
  const place = Math.max(0, Math.min(to, title.end || to));
  offers.jump(whereItIs(), place);
  jump = { to: place, until: now() + JUMPS };
  reached = place;
  aim = null;
  screen.aim(null);
  return place;
}

/** Other [tracks] of the same title, from where it is. */
function openAgain(tracks) {
  const last = title ? { tracks: { source: title.source.Id, audio: title.audio, subtitle: title.subtitle }, without: title.without } : wanted;
  open(index, Object.assign({}, last, { from: title ? whereItIs() : goal, tracks: Object.assign({}, last.tracks, tracks), isPaused: phase === 'paused' }));
}

/** They become a part of addresses. */
const isTitle = (id) => typeof id === 'string' && /^[\w-]+$/.test(id);

/** Everything that the page needs comes with one order: the sign-in where Google wants it, and the rest in our own words. */
function load({ credentials, customData, currentTime = 0, autoplay }) {
  const { server: place, device: names, items, index: at = 0, tracks, run: newRun, wishes: newWishes, limit: most } = customData || {};
  const way = Object.assign({}, place, { token: credentials });
  if (!isServer(way) || !Array.isArray(items) || !items.length || !items.every(isTitle)) return false;
  close();
  const mine = reach(way, names);
  server = mine;
  // The sign-in before this one may have ended, and the server says so only now.
  reports = reportTo(mine, (problem) => mine === server && onRefused(problem));
  run = newRun;
  wishes = newWishes || {};
  limit = most || MOST;
  queue = items.slice();
  speak(wishes.language);
  screen.meet({ name: names.name, wishes });
  open(Math.min(at, queue.length - 1), { from: currentTime, tracks, isPaused: autoplay === false });
  return true;
}

/** Only who has sent what is on puts something in line with it, as it is played with their sign-in. */
function add({ items, customData }) {
  const { owner, isNext } = customData || {};
  const ids = items.map(({ media }) => media && media.contentId);
  if (!server || owner !== server.user || !ids.every(isTitle)) return false;
  queue.splice(isNext ? index + 1 : queue.length, 0, ...ids);
  if (isNext) dropNext();
  told = '';
  if (phase === 'ready') open(index + 1);
  tell();
  return true;
}

/** To a title beside this one. The remote of the TV may do that as well, and has no name. Another person may not. */
function step({ jump: by, customData }) {
  const { owner } = customData || {};
  const to = index + by;
  if (!server || (owner && owner !== server.user) || !(to >= 0 && to < queue.length)) return false;
  if (by === 1) goOn();
  else open(to, { like: likeThis() });
  return true;
}

/** An order has the numbers of all tracks that are to be on. */
function choose(ids) {
  if (!title) return false;
  const find = (kind) => (title.source.MediaStreams.find(({ Type, Index }) => Type === kind && ids.includes(Index)) || {}).Index;
  const [audio = title.audio, subtitle = -1] = [find('Audio'), find('Subtitle')];
  if (audio !== title.audio || subtitle !== title.subtitle) openAgain({ audio, subtitle });
  return true;
}

/** What Google has no words for. */
const answers = {
  /** Anybody may ask, and nothing changes. */
  hello() {},
  /** Somebody holds the line of the film on a phone. Null when they have let go without a jump. */
  aim({ at }) {
    if (!title) return;
    aim = Number.isFinite(at) ? Math.max(0, Math.min(at, title.end)) : null;
    screen.aim(aim);
  },
  skip() {
    if (offer.type === 'Next' || offer.isLast) goOn({ isOver: true });
    else if (offer.offered) player.seek(goTo(offer.offered));
  },
};

context.addCustomMessageListener(LINE, ({ data }) => {
  const words = typeof data === 'string' ? JSON.parse(data) : data;
  if (!words || !Object.prototype.hasOwnProperty.call(answers, words.type)) return;
  answers[words.type](words);
  tell({ isAsked: words.type === 'hello' });
});

// ----- While it plays -----

function follow() {
  // It was told to stand before it was there, and then nothing is heard of it.
  if (title && phase === 'opening' && player.isStill) hear('stands', title);
  if (title && hasMoved && phase !== 'opening') {
    const at = whereItIs();
    reached = at;
    const { to, type, offered, isLast } = jump ? {} : offers.follow(at, { end: title.end, hasNext: index + 1 < queue.length && !title.isSong });
    if (to && isLast) return goOn({ isOver: true });
    if (to) player.seek(goTo(to));
    offer = type ? { type, offered, isLast } : {};
    if (title.end && title.end - at <= READY && now() > preparedAt) prepare();
    if (now() - reportedAt >= REPORTS) report();
    if (phase === 'paused' && now() - stillSince >= STILL_ENDS) finish();
  }
  screen.follow({ at: title ? whereItIs() : 0, aim, offer, isPaused: phase === 'paused', stillSince });
  tell();
}

context.addEventListener(cast.framework.system.EventType.READY, () => {
  isUp = true;
  const facts = context.getDeviceCapabilities() || {};
  device.facts = facts;
  screen.fit({ hasTouch: facts.touch_input_supported === true, hasPicture: facts.display_supported !== false });
  tell({ isAsked: true });
});
context.addEventListener(cast.framework.system.EventType.SHUTDOWN, () => close());
// Google's player ends the page when the last phone says goodbye, which Google's code on a phone does whenever somebody lets go
// of the device. What plays there plays on.
const stop = context.stop.bind(context);
context.stop = (reason) => {
  if (phase === 'ready') stop(reason);
};
// A phone that is gone lets go of nothing any more.
context.addEventListener(cast.framework.system.EventType.SENDER_DISCONNECTED, () => {
  answers.aim({ at: null });
  tell();
});

const options = new cast.framework.CastReceiverOptions();
Object.assign(options, {
  customNamespaces: { [LINE]: cast.framework.system.MessageType.JSON },
  playbackConfig: player.settings,
  // The other player that Google has for these films gets no repairs any more.
  useShakaForHls: true,
  skipMplLoad: true,
});
screen.ready();
setInterval(follow, 250);
context.start(options);
