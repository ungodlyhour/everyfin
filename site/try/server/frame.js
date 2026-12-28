// What the app has to know of a page that shows it inside of itself, and that page of the app. Such a page leaves a host on its
// frame before the app begins, see site/public/live.js:
//
//   canFill      Whether it can give the app more room, by filling the screen or the window
//   isFull       Whether it does so now
//   fill(isFull) Does so, or ends that
//   isSeen       Whether anybody sees the app. What plays waits for that
//   isMeant      Whether somebody uses the app, and not the page around it. Then the wheel is for the app, and it may take the keys
//   leave(step)  Takes the keys back: 0 for the page itself, 1 for what comes after the frame, -1 for what comes before it
//   asksWho      Whether the app begins with asking who is there

/** What is drawn on to find out what light the app gives: so few points that one look costs nothing. */
const PAPER = { width: 16, height: 9 };
/** The app tries out of sight how a browser shows HDR, with a film this wide. */
const TRIAL = 64;

/** Hands out what the page around can ask of the app. */
export function shareFrame(page, host) {
  drawSharp(page);
  shareScreen(page, host);
  shareKeys(page, host);

  const { document } = page;
  const held = new Set();
  const hold = (film) => {
    // One in a window of its own is seen wherever somebody goes.
    if (film.paused || film.ended || film === document.pictureInPictureElement) return;
    film.pause();
    held.add(film);
  };
  document.addEventListener('play', ({ target }) => host.isSeen || hold(target), true);
  return {
    press: (key) => press(page, key),
    /** Whoever comes in with the keys of a keyboard is where the highlight is. The first stop of Flutter is one for screen readers, which find it anyway. */
    enter() {
      if (!isTyping(page)) document.querySelector('flutter-view')?.focus({ preventScroll: true });
    },
    /** What plays stands still until [goOn], as if the browser had done so. */
    hold() {
      document.querySelectorAll('video').forEach(hold);
    },
    goOn() {
      held.forEach((film) => film.play().catch(() => {}));
      held.clear();
    },
    /** Whether a film is on. */
    get isPlaying() {
      return listFilms(page).some(({ paused }) => !paused);
    },
    look: () => look(page),
    watch: (tell) => watch(page, tell),
  };
}

/** The frame of a TV has a fixed size and is drawn smaller or larger. The app then draws as many points as there really are. */
function drawSharp(page) {
  const { frameElement } = page;
  const real = Object.getOwnPropertyDescriptor(page, 'devicePixelRatio')?.get;
  if (!real) return;
  let scale = 1;
  const measure = () => (scale = frameElement.getBoundingClientRect().width / frameElement.offsetWidth || 1);
  measure();
  for (const it of [page, page.visualViewport]) it.addEventListener('resize', measure, true);
  Object.defineProperty(page, 'devicePixelRatio', { get: () => real.call(page) * scale, configurable: true });
}

/** The whole screen belongs to the page around, so the button of the app and the one out there are about the same thing. */
function shareScreen(page, host) {
  const { document } = page;
  Object.defineProperties(document, {
    fullscreenEnabled: { get: () => host.canFill, configurable: true },
    fullscreenElement: { get: () => (host.isFull ? document.documentElement : null), configurable: true },
  });
  document.documentElement.requestFullscreen = async () => host.fill(true);
  document.exitFullscreen = async () => host.fill(false);
}

const isTyping = ({ document }) => /^(input|textarea)$/i.test(document.activeElement?.localName ?? '');

/** What a browser scrolls with. In there that would be the page around. With another key they are its own: Alt and an arrow go back. */
const SCROLLS = new Set(['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'PageUp', 'PageDown', 'Home', 'End', ' ']);

/** Arrows and Enter are for the app. These lead out of it, or back in it as the key of a remote does. */
function shareKeys(page, host) {
  const { document } = page;
  const ways = {
    Tab: ({ shiftKey }) => host.leave(shiftKey ? -1 : 1),
    Escape: () => (host.isFull ? host.fill(false) : host.leave(0)),
    Backspace: () => press(page, 'BrowserBack'),
  };
  const taken = new Set();
  page.addEventListener('keydown', (event) => {
    const { key, code, ctrlKey, altKey, metaKey, repeat, isTrusted } = event;
    if (ctrlKey || altKey || metaKey) return;
    if (SCROLLS.has(key) && !isTyping(page)) event.preventDefault();
    const way = ways[key];
    if (!way || !isTrusted || (key === 'Backspace' && isTyping(page))) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    taken.add(code);
    if (!repeat) way(event);
  }, true);
  page.addEventListener('keyup', (event) => taken.delete(event.code) && event.stopImmediatePropagation(), true);

  // Nobody in there hears of it, so the browser scrolls what is around.
  page.addEventListener('wheel', (event) => host.isMeant || event.stopImmediatePropagation(), { capture: true, passive: true });

  // The app wants the keys as soon as it is there. Somebody may be about something else on the page by then.
  const { focus } = page.HTMLElement.prototype;
  page.HTMLElement.prototype.focus = function (options) {
    if (host.isMeant) focus.call(this, options);
  };
}

function press(page, key) {
  for (const it of ['keydown', 'keyup']) {
    page.document.body.dispatchEvent(new page.KeyboardEvent(it, { key, code: key, bubbles: true, cancelable: true }));
  }
}

/** Those that show something. */
const listFilms = ({ document }) => [...document.querySelectorAll('video')].filter(({ videoWidth }) => videoWidth > TRIAL);

/** The colours of the left and the right half of the screen, each as three numbers up to 255. Null when the browser does not hand them out. */
function look(page) {
  try {
    return read(page);
  } catch {
    return null;
  }
}

function read({ document }) {
  const { width, height } = PAPER;
  // On the graphics card, where the films are: a whole picture that comes from there takes longer than these few points.
  const paper = (read.paper ??= Object.assign(document.createElement('canvas'), PAPER).getContext('2d', { willReadFrequently: false }));
  paper.imageSmoothingQuality = 'medium';
  paper.fillStyle = '#000';
  paper.fillRect(0, 0, width, height);
  // Only a canvas that is handed whole pictures may be looked at. One that WebGL draws on is empty after that in Safari, until
  // something moves.
  const drawn = [...(document.querySelector('flt-glass-pane')?.shadowRoot?.querySelectorAll('canvas') ?? [])].filter((it) => it.getContext('bitmaprenderer'));
  for (const it of [...listFilms({ document }), ...drawn]) paper.drawImage(it, 0, 0, width, height);
  const halves = [0, width / 2].map((left) => mix(paper.getImageData(left, 0, width / 2, height).data));
  return halves.flat().some(Boolean) ? halves : null;
}

/** Calls [tell] each time that something new may be on the screen: a picture of a film, or what the app draws. It draws nothing while nothing changes. */
function watch(page, tell) {
  const known = new WeakSet();
  const follow = (film) => {
    known.add(film);
    if (!film.requestVideoFrameCallback) return film.addEventListener('timeupdate', tell);
    const next = () => film.requestVideoFrameCallback(() => {
      tell();
      next();
    });
    next();
  };
  const { requestAnimationFrame } = page;
  const drawn = () => {
    [...page.document.querySelectorAll('video')].filter((film) => !known.has(film)).forEach(follow);
    tell();
  };
  page.requestAnimationFrame = (draw) => requestAnimationFrame.call(page, (time) => {
    draw(time);
    drawn();
  });
  drawn();
}

/** Red, yellow, green and so on, as directions on the wheel of colours. */
const HUES = Array.from({ length: 12 }, (_, at) => [Math.cos((at * Math.PI) / 6), Math.sin((at * Math.PI) / 6)]);
/** So much of the light has the one colour that there is most of. The rest is what all come to together, which is mostly grey. */
const CLEAR = 0.75;

/** The light that [points] give together, which lie one after the other with four numbers each. */
export function mix(points) {
  const heaps = HUES.map(() => ({ weight: 0, sums: [0, 0, 0] }));
  let [light, all] = [0, [0, 0, 0]];
  for (let at = 0; at < points.length; at += 4) {
    const point = [...points.subarray(at, at + 3)];
    const [red, green, blue] = point;
    light += Math.max(...point) / (points.length / 4);
    all = all.map((sum, part) => sum + point[part]);
    // Where it is on the wheel of colours, and how far from the grey in its middle.
    const [x, y] = [red - (green + blue) / 2, ((green - blue) * Math.sqrt(3)) / 2];
    heaps.forEach((heap, hue) => {
      const share = Math.max(0, x * HUES[hue][0] + y * HUES[hue][1]) ** 2 / (Math.hypot(x, y) || 1);
      heap.weight += share;
      heap.sums = heap.sums.map((sum, part) => sum + point[part] * share);
    });
  }
  const { weight, sums } = heaps.reduce((most, heap) => (heap.weight > most.weight ? heap : most));
  const [clear, grey] = [weight ? sums : all, all].map((sum) => sum.map((part) => part / (Math.max(...sum) || 1)));
  return clear.map((part, at) => Math.round((part * CLEAR + grey[at] * (1 - CLEAR)) * light));
}
