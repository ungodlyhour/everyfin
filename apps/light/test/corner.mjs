// What plays has its sign in the corner of every page, before whoever is here.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

/** What can be read or pressed and lies under the sign. */
const UNDER = `(() => {
  const sign = document.querySelector('.music-strip').getBoundingClientRect();
  const found = [], words = document.createRange();
  const walk = document.createTreeWalker(document.querySelector('#screen'), NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
  for (let node; node = walk.nextNode();) {
    const one = node.nodeType === 3 ? node.parentElement : node;
    if (one.closest('.corner, .backdrop, .glow') || (node.nodeType === 3 ? !node.data.trim() : !one.matches('.frame, .cover, .button, .entry, .song-line'))) continue;
    words.selectNodeContents(node);
    for (let { left, top, right, bottom } of Array.from(node.nodeType === 3 ? words.getClientRects() : [one.getBoundingClientRect()])) {
      for (let around = one; around.id !== 'screen'; around = around.parentElement) {
        if (getComputedStyle(around).overflow === 'visible') continue;
        const clip = around.getBoundingClientRect();
        [left, top, right, bottom] = [Math.max(left, clip.left), Math.max(top, clip.top), Math.min(right, clip.right), Math.min(bottom, clip.bottom)];
      }
      if (right - left > 1 && bottom - top > 1 && left < sign.right && right > sign.left && top < sign.bottom && bottom > sign.top) found.push(one.className + ': ' + one.textContent);
    }
  }
  return found;
})()`;

const LONG = 'The winter in which the lighthouse keeper, his daughter and the dog waited for a ship';

async function walk(what, steps, { zoom = 100, named, pins, signedOut, away, quick, ...world } = {}) {
  const calls = { hold: null, refused: false };
  const it = await serveSimple(process.env.LIGHT_BUILD, { on: false, ...world, reply({ path, send, state, method, body, search, headers, server, json }) {
    if (quick && path === '/QuickConnect/Enabled') return json(true), true;
    if (away && path === '/System/Info/Public') return send(503), true;
    if (named) server.library.items.get(state.titles('Spring').Id).Name = named;
    if (calls.refused && path.endsWith('/PlaybackInfo')) return send(403), true;
    if (!calls.hold || !path.startsWith('/Items')) return false;
    calls.hold.then(() => server.answer({ method, path, search, body, headers: new Headers(headers) })).then(({ json: found }) => json(found));
    return true;
  } });
  const places = it.fill;
  it.fill = (of, at) => [at([...it.answers.library.items.values()].find(item => item.Name === 'Peer Gynt').Id), ...places(of, at).slice(1)];
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex', 'Sam'], { display_size: zoom }, { pins, signedOut }) });
  const app = handsOn(page);
  const { press, run, see, text, wait } = app;
  Object.assign(app, {
    it, calls, page,
    lit: () => text('.selected'),
    box: selector => run(`(({ left, top, right, bottom }) => ({ left, top, right, bottom }))(document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect())`),
    async isClear(where) {
      await app.rest(400);
      if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/corner-${zoom}-${where.replace(/\W+/g, '-')}.png`);
      assert.deepEqual(await run(UNDER), [], `${where} at ${zoom} percent`);
    },
    async find(key, name, limit = 25) {
      for (let i = 0; i < limit && !(await app.lit() ?? '').startsWith(name); i++) await press(key), await app.rest(80);
      assert.ok((await app.lit()).startsWith(name), `${name} is not there, but ${await app.lit()}`);
    },
    async goToPlace(name) {
      for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
      await press(...Array(14).fill('Left'));
      await app.find('Right', name);
      await press('Enter');
    },
    /** Opens the page of the album, and plays it. */
    async play() {
      await app.goToPlace('Music');
      await see('.library.shelves .card.selected');
      await app.find('Right', 'Peer Gynt');
      await press('Enter');
      await see('.album .play.selected');
      await press('Enter');
      await see('.listening');
      await press('Escape');
      await see('.album .music-strip .glyph.playing');
    },
  });
  try {
    await see(world.on ? '.six .selected' : '.home .card.selected');
    await steps(app);
    assert.deepEqual(page.problems, []);
    console.log(what);
  } catch (error) {
    if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/corner-problem.png`);
    throw Error(what, { cause: error });
  } finally {
    await page.close();
    it.server.close();
  }
}

const isLeftOf = (one, other) => assert.ok(one.right <= other.left && one.top < other.bottom && one.bottom > other.top, JSON.stringify([one, other]));

await Promise.all([
  walk('The song stands before the face, and the remote goes from one to the other', async ({ box, gone, isClear, lit, play, press, see, text }) => {
    await play();
    assert.equal(await text('.sign-words'), `${await text('.song-line.playing .type-label')}\nEdvard Grieg`);
    isLeftOf(await box('.music-strip'), await box('.corner .avatar'));
    await isClear('an album');
    await press('Up');
    await see('.music-strip.selected');
    await press('Up', 'Right');
    await see('.corner.selected');
    await press('Right', 'Left');
    await see('.music-strip.selected');
    await press('Down');
    assert.equal(await lit(), 'Play');
    await press('Up', 'Left');
    assert.equal(await lit(), 'Play');

    await press('MediaPlayPause');
    await see('.music-strip .glyph.pause');
    await press('MediaPlayPause');
    await see('.music-strip .glyph.playing');

    await press('Up', 'Enter');
    await see('.listening');
    await press('Escape');
    assert.equal(await lit(), 'Play', 'Back leads past the sign to the page');
    await press('MediaStop');
    await gone('.music-strip');
    await press('Up');
    await see('.corner.selected');
  }),

  walk('On a page with the bar the song stands after the clock, at the end of the places', async ({ box, goToPlace, isClear, lit, play, press, run, see, find }) => {
    await play();
    await press('Escape');
    await see('.library.shelves .card.selected');
    await goToPlace('Home');
    await see('.home .card.selected');
    isLeftOf(await box('.navigation .clock'), await box('.music-strip'));
    assert.equal(await run("document.querySelectorAll('.corner .avatar').length"), 0, 'The face is in the bar');
    await isClear('Home');
    await press('Up', 'Up');
    await see('.music-strip.selected');
    await press('Right');
    await see('.music-strip.selected');
    await press('Down');
    assert.equal(await lit(), 'Home');
    await press(...Array(14).fill('Right'));
    await see('.music-strip.selected');
    await press('Left');
    await see('.navigation .selected[data-settings]');
    await press('Right', 'Enter');
    await see('.listening');
  }),

  walk('The six places have the song in the corner as well', async ({ box, isClear, press, see }) => {
    await press(1);
    await see('.listening');
    await press('Escape');
    await see('.six .selected');
    await see('.music-strip');
    await isClear('the six places');
    isLeftOf(await box('.type-hour'), await box('.music-strip'));
  }, { on: true }),

  walk('What is on its way, and what cannot be played, can be seen from the sign', async ({ calls, goToPlace, find, press, see, text }) => {
    await goToPlace('Music');
    await see('.library.shelves .card.selected');
    await find('Right', 'Peer Gynt');
    let release;
    calls.hold = new Promise(done => { release = done; });
    await press('MediaPlayPause');
    await see('.music-strip .fins');
    assert.equal(await text('.sign-words'), 'Getting the songs');
    calls.hold = null;
    calls.refused = true;
    release();
    await see('.listening');
    await press('Escape');
    await see('.music-strip .glyph.error');
  }),

  walk('Back from the people leads to the face on the page somebody was on, and that is still the same', async ({ find, gone, goToPlace, lit, play, press, run, see, wait }) => {
    const toPeople = async (name, place) => {
      await press('Enter');
      await see('.who .selected');
      await find('Down', name);
      await press('Enter');
      await see(place);
    };
    const comesBack = async (page, times = 1) => {
      await press(...Array(times).fill('Escape'));
      await see(`${page} .corner.selected`);
      assert.equal(await run(`document.querySelector('${page}').isOld`), true);
      assert.equal(await run("document.querySelectorAll('#screen > .people, #screen > .address, #screen > .pin').length"), 0);
    };
    await play();
    await run("document.querySelector('.album').isOld = true");
    await press('Up', 'Right');
    await see('.corner.selected');
    await toPeople('Manage people', '.people');
    await comesBack('.album');
    await toPeople('Add someone', '.address');
    await comesBack('.album');
    await toPeople('Sam', '.pin');
    await comesBack('.album');
    await press('Left');
    await see('.music-strip.selected');
    await press('Down');
    assert.equal(await lit(), 'Play');

    await press('Escape');
    await goToPlace('Home');
    await see('.home .card.selected');
    await press('Enter');
    await see('.detail .play.selected');
    await find('Right', 'More');
    await press('Enter');
    await see('.drawer .selected');
    await find('Down', 'About the file');
    await press('Enter');
    await see('.story');
    await run("document.querySelectorAll('.detail, .story').forEach(page => page.isOld = true)");
    for (let i = 0; i < 4 && !await run("!!document.querySelector('.story .corner.selected')"); i++) await press('Up', 'Right');
    await toPeople('Manage people', '.people');
    await comesBack('.story');
    await press('Escape', 'Escape');
    await gone('.story');
    await see('.detail .selected');
    await wait("document.querySelector('.detail').isOld");

    for (let i = 0; i < 4 && !await run("!!document.querySelector('.detail .corner.selected')"); i++) await press('Up', 'Right');
    await toPeople('Sam', '.pin');
    await press(1, 2, 3, 4);
    await see('.home .card.selected');
    await gone('.detail');
  }, { pins: { Sam: '1234' } }),

  walk('Back from somebody whose server is away leads to the page below', async ({ find, gone, press, run, see }) => {
    await press('Enter');
    await see('.detail .play.selected');
    await find('Right', 'More');
    await press('Enter');
    await see('.drawer .selected');
    await find('Down', 'About the file');
    await press('Enter');
    await see('.story');
    await run("document.querySelectorAll('.detail, .story').forEach(page => page.isOld = true)");
    for (let i = 0; i < 4 && !await run("!!document.querySelector('.story .corner.selected')"); i++) await press('Up', 'Right');
    await press('Enter');
    await see('.who .selected');
    await find('Down', 'Sam');
    await press('Enter');
    await see('.failure .selected');
    assert.ok(await run("!document.querySelector('.failure .corner')"), 'One way leads back');
    await press('Up', 'Escape');
    await gone('.failure');
    await see('.story .corner.selected');
    await press('Escape', 'Escape');
    await gone('.story');
    await see('.detail .selected');
    assert.ok(await run("document.querySelector('.detail').isOld"));
  }, { signedOut: 'Sam', away: true }),

  walk('The page for the code of another device stays below the people while the TV shows something else', async ({ find, goToPlace, press, run, see }) => {
    await goToPlace('Settings');
    await see('.settings .selected');
    await find('Down', 'Profile');
    await press('Right');
    await find('Down', 'Sign in another device');
    await press('Enter');
    await see('.approval .selected');
    for (let i = 0; i < 6 && !await run("!!document.querySelector('.approval .corner.selected')"); i++) await press('Up', 'Right');
    await press('Enter');
    await see('.who .selected');
    await find('Down', 'Add someone');
    await press('Enter');
    await see('.address');
    for (const isHidden of [true, false]) {
      await run(`Object.defineProperty(document, 'hidden', { configurable: true, value: ${isHidden} }); document.dispatchEvent(new Event('visibilitychange'))`);
    }
    await see('.approval');
    await see('.address');
    await press('Escape');
    await see('.approval .corner.selected');
  }, { quick: true }),

  walk('The people can be seen over the facts about a song as well', async ({ find, play, press, run, see }) => {
    await play();
    await press('Up', 'Enter');
    await see('.listening');
    await press('Down');
    for (let i = 0; i < 12 && !await run("!!document.querySelector('.listening .selected.more, .listening .selected .more')"); i++) await press('Right');
    await press('Enter');
    await see('.drawer .selected');
    await find('Down', 'About the file');
    await press('Enter');
    await see('.story');
    for (let i = 0; i < 4 && !await run("!!document.querySelector('.story .corner.selected')"); i++) await press('Up', 'Right');
    await press('Enter');
    await see('.story .who .selected');
  }),

  ...[80, 100, 125].map(zoom => walk(`Nothing lies under the song at ${zoom} percent`, async ({ goToPlace, isClear, play, press, rest, see, wait }) => {
    await play();
    await isClear('an album');
    await press('Escape');
    await see('.library.shelves .card.selected');
    await isClear('a library');
    await goToPlace('Films');
    await see('.library .card.selected');
    await isClear('films');
    await goToPlace('Home');
    await press('Enter');
    await see('.detail .play.selected');
    await isClear('a film');
    await rest(600);
    await press('Down');
    await wait("document.querySelector('.row .card.selected') && !document.querySelector('.music-strip').getClientRects().length");
    await press('Up');
    await press('Up', 'Enter');
    await see('.story .music-strip');
    await isClear('a story');
  }, { zoom, named: LONG })),
]);
