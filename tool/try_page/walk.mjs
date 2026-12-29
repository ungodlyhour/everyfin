// The app with its pretended server, in a real browser: tool/test_try.sh. Nobody else may be asked for anything, and no question
// may go without an answer.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, suite, test } from 'node:test';
import { Guide } from '../../site/try/server/guide.js';
import { openBrowser, sleep } from '../cast_page/browser.mjs';
import { driveTab, early, find } from '../web_page/rig.mjs';
import { openSite } from './site.mjs';

const { TRY_SITE: folder, TRY_BROWSER: browser } = process.env;
/** Without a graphics card Chromium draws with the processor, and says so only when asked. It has a mouse, as a computer does. */
const more = ['--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--blink-settings=primaryHoverType=2,availableHoverTypes=2,primaryPointerType=4,availablePointerTypes=4'];
const [width, height] = [1280, 800];
const library = JSON.parse(readFileSync(new URL('../../site/try/library.json', import.meta.url)));

suite('The try-out', () => {
  let site;
  let page;
  beforeEach(async () => (site = await openSite({ folder })));
  afterEach(async () => {
    const strangers = page.asked.filter((url) => /^(https?|wss?):/.test(url) && !url.startsWith(`${site.origin}/try/`) && url !== `${site.origin}/favicon.ico`);
    const wrong = page.problems.concat(page.logged.filter((line) => /Content Security Policy|violates/i.test(line)));
    const missing = site.asked.filter(({ status, path }) => status === 404 && path !== '/favicon.ico');
    const seen = await page.run(`(({ unanswered, strangers }) => ({ unanswered, refused: strangers }))((self.frame ?? self).everyfinTry)`);
    await page.close();
    site.close();
    assert.deepEqual({ strangers, wrong, missing, ...seen }, { strangers: [], wrong: [], missing: [], unanswered: [], refused: [] });
  });

  /** [first] runs before anything of the page does. */
  const open = async (start = '', first = '') => {
    page = await openBrowser(browser, `${site.origin}/try/${start}`, { width, height, early: early + first, more });
    return begin(page);
  };
  const begin = async (page) => {
    const tab = driveTab({ page, site, width });
    /** Every name that begins with [start]. What stands on a second line says more, so that is not asked for. */
    const listNames = (start) =>
      page.run(`[...document.querySelectorAll('flt-semantics-host *')].map((it) => it.getAttribute('aria-label') || (it.childElementCount ? '' : it.textContent)).filter((name) => name.startsWith(${JSON.stringify(start)}))`);
    /** Presses what begins with [start], such as a programme, of which the time stands behind the name. */
    const pressFirst = async (start) => {
      const [name] = await tab.wait(`Something that begins with "${start}"`, async () => (await listNames(start)).length && listNames(start));
      return tab.press(name.split('\n')[0]);
    };
    await tab.see('Continue watching');
    /** For what the menu has as well, which stands before it. */
    const pressLast = (name) => page.run(`[...document.querySelectorAll('flt-semantics-host [role="button"]')].filter((it) => it.textContent === ${JSON.stringify(name)}).at(-1).click()`);
    return { ...tab, listNames, pressFirst, pressLast, isThere: (name) => page.run(`!!${find(name)}`) };
  };

  test('begins at Home, with everybody signed in and nobody asked', async () => {
    const { see, isThere } = await open();
    for (const name of ['Everyfin, to try out', 'Spring', 'On now', 'Films', 'Live TV', 'Music']) await see(name);
    assert.equal(await isThere('Sign in'), false);
  });

  test('begins with JavaScript as well, for browsers without the other one', async () => {
    const { see } = await open('?js');
    await see('Spring');
    assert.ok(page.asked.some((url) => /main\.[^/]*\.js$/.test(url)));
  });

  test('has something on each of its main pages', async () => {
    const { press, pressLast, see } = await open();
    const pages = {
      Films: ['Big Buck Bunny'],
      Series: ['Caminandes'],
      Collections: ['Animals with Plans'],
      Playlists: ['Short Films for Tonight'],
      Recordings: ['Great Bridges'],
      Favourites: ['Films'],
      'Live TV': ['1   Harbour One', '40   Kite Club'],
      Music: ['Goldberg Variations', 'Nocturnes', 'Peer Gynt'],
    };
    for (const [name, all] of Object.entries(pages)) {
      // Some pages have a part of the same name.
      await press('Home');
      await see('Continue watching');
      await press(name);
      for (const one of all) await see(one);
    }
    await press('Live TV');
    for (const [name, one] of Object.entries({ Channels: 'Harbour One', Programmes: 'On now', Schedule: 'Night Ferry', Series: 'Night Ferry', Recordings: 'Summer Concert' })) {
      await see(name);
      await pressLast(name);
      await see(one);
    }
    await press('Home');
    await press('Films');
    await press('Suggestions');
    await see('Continue watching');
    await press('Genres');
    await see('Adventure');
  });

  test('plays a film from where somebody left it, jumps, and knows it afterwards', async () => {
    const { press, see, watch, look, jumpTo, wait, key, isThere, listNames } = await open();
    await press('Play Spring');
    const first = await watch('Spring');
    assert.ok(first.at > 15 && first.width > 0 && first.isInPieces, JSON.stringify(first));
    await jumpTo(3);
    await wait('A jump back', async () => (await look()).at < first.at);
    await jumpTo(25);
    await wait('Playing on', async () => ((film) => film.at > 27 && !film.isPaused)(await look()));
    await key('Escape');
    await press('Films');
    await see('Sort: Name');
    await press('Spring');
    const isBegun = async () => (await listNames('Resume from 0:2')).length > 0;
    await wait('Going on from there', isBegun);
    await press('Watched');
    await wait('Beginning anew', async () => !(await isBegun()) && (await isThere('Play')));
  });

  test('shows a channel that goes on after the end of its film', async () => {
    const { press, watch, look, wait } = await open();
    await press('Live TV');
    await press('Channels');
    await press('Harbour One');
    const { at } = await watch('Harbour One');
    // Its film takes 18 seconds, and then begins again.
    await wait('The next round', async () => (await look()).at > at + 21);
  });

  test('says so where a browser is too old for a channel', async () => {
    const { press, see, look } = await open('', 'delete self.MediaSource; delete self.ManagedMediaSource;');
    await press('Live TV');
    await press('Channels');
    await press('Harbour One');
    await see('Not in this browser');
    await see("This channel can't be opened");
    assert.equal((await look())?.width ?? 0, 0);
  });

  test('plays an album, one song after the other', async () => {
    const { press, see, watch } = await open();
    await press('Music');
    await press('Peer Gynt');
    await press('Play');
    const { src } = await watch('A song');
    await press('Next song');
    await watch('The next one', src);
    await see('Pause');
  });

  test('finds things, and says it calmly when there are none', async () => {
    const { press, see, type, isTyping } = await open();
    await press('Search');
    await isTyping('text');
    await type('harbour');
    await see('Harbour Lights');
    await type('zzzz');
    await see('Nothing found for "harbourzzzz"');
  });

  test('records a programme, and takes that back', async () => {
    const { press, pressFirst, see, listNames, wait } = await open();
    await press('Live TV');
    // What comes next on a channel of which nothing is recorded by itself.
    const guide = new Guide(library);
    const { Id } = library.channels.find(({ Name }) => Name === 'Harbour Two');
    const { name } = guide.onNow(Id, guide.onNow(Id, Date.now()).end);
    await pressFirst(`${name}, Harbour Two`);
    await press('Record');
    await see("Don't record");
    await press('Back');
    await wait('A mark in the guide', async () => (await listNames(`${name}, Harbour Two`)).some((name) => name.endsWith('Will be recorded')));
    await press('Schedule');
    await see(name);
  });

  test('keeps what there is of a recording that somebody stops', async () => {
    const { press, pressFirst, pressLast, see, wait } = await open();
    await press('Live TV');
    const guide = new Guide(library);
    const { Id } = library.channels.find(({ Name }) => Name === 'Harbour Two');
    const { name } = guide.onNow(Id, Date.now());
    await pressFirst(`${name}, Harbour Two`);
    await press('Record');
    await see('Record the series');
    await press('Record');
    await press('Stop recording');
    await see('Record the series');
    await press('Stop recording');
    await see('What has been recorded so far is kept.');
    await pressLast('Stop recording');
    await wait('A recording that is over', () => page.run(`everyfinTry.server.recordings.made.some(({ programme, until, isRunning }) => programme.channelId === '${Id}' && !isRunning && until < programme.end)`));
    await press('Back');
    await press('Recordings');
    await see(name);
  });

  test('has a recording begin as early as somebody says', async () => {
    // By a clock that stands three minutes before the next one. It would be under way at once, and have no options any more.
    const { from, to } = Guide.reach(Date.now());
    const { start } = new Guide(library).list(null, from, to).filter(({ name, start }) => name === 'Harbour Lights' && start > Date.now()).sort((a, b) => a.start - b.start)[0];
    const { press, pressFirst, listNames, wait, isThere } = await open('', `{
      const [Real, ahead] = [Date, ${start - Date.now() - 3 * 60 * 1000}];
      globalThis.Date = class extends Real {
        constructor(...given) { super(...(given.length ? given : [Real.now() + ahead])); }
        static now() { return Real.now() + ahead; }
      };
    }`);
    await press('Live TV');
    await press('Schedule');
    await pressFirst('Harbour Lights');
    await press('Recording options');
    await press('Start early');
    await press('5 minutes');
    // The value stands on the second line of the row.
    const isSaid = async () => (await listNames('Start early')).includes('Start early\n5 minutes');
    await wait('The row with it', isSaid);
    // The menu may go by itself between the look and the press, so this never waits for its button.
    await wait('The page behind it', async () => !(await isThere('Start early')) || page.run(`${find('Close')}?.click()`));
    await press('Recording options');
    await wait('The row with it once more', isSaid);
  });

  test('is another one for each person', async () => {
    const { press, see, isThere } = await open();
    await press('Favourites');
    await see('Spring');
    await press('Switch person');
    await press('Sam');
    await press('Favourites');
    await see('The Daily Dweebs');
    assert.equal(await isThere('Spring'), false);
  });

  test('says what it leaves out', async () => {
    const { press, see } = await open();
    await press('Settings');
    await press('Server');
    await press("Jellyfin's own page");
    await see('Only a try-out');
  });

  test('leaves nothing behind in the browser', async () => {
    const { press, see } = await open();
    await press('Films');
    await see('Big Buck Bunny');
    // A page of the site that has none of it is asked what there is, since the page itself only knows its own.
    const other = await page.openTab(`${site.origin}/try/made-of.json`);
    await sleep(300);
    const left = await other.run(`(async () => ({
      kept: Object.keys(localStorage), ofTab: Object.keys(sessionStorage),
      databases: await indexedDB.databases(), caches: self.caches ? await caches.keys() : [],
      workers: navigator.serviceWorker ? (await navigator.serviceWorker.getRegistrations()).length : 0, cookies: document.cookie,
    }))()`);
    assert.deepEqual(left, { kept: [], ofTab: [], databases: [], caches: [], workers: 0, cookies: '' });
  });

  test('works inside of another page, and leaves its way back alone', async () => {
    const around = `${site.origin}/try/made-of.json`;
    page = await openBrowser(browser, around, { width, height, more });
    await page.run(`(() => {
      document.body.innerHTML = '<iframe src="/try/" style="border:0;width:1000px;height:640px" allow="fullscreen; autoplay"></iframe>';
      self.frame = document.querySelector('iframe').contentWindow;
    })()`);
    const steps = await page.run('history.length');
    // What is asked of the page is asked of the one inside.
    const inside = { ...page, run: (code) => page.run(`((self, document, location, HTMLCanvasElement) => (${code}))(frame, frame.document, frame.location, frame.HTMLCanvasElement)`) };
    const { press, see, wait, isThere } = await begin(inside);
    assert.equal(await isThere('Everyfin, to try out'), false, 'the other page says it');
    await press('Films');
    await press('Big Buck Bunny');
    await see('Play');
    await page.run(`frame.history.back()`);
    await wait('The list of films', () => isThere('Sort: Name'));
    await press('Big Buck Bunny');
    await see('Play');
    await press('Back');
    await wait('The list of films', () => isThere('Sort: Name'));
    assert.equal(await page.run('history.length'), steps);
    assert.equal(await page.run('location.href'), around);
  });
});
