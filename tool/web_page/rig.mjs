// The built app in a browser, with a real server behind it. It is read and pressed as a screen reader does.
import { openBrowser, sleep } from '../cast_page/browser.mjs';
import { openSite } from './site.mjs';

const SECOND = 1000;
/** What the PC may take for something on a bad day. */
const PATIENCE = 60 * SECOND;
/** Without a graphics card Chromium draws with the processor, and says so only when asked. */
const more = ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'];
/** Looks for what has [name] on the page. Flutter tells a page nothing of it until somebody asks to hear it. */
export const find = (name) => `(() => {
  document.querySelector('flt-semantics-placeholder')?.click();
  const all = document.querySelectorAll('flt-semantics-host *');
  const getName = (it) => it.getAttribute('aria-label') || (it.childElementCount ? '' : it.textContent);
  return [...all].find((it) => getName(it).split('\\n')[0] === ${JSON.stringify(name)});
})()`;
/** Which keys the page has taken from the browser. Its own listener comes first, and looks once all others are through. */
const early = `{
  self.keys = {};
  addEventListener('keydown', (event) => setTimeout(() => (self.keys[event.code] = event.defaultPrevented)), true);
}`;
/** What the browser's own line calls a key that is held along with one. */
const CONTROL = 2;
const KEYS = { Enter: 13, F11: 122, F12: 123, Equal: 187, KeyC: 67, KeyF: 70 };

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
  const wait = async (what, find, patience = PATIENCE) => {
    for (const end = Date.now() + patience; Date.now() < end; await sleep(100)) {
      const found = await find();
      if (found) return found;
    }
    throw new Error(`${what} never happened at ${await page.run('location.href')}. ${page.problems.concat(page.logged).slice(-3).join('; ')}`);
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
  return {
    page,
    site,
    wait,
    see,
    press,
    key,
    type,
    isTyping,
    leave,
    reload: () => leave(() => page.send('Page.reload')),
    goTo: (url) => leave(() => page.send('Page.navigate', { url })),
    getAddress: () => page.run('location.hash'),
    /** Where the title [name] has its page. */
    async findTitle(name, kind = 'Movie') {
      const ask = async (path) => {
        const answer = await fetch(account.url + path, { headers: { Authorization: `MediaBrowser Token="${account.token}"` } });
        return answer.ok ? answer.json() : Promise.reject(new Error(`${answer.status} ${path}`));
      };
      const [{ Id }, { Items }] = await Promise.all([
        ask('/System/Info/Public'),
        ask(`/Items?recursive=true&includeItemTypes=${kind}&searchTerm=${encodeURIComponent(name)}`),
      ]);
      return `#title/${Id}/${Items[0].Id}`;
    },
    /** All but one of the people have the same password. */
    async signIn(name = account.username) {
      await press(name);
      await isTyping('password');
      await type(account.password);
      await key('Enter');
      await see('Home');
    },
    async close() {
      await page.close();
      site.close();
    },
  };
}
