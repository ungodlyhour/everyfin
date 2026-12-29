// The built app in a browser, with a real server behind it. It is read and pressed as a screen reader does.
import { openBrowser, sleep } from '../cast_page/browser.mjs';
import { openSite } from './site.mjs';

const SECOND = 1000;
/** What the PC may take for something on a bad day. */
const PATIENCE = 60 * SECOND;
/** Without a graphics card Chromium draws with the processor, and says so only when asked. */
const more = ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'];
/** What a part of the page is called, to be run in there. */
const getName = `(it) => it.getAttribute('aria-label') || (it.childElementCount ? '' : it.textContent)`;
/** Looks for what has [name] on the page. Flutter tells a page nothing of it until somebody asks to hear it. */
export const find = (name) => `(() => {
  document.querySelector('flt-semantics-placeholder')?.click();
  const all = document.querySelectorAll('flt-semantics-host *');
  const getName = ${getName};
  return [...all].find((it) => getName(it).split('\\n')[0] === ${JSON.stringify(name)});
})()`;
/**
 * Which keys the page has taken from the browser. Its own listener comes first, and looks once all others are through. And what
 * it does when somebody presses a button that the browser has for what plays, such as "pause" on headphones.
 */
export const early = `{
  self.keys = {};
  addEventListener('keydown', (event) => setTimeout(() => (self.keys[event.code] = event.defaultPrevented)), true);
  self.offered = {};
  const { setActionHandler } = MediaSession.prototype;
  MediaSession.prototype.setActionHandler = function (action, handler) {
    self.offered[action] = handler;
    return setActionHandler.call(this, action, handler);
  };
}`;
/** What the browser's own line calls a key that is held along with one. */
const CONTROL = 2;
const KEYS = { Enter: 13, Escape: 27, ArrowUp: 38, ArrowRight: 39, Digit2: 50, F11: 122, F12: 123, Equal: 187, KeyC: 67, KeyF: 70, MediaPlayPause: 179 };

/**
 * [account] is what tool/test_server/start.py has written, [files] the built folder, and [start] what stands behind the address.
 * For [folders] see `openSite`.
 */
export async function openRig({ browser, account, files, folders, missing, start = '', width = 1600, height = 900 }) {
  const site = await openSite({ files, server: account.url, folders });
  if (missing) site.missing = missing;
  const page = await openBrowser(browser, site.addresses[0] + start, { width, height, early, more }).catch((problem) => {
    site.close();
    throw problem;
  });
  const drive = (page) => driveTab({ page, site, account, width });
  const rig = drive(page);
  return {
    ...rig,
    /** Another tab, which is at [start] of the same app. For [more] see `openBrowser`. */
    openTab: async (start = '', more) => drive(await page.openTab(site.addresses[0] + start, more)),
    async close() {
      await page.close();
      site.close();
    },
  };
}

/** Reads and presses what is in one tab. Without a server of its own, as in the try-out of the site, nobody has an [account]. */
export function driveTab({ page, site, account, width }) {
  const wait = async (what, find, patience = PATIENCE) => {
    for (const end = Date.now() + patience; Date.now() < end; await sleep(100)) {
      const found = await find();
      if (found) return found;
    }
    const [address, names] = await page.run(`[location.href, [...document.querySelectorAll('flt-semantics-host *')].map(${getName}).filter(Boolean)]`);
    throw new Error(`${what} never happened at ${address}, which shows ${names.join(' | ')}. ${page.problems.concat(page.logged).slice(-3).join('; ')}`);
  };
  /** Until there is something with [name], below which there may be more lines. */
  const see = (name) => wait(`"${name}"`, () => page.run(`!!${find(name)}`));
  /** As a screen reader does it. */
  const press = (name) =>
    wait(`"${name}"`, () => page.run(`(() => { const it = ${find(name)}; it?.click(); return !!it; })()`));
  const key = async (code, { withControl = false, key = code } = {}) => {
    for (const type of ['rawKeyDown', 'keyUp']) {
      await page.send('Input.dispatchKeyEvent', { type, code, key, modifiers: withControl ? CONTROL : 0, windowsVirtualKeyCode: KEYS[code] });
    }
  };
  /** Until letters go into a field. */
  const isTyping = (kind) => wait(`A field for ${kind}`, () => page.run(`document.activeElement?.type === '${kind}'`));
  const type = (text) => page.send('Input.insertText', { text });
  /** Until the page is another one, which comes of what [act] does. */
  const leave = async (act) => {
    await page.run('self.isLeft = true');
    await act();
    await wait('Another page', () => page.run('!self.isLeft'));
  };
  /** What the film on the page does. */
  const look = () =>
    page.run(`(() => {
      const film = document.querySelector('video');
      if (!film) return null;
      const { currentTime: at, paused: isPaused, videoWidth: width, src, seeking: isJumping } = film;
      return { at, isPaused, width, src, isInPieces: src.startsWith('blob:'), isJumping };
    })()`);
  /** Whether the app has drawn something into this part of the window, which goes from 0 to 1 both ways. */
  const isDrawn = ({ left, top, right, bottom }) =>
    page.run(`(() => {
      const canvases = [];
      for (const places = [document]; places.length; ) {
        for (const it of places.pop().querySelectorAll('*')) {
          if (it.shadowRoot) places.push(it.shadowRoot);
          if (it instanceof HTMLCanvasElement && it.width > 100) canvases.push(it);
        }
      }
      const paper = Object.assign(document.createElement('canvas'), { width: 400, height: 200 }).getContext('2d');
      for (const it of canvases) paper.drawImage(it, 0, 0, 400, 200);
      const { data } = paper.getImageData(${left * 400}, ${top * 200}, ${(right - left) * 400}, ${(bottom - top) * 200});
      return data.some((value, at) => at % 4 === 3 && value > 100);
    })()`);
  /** Asks the server itself, as the one who signs in here, or tells it something. */
  const ask = async (path, { method = 'GET', body } = {}) => {
    const headers = { Authorization: `MediaBrowser Token="${account.token}"`, 'Content-Type': 'application/json' };
    const answer = await fetch(account.url + path, { method, headers, body: body && JSON.stringify(body) });
    if (!answer.ok) throw new Error(`${answer.status} ${path}`);
    return answer.status === 204 ? null : answer.json();
  };
  const findItem = async (name, kind = 'Movie') => {
    const { Items } = await ask(`/Items?recursive=true&includeItemTypes=${kind}&searchTerm=${encodeURIComponent(name)}`);
    return Items[0];
  };
  /** Where the title [name] has its page. */
  const findTitle = async (name, kind) => {
    const [{ Id }, item] = await Promise.all([ask('/System/Info/Public'), findItem(name, kind)]);
    return `#title/${Id}/${item.Id}`;
  };
  /** Until a film has played for a second that was not on before. */
  const watch = (what, before) =>
    wait(what, async () => {
      const film = await look();
      return film?.at > 1 && film.src !== before && film;
    });
  /** Goes to a place in what plays, as a button of the browser does. */
  const jumpTo = (seconds) => page.run(`self.offered.seekto({ action: 'seekto', seekTime: ${seconds} })`);
  /** Has the buttons over a film come up, for as long as nobody has moved the mouse for a while. */
  const point = async () => {
    for (const x of [width / 2, width / 2 + 20]) await page.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y: 300 });
  };
  /** Opens the page of the title [name] and has it played from its start, until it has for a second. */
  const play = async (name, kind) => {
    const { UserData } = await findItem(name, kind);
    await page.run(`location.hash = '${await findTitle(name, kind)}'`);
    // The page before it can have a button of the same name.
    await see('Favourite');
    await press(UserData.PlaybackPositionTicks ? 'Play from the start' : 'Play');
    return watch(name);
  };
  return {
    page,
    site,
    wait,
    look,
    isDrawn,
    ask,
    findItem,
    findTitle,
    play,
    watch,
    jumpTo,
    point,
    see,
    press,
    key,
    type,
    isTyping,
    leave,
    reload: () => leave(() => page.send('Page.reload')),
    goTo: (url) => leave(() => page.send('Page.navigate', { url })),
    getAddress: () => page.run('location.hash'),
    /** All but one of the people have the same password. */
    async signIn(name = account.username, first = 'Home') {
      await press(name);
      await isTyping('password');
      await type(account.password);
      await key('Enter');
      await see(first);
    },
  };
}
