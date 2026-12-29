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
/** The two places of the film about Everyfin: over the page and below its rooms. */
const [CINEMA, BAND] = ['.cinema', '.showing'];
/** In points. A window this high has all of the page in it, so the TV, the link to the film and the film below the rooms stay in sight. */
const ALL = 12_000;
/** In seconds. The film is over a moment later. */
const NEAR_END = 43.5;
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
    /** Where something is on the page, or in the film that is [inside] of a part of it. */
    const find = (selector, { x = 0.5, y = 0.5, inside } = {}) =>
      page.run(`(() => {
        const frame = ${inside ? `document.querySelector('${inside} iframe.film')` : null};
        const around = frame?.getBoundingClientRect();
        const it = (frame?.contentDocument ?? document).querySelector('${selector}')?.getBoundingClientRect();
        return it?.width ? { x: (around?.x ?? 0) + it.x + it.width * ${x}, y: (around?.y ?? 0) + it.y + it.height * ${y} } : null;
      })()`);
    /** Where it is once it stands still: a press on what still moves lands beside it. */
    const settle = async (selector, where) => {
      let last;
      return wait(selector, async () => {
        const place = await find(selector, where);
        const isStill = place && JSON.stringify(place) === last;
        last = JSON.stringify(place);
        return isStill && place;
      });
    };
    const point = async (selector, where) => {
      const place = await settle(selector, where);
      await page.send('Input.dispatchMouseEvent', { type: 'mouseMoved', ...place });
      return place;
    };
    const press = async (selector, where) => {
      const place = await point(selector, where);
      for (const type of ['mousePressed', 'mouseReleased']) await page.send('Input.dispatchMouseEvent', { type, ...place, button: 'left', clickCount: 1 });
    };
    const tap = async (selector, where) => {
      const place = await settle(selector, where);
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
      // A slow machine has nothing to press there yet, or the second press comes as the film begins and stops it.
      const isOn = ({ film }) => film && !film.isPaused;
      await wait('The player', async () => {
        await key('Enter');
        for (const end = Date.now() + 5000; Date.now() < end; await sleep(100)) if (isOn(await look())) return true;
      });
      return until('The film', (it) => isOn(it) && it.film.at > 20);
    };
    /** What the film about Everyfin does in one of its two places, once its page is there. */
    const lookAtFilm = (place) =>
      page.run(`(() => {
        const frame = document.querySelector('${place} iframe.film');
        const inside = frame.contentDocument;
        const video = inside?.querySelector('video');
        return {
          isOpen: document.querySelector('.cinema').open, isThere: !!video, isPlaying: !!video && !video.paused, isOver: !!video?.ended,
          at: video?.currentTime, waits: !!inside?.querySelector('.start:enabled')?.checkVisibility(), says: inside?.querySelector('.start .button')?.innerText,
          isComing: !!inside?.querySelector('.start:disabled')?.checkVisibility(), leadsOn: !!inside?.querySelector('.onward')?.checkVisibility(), hasControls: !!video?.controls,
          has: inside?.activeElement?.classList[0], isCut: frame.clientHeight < Math.floor(inside?.querySelector('main')?.getBoundingClientRect().height), given: frame.style.height,
        };
      })()`);
    const untilFilm = (place, what, fits) => wait(what, async () => ((it) => fits(it) && it)(await lookAtFilm(place)));
    /** Until the browser has gone back too, which takes a moment longer. */
    const closeFilm = async () => {
      await key('Escape');
      await untilFilm(CINEMA, 'The page', ({ isOpen, isPlaying }) => !isOpen && !isPlaying);
      await wait('The step back', () => page.run('history.state === null'));
    };
    const seeFilm = (place) => untilFilm(place, 'The film', ({ isPlaying, isComing, waits, at }) => isPlaying && !isComing && !waits && at > 0);
    /** To its last picture. */
    const endFilm = async (place, second = NEAR_END) => {
      await seeFilm(place);
      await page.run(`document.querySelector('${place} iframe.film').contentDocument.querySelector('video').currentTime = ${second}`);
      return untilFilm(place, 'Its end', ({ isOver, leadsOn }) => isOver && leadsOn);
    };
    const resize = (width, height) => page.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
    /** So slow that somebody sees what comes before the film. */
    const slowDown = (downloadThroughput = -1, latency = 0) => page.send('Network.emulateNetworkConditions', { offline: false, latency, downloadThroughput, uploadThroughput: -1 });
    /** To the film below the rooms. */
    const goToBand = async () => {
      await page.run(`document.querySelector('.showing').scrollIntoView({ block: 'end', behavior: 'instant' })`);
      await untilFilm(BAND, 'The film to press', ({ waits }) => waits);
    };
    await wait('The invitation', () => page.run(`document.readyState === 'complete' && !!document.querySelector('.invite:not([hidden])')`));
    return { look, find, point, press, tap, key, wheel, until, wait, start, play, untilFilm, closeFilm, seeFilm, endFilm, goToBand, resize, slowDown };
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
    await until('What comes before the TV, the link to the film', ({ has }) => has === 'a');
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

  test('opens the film over the page, and gives the keys back to whoever had them', async () => {
    const { press, key, until, untilFilm, closeFilm, start } = await open();
    await press('.watch a');
    await untilFilm(CINEMA, 'The film', ({ isPlaying, has }) => isPlaying && has === 'screen');
    await closeFilm();
    await until('The link', ({ has }) => has === 'a');

    await start();
    await press('.watch a');
    await untilFilm(CINEMA, 'The film', ({ isPlaying }) => isPlaying);
    await until('The page', ({ has }) => has !== 'app');
    await key('Escape');
    await until('The app has them', ({ has }) => has === 'app');
  });

  test('leaves the page where it is when the film closes, also with a part of it in the address', async () => {
    const { press, key, until, untilFilm, wait, look } = await open();
    await press('.top nav a[href="#get"]');
    await until('The downloads', ({ scroll }) => scroll > 2000);
    await sleep(1000);
    // A slow machine may still be on its way down, and goes on with that.
    await wait('The top', async () => {
      await page.run(`scrollTo({ top: 60, behavior: 'instant' })`);
      await sleep(300);
      return (await look()).scroll === 60;
    });
    await press('.watch a');
    await untilFilm(CINEMA, 'The film', ({ isPlaying }) => isPlaying);
    await key('Escape');
    await until('The link', ({ has }) => has === 'a');
    await sleep(500);
    assert.equal((await look()).scroll, 60);
  });

  test('begins at the film again for whoever has read its words', async () => {
    const { press, closeFilm, untilFilm } = await open({ width: 1000, height: 400 });
    await page.run(`document.querySelector('.watch').scrollIntoView({ block: 'center', behavior: 'instant' })`);
    await press('.watch a');
    await untilFilm(CINEMA, 'The film', ({ isPlaying }) => isPlaying);
    await page.run(`(() => {
      const details = document.querySelector('.cinema iframe').contentDocument.querySelector('details');
      details.open = true;
      details.scrollIntoView({ block: 'end', behavior: 'instant' });
    })()`);
    await untilFilm(CINEMA, 'Silence, as nobody sees it', ({ isPlaying }) => !isPlaying);
    await closeFilm();
    await press('.watch a');
    await untilFilm(CINEMA, 'The film again', ({ isPlaying }) => isPlaying);
    assert.equal(await page.run(`document.querySelector('.cinema iframe').contentWindow.scrollY`), 0);
  });

  test('has the app fall silent for the film also in a window of its own, and the film for that', async () => {
    const { press, until, untilFilm, start, play } = await open();
    await start();
    await play();
    await page.run(`(() => {
      const { document: inside } = document.querySelector('.live iframe').contentWindow;
      const film = [...inside.querySelectorAll('video')].find(({ videoWidth }) => videoWidth > 100);
      Object.defineProperty(inside, 'pictureInPictureElement', { value: film });
    })()`);
    await press('.watch a');
    await untilFilm(CINEMA, 'The film', ({ isPlaying }) => isPlaying);
    await until('The app is still', ({ film }) => film.isPaused);
    await page.run(`document.querySelector('.live iframe').contentDocument.pictureInPictureElement.play()`);
    await untilFilm(CINEMA, 'Silence', ({ isPlaying }) => !isPlaying);
    await until('The app goes on', ({ film }) => !film.isPaused);
  });

  test('has the app wait for as long as the film lies over it, also while that stands still', async () => {
    const { press, until, untilFilm, endFilm, start, play } = await open();
    await start();
    await play();
    await press('.watch a');
    await endFilm(CINEMA);
    await sleep(500);
    assert.equal((await until('The app', () => true)).film.isPaused, true, 'after its end');
    await page.run('history.back()');
    await until('The app goes on', ({ film }) => !film.isPaused);
    await page.run('history.forward()');
    await untilFilm(CINEMA, 'The film', ({ isOpen }) => isOpen);
    await until('The app is still', ({ film }) => film.isPaused);
  });

  test('has the way out of the film before the film', async () => {
    const { press, untilFilm, slowDown } = await open();
    await slowDown(-1, 3000);
    await press('.watch a');
    await untilFilm(CINEMA, 'Nothing but the way out', ({ isOpen, isThere }) => isOpen && !isThere);
    await press('.cinema button');
    await untilFilm(CINEMA, 'The page', ({ isOpen }) => !isOpen);
  });

  test('fetches nothing of the film for whoever only reads', async () => {
    const { goToBand, wheel, look } = await open();
    await goToBand();
    const { scroll } = await look();
    await wheel('.showing iframe');
    assert.notEqual((await look()).scroll, scroll, 'the wheel is for the page');
    assert.deepEqual(site.asked.filter(({ path }) => path.startsWith('/film/play/')), []);
  });

  const places = { 'over the page': [CINEMA, ({ press }) => press('.watch a')], 'below the rooms': [BAND, ({ goToBand, press }) => goToBand().then(() => press('.start', { inside: BAND }))] };
  for (const [name, [inside, begin]] of Object.entries(places)) {
    test(`leaves the last picture of the film ${name} to itself, and leads from there into the app`, async () => {
      const tools = await open();
      const { press, until, untilFilm, endFilm } = tools;
      await begin(tools);
      assert.equal((await endFilm(inside)).hasControls, false);
      await press('.again', { inside });
      await untilFilm(inside, 'The film once more', ({ isPlaying, leadsOn, at }) => isPlaying && !leadsOn && at < 40);
      await endFilm(inside);
      await press('.try', { inside });
      await until('The app', ({ isLive, has }) => isLive && has === 'app');
      assert.ok((await tools.look()).scroll < 300, 'the way back to the TV is long');
    });

    test(`leads from the end of the film ${name} to the downloads`, async () => {
      const tools = await open();
      const { press, until, endFilm } = tools;
      await page.run(`document.mark = 'the same'`);
      await begin(tools);
      await endFilm(inside);
      const { scroll } = await tools.look();
      await press('.get', { inside });
      await until('The downloads', ({ scroll: now }) => now > Math.max(scroll, 2000));
      assert.equal(await page.run('location.hash'), '#get');
      assert.equal(await page.run('document.mark'), 'the same', 'nothing is loaded anew');
    });
  }

  test('gives the film below the rooms the room for its words, and for what leads on', async () => {
    const { goToBand, press, untilFilm, endFilm } = await open();
    await goToBand();
    const getHeight = () => page.run(`document.querySelector('.showing iframe').clientHeight`);
    const height = await getHeight();
    await press('.start', { inside: BAND });
    await endFilm(BAND);
    const { isCut, given } = await untilFilm(BAND, 'The buttons', ({ leadsOn }) => leadsOn);
    // Safari breaks off its way to the downloads when the height of anything changes meanwhile.
    assert.deepEqual([isCut, given, await getHeight()], [false, '', height], 'the page stands still');
    await press('summary', { inside: BAND });
    await untilFilm(BAND, 'Room for the words', ({ isCut, given }) => given && !isCut);
    assert.ok(await getHeight() > height + 50);
    await press('summary', { inside: BAND });
    await untilFilm(BAND, 'As before', ({ given }) => !given);
    assert.equal(await getHeight(), height);
  });

  test('has room in one window for the film below the rooms, its heading and what leads on', async () => {
    const { goToBand, find, press, endFilm, resize } = await open();
    await goToBand();
    for (const [width, height] of [[1280, 720], [1366, 650], [1920, 970], [2560, 1300]]) {
      await resize(width, height);
      const top = await page.run(`document.querySelector('.showing').getBoundingClientRect().top`);
      const { y } = await find('summary', { inside: BAND, y: 1 });
      assert.ok(y - top < height, `${width} by ${height}: ${y - top}`);
    }
    await resize(1280, 720);
    await page.run(`document.querySelector('.showing').scrollIntoView({ block: 'start', behavior: 'instant' })`);
    await press('.start', { inside: BAND });
    await endFilm(BAND);
    const [above, below] = await Promise.all([find('.screen', { inside: BAND, y: 0 }), find('.onward', { inside: BAND, y: 1 })]);
    assert.ok(above.y > 0 && below.y < 720, `${above.y} to ${below.y}`);
  });

  test('leaves what is below the film where it is when that ends on a phone, and its buttons in one row', async () => {
    const { goToBand, find, tap, endFilm, resize } = await open({ hasFinger: true, width: 390, height: 844 });
    await goToBand();
    const getPlace = () => page.run(`document.querySelector('.does').offsetTop`);
    const before = await getPlace();
    await tap('.start', { inside: BAND });
    const { isCut } = await endFilm(BAND);
    assert.deepEqual([isCut, await getPlace()], [false, before]);
    for (const width of [390, 360, 320]) {
      await resize(width, 844);
      const rows = await Promise.all(['.try', '.get', '.again'].map((name) => find(name, { inside: BAND })));
      assert.ok(rows.every(({ y }) => Math.abs(y - rows[0].y) < 3), JSON.stringify(rows));
      const { x } = await find('.again', { inside: BAND, x: 1 });
      assert.ok(x < width, `${x} of ${width}`);
    }
  });

  test('has the line to the film beside the download where there is no room below that', async () => {
    const { find, resize } = await open();
    for (const width of [1100, 1180, 1280, 1366, 1440]) {
      await resize(width, 800);
      const [button, line] = await Promise.all([find('#own'), find('.watch')]);
      assert.ok(Math.abs(button.y - line.y) < 3, `${width}: ${button.y} and ${line.y}`);
    }
  });

  test('says that the film comes while it does', async () => {
    const { goToBand, press, closeFilm, untilFilm, seeFilm, slowDown } = await open();
    await goToBand();
    await scroll(0);
    await slowDown(200_000);
    await press('.watch a');
    await untilFilm(CINEMA, 'That it comes', ({ isComing, says }) => isComing && says === 'Starting');
    await closeFilm();
    await goToBand();
    await press('.start', { inside: BAND });
    await untilFilm(BAND, 'That it comes', ({ isComing, says }) => isComing && says === 'Starting');
    await slowDown();
    await seeFilm(BAND);
  });

  test('shows the controls of the browser once somebody wants them, and not over the first words', async () => {
    const { press, point, closeFilm, untilFilm, seeFilm } = await open();
    await press('.watch a');
    await seeFilm(CINEMA);
    await sleep(1000);
    const calm = await untilFilm(CINEMA, 'The film', () => true);
    assert.equal(calm.hasControls, false);
    await press('.screen', { inside: CINEMA, x: 0.6 });
    const pressed = await untilFilm(CINEMA, 'The controls', ({ hasControls }) => hasControls);
    assert.equal(pressed.isPlaying, true, 'a press brings them, and does not stop the film');

    await closeFilm();
    await press('.watch a');
    await untilFilm(CINEMA, 'The film without them', ({ isPlaying, hasControls }) => isPlaying && !hasControls);
    await seeFilm(CINEMA);
    await point('.screen', { inside: CINEMA, x: 0.3 });
    await point('.screen', { inside: CINEMA, x: 0.4 });
    await untilFilm(CINEMA, 'The controls', ({ hasControls, isPlaying }) => hasControls && isPlaying);
  });

  test('closes and opens the film with the buttons of the browser, and waits for a press then', async () => {
    const { press, until, untilFilm, seeFilm, look } = await open();
    await press('.watch a');
    await seeFilm(CINEMA);
    await page.run('history.back()');
    await untilFilm(CINEMA, 'The page', ({ isOpen, isPlaying }) => !isOpen && !isPlaying);
    const { steps } = await look();
    await page.run('history.forward()');
    await untilFilm(CINEMA, 'The film to press', ({ isOpen, waits, isPlaying }) => isOpen && waits && !isPlaying);
    await press('.start', { inside: CINEMA });
    await seeFilm(CINEMA);
    await page.run('history.back()');
    await untilFilm(CINEMA, 'The page', ({ isOpen }) => !isOpen);
    await until('The link', ({ has }) => has === 'a');
    assert.deepEqual([(await look()).steps, await page.run('history.state')], [steps, null], 'no step more than before');
  });

  test('comes to its end for whoever goes there at once', async () => {
    const { press, endFilm } = await open();
    await press('.watch a');
    await endFilm(CINEMA, `document.querySelector('.cinema iframe').contentDocument.querySelector('video').duration`);
  });

  test('does not offer the film as new to whoever has just seen it', async () => {
    const { goToBand, press, key, untilFilm, endFilm } = await open();
    await goToBand();
    await scroll(0);
    await press('.watch a');
    await endFilm(CINEMA);
    await key('Escape');
    const { waits, isPlaying } = await untilFilm(BAND, 'What leads on', ({ leadsOn }) => leadsOn);
    assert.deepEqual([waits, isPlaying], [false, false]);
    assert.ok(await page.run(`document.querySelector('.showing iframe').contentDocument.querySelector('.last').checkVisibility()`));
    await page.run(`document.querySelector('.showing').scrollIntoView({ block: 'end', behavior: 'instant' })`);
    await press('.again', { inside: BAND });
    await untilFilm(BAND, 'The film', ({ isPlaying, leadsOn, at }) => isPlaying && !leadsOn && at > 0);
  });

  test('has the film below the rooms fall silent once its small window is gone and nobody sees it', async () => {
    const { goToBand, press, untilFilm, seeFilm } = await open();
    await goToBand();
    await press('.start', { inside: BAND });
    await seeFilm(BAND);
    const setSmall = (isSmall) => page.run(`(() => {
      const { document: inside } = document.querySelector('.showing iframe').contentWindow;
      const film = inside.querySelector('video');
      Object.defineProperty(inside, 'pictureInPictureElement', { value: ${isSmall} ? film : null, configurable: true });
      if (!${isSmall}) film.dispatchEvent(new Event('leavepictureinpicture', { bubbles: true }));
    })()`);
    await setSmall(true);
    await scroll(0);
    await sleep(700);
    await untilFilm(BAND, 'The film', ({ isPlaying }) => isPlaying);
    await setSmall(false);
    await untilFilm(BAND, 'Silence', ({ isPlaying }) => !isPlaying);
  });

  test('does not begin in a tab that nobody looks at any more', async () => {
    const { press, untilFilm, slowDown } = await open({ blocked: ['*/film/film.css'] });
    await slowDown(-1, 1500);
    await press('.watch a');
    const other = await page.openTab(`${site.origin}/privacy`);
    await untilFilm(CINEMA, 'The film to press', ({ isOpen, waits }) => isOpen && waits);
    await sleep(700);
    assert.equal((await untilFilm(CINEMA, 'Silence', () => true)).isPlaying, false);
    await other.close();
    // What a browser says of files that did not come is expected here.
    page.logged.length = 0;
  });

  test('starts the app for whoever comes from the page of the film by itself', async () => {
    const { until, wait } = await open();
    await page.send('Page.navigate', { url: `${site.origin}/film/` });
    await wait('That page', () => page.run(`document.readyState === 'complete' && !!document.querySelector('.start:not([hidden])')`));
    await page.run(`document.querySelector('.try').click()`);
    await wait('The start page', () => page.run(`location.pathname === '/' && document.readyState === 'complete'`));
    await until('The app', ({ isLive }) => isLive);
    assert.equal(await page.run('location.hash'), '', 'whoever loads the page anew gets the page');
  });

  test('has one film at a time, also with both in sight', async () => {
    const { press, closeFilm, untilFilm, seeFilm } = await open({ height: ALL });
    await press('.start', { inside: BAND });
    await untilFilm(BAND, 'The film below the rooms', ({ isPlaying, at }) => isPlaying && at > .5);

    await press('.watch a');
    await untilFilm(BAND, 'As before its first press', ({ isPlaying, waits, hasControls }) => !isPlaying && waits && !hasControls);
    assert.ok((await seeFilm(CINEMA)).isOpen);
    await closeFilm();
    assert.equal((await untilFilm(BAND, 'Still to press', ({ waits }) => waits)).isPlaying, false);

    await press('.start', { inside: BAND });
    const { at } = await seeFilm(BAND);
    assert.ok(at < 3);
    assert.equal((await untilFilm(CINEMA, 'The other', () => true)).isPlaying, false);
  });

  test('has the app fall silent for the film below the rooms, and that for the app', async () => {
    const { press, until, untilFilm, seeFilm, start, play } = await open({ height: ALL });
    await press('.start', { inside: BAND });
    await seeFilm(BAND);
    await start();
    await untilFilm(BAND, 'Silence', ({ isPlaying }) => !isPlaying);
    await play();

    await page.run(`document.querySelector('.showing iframe').contentWindow.everyfinFilm.begin(false)`);
    await untilFilm(BAND, 'The film', ({ isPlaying }) => isPlaying);
    await until('The app is still', ({ film }) => film.isPaused);
    await press('.live');
    await untilFilm(BAND, 'Silence', ({ isPlaying }) => !isPlaying);
    await until('The app goes on', ({ film }) => !film.isPaused);
  });
});
