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
const ofApp = (url) => /\/(try\/|live\.|light\.)/.test(url);
/** In bytes. Of what the app fetches after a press, nothing is larger when somebody came near before that. */
const SMALL = 30_000;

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
  const open = async ({ width = 1440, height = 900, hasFinger = false, hasLessMotion = false, blocked = [], early } = {}) => {
    page = await openBrowser(browser, 'about:blank', { width, height, early, more: [...swift, hasFinger ? finger : mouse] });
    if (hasFinger) await page.send('Emulation.setTouchEmulationEnabled', { enabled: true });
    if (hasLessMotion) await page.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });
    if (blocked.length) await page.send('Network.setBlockedURLs', { urls: blocked });
    await page.send('Page.navigate', { url: `${site.origin}/` });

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
    await wait('The invitation', () => page.run(`document.readyState === 'complete' && !!document.querySelector('.invite:not([hidden])')`));
    return { look, point, press, tap, key, wheel, until, wait, start, play };
  };

  /** What the browser says of the line. */
  const line = (facts) => `Object.defineProperty(navigator, 'connection', { value: ${JSON.stringify(facts)} });`;
  const good = line({ effectiveType: '4g', saveData: false });

  test('loads nothing of the app for whoever only reads', async () => {
    const { point, wheel, look } = await open({ early: good });
    await point('.words h1');
    await wheel('.words .lede');
    assert.ok((await look()).scroll > 0);
    await page.run(`scrollTo({ top: 0, behavior: 'instant' })`);
    // On its way to somewhere else.
    await point('.glass');
    await point('.words h1');
    await sleep(1000);
    assert.deepEqual(page.asked.filter(ofApp), []);
  });

  test('loads nothing in advance where that costs money or time', async () => {
    for (const facts of [{ effectiveType: '4g', saveData: true }, { effectiveType: '3g' }, { effectiveType: '4g', type: 'cellular' }]) {
      const { point, key, until } = await open({ early: line(facts) });
      await point('.invite button');
      await key('ArrowRight');
      await until('The next picture', () => page.run(`document.querySelector('a[href="#tv-2"]').matches('[aria-current]')`));
      await sleep(1000);
      assert.deepEqual(page.asked.filter(ofApp), [], JSON.stringify(facts));
      if (facts.type !== 'cellular') await page.close();
    }
  });

  const ways = {
    'with a mouse': [{}, ({ point }) => point('.glass', { y: 0.1 })],
    'with the keys': [{}, ({ key }) => key('ArrowRight')],
    'with a finger': [{ hasFinger: true, width: 1180, height: 820 }, ({ tap }) => tap('.screens', { y: 0.1 })],
  };
  for (const [name, [options, comeNear]] of Object.entries(ways)) {
    test(`loads in advance what the app begins with for whoever comes near ${name}, and starts with a press`, async () => {
      const tools = await open({ ...options, early: good });
      await comeNear(tools);
      const { all, wasm } = JSON.parse(await page.run(`fetch('try/ahead.json').then((answer) => answer.text())`));
      await tools.wait('All of it', () => page.run(`(${JSON.stringify([...all, ...wasm])}).every((name) => performance.getEntriesByName(new URL('try/' + name, location.href).href).some(({ responseEnd }) => responseEnd))`));
      assert.equal((await tools.look()).address, undefined);
      await sleep(300);
      const count = site.asked.length;
      await tools.start();
      // The keys have changed the picture to a channel, which plays.
      assert.deepEqual(site.asked.slice(count).filter(({ path, size }) => size > SMALL && !path.startsWith('/try/play.')), []);
    });
  }

  test('has an invitation that breathes until somebody comes to it or has been in the app', async () => {
    const { point, press, start, until } = await open();
    const breath = () => page.run(`(() => { const it = document.querySelector('.invite button'); const [one] = it.getAnimations({ subtree: true }).filter(({ animationName }) => animationName === 'beckon'); return one?.playState ?? 'none'; })()`);
    assert.equal(await breath(), 'running');
    await point('.invite button');
    assert.equal(await breath(), 'paused');
    await point('.words h1');
    assert.equal(await breath(), 'running');
    await page.run(`document.querySelector('.invite button').focus({ focusVisible: true })`);
    assert.equal(await breath(), 'paused');
    await start();
    await press('.under .off');
    await until('The picture', ({ isLive }) => !isLive);
    await point('.words h1');
    await page.run('document.activeElement.blur()');
    assert.equal(await breath(), 'none');
  });

  test('puts the invitation where the clock is once somebody looks at the pictures', async () => {
    const { press, until, start } = await open();
    const place = () => page.run(`(() => {
      const [tv, it] = ['.glass .screens', '.invite button'].map((part) => document.querySelector(part).getBoundingClientRect());
      return { isAside: it.left > tv.left + tv.width * .75 && it.right < tv.right && it.bottom < tv.top + tv.height * .16, width: it.width, words: getComputedStyle(document.querySelector('.invite p')).opacity };
    })()`);
    const before = await place();
    assert.equal(before.isAside, false);
    // Also whoever presses the one that is there already.
    await press('a[href="#tv-1"]');
    await sleep(700);
    const after = await place();
    assert.deepEqual([after.isAside, after.width < before.width * .75, after.words], [true, true, '0']);
    await press('a[href="#tv-3"]');
    await sleep(700);
    assert.deepEqual(await place(), after);
    await start();
    // It begins with the picture that was chosen.
    await until('Live TV', ({ address }) => address === '#place/54c4e8dbdc43511d9b3a452c48adf58a');
  });

  test('has the invitation shine as much for whoever wants less motion, and stand still', async () => {
    await open({ hasLessMotion: true });
    const now = await page.run(`(() => { const { animationName, opacity, transform, boxShadow } = getComputedStyle(document.querySelector('.invite button'), '::before'); return { animationName, opacity, transform, isLit: boxShadow !== 'none' }; })()`);
    assert.deepEqual(now, { animationName: 'none', opacity: '1', transform: 'none', isLit: true });
  });

  test('goes on to the next picture when a finger swipes over the button', async () => {
    const { wait, look } = await open({ hasFinger: true, width: 390, height: 844 });
    const from = await page.run(`(({ x, y, width, height }) => ({ x: x + width * .7, y: y + height / 2 }))(document.querySelector('.invite button').getBoundingClientRect())`);
    await page.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [from] });
    for (const step of [20, 40, 60, 80]) await page.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ ...from, x: from.x - step }] });
    await page.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await wait('The next picture', () => page.run(`document.querySelector('a[href="#tv-2"]').matches('[aria-current]')`));
    await sleep(500);
    assert.equal((await look()).address, undefined);
  });

  test('lights the room by what is on the screen once it is dark, and draws nothing while that stands still', async () => {
    const { start, press, wait } = await open({ early: `(() => { const real = requestAnimationFrame; self.steps = 0; self.requestAnimationFrame = (step) => { steps++; return real(step); }; })();` });
    await start();
    const isLit = () => page.run(`document.querySelector('.glow canvas').getContext('2d').getImageData(0, 0, 4, 1).data.every((part, at) => at % 4 < 3 || part === 255)`);
    assert.equal(await isLit(), false, 'by day there is the sun');
    await press('.switch');
    await wait('The light', isLit);
    await wait('Rest', async () => {
      const before = await page.run('steps');
      await sleep(1000);
      return before === await page.run('steps');
    });
  });

  test('has some light in the room when the browser lets nobody look at the screen, and that of the screen once it does', async () => {
    const { start, point, press, wait } = await open({ early: `if (parent !== self) { const { getImageData } = CanvasRenderingContext2D.prototype; parent.isRefused = true; CanvasRenderingContext2D.prototype.getImageData = function (...where) { if (parent.isRefused) throw new Error('The operation is insecure.'); return getImageData.apply(this, where); }; }` });
    await start();
    const light = () => page.run(`[...document.querySelector('.glow canvas').getContext('2d').getImageData(0, 0, 1, 1).data]`);
    await press('.switch');
    const calm = await wait('A calm light', async () => ((colour) => colour[3] === 255 && colour)(await light()));
    assert.ok(Math.min(...calm) > 60, `${calm}`);
    await page.run('isRefused = false');
    await point('.live iframe', { y: 0.7 });
    await press('.live iframe', { y: 0.05 });
    await wait('That of the screen', async () => `${await light()}` !== `${calm}`);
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

  test('gives the wheel back to whoever does something else on the page', async () => {
    // While the light changes softly there is only a picture of the page, which no wheel reaches.
    const { start, press, wheel, until, look } = await open({ hasLessMotion: true });
    await start();
    await press('.switch');
    await until('The page has the keys', ({ has }) => has === 'button.switch');
    await wheel('.glass');
    assert.ok((await look()).scroll > 0);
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

  /** For whoever reads on below the TV, and for whoever comes back to it. */
  const scroll = (top) => page.run(`scrollTo({ top: ${top}, behavior: 'instant' })`);

  test('has a film wait while nobody sees it', async () => {
    const { start, play, until } = await open();
    await start();
    await play();
    await scroll(1500);
    await until('Standing still', ({ film }) => film.isPaused);
    await scroll(0);
    await until('Going on', ({ film }) => !film.isPaused);
    const other = await page.openTab(`${site.origin}/privacy`);
    await until('Standing still behind another tab', ({ film }) => film?.isPaused);
    await other.close();
    await page.send('Page.bringToFront');
    await until('Going on', ({ film }) => !film.isPaused);
  });

  test('has a channel wait, and leaves the page where it is, when somebody reads on before the app is there', async () => {
    const { press, until, look } = await open();
    await press('a[href="#tv-2"]');
    await page.run(`document.querySelector('.invite button').addEventListener('click', () => setTimeout(() => scrollTo({ top: 1500, behavior: 'instant' })))`);
    await press('.invite button');
    await until('The app', ({ isLive }) => isLive);
    await sleep(1500);
    const { scroll: place, has, film } = await look();
    assert.deepEqual([place, has, film?.isPaused], [1500, 'body', true]);
    assert.ok(film.at < 0.1, `${film.at}`);
    await scroll(0);
    await until('The channel', ({ film }) => !film.isPaused && film.at > 0.5);
    assert.equal((await look()).has, 'body', 'nobody has asked for the keys');
    await press('.live iframe', { y: 0.5 });
    await until('The app has them', ({ has }) => has === 'app');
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
});
