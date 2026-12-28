// The film about Everyfin. It plays after a press here, or after one on the start page, which then calls begin(). Before that nothing of it is fetched.
import { comes, feed, pause } from './pieces.js';

const LIST = new URL('play/film.m3u8', import.meta.url).href;
/** In points. On a smaller screen nobody sees more in the large film, which weighs twice as much. */
const LARGE = 1100;
/** Below this part of the film in sight, nobody watches. */
const IN_SIGHT = .3;
/** In milliseconds: so long the page takes to go dark around the film, see .cinema in style.css. */
const DARK = 250;
/** In milliseconds. Whoever waits longer sees that the film comes. */
const LONG = 500;
/** In points. A hand that has just pressed is not still at once. */
const NUDGE = 8;
const BROKEN = 'The line broke off. Press Play to go on.';

const stage = document.querySelector('.screen');
const video = document.querySelector('video');
const start = document.querySelector('.start');
const label = start.querySelector('.button span');
const last = document.querySelector('.last');
const news = document.querySelector('.news');
const words = document.querySelector('details');

// The start page shows it over itself, and in the middle of itself.
const isOverPage = !!frameElement?.closest('dialog');
const isPart = !!frameElement && !isOverPage;

const takesPieces = 'MediaSource' in self;
/** Safari reads the list by itself, and only then hands the film to a TV with AirPlay. So does whoever has no other way. */
let readsList = !takesPieces || 'WebKitPlaybackTargetAvailabilityEvent' in self;
const isLarge = Math.max(screen.width, screen.height) > LARGE && !navigator.connection?.saveData;
let isThere = false;
/** Has somebody seen it to its end, here or in the other place of the start page? */
let isSeen = false;
/** Has a key begun it? Then nothing else may call up the controls of the browser, such as for whoever has the page read out. */
let isByKeys = false;

/** The way in ("start"), nothing new yet ("dark"), that the film comes ("coming"), the film ("film"), or its last picture and what leads on ("end"). */
let shows;
const isAwaited = () => shows === 'dark' || shows === 'coming';
/** Where the mouse was when the film began. */
let from;

/** With the controls of the browser, or as a picture that takes no keys. */
function setUsable(isUsable) {
  video.controls = isUsable;
  video.inert = !isUsable;
}

function show(what) {
  shows = what;
  start.hidden = what !== 'start' && what !== 'coming';
  start.disabled = what === 'coming';
  start.classList.toggle('is-starting', what === 'coming');
  label.textContent = what === 'coming' ? 'Starting' : 'Play the film';
  // What leads on is below the film.
  stage.classList.toggle('is-over', what === 'end');
  if (what !== 'dark') {
    last.hidden = what !== 'end' || video.ended;
  }
  // The film has words where browsers put their controls, so these come only once somebody wants them.
  setUsable(what === 'film' && isByKeys);
  from = undefined;
}

/** Has the film come, for whoever is at the second [now]. Fails once it cannot go on. */
async function fetchFilm(now) {
  const breaks = comes(video, 'error').then(() => { throw video.error });
  if (readsList) {
    video.src = LIST;
    await Promise.race([comes(video, 'loadedmetadata'), breaks]);
    video.currentTime = now;
    return breaks;
  }

  return Promise.race([feed(video, LIST, { isLarge, now }), breaks]);
}

/** Goes on where it was, also after the line broke off. It may have to wait for [time]. */
async function play(time = 0) {
  news.textContent = '';
  if (!isThere) {
    isThere = true;
    fetchFilm(video.currentTime).catch(() => {
      isThere = false;
      readsList &&= !takesPieces;
      stop();
      news.textContent = BROKEN;
    });
  }
  if (time) {
    await pause(time);
    if (!isAwaited()) {
      return;
    }
  }
  await video.play();
}

function stop() {
  video.pause();
  // Whoever has not seen anything of it yet can press again.
  if (isAwaited()) {
    rest();
  }
}

/** As before the first press. For whoever has seen it, as after its end. */
function rest() {
  if (document.pictureInPictureElement) {
    document.exitPictureInPicture();
  }
  video.pause();
  show(isSeen ? 'end' : 'start');
}

let late;
/** From the beginning, with sound. A browser that wants a press in here for that shows what to press. [hasKeys] is whether somebody pressed a key for it. */
function begin(hasKeys) {
  // The page may have come only after somebody went to another tab.
  if (document.hidden) {
    rest();
    return;
  }

  isByKeys = hasKeys;
  // Over the page everything is black first, and only then comes the film.
  last.hidden ||= isOverPage;
  show(isOverPage || shows === 'end' ? 'dark' : 'coming');
  clearTimeout(late);
  late = setTimeout(() => shows === 'dark' && show('coming'), LONG);
  video.currentTime = 0;
  // Whoever has read the words is below it.
  scrollTo({ top: 0, behavior: 'instant' });
  // Firefox gives nothing in a frame the keys before the frame has them.
  frameElement?.focus({ preventScroll: true });
  // Not the film itself, or Chrome leaves its controls over the words of the film.
  stage.focus({ preventScroll: true, focusVisible: hasKeys });
  if (isPart) {
    // With what leads on at its end, unless its words are open and take more than the window.
    (words.open ? stage : frameElement).scrollIntoView({ block: 'center' });
  }
  // Safari plays with sound only within the press, and has to ask for more before it can begin.
  play(isOverPage && !readsList ? DARK : 0).catch(({ name }) => {
    if (name === 'NotAllowedError') {
      show('start');
      start.focus({ preventScroll: true });
    }
  });
}

rest();
// Browsers leave out what stands in a part that is closed.
stage.ariaDescription = document.getElementById('heard').textContent;
for (const it of [start, document.querySelector('.again')]) {
  it.addEventListener('click', ({ detail }) => begin(detail === 0));
}

stage.addEventListener('pointermove', ({ pointerType, screenX: x, screenY: y }) => {
  if (pointerType !== 'mouse' || shows !== 'film') {
    return;
  }

  // Browsers also say this of a mouse at rest once something moves below it.
  from ??= { x, y };
  if (Math.hypot(x - from.x, y - from.y) > NUDGE) {
    setUsable(true);
  }
});
// Without the controls the film itself hears no press, so it does not stop for that.
stage.addEventListener('click', () => shows === 'film' && setUsable(true));
stage.addEventListener('keydown', (event) => {
  if (event.target !== stage || event.key === 'Escape') {
    return;
  }

  if (event.key === ' ') {
    event.preventDefault();
    if (shows === 'film') {
      video.paused ? play().catch(() => {}) : video.pause();
    } else if (!isAwaited()) {
      begin(true);
    }
  }
  if (shows === 'film') {
    setUsable(true);
  }
});
// Somebody has pressed it in the controls of the browser.
video.addEventListener('play', () => isThere || play().catch(() => {}));
video.addEventListener('playing', () => shows === 'film' || show('film'));
video.addEventListener('pause', () => {
  if (!video.paused || video.ended) {
    return;
  }

  // Whatever has stopped it: there is something to press.
  stop();
  if (shows === 'film') {
    setUsable(true);
  }
});
// Browsers say with their controls that a film waits for the line.
video.addEventListener('waiting', () => setTimeout(() => {
  if (shows === 'film' && video.readyState < video.HAVE_FUTURE_DATA) {
    setUsable(true);
  }
}, LONG));
video.addEventListener('ended', () => {
  if (document.activeElement === video) {
    stage.focus({ preventScroll: true });
  }
  isSeen = true;
  // The last picture says what this is and where to find it. Browsers would leave their controls on that.
  show('end');
  // Without the controls there would be no way out of the whole screen, and the way on is below the film.
  if (document.fullscreenElement) {
    document.exitFullscreen();
  } else if (video.webkitDisplayingFullscreen) {
    video.webkitExitFullscreen();
  }
});

self.everyfinFilm = {
  begin,
  stop,
  rest,
  /** Somebody has seen it to its end in the other place. */
  see() {
    isSeen = true;
    if (shows === 'start') {
      rest();
    }
  },
  get isPlaying() { return !video.paused; },
  get isSeen() { return isSeen; },
};

// Sound from nowhere is not what somebody expects who reads on, or is in another tab.
let isInSight = true;
const isElsewhere = () => [document.pictureInPictureElement, document.fullscreenElement].includes(video);
const look = () => (document.hidden || !isInSight) && !isElsewhere() && stop();
new IntersectionObserver((all) => {
  isInSight = all.at(-1).intersectionRatio >= IN_SIGHT;
  look();
}, { threshold: [0, IN_SIGHT] }).observe(video);
document.addEventListener('visibilitychange', look);
document.addEventListener('fullscreenchange', look);
video.addEventListener('leavepictureinpicture', look);

const root = document.documentElement;
root.classList.toggle('is-inside', !!frameElement);
root.classList.toggle('is-part', isPart);
if (isPart) {
  // The heading above it says how long it is.
  start.querySelector('.long').textContent = 'With sound';
  // Its frame has the right height from the beginning, see .showing in style.css. Only the words need more once somebody reads them:
  // Safari breaks off its way to a part of the page when the height of anything changes meanwhile.
  new ResizeObserver(([{ borderBoxSize: [{ blockSize }] }]) => {
    frameElement.style.height = words.open ? `${blockSize}px` : '';
  }).observe(document.querySelector('main'));
}
for (const link of document.querySelectorAll('.onward a')) {
  link.addEventListener('click', (event) => {
    // Firefox leaves the keys to a frame until that lets go of them.
    frameElement?.blur();
    // The app is there already, in the TV of that page.
    if (frameElement && link.matches('.try')) {
      event.preventDefault();
      frameElement.dispatchEvent(new Event('try', { bubbles: true }));
    }
  });
}
// That page also hears when the film begins and when it stops.
for (const type of ['play', 'pause', 'ended']) {
  video.addEventListener(type, () => frameElement?.dispatchEvent(new Event('film', { bubbles: true })));
}
