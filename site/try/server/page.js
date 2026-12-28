// Puts the pretended server in the place of the network, for this page alone and before the app is there. What lies beside the
// page still comes from there, and nobody else is ever asked.
import { Server } from './answers.js';
import { shareFrame } from './frame.js';

/** The app keeps what it knows by these names, see `BrowserStore`, `AccountStore` and `ServerPage` in apps/client. */
const KEPT = { accounts: 'accounts', last: 'active_account', server: 'page_server', left: 'left_at' };

/** What a browser keeps for a page, only that this is gone with it. */
export class Memory {
  #kept = new Map();

  get length() {
    return this.#kept.size;
  }

  key(at) {
    return [...this.#kept.keys()][at] ?? null;
  }

  getItem(name) {
    return this.#kept.get(name) ?? null;
  }

  setItem(name, value) {
    this.#kept.set(name, `${value}`);
  }

  removeItem(name) {
    this.#kept.delete(name);
  }

  clear() {
    this.#kept.clear();
  }
}

/** Has [page], which is a window, talk to a server made of [recorded]. [files] says in which folder each kind of file lies. */
export function pretend(page, recorded, files) {
  const { location, fetch: ask, XMLHttpRequest: Request, Response, Headers, TypeError, URL } = page;
  const base = new URL('.', location.href);
  const around = new URL('..', base);
  /** Whoever wants to know whether all went well. The tests do. */
  const seen = { strangers: [], waiting: 0, get unanswered() { return server.unanswered; } };
  const name = (path) => path.replace(/^\w+/, (folder) => files[folder] ?? folder);
  const readFile = async (path, options) => {
    const answer = await ask.call(page, new URL(name(path), base).href, options);
    if (!answer.ok) throw new TypeError(`${path} did not come`);
    return answer;
  };
  // Inside of another page that one says it.
  const greeting = page.parent === page ? ['Everyfin, to try out', 'This is the real app, with parts of free films and an invented server. Nothing you do here leaves your browser.'] : null;
  const takesPieces = 'MediaSource' in page || 'ManagedMediaSource' in page;
  const server = new Server(recorded, { readFile, greeting, takesPieces, placeOf: (path) => base.pathname.slice(around.pathname.length - 1) + name(path) });

  /** Where something is: a file beside the page, a question for the server, or somebody else, of whom nobody is ever asked. */
  const judge = (address) => {
    const url = new URL(address, location.href);
    if (url.protocol === 'blob:' || url.protocol === 'data:' || (url.origin === base.origin && url.pathname.startsWith(base.pathname))) return { url, isFile: true };
    if (url.origin === base.origin && url.pathname.startsWith(around.pathname)) return { url, path: url.pathname.slice(around.pathname.length - 1) };
    seen.strangers.push(url.href);
    return { url };
  };

  /** The answer to a question, as the page would have it from the network. */
  const answer = async ({ url, path }, { method, headers, body, signal }) => {
    if (!path) throw new TypeError(`Nobody asks ${url.origin} in the try-out`);
    const isJson = headers.get('Content-Type')?.includes('json');
    const said = await server.answer({ method, path, search: url.search, headers, body: isJson && body ? JSON.parse(body) : null });
    if (signal?.aborted) throw signal.reason;
    if (said.file) return readFile(said.file, { signal });
    const facts = new Headers({ Date: new Date().toUTCString(), 'Content-Type': said.type ?? 'application/json; charset=utf-8' });
    if (said.status !== 200) return new Response(null, { status: said.status, headers: facts });
    if (said.text === undefined) return new Response(said.bytes ?? JSON.stringify(said.json), { headers: facts });
    const [from, to] = /^bytes=(\d+)-(\d*)$/.exec(headers.get('Range') ?? '')?.slice(1) ?? [];
    if (from === undefined) return new Response(said.text, { headers: facts });
    // Lists are plain letters, so each is a byte.
    const part = said.text.slice(Number(from), to ? Number(to) + 1 : undefined);
    facts.set('Content-Range', `bytes ${from}-${Number(from) + part.length - 1}/${said.text.length}`);
    return new Response(part, { status: 206, headers: facts });
  };

  page.fetch = async (address, options = {}) => {
    const place = judge(address instanceof page.Request ? address.url : address);
    if (place.isFile) return ask.call(page, address, options);
    seen.waiting++;
    try {
      return await answer(place, { ...options, method: options.method ?? 'GET', headers: new Headers(options.headers) });
    } finally {
      seen.waiting--;
    }
  };

  /** What hls.js asks with. An answer of ours becomes a file in memory, which is then asked for in the usual way. */
  page.XMLHttpRequest = class extends Request {
    #place;
    #method;

    /** What stands in a list is beside that list. */
    get responseURL() {
      return this.#place?.isFile ? super.responseURL : (this.#place?.url.href ?? '');
    }

    open(method, address, ...rest) {
      this.#place = judge(address);
      this.#method = method;
      super.open(method, this.#place.isFile ? address : 'data:,', ...rest);
    }

    async send(body) {
      if (this.#place.isFile) return super.send(body);
      let made = 'data:text/plain;base64,!';
      try {
        const said = await answer(this.#place, { method: this.#method, headers: new Headers(), body });
        if (said.ok) made = URL.createObjectURL(await said.blob());
      } catch {
        // That address leads to nothing, so whoever asks hears that it failed.
      }
      super.open('GET', made);
      this.addEventListener('loadend', () => made.startsWith('blob:') && URL.revokeObjectURL(made), { once: true });
      return super.send();
    }
  };

  page.WebSocket = class extends page.EventTarget {
    static CONNECTING = 0;
    static OPEN = 1;
    static CLOSING = 2;
    static CLOSED = 3;
    readyState = 0;
    binaryType = 'blob';
    bufferedAmount = 0;
    #hangUp = () => {};

    constructor(address) {
      super();
      this.url = `${address}`;
      const { url } = judge(this.url.replace(/^ws/, 'http'));
      setTimeout(() => {
        const person = server.people.find(({ token }) => token === url.searchParams.get('ApiKey')) ?? server.people[0];
        this.readyState = 1;
        this.#say('open', new page.Event('open'));
        this.#hangUp = server.connect(person, (news) => this.#say('message', new page.MessageEvent('message', { data: JSON.stringify(news) })));
      });
    }

    #say(kind, event) {
      if (this.readyState === 1 || kind === 'close') {
        this[`on${kind}`]?.(event);
        this.dispatchEvent(event);
      }
    }

    send(text) {
      if (JSON.parse(text).MessageType === 'KeepAlive') this.#say('message', new page.MessageEvent('message', { data: '{"MessageType":"KeepAlive"}' }));
    }

    close() {
      if (this.readyState === 3) return;
      this.readyState = 3;
      this.#hangUp();
      setTimeout(() => this.#say('close', new page.CloseEvent('close', { code: 1000, wasClean: true })));
    }
  };

  const host = page.frameElement?.everyfinHost;
  keepNothing(page, base, recorded, server, { asksWho: host?.asksWho });
  watchDoors(page, base, server);
  if (page.parent !== page) seen.goBack = keepHistory(page);
  if (host) seen.frame = shareFrame(page, host);
  return Object.assign(seen, { server });
}

/** Whoever comes has never been here, and is signed in all the same. With [asksWho] the app asks first which of the people it is. */
function keepNothing(page, base, { server: about, people }, { people: signedIn }, { asksWho = false } = {}) {
  const [lasting, ofTab] = [new Memory(), new Memory()];
  const prefix = `everyfin:${base.pathname}:`;
  const address = new URL('..', base).href.replace(/\/$/, '');
  const { Id: serverId, ServerName: serverName, Version: version } = about;
  const accounts = signedIn.map(({ Name, Id, token }) => ({ serverId, serverName, userId: Id, userName: Name, token, imageTag: 'try', baseUrl: address }));
  lasting.setItem(prefix + KEPT.accounts, JSON.stringify(accounts));
  lasting.setItem(prefix + KEPT.server, JSON.stringify({ id: serverId, name: serverName, version }));
  lasting.setItem(prefix + KEPT.last, `${serverId}/${people[0].Id}`);
  // As if they had only loaded the page anew. Otherwise the app would ask first who they are.
  if (!asksWho) ofTab.setItem(prefix + KEPT.left, `${Date.now()}`);
  const instead = { localStorage: lasting, sessionStorage: ofTab, indexedDB: undefined };
  for (const [name, value] of Object.entries(instead)) Object.defineProperty(page, name, { value, configurable: true });
}

/** Pages that a server of one's own would have open in another tab. */
function watchDoors(page, base, server) {
  const { click } = page.HTMLAnchorElement.prototype;
  page.HTMLAnchorElement.prototype.click = function () {
    const isOfServer = this.origin === base.origin && this.pathname.startsWith(new URL('../web/', base).pathname);
    if (!isOfServer) return click.call(this);
    server.say('Only a try-out', "On your own server this opens Jellyfin's own page.");
  };
}

/** Inside of another page the way back is that of the other one. So what the app writes down stays in here. Hands out what goes back, and says whether there was anything to go back to. */
function keepHistory(page) {
  const { history } = page;
  const replace = history.replaceState.bind(history);
  const places = [{ state: null, address: page.location.href }];
  let at = 0;
  const show = () => replace(places[at].state, '', places[at].address);
  const write = (state, address) => ({ state, address: address === undefined || address === null ? places[at].address : new page.URL(address, page.location.href).href });
  history.pushState = (state, _, address) => {
    places.splice(++at, Infinity, write(state, address));
    show();
  };
  history.replaceState = (state, _, address) => {
    places[at] = write(state, address);
    show();
  };
  history.go = (steps = 0) => {
    const to = at + steps;
    if (!places[to]) return;
    at = to;
    page.setTimeout(() => {
      show();
      page.dispatchEvent(new page.PopStateEvent('popstate', { state: places[at].state }));
    });
  };
  history.back = () => history.go(-1);
  history.forward = () => history.go(1);
  return () => at > 0 && (history.back(), true);
}
