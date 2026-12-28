// The app itself, in the TV of the start page. page.js fetches this and live.css once somebody comes near the TV. What the
// frame shows is /try/: the web app as it is, with a server that is only pretended inside of it (site/try). It is never taken out
// of the page and put in again, which would load it anew: filling the screen and going back only gives it another size.
import { Light } from './light.js';

/** The pictures on the TV are those of a window this large. So the app stands where the picture was, line for line. */
const WINDOW = { width: 1280, height: 720 };
/** In points. On a smaller TV, or a phone on its side, nobody finds anything, so there the app has all of the window from the beginning. */
const [SMALLEST_TV, SMALLEST_TABLET] = [640, 600];
/** In milliseconds: how long nothing may come until the line counts as gone, how long the pictures of the first page are waited
    for, how long a press may take, when to say that it takes long, and how long a word on the whole screen stays. */
const [PATIENCE, PICTURES, PRESS, LONG, WORD] = [45_000, 2500, 400, 4000, 6000];
/** Below this part of the TV in sight, nobody watches. */
const IN_SIGHT = .3;

/** Whether a script can hand the browser what plays. The channels need that, see site/try/server/page.js. */
const takesPieces = 'MediaSource' in self || 'ManagedMediaSource' in self;
/** What stands in site/try/library.json. */
const SERVER = '2ed38546dbde52ff298784813d92d6f2';
/** Where the app begins, by the picture that was on the TV. */
const STARTS = [
  { shows: 'Home' },
  { shows: 'Matinee', address: `title/${SERVER}/8fb130951c8e11a50ad2679830443c16`, plays: takesPieces },
  { shows: 'Live TV', address: 'place/54c4e8dbdc43511d9b3a452c48adf58a' },
  { shows: 'Films', address: 'place/db4c1708cbb5dd1676284a40f2950aba' },
  { shows: 'Spring', address: `title/${SERVER}/87ca7dbacb2cc764f206a5a74caa4616` },
  { shows: 'Who is watching', asksWho: true },
];

const WORDS = {
  old: 'This browser cannot run the app. The pictures stay, and below is the app for your devices.',
  line: 'The line broke off before the app was here. The pictures stay.',
  broken: 'The app did not start here. The pictures stay.',
  long: 'Still on its way, about 4 MB. Press again to leave it.',
};

const root = document.documentElement;
const glass = document.querySelector('.glass');
const make = (kind, facts = {}, ...children) => {
  const it = Object.assign(document.createElement(kind), facts);
  it.append(...children);
  return it;
};
const draw = (kind, facts, ...children) => {
  const it = document.createElementNS('http://www.w3.org/2000/svg', kind);
  Object.entries(facts).forEach(([name, value]) => it.setAttribute(name, value));
  it.append(...children);
  return it;
};
const icon = (path) => draw('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' }, draw('path', { d: path }));
const ICONS = {
  fill: 'M4 4h6v2H6v4H4zM14 4h6v6h-2V6h-4zM4 14h2v4h4v2H4zM18 14h2v6h-6v-2h4z',
  leave: 'M8 4h2v6H4V8h4zM14 4h2v4h4v2h-6zM4 14h6v6H8v-4H4zM14 14h6v2h-4v4h-2z',
  close: 'M6.4 5L12 10.6 17.6 5 19 6.4 13.4 12 19 17.6 17.6 19 12 13.4 6.4 19 5 17.6 10.6 12 5 6.4z',
  off: 'M11 3h2v9h-2zM7.76 5.68l1.3 1.56a5.5 5.5 0 1 0 5.88 0l1.3-1.56a7.5 7.5 0 1 1-8.48 0z',
};
const button = (name, words, onPress) => {
  const it = make('button', { type: 'button', className: `press ${name}` }, icon(ICONS[name]), make('span', { textContent: words }));
  it.addEventListener('click', onPress);
  return it;
};
/** Words, in which the names of keys look like keys. */
const KEYS = new Set(['Arrows', 'Enter', 'Backspace', 'Esc']);
const write = (words) => words.map((word) => (KEYS.has(word) ? make('kbd', { textContent: word }) : word));
const pause = (time) => new Promise((done) => setTimeout(done, time));
/** The film about Everyfin, see film/film.js, in each place whose page has come. Only the app or one of them is heard: whatever somebody pressed last. */
const getFilms = () => [...document.querySelectorAll('iframe.film')].flatMap((frame) => frame.contentDocument?.defaultView.everyfinFilm ?? []);
const isFilmOn = () => getFilms().some(({ isPlaying }) => isPlaying);
/** Over the page the film is all that somebody sees, also while it stands still. */
const isBehindFilm = () => !!document.querySelector('.cinema[open]');
const stopFilms = () => getFilms().forEach((film) => film.stop());

let styled;
/** What the page has to look like for the app, before anything of it is shown. */
const style = () =>
  (styled ??= new Promise((done, fail) => {
    const onerror = () => {
      styled = null;
      fail(new Error(WORDS.line));
    };
    document.head.append(make('link', { rel: 'stylesheet', href: 'live.css', onload: done, onerror }));
  }));
style().catch(() => {});

/**
 * The app in the TV, from the moment somebody wants it until it is switched off. It says "change" when the keys go somewhere else,
 * "press" for each key in the app, and "end".
 */
class Live extends EventTarget {
  isOn = false;
  isFilled = false;
  /** Whether the app has the keys. */
  hasKeys = false;
  /** Whether somebody uses the app now, and whether anybody ever has. Only now the wheel is for it. */
  isMeant = false;
  isUsed = false;
  /** Whether it is in sight, and whether anybody sees it: not from another tab. */
  isInSight = true;
  isSeen = true;
  #ends = new AbortController();
  #around = [];
  /** Whether what the app begins with has to play. Its button is the one that is highlighted. */
  #plays;
  #light;

  constructor({ address = '', asksWho = false, plays = false }) {
    super();
    this.#plays = plays;
    const { width } = glass.getBoundingClientRect();
    this.isAlone = width < SMALLEST_TV || (matchMedia('(pointer: coarse)').matches && Math.min(screen.width, screen.height) < SMALLEST_TABLET);
    this.frame = make('iframe', { title: 'Everyfin, the app itself, to try out', src: `try/${address && `#${address}`}`, allow: 'autoplay; fullscreen; picture-in-picture' });
    this.note = make('p', { className: 'note' });
    this.bar = make('div', { className: 'bar' }, this.note, button('leave', 'Leave full screen', () => this.fill(false)), button('fill', 'Full screen', () => this.fill(true)), this.isAlone ? button('close', 'Close', () => this.end()) : button('off', 'Switch off', () => this.end()));
    this.stage = make('div', { className: `live${matchMedia('(hover: hover)').matches ? '' : ' for-fingers'}`, tabIndex: -1 }, this.frame, this.bar);
    if (this.isAlone && !document.fullscreenEnabled) {
      this.bar.querySelector('.fill').remove();
    }
    const live = this;
    this.frame.everyfinHost = {
      asksWho,
      // On a phone the app fills the window already, and only has to turn its films.
      canFill: !this.isAlone,
      get isFull() { return live.isFilled && !live.isAlone; },
      get isSeen() { return live.isSeen; },
      get isMeant() { return live.isMeant || live.isFilled; },
      fill: (isFull) => live.fill(isFull),
      leave: (step) => live.leave(step),
    };
  }

  /** Whether there is a way back to something smaller. Where the app has the whole window from the beginning, only the browser has one. */
  get isFull() {
    return this.isAlone ? document.fullscreenElement === this.stage : this.isFilled;
  }

  /** What the app hands out, see site/try/server/frame.js. */
  get app() {
    // What a browser shows in the place of a page that did not come is not ours to look into.
    return this.frame.contentDocument ? this.frame.contentWindow.everyfinTry : undefined;
  }

  /** Has the app start behind the picture, and is done once its first page is there with its pictures. */
  async load() {
    const { signal } = this.#ends;
    await style();
    signal.throwIfAborted();
    this.#watchSize();
    document.addEventListener('fullscreenchange', () => this.#onScreen(), { signal });
    addEventListener('pagehide', () => this.end({ isBack: true }), { signal });
    glass.append(this.stage);
    if (this.isAlone) {
      this.#beAlone();
    }
    this.#watchSight();
    let hasLoaded = false;
    this.frame.addEventListener('load', () => (hasLoaded = true), { signal });
    let [came, last] = [0, performance.now()];
    while (!signal.aborted) {
      await pause(80);
      const page = this.frame.contentDocument;
      const now = page ? this.frame.contentWindow.performance.getEntriesByType('resource').length : 0;
      if (now > came) {
        [came, last] = [now, performance.now()];
      }
      if (hasLoaded && !this.app || performance.now() - last > PATIENCE) {
        throw new Error(WORDS.line);
      }
      const start = page?.getElementById('start');
      if (start?.className === 'failed') {
        throw new Error(navigator.onLine ? WORDS.broken : WORDS.line);
      }
      if (this.app && !start) {
        break;
      }
    }
    await this.#until(() => !this.app.waiting);
    signal.throwIfAborted();
    if (this.#plays) {
      await this.#play();
      signal.throwIfAborted();
    }
    this.#listen();
  }

  /** Presses what is highlighted. While its page still moves in, the app takes no press and says nothing of that, so this goes on until it does. */
  async #play() {
    const { server, frame } = this.app;
    for (const end = performance.now() + PICTURES; !server.opened && performance.now() < end && !this.#ends.signal.aborted; ) {
      frame.press('Enter');
      await this.#until(() => server.opened, PRESS);
    }
    await this.#until(() => frame.isPlaying);
  }

  /** Waits for something that is nice to have, and not for long. */
  async #until(isThere, time = PICTURES) {
    for (const end = performance.now() + time; performance.now() < end && !this.#ends.signal.aborted; ) {
      await pause(120);
      if (isThere()) {
        return;
      }
    }
  }

  /** The TV wakes up. */
  show() {
    this.isOn = true;
    root.classList.add('is-live');
    this.stage.classList.add('is-on');
    for (const part of [glass.querySelector('.screens'), document.querySelector('.set .numbers')]) {
      part.inert = true;
      this.#around.push(part);
    }
    this.#lightRoom();
    this.#tell();
  }

  /** The app gets the keys. */
  take() {
    this.#use();
    if (!this.isFilled) {
      this.stage.scrollIntoView({ block: 'nearest' });
    }
    this.frame.focus({ preventScroll: true });
    this.frame.contentWindow.focus();
    this.#tell();
  }

  #use() {
    stopFilms();
    this.isMeant = this.isUsed = true;
  }

  /** The page gets them back: at the TV, or [step] further. */
  leave(step = 0) {
    this.isMeant = false;
    let next = this.stage;
    if (step !== 0) {
      // Otherwise the way out of the whole screen is out of sight, and what is out of sight gets no keys.
      if (this.isFilled) {
        this.#wake();
      }
      const all = [...document.querySelectorAll('a[href], button, summary, [tabindex="0"], iframe')].filter((it) => !it.closest('[inert]') && it.getClientRects().length && getComputedStyle(it).visibility === 'visible');
      next = all[(all.indexOf(this.frame) + step + all.length) % all.length];
    }
    const go = () => next.focus({ focusVisible: true, preventScroll: step === 0 });
    go();
    // Firefox does not always let go of a frame in the middle of a press.
    setTimeout(() => document.activeElement === this.frame && !this.isMeant && go());
    this.#tell();
  }

  /** The whole screen, or the whole window where the browser does not give that to a page. Nothing is loaded anew for it. */
  async fill(isFull) {
    if (isFull === this.isFull) {
      return;
    }

    if (!isFull) {
      return document.fullscreenElement === this.stage ? document.exitFullscreen() : this.#setFilled(this.isAlone);
    }

    try {
      await this.stage.requestFullscreen({ navigationUI: 'hide' });
    } catch {
      this.#setFilled(true);
    }
  }

  #onScreen() {
    this.#setFilled(this.isAlone || document.fullscreenElement === this.stage);
  }

  #setFilled(isFilled) {
    if (this.#ends.signal.aborted) {
      return;
    }

    if (isFilled !== this.isFilled) {
      this.isFilled = isFilled;
      root.classList.toggle('is-filled', isFilled);
      this.stage.classList.toggle('is-filled', isFilled);
      this.#leaveAround(isFilled);
      this.#light?.wake();
    }
    this.stage.classList.toggle('is-full', this.isFull);
    // What the button of the app shows, and what is under the finger, are up to date again.
    const page = this.frame.contentDocument;
    page?.dispatchEvent(new Event('fullscreenchange'));
    if (this.isOn) {
      this.take();
      const hasKeyboard = matchMedia('(any-hover: hover)').matches;
      this.#say(this.isFull && hasKeyboard ? ['Esc', ' leaves the full screen, ', 'Backspace', ' goes back in the app.'] : []);
    }
  }

  /** Where the app has all of the window nobody can come to what is behind it, also not with Tab or a screen reader. */
  #leaveAround(isLeft) {
    if (!isLeft) {
      this.hidden?.forEach((it) => (it.inert = false));
      this.hidden = null;
      return;
    }

    this.hidden = [];
    for (let it = this.stage; it !== document.body; it = it.parentElement) {
      this.hidden.push(...[...it.parentElement.children].filter((other) => other !== it && !other.inert));
    }
    this.hidden.forEach((it) => (it.inert = true));
  }

  /** On a phone the app has the window at once, and with it the button of the phone that goes back. */
  #beAlone() {
    const { signal } = this.#ends;
    root.classList.add('is-alone');
    this.stage.classList.add('is-on');
    this.note.textContent = 'The real app, free films, an invented server';
    this.#setFilled(true);
    this.fill(true);
    const mark = () => history.pushState({ everyfin: 'live' }, '');
    mark();
    addEventListener('popstate', () => (this.app?.goBack?.() ? mark() : this.end({ isBack: true })), { signal });
  }

  /** Movement brings the bar over the whole screen, and [words] stay a moment longer. */
  #say(words) {
    if (!this.isAlone) {
      this.note.replaceChildren(...write(words));
    }
    this.#wake(words.length ? WORD : undefined);
  }

  #wake(time = 2500) {
    if (this.wakes > performance.now() + time) {
      return;
    }

    this.wakes = performance.now() + time;
    this.stage.classList.add('is-moved');
    clearTimeout(this.sleep);
    this.sleep = setTimeout(() => {
      this.stage.classList.remove('is-moved');
      if (!this.isAlone) {
        this.note.textContent = '';
      }
    }, time);
  }

  /** The frame keeps the size of its window and is drawn as large as the TV is. */
  #watchSize() {
    const fit = () => {
      const page = this.frame.contentWindow;
      const width = Math.round(this.stage.clientWidth * devicePixelRatio) / devicePixelRatio;
      this.frame.style.transform = this.isFilled ? '' : `scale(${width / WINDOW.width})`;
      if (this.app) {
        page.visualViewport.dispatchEvent(new Event('resize'));
      }
    };
    const watch = new ResizeObserver(fit);
    watch.observe(this.stage);
    this.#ends.signal.addEventListener('abort', () => watch.disconnect());
  }

  /** A film that nobody sees waits for them. Sound from nowhere is not what somebody expects who reads on, is in another tab or watches the film. */
  #watchSight() {
    const { signal } = this.#ends;
    const look = () => {
      const isSeen = this.isInSight && !document.hidden && !isFilmOn() && !isBehindFilm();
      if (isSeen === this.isSeen) {
        return;
      }

      this.isSeen = isSeen;
      isSeen ? this.app?.frame.goOn() : this.app?.frame.hold();
      this.#light?.wake();
    };
    const watch = new IntersectionObserver((all) => {
      this.isInSight = all.at(-1).intersectionRatio >= IN_SIGHT;
      look();
    }, { threshold: [0, IN_SIGHT] });
    watch.observe(this.stage);
    signal.addEventListener('abort', () => watch.disconnect());
    document.addEventListener('visibilitychange', look, { signal });
    document.addEventListener('film', () => {
      // What is in a window of its own goes on wherever somebody looks, but not beside that.
      if (isFilmOn()) {
        this.frame.contentDocument?.pictureInPictureElement?.pause();
      }
      look();
    }, { signal });
  }

  #listen() {
    const { signal } = this.#ends;
    const page = this.frame.contentWindow;
    // Browsers say in different places that the keys went into a frame or out of it, and some a moment before it is so.
    for (const it of [page, window]) {
      for (const type of ['focus', 'blur']) {
        it.addEventListener(type, () => setTimeout(() => this.isOn && this.#tell()), { signal, capture: true });
      }
    }
    this.stage.addEventListener('keydown', (event) => {
      if (event.key === 'Enter' && event.target === this.stage) {
        event.preventDefault();
        this.take();
      } else if (event.key === 'Escape') {
        this.fill(false);
      }
    }, { signal });
    page.addEventListener('pointerdown', () => this.#use(), { signal, capture: true });
    page.addEventListener('play', ({ target }) => target === page.document.pictureInPictureElement && stopFilms(), { signal, capture: true });
    page.addEventListener('keydown', ({ key }) => {
      this.#use();
      this.dispatchEvent(new CustomEvent('press', { detail: key }));
    }, { signal, capture: true });
    for (const it of [page, this.stage]) {
      for (const type of ['pointermove', 'pointerdown', 'focusin']) {
        it.addEventListener(type, () => this.#wake(), { signal, capture: true });
      }
    }
  }

  /** By night the screen is the only light. A lamp without a colour of its own takes on that of what is there. */
  #lightRoom() {
    const lamps = document.querySelector('.set .lamps');
    const paper = make('canvas', { width: 4, height: 1 });
    const lamp = make('div', { className: 'lamp glow' }, make('img', { src: lamps.querySelector('img').currentSrc, alt: '' }), paper);
    // Day has the sun, and the whole screen no room around it. Without movement the light does not follow a film either.
    const isStill = () => matchMedia('(prefers-reduced-motion: reduce)').matches && this.app.frame.isPlaying;
    this.#light = new Light(paper.getContext('2d'), () => (!this.app || this.isFilled || !this.isSeen || !lamps.clientWidth || isStill() ? undefined : this.app.frame.look()));
    lamps.append(lamp);
    this.app.frame.watch(() => this.#light?.wake());
    // It changes its size when it gets dark.
    const night = new ResizeObserver(() => this.#light.wake());
    night.observe(lamps);
    requestAnimationFrame(() => lamp.classList.add('is-on'));
    this.#ends.signal.addEventListener('abort', () => {
      this.#light = null;
      night.disconnect();
      lamp.classList.remove('is-on');
      setTimeout(() => lamp.remove(), 1000);
    });
  }

  #tell() {
    const hadKeys = this.hasKeys;
    this.hasKeys = this.isOn && document.activeElement === this.frame;
    if (this.hasKeys && !hadKeys) {
      this.#use();
      this.app.frame.enter();
    } else if (!this.hasKeys && hadKeys) {
      this.isMeant = false;
    }
    this.stage.classList.toggle('has-keys', this.hasKeys);
    this.dispatchEvent(new Event('change'));
  }

  /** Nothing of the app is left after this: no sound, no line, no memory. */
  end({ isBack = false } = {}) {
    if (this.#ends.signal.aborted) {
      return;
    }

    // Whoever only came by keeps their place on the page.
    const hadFocus = this.isUsed && (this.stage.contains(document.activeElement) || document.activeElement === document.body);
    try {
      this.app?.frame?.hold();
    } catch {
      // It may be too far gone for that.
    }
    this.#leaveAround(false);
    this.#ends.abort();
    this.isOn = false;
    if (document.fullscreenElement === this.stage) {
      document.exitFullscreen().catch(() => {});
    }
    if (this.isAlone && !isBack && history.state?.everyfin === 'live') {
      history.back();
    }
    this.stage.remove();
    root.classList.remove('is-live', 'is-filled', 'is-alone');
    this.#around.forEach((part) => (part.inert = false));
    this.dispatchEvent(new CustomEvent('end', { detail: { hadFocus } }));
  }
}

/** What this is, for as long as it is on. */
const HONEST = 'The real app, with parts of free films and an invented server. Nothing you do in it leaves your browser.';

/** Who has the keys, for the place under the TV while the app is on. */
function tellKeys(live) {
  const words = make('p', { className: 'keys' });
  words.setAttribute('role', 'status');
  const learned = new Set();
  let said;
  const say = (name, ...text) => {
    if (said !== name + text) {
      said = name + text;
      words.replaceChildren(make('b', { textContent: name }), ...write(text));
    }
  };
  const tell = () => {
    if (!matchMedia('(any-hover: hover)').matches) {
      return say('Go ahead', 'Tap and swipe, as in any app.');
    }
    if (!live.hasKeys) {
      return live.isUsed ? say('Your keys work the page again', 'Click the TV to go on, or press ', 'Enter', '.') : say('Go ahead', 'Click the TV, and your keys work it.');
    }
    // Who has moved, chosen and gone back knows how. The way out stays.
    learned.size < 3 ? say('Your keys work the TV', 'Arrows', ' and ', 'Enter', '. ', 'Backspace', ' goes back, ', 'Esc', ' gives them back.') : say('Your keys work the TV', 'Esc', ' gives them back.');
  };
  const steps = { ArrowLeft: 'move', ArrowRight: 'move', ArrowUp: 'move', ArrowDown: 'move', Enter: 'choose', BrowserBack: 'back' };
  live.addEventListener('press', ({ detail }) => steps[detail] && learned.add(steps[detail]) && tell());
  live.addEventListener('change', tell);
  return words;
}

/** All that stands there, with buttons and what this is. */
function makePanel(live) {
  const buttons = [button('fill', 'Full screen', () => live.fill(true)), button('off', 'Switch off', () => live.end())];
  return make('div', { className: 'under' }, tellKeys(live), make('div', { className: 'ends' }, ...buttons), make('p', { className: 'honest', textContent: HONEST }));
}

/** Whether this browser can run the app at all. */
const isAble = () => typeof WebAssembly === 'object';

/** One sentence for whoever waited. */
const nameProblem = ({ message }) => (Object.values(WORDS).includes(message) ? message : WORDS.broken);

let ahead;

/** Has the browser fetch what the app begins with, after all that is more urgent. It finds that again when the app asks for it. */
export const fetchAhead = () =>
  (ahead ??= (async () => {
    if (!isAble()) {
      return;
    }

    const files = await (await fetch('try/ahead.json')).json();
    // As start.js chooses.
    const isChromium = navigator.vendor === 'Google Inc.' || navigator.userAgent.includes('Edg/');
    await Promise.all([...files.all, ...files[isChromium ? 'wasm' : 'script']].map(async (name) => {
      const { body } = await fetch(`try/${name}`, { priority: 'low' });
      // Nobody needs it here. The browser keeps only what has come to its end.
      await body.pipeTo(new WritableStream());
    }));
  })().catch(() => {}));

let live;

/** Starts the app in the TV, from the picture with the number [screen]. Called again while it starts, it ends that. */
export async function begin(screen = 0) {
  if (live) {
    return live.end();
  }

  const invite = document.querySelector('.invite');
  const [start, words] = [invite.querySelector('button'), invite.querySelector('p')];
  const label = start.querySelector('span');
  const usual = { label: label.textContent, words: [...words.childNodes] };
  // News has to be seen, also where the usual words are not.
  const say = (text) => {
    words.textContent = text;
    words.classList.add('is-news');
  };
  if (!isAble()) {
    start.hidden = true;
    say(WORDS.old);
    return;
  }

  stopFilms();
  const mine = live = new Live(STARTS[screen]);
  const rest = () => {
    invite.classList.remove('is-starting');
    start.removeAttribute('aria-busy');
    label.textContent = usual.label;
    words.replaceChildren(...usual.words);
    words.classList.remove('is-news');
    live = null;
  };
  const panel = makePanel(mine);
  mine.addEventListener('end', ({ detail: { hadFocus } }) => {
    rest();
    invite.classList.remove('is-gone');
    const isHere = hadFocus || panel.contains(document.activeElement);
    panel.remove();
    if (isHere) {
      start.focus({ preventScroll: true });
    }
  });
  invite.classList.add('is-starting');
  start.setAttribute('aria-busy', 'true');
  label.textContent = 'Starting';
  const late = setTimeout(() => say(WORDS.long), LONG);
  try {
    await mine.load();
  } catch (error) {
    if (live === mine) {
      mine.end();
      say(nameProblem(error));
    }
    return;
  } finally {
    clearTimeout(late);
  }

  invite.classList.replace('is-starting', 'is-gone');
  if (!mine.isAlone) {
    glass.after(panel);
  }
  mine.show();
  // Somebody who has gone on to something else meanwhile keeps the keys, and their place on the page.
  if (mine.isAlone || (mine.isInSight && [start, document.body].includes(document.activeElement))) {
    mine.take();
  }
}
