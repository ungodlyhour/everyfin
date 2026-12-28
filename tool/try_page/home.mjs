// The start page of the site with the app in its TV, in a real browser: tool/test_try.sh. All that is pressed here is pressed as
// a hand does it, because a browser gives the whole screen to nobody else.
import assert from 'node:assert/strict';
import { afterEach, beforeEach, suite, test } from 'node:test';
import { openBrowser, sleep } from '../cast_page/browser.mjs';
import { openSite } from './site.mjs';

const { TRY_SITE: folder, TRY_BROWSER: browser } = process.env;
/** Without a graphics card Chromium draws with the processor, and says so only when asked. It has a mouse, as a computer does. */
const swift = ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'];
const mouse = '--blink-settings=primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4';
const finger = '--blink-settings=primaryHoverType=1,availableHoverTypes=1,primaryPointerType=2,availablePointerTypes=2';
const KEYS = { Tab: 9, Enter: 13, Escape: 27, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Backspace: 8 };
const SHIFT = 8;
const PATIENCE = 60_000;
/** Whatever belongs to trying the app out, and to nobody who only reads the page. */
const ofApp = (url) => /\/(try\/|live\.|remote\.)/.test(url);

suite('The start page', () => {
  let site;
  let page;
  beforeEach(async () => (site = await openSite({ folder })));
  afterEach(async () => {
    const strangers = page.asked.filter((url) => /^(https?|wss?):/.test(url) && !url.startsWith(`${site.origin}/`));
    const refused = page.logged.filter((line) => /Content Security Policy|violates/i.test(line));
    const { problems } = page;
    await page.close();
    site.close();
    assert.deepEqual({ strangers, refused, problems }, { strangers: [], refused: [], problems: [] });
  });

  /** [blocked] are addresses that never come, and [early] runs before anything of a page does. */
  const open = async ({ way = '', width = 1440, height = 900, hasFinger = false, blocked = [], early } = {}) => {
    page = await openBrowser(browser, 'about:blank', { width, height, early, more: [...swift, hasFinger ? finger : mouse] });
    if (hasFinger) await page.send('Emulation.setTouchEmulationEnabled', { enabled: true });
    if (blocked.length) await page.send('Network.setBlockedURLs', { urls: blocked });
    await page.send('Page.navigate', { url: `${site.origin}/${way}` });

    const wait = async (what, find) => {
      for (const end = Date.now() + PATIENCE; Date.now() < end; await sleep(100)) {
        const found = await find();
        if (found) return found;
      }
      throw new Error(`${what} never happened. ${JSON.stringify(await look())} ${page.problems.concat(page.logged).slice(-3).join('; ')}`);
    };
    const look = () =>
      page.run(`(() => {
        const stage = document.querySelector('.live');
        const inside = stage?.querySelector('iframe').contentWindow;
        const film = inside && [...inside.document.querySelectorAll('video')].find(({ videoWidth }) => videoWidth > 100);
        const { activeElement: active, fullscreenElement, documentElement: root } = document;
        return {
          isLive: root.matches('.is-live'), isFilled: root.matches('.is-filled'), isFull: !!stage && fullscreenElement === stage,
          has: stage?.matches('.has-keys') ? 'app' : [active.localName, ...active.classList].join('.'),
          address: inside?.location.hash, size: inside && [inside.innerWidth, inside.innerHeight], mark: inside?.mark,
          film: film && { at: film.currentTime, isPaused: film.paused }, scroll: scrollY, steps: history.length,
          words: document.querySelector('.invite p').textContent, label: document.querySelector('.label')?.textContent,
        };
      })()`);
    const find = (selector, { x = 0.5, y = 0.5 } = {}) =>
      page.run(`(() => { const it = document.querySelector('${selector}')?.getBoundingClientRect(); return it?.width ? { x: it.x + it.width * ${x}, y: it.y + it.height * ${y} } : null; })()`);
    const point = async (selector, where) => {
      const place = await wait(selector, () => find(selector, where));
      await page.send('Input.dispatchMouseEvent', { type: 'mouseMoved', ...place });
      return place;
    };
    const press = async (selector, where) => {
      const place = await point(selector, where);
      for (const type of ['mousePressed', 'mouseReleased']) await page.send('Input.dispatchMouseEvent', { type, ...place, button: 'left', clickCount: 1 });
    };
    const tap = async (selector, where) => {
      const place = await wait(selector, () => find(selector, where));
      await page.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [place] });
      await page.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    };
    const key = async (key, { withShift = false } = {}) => {
      const facts = { key, code: key, windowsVirtualKeyCode: KEYS[key], modifiers: withShift ? SHIFT : 0 };
      await page.send('Input.dispatchKeyEvent', { type: 'keyDown', ...facts, ...(key === 'Enter' && { text: '\r' }) });
      await page.send('Input.dispatchKeyEvent', { type: 'keyUp', ...facts });
    };
    const wheel = async (selector) => {
      await page.send('Input.dispatchMouseEvent', { type: 'mouseWheel', ...(await point(selector)), deltaX: 0, deltaY: 300 });
      await sleep(600);
    };
    const until = (what, fits) => wait(what, async () => ((it) => fits(it) && it)(await look()));
    /** Switches the app on, and leaves a mark in it that is gone once it is loaded anew. */
    const start = async (button = '.invite button') => {
      await press(button);
      await until('The app', ({ isLive, has }) => isLive && has === 'app');
      // Until it shows what is highlighted, which a press is about.
      await sleep(500);
      return page.run(`document.querySelector('.live iframe').contentWindow.mark = 'the same'`);
    };
    /** Goes to what it was that somebody watched last, and on with it. */
    const play = async () => {
      await key('Enter');
      await until('The page of the film', ({ address }) => address.startsWith('#title/'));
      await sleep(600);
      await key('Enter');
      return until('The film', ({ film }) => film && !film.isPaused && film.at > 20);
    };
    await wait('The invitation', () => page.run(`document.readyState === 'complete' && !!document.querySelector('.invite:not([hidden]), .table')`));
    return { look, point, press, tap, key, wheel, until, wait, start, play };
  };

  test('loads nothing of the app for whoever only reads', async () => {
    const { point, wheel, key, look, until } = await open();
    await point('.invite button');
    await point('.glass', { y: 0.2 });
    await key('ArrowRight');
    await until('The next picture', () => page.run(`document.querySelector('a[href="#tv-2"]').matches('[aria-current]')`));
    await wheel('.glass');
    assert.ok((await look()).scroll > 0);
    await sleep(1000);
    assert.deepEqual(page.asked.filter(ofApp), []);
  });

  test('has the app begin where the picture was, and gives it the keys', async () => {
    const { start, press, key, until, look } = await open();
    await press('a[href="#tv-4"]');
    await start();
    const { address, size, steps } = await until('The films', ({ address }) => address.startsWith('#place/'));
    assert.deepEqual(size, [1280, 720], 'the window that the pictures are of');
    await key('ArrowRight');
    await sleep(300);
    await key('Enter');
    await until('A film', ({ address }) => address.startsWith('#title/'));
    await key('Backspace');
    await until('The list again', (now) => now.address === address);
    const inside = await page.run(`(({ unanswered, strangers }) => ({ unanswered, strangers }))(document.querySelector('.live iframe').contentWindow.everyfinTry)`);
    assert.deepEqual(inside, { unanswered: [], strangers: [] });
    assert.equal((await look()).steps, steps, 'the way back of the page is its own');
  });

  test('has a channel play when one was on the picture', async () => {
    const { press, start, look } = await open();
    await press('a[href="#tv-2"]');
    await start();
    const { film } = await look();
    assert.ok(film && !film.isPaused, JSON.stringify(film));
  });

  test('begins for whoever clicks the picture, and not for a finger that only swipes it', async () => {
    const { start } = await open();
    await start('.screens');
    await page.close();
    const { tap, look } = await open({ hasFinger: true, width: 1180, height: 820 });
    await tap('.screens', { y: 0.2 });
    await sleep(1000);
    assert.equal((await look()).address, undefined);
  });

  test('stands exactly where the picture was, also on a tablet', async () => {
    for (const [width, height] of [[1180, 820], [820, 1180]]) {
      const { start } = await open({ hasFinger: true, width, height });
      await start();
      const [app, picture] = await page.run(`['.live iframe', '.screens img'].map((name) => document.querySelector(name).getBoundingClientRect()).map(({ x, y, width, height }) => [x, y, width, height])`);
      app.forEach((side, at) => assert.ok(Math.abs(side - picture[at]) < 2, `${app} and ${picture}`));
      if (width === 1180) await page.close();
    }
  });

  test('gives the keys and the wheel back, and takes them again', async () => {
    const { start, key, press, wheel, until, look } = await open();
    await start();
    await wheel('.glass');
    assert.equal((await look()).scroll, 0, 'the wheel is for the app');
    await key('Escape');
    await until('The page has them', ({ has }) => has.startsWith('div.live'));
    await wheel('.glass');
    assert.ok((await look()).scroll > 0, 'the wheel is for the page');
    await page.run(`scrollTo({ top: 0, behavior: 'instant' })`);
    await key('Enter');
    await until('The app has them', ({ has }) => has === 'app');
    await key('Tab');
    await until('What comes after the TV', ({ has }) => has === 'button.press.fill');
    await key('Tab', { withShift: true });
    await until('The app has them', ({ has }) => has === 'app');
    await key('Tab', { withShift: true });
    await until('What comes before the TV', ({ has }) => has === 'a.also');
    await press('.live iframe', { y: 0.1 });
    await until('The app has them', ({ has }) => has === 'app');
  });

  test('fills the screen and goes back while a film goes on, without loading anything anew', async () => {
    const { start, play, press, key, until, wait, look } = await open();
    await start();
    const before = await play();
    await press('.under .fill');
    const full = await until('The whole screen', ({ isFull, has, size }) => isFull && has === 'app' && size[0] === 1440);
    assert.ok(full.film.at > before.film.at && !full.film.isPaused);
    // The browser itself does that for Escape, and tells the page only afterwards.
    await page.run('document.exitFullscreen()');
    const small = await until('The TV', ({ isFull, isFilled, has, size }) => !isFull && !isFilled && has === 'app' && size[0] === 1280);
    assert.ok(small.film.at > full.film.at && !small.film.isPaused);
    // The key of the app is about the same screen.
    await key('f');
    await until('The whole screen', ({ isFull, isFilled, has }) => isFull && isFilled && has === 'app');
    // The bar is long gone by then, and what nobody sees gets no keys.
    await wait('The end of the bar', () => page.run(`getComputedStyle(document.querySelector('.bar')).visibility === 'hidden'`));
    await key('Tab');
    await until('The way back', ({ has }) => has === 'button.press.leave');
    await key('Tab', { withShift: true });
    await until('The app', ({ has }) => has === 'app');
    await wait('The end of the bar', () => page.run(`getComputedStyle(document.querySelector('.bar')).visibility === 'hidden'`));
    await key('Tab', { withShift: true });
    await until('The last button', ({ has }) => has === 'button.press.off');
    await press('.bar .leave');
    await until('The TV', ({ isFilled }) => !isFilled);
    const { mark, address } = await look();
    assert.deepEqual([mark, address], ['the same', before.address]);
    assert.equal(site.asked.filter(({ path }) => path === '/try/').length, 1);
  });

  test('fills the window where no page gets the screen', async () => {
    const { start, press, key, until, look } = await open({ early: 'delete Element.prototype.requestFullscreen;' });
    await start();
    await press('.under .fill');
    await until('The whole window', ({ isFilled, isFull, size }) => isFilled && !isFull && size[0] === 1440 && size[1] === 900);
    assert.ok(await page.run(`!!document.querySelector('.words').closest('[inert]') && !!document.querySelector('#get').closest('[inert]')`));
    await key('Escape');
    const { mark } = await until('The TV', ({ isFilled, has }) => !isFilled && has === 'app');
    assert.equal(mark, 'the same');
    assert.equal(await page.run(`!!document.querySelector('.words').closest('[inert]')`), false);
    assert.equal((await look()).scroll, 0);
  });

  test('has a film wait while nobody sees it', async () => {
    const { start, play, until } = await open();
    await start();
    await play();
    await page.run(`scrollTo({ top: 1500, behavior: 'instant' })`);
    await until('Standing still', ({ film }) => film.isPaused);
    await page.run(`scrollTo({ top: 0, behavior: 'instant' })`);
    await until('Going on', ({ film }) => !film.isPaused);
  });

  test('leaves nothing of the app when it is switched off, and starts once more', async () => {
    const { start, play, press, until, look } = await open();
    await start();
    await play();
    await press('.under .off');
    await until('The picture', ({ isLive, has, address }) => !isLive && has === 'button.button' && address === undefined);
    const asked = page.asked.length;
    await sleep(1500);
    assert.equal(page.asked.length, asked, 'nobody asks for anything any more');
    assert.equal(await page.run(`document.querySelector('.screens').inert`), false);
    await start();
    assert.equal((await look()).address, '');
  });

  const reasons = [
    ['live.js does not come', { blocked: ['*/live.js'] }, /did not come/],
    ['the page of the app does not come', { blocked: ['*/try/'] }, /line broke off/],
    ['the app itself does not come', { blocked: ['*/try/main.*'] }, /did not start/],
    ['the browser cannot run it', { early: 'delete self.WebAssembly;' }, /cannot run/],
  ];
  for (const [name, options, words] of reasons) {
    test(`leaves the picture and says so when ${name}`, async () => {
      const { press, until } = await open(options);
      await press('.invite button');
      const { isLive, address } = await until('One sentence', (now) => words.test(now.words));
      assert.deepEqual([isLive, address], [false, undefined]);
      // What a browser says of files that did not come is expected here.
      page.logged.length = 0;
    });
  }

  test('begins beside a channel that this browser cannot play', async () => {
    const { start, press, until, look } = await open({ early: 'delete self.MediaSource; delete self.ManagedMediaSource;' });
    await press('a[href="#tv-2"]');
    await start();
    await until('Its page', ({ address }) => address.startsWith('#title/'));
    await sleep(1000);
    assert.equal((await look()).film, undefined);
  });

  test('fills the window of a phone at once, and has its button go back in the app', async () => {
    const { start, tap, until, look } = await open({ hasFinger: true, width: 390, height: 844 });
    const { steps } = await look();
    await start();
    const { size, isFilled } = await look();
    assert.ok(isFilled && size[0] === 390 && size[1] > 780, `${size}`);
    // The large button below the title.
    await tap('.live iframe', { x: 0.3, y: 0.41 });
    await until('A film', ({ film }) => film && !film.isPaused);
    await page.run('history.back()');
    await until('The app without it', ({ film, isLive }) => !film && isLive);
    await page.run('history.back()');
    await until('The page', ({ isLive, isFilled, address }) => !isLive && !isFilled && address === undefined);
    assert.equal((await look()).steps, steps + 1, 'the step of the app is ahead, where it harms nobody');
  });

  suite('with the remote', () => {
    test('loads nothing of the app for whoever only points, however wide the window is', async () => {
      const { point, wheel, look } = await open({ way: '?way=b' });
      for (const width of [1440, 600]) {
        await page.send('Emulation.setDeviceMetricsOverride', { width, height: 900, deviceScaleFactor: 1, mobile: false });
        await point('.words h1');
        await point('.glass');
        await point('.glass', { y: 0.6 });
        await sleep(1000);
      }
      const { isLive, address } = await look();
      assert.deepEqual([isLive, address], [false, undefined]);
      await wheel('.glass');
      assert.ok((await look()).scroll > 0, 'the page is still there to read');
      assert.deepEqual([...new Set(page.asked.filter(ofApp).map((url) => new URL(url).pathname))].sort(), ['/remote.css', '/remote.js']);
    });

    test('wakes the TV for whoever clicks it', async () => {
      const { start } = await open({ way: '?way=b' });
      await start('.glass');
    });

    test('does what a keyboard does, and is off when it is switched off', async () => {
      const { start, press, until } = await open({ way: '?way=b' });
      await start('.key.power');
      await press('.key.ArrowRight');
      await press('.key.Enter');
      await until('Another film', ({ address, has }) => address.startsWith('#title/') && has === 'app');
      await press('.key.BrowserBack');
      await until('Home', ({ address }) => address === '');
      await press('.key.power');
      await until('The picture', ({ isLive, address }) => !isLive && address === undefined);
    });
  });
});
