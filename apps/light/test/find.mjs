import assert from 'node:assert/strict';
import { checkPlaces } from './places.mjs';
import { readFileSync } from 'node:fs';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';

const server = await serve(process.env.LIGHT_BUILD || 'apps/light/build/Everyfin', 0, {
  reply({ path, search, server, json }) {
    const query = new URLSearchParams(search);
    if (path !== '/Items' || query.get('sortBy') !== 'Random') return;
    const list = server.library.items.get(query.get('parentId'));
    if (list?.Type !== 'Playlist') return;
    const items = list.Holds.map(id => server.library.items.get(id)).reverse();
    json({ Items: items, TotalRecordCount: items.length });
    return true;
  },
  prepare({ items, views }) {
    const films = views.find(view => view.CollectionType === 'movies');
    const collection = items.find(item => item.Type === 'BoxSet');
    const playlist = items.find(item => item.Type === 'Playlist' && item.MediaType === 'Video');
    items.push(
      { ...collection, ParentId: films.Id, Id: 'b'.repeat(32), Name: 'Film collection' },
      { ...playlist, ParentId: films.Id, Id: 'c'.repeat(32), Name: 'Film playlist' },
      { ...collection, ParentId: films.Id, Id: 'd'.repeat(32), Name: 'Long collection',
        Holds: items.filter(item => item.ParentId === films.Id && item.Type === 'Movie').slice(0, 60).map(item => item.Id) },
    );
  },
});
const fake = readFileSync(new URL('player/fake_av_play.js', import.meta.url), 'utf8');
const tv = 'const send = window.fetch;\n' + fake + `
window.fetch = send;
function skip(ms) {
  elapsed += ms;
  for (const timer of timers.values()) timer.due += ms;
}
`;
const browser = process.env.BROWSER || 'chromium';
const keys = { ok: 13, back: 27, left: 37, up: 38, right: 39, down: 40, pause: 10252 };
for (let i = 0; i <= 9; i++) keys[i] = 48 + i;
let page;
const run = expression => page.run(expression);
const text = (selector = '.selected') => run(`document.querySelector('${selector}').textContent`);
const repeat = (times, key) => Array(times).fill(key);
const spring = ['down', 'down', 'down', 'ok', 'up', 'right', 'right', 'right', 'ok', 'right', 'right', 'ok',
  'up', 'left', 'left', 'left', 'ok'];
async function press(...names) {
  for (const name of names) {
    const key = name.length === 1 ? name : ({ ok: 'Enter', back: 'Escape', pause: 'MediaPlayPause' })[name] ||
      'Arrow' + name[0].toUpperCase() + name.slice(1);
    for (const type of ['keyDown', 'keyUp']) {
      await page.send('Input.dispatchKeyEvent', { type, key, windowsVirtualKeyCode: keys[name] || name.charCodeAt(0) });
    }
  }
}
async function type(value) {
  for (const key of value) {
    await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key, text: key });
    await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key });
  }
}
let onTV = false;
async function wait(expression) {
  const end = Date.now() + 12000;
  do {
    if (page.problems.length) throw Error(page.problems.join('\n'));
    if (typeof expression === 'function' ? expression() : await run(expression)) return;
    if (onTV) await run('advance(elapsed + 5000)');
    await run('new Promise(requestAnimationFrame)');
  } while (Date.now() < end);
  throw Error(`Missing ${expression} on ${await run('document.querySelector("#screen > *").className + ", at " + document.querySelector(".selected")?.textContent')}`);
}
const see = selector => wait(`!!document.querySelector('${selector}')`);
const includes = (selector, word) => wait(`document.querySelector('${selector}') && document.querySelector('${selector}').textContent.includes('${word}')`);
async function signIn(origin = server.origin) {
  await see('.address input.selected');
  await type(origin);
  await press('ok', 'ok');
  await see('.sign-in');
  await press('down');
  await type('Alex');
  await press('ok');
  await type('films');
  await press('ok', 'ok');
}
async function bar(name, suggestions = false) {
  await wait("!!document.querySelector('.navigation') && !!document.querySelector('.selected')");
  for (let i = 0; i < 12 && !await run('!!document.querySelector(".bar .selected")'); i++) await press('up');
  const delta = await run(`(function(){
    const buttons = Array.from(document.querySelectorAll('.bar .button'));
    return buttons.findIndex(b => b.textContent === '${name}') - buttons.indexOf(document.querySelector('.selected'));
  })()`);
  await press(...repeat(Math.abs(delta), delta > 0 ? 'right' : 'left'));
  assert.equal(await text(), name);
  await press('ok');
  if (name === 'Music' && !suggestions) {
    await see('.library.shelves .card.selected');
    await press('up', 'right', 'ok');
  }
}

async function find() {
  page = await openBrowser(browser, server.origin, { early: 'delete Array.prototype.at;' });
  server.offline = true;
  await signIn();
  await see('.failure .button.selected');
  assert.equal(await run('[1,2].at(-1)'), 2);
  server.offline = false;
  await press('ok');
  await see('.home .card.selected');
  console.log('Home retries its failed rows, also without AVPlay or Array.at');
  await checkPlaces({ bar, press, see, text, includes, run });

  await press('up', 'right', 'right', 'down');
  await see('.library');
  assert.equal(await text('.sub-bar .selected'), 'Films');
  assert.deepEqual(await run("Array.from(document.querySelectorAll('.sub-bar .button'), b => b.textContent)"),
    ['Films', 'Suggestions', 'Favourites', 'Collections', 'Genres', 'Studios', 'Playlists']);
  await press('right', 'down');
  await see('.library .row .card.selected');
  await press('up', 'right', 'ok');
  await includes('.grid .card.selected', 'Big Buck Bunny');
  assert.equal(await text('.sub-bar .current'), 'Favourites');
  await press('ok');
  await includes('.detail .heading', 'Big Buck Bunny');
  await press('back');
  await includes('.grid .card.selected', 'Big Buck Bunny');
  await press('ok');
  await see('.detail .actions .favorite');
  const toHeart = await run("Array.from(document.querySelectorAll('.actions .button')).findIndex(b => b.querySelector('.favorite'))");
  await press(...repeat(toHeart, 'right'), 'ok');
  await see('.detail .actions .favoriteBorder');
  await press('back');
  await includes('.grid .card.selected', 'Spring');
  await press('up', 'up', 'right', 'ok');
  await includes('.grid .card.selected', 'Film collection');
  await press('ok');
  await includes('.detail .heading', 'Film collection');
  await press('back');
  await includes('.grid .card.selected', 'Film collection');
  await press('up', 'up', 'right', 'ok');
  await includes('.library .row .card.selected', 'Show all');
  await press('ok');
  await see('.grid .card.selected');
  assert.ok(server.queries.some(q => q.has('genreIds')));
  await press('back');
  await see('.library .row .card.selected');
  await press('up', 'right', 'down');
  await see('.grid .card.selected');
  assert.equal(await text('.sub-bar .current'), 'Studios');
  await press('ok');
  await see('.grid .card.selected');
  assert.ok(server.queries.some(q => q.has('studioIds')));
  await press('back');
  await see('.grid .card.selected');
  const studio = await text('.grid .card.selected .caption');
  await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Enter', windowsVirtualKeyCode: 13 });
  await see('.item-menu .selected');
  await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Enter', windowsVirtualKeyCode: 13 });
  await press('down', 'down', 'down');
  assert.equal(await text(), 'Add to favourites');
  await press('ok');
  await see('.grid .card.selected');
  await press('up', 'up', 'right', 'ok');
  await includes('.grid .card.selected', 'Film playlist');
  assert.ok(await run("document.querySelector('.selected .frame').clientWidth === document.querySelector('.selected .frame').clientHeight"));
  await press('ok');
  await includes('.playlist .entry.selected', 'Spring');
  await press('left', 'down', 'down');
  for (const words of ['Add to favourites', 'Remove from favourites']) {
    await includes('.playlist .button.selected', 'More');
    await press('ok');
    await see('.item-menu .selected');
    for (let i = 0; i < 9 && await text() !== words; i++) await press('down');
    await run("document.querySelector('.playlist').isOld = true");
    await press('ok');
    await wait("!document.querySelector('.playlist')?.isOld");
  }
  await includes('.playlist .button.selected', 'More');
  await press('back');
  await includes('.grid .card.selected', 'Film playlist');
  await press('back');
  await bar('Favourites');
  await see('.favorites .card.selected');
  await includes('.favorites .viewport', studio);
  await press('down');
  assert.equal(await text('.favorites .card.selected .caption'), studio);
  assert.ok(await run('document.querySelector(".selected .frame").clientWidth > document.querySelector(".selected .frame").clientHeight'));
  await press('ok');
  await see('.grid .card.selected');
  assert.equal(await text('.tools .type-title'), studio);
  await press('back');
  await see('.favorites .card.selected');
  assert.equal(await text('.favorites .card.selected .caption'), studio);
  await press('back');
  await bar('Series');
  await see('.grid .card.selected');
  assert.deepEqual(await run("Array.from(document.querySelectorAll('.sub-bar .button'), b => b.textContent)"),
    ['Series', 'Suggestions', 'Upcoming', 'Favourites', 'Episodes', 'Genres', 'Networks', 'Collections', 'Playlists']);
  await press('back');
  console.log('Films opens its own favourite, collection and playlist. Series has all nine tabs');
  await bar('Films');
  await see('.grid .card.selected img');
  assert.equal(await text('.count'), '5,000 items');
  await wait('document.querySelector(".grid .card.selected img").naturalWidth > 0');
  assert.ok(server.queries.some(q => q.get('startIndex') === '60'));
  await run('window.firstImage = document.querySelector(".grid .card.selected img")');
  await press(...repeat(30, 'down'), ...repeat(6, 'right'));
  await see('.grid .card.selected');
  assert.equal(await text('.count'), '5,000 items');
  assert.ok(await run('!firstImage.isConnected && !firstImage.hasAttribute("src")'));
  assert.ok(await run('document.querySelectorAll(".grid .card").length <= 28'));
  await run("document.dispatchEvent(new KeyboardEvent('keydown',{key:'ArrowRight',keyCode:39,repeat:true}))");
  await see('.grid .card.selected');
  await press('right');
  assert.equal(await text(), '#');
  await press(...repeat(13, 'down'));
  assert.equal(await text(), 'M');
  await press('ok');
  await wait("Array.from(document.querySelectorAll('.grid .card')).some(card => /^M/.test(card.textContent))");
  assert.equal(await text(), 'M');
  await press('left');
  await see('.grid .card.selected');
  assert.match(await text(), /^M/);
  await press('up');
  assert.match(await text(), /^L/);
  const place = await text();
  await press('ok');
  await see('.detail');
  await press('back');
  assert.equal(await text(), place);
  await press('back', 'back');
  await see('.home .selected');
  await bar('Films');
  await see('.grid .card.selected');
  await see('.tools .surprise');
  await press('up', 'ok');
  assert.match(await text(), /^Name/);
  await press('ok');
  await see('.tools .selected .descending');
  await see('.grid .card');
  assert.ok(server.queries.some(q => q.get('sortBy')?.includes('SortName') && q.get('sortOrder') === 'Descending'));
  await press('ok', 'down', 'ok');
  await see('.grid .card');
  assert.equal(await text(), 'Sort: Recently added');
  await wait(() => Object.entries(server.live.preferences || {}).some(([key, value]) =>
    key.endsWith('-movies') && JSON.parse(value).SortBy.includes('DateCreated')));
  assert.ok(server.queries.some(q => q.get('sortBy')?.includes('DateCreated') && q.get('sortOrder') === 'Descending'));
  await press('down', ...repeat(7, 'right'), 'down', 'down', 'ok');
  await wait(() => server.queries.some(q => q.get('nameStartsWith') === 'B'));
  await see('.grid .card');
  await press('ok', 'left', 'up', 'right', 'ok');
  assert.match(await text(), /^Watched and favourites/);
  await press('ok', 'down', 'ok');
  await see('.drawer .chosen.selected');
  assert.equal(await text(), 'Unwatched');
  await press('back');
  await wait(() => server.queries.some(q => q.get('filters') === 'IsUnplayed'));
  await see('.grid .card');
  assert.doesNotMatch(await text('.count'), /5,000/);
  await press(...repeat(5, 'down'));
  assert.match(await text(), /^Years/);
  await press('ok');
  await wait("/^\\d{4}$/.test((document.querySelector('.selected') || {}).textContent)");
  await press('ok', 'back');
  await wait(() => server.queries.some(q => q.get('years') && q.get('filters') === 'IsUnplayed'));
  await press(...repeat(12, 'down'));
  assert.equal(await text(), 'Clear filters');
  await press('ok', 'back');
  await see('.tools .selected');
  await includes('.count', '5,000');
  await press('right', 'ok');
  assert.equal(await text('.selected .option-label'), 'Wide pictures');
  assert.equal(await text('.selected .option-detail'), 'Off');
  await press('ok', 'down', 'ok', 'back');
  await see('.grid .card');
  assert.ok(await run("document.querySelector('.grid .frame').clientWidth > document.querySelector('.grid .frame').clientHeight"));
  assert.equal(await run("document.querySelector('.grid .caption').offsetHeight"), 0);
  await wait(() => Object.entries(server.live.preferences || {}).some(([key, value]) =>
    key.endsWith('-movies-_view') && value === 'Thumb'));
  await press('ok', 'ok', 'up', 'ok', 'back');
  await see('.tools .surprise');
  await press('right', 'right', 'right', 'ok');
  await see('.detail');
  assert.ok(server.queries.some(q => q.get('sortBy') === 'Random'));
  await press('back');
  await see('.tools .selected .surprise');
  await press('right', 'ok');
  await see('.keyboard .selected');
  const scoped = server.queries.length;
  await press(...spring);
  await see('.search.ready .card');
  const local = server.queries.slice(scoped).filter(q => q.get('searchTerm'));
  assert.ok(local.length && local.every(q => q.get('parentId') && q.get('searchTerm') === 'spri'));
  await press(...repeat(6, 'down'));
  assert.equal(await text(), 'Films');
  await press('right');
  assert.equal(await text(), 'Everywhere');
  const everywhere = server.queries.length;
  await press('ok');
  await see('.search.ready .card');
  await wait(() => server.queries.slice(everywhere).some(q => q.get('searchTerm') === 'spri' && !q.has('parentId')));
  await press('back');
  await see('.library .tools .selected');
  await press('back');
  console.log('Paging, letter, release of covers, return, order and unwatched');

  await bar('Search');
  await see('.keyboard .selected');
  assert.equal(await run('document.querySelectorAll("input").length'), 0);
  await press(...spring);
  await see('.search.ready .card');
  assert.equal(await text('.search .field'), 'spri');
  assert.match(await text('.row'), /Best matches.*Spring/);
  const queries = server.queries.map(q => q.get('searchTerm')).filter(Boolean);
  assert.deepEqual([...new Set(queries)], ['spri']);
  await press('right', 'right', 'right', 'right', 'ok');
  await includes('.detail .heading', 'Spring');
  await press('back');
  await see('.search.ready .card.selected');
  await press('back', 'back');
  await see('.home .selected');
  await bar('Search');
  await see('.keyboard .selected');
  await includes('.search .viewport', 'Searched before');
  await press(...repeat(6, 'right'));
  assert.equal(await text(), 'spri');
  await press('left');
  await press('7', '7', '7', '4');
  await includes('.field', 'spri');
  await includes('.row', 'Spring');
  await press('ok');
  await includes('.card.selected', 'Spring');
  await press('7');
  assert.match(await text('.field'), /7$/);
  await press(...repeat(5, 'back'));
  assert.equal(await text('.field'), 'Search');
  await press('back');
  assert.ok(await run("!!document.querySelector('.search .bar .selected')"));
  await press('back');
  await see('.home .card.selected');
  console.log('On-screen keyboard, settled results, history and predictive digits');

  server.expired = true;
  await page.send('Page.reload');
  await see('.people .selected');
  assert.match(await text(), /Signed out/);
  await wait(async () => (await text('.recording-notice')) === 'Your server signed Alex out');
  server.expired = false;
  await press('ok');
  await see('.sign-in');
  assert.equal(await run('document.querySelector("input").value'), 'Alex');
  console.log('A revoked sign-in offers the same person a fresh sign-in');
}

const videoTV = tv + "\nwebapis.avplay.setDisplayMethod = mode => check(/AUTO_ASPECT_RATIO|FULL_SCREEN/.test(mode));";

async function playLibrary() {
  onTV = true;
  page = await openBrowser(browser, server.origin, { early: videoTV });
  await signIn();
  await bar('Shorts');
  await see('.grid .card.selected');
  assert.equal(await run("getComputedStyle(document.querySelector('.alphabet')).display"), 'none');
  await press('right', 'right', 'right');
  await see('.grid .card.selected');
  await press('up', 'right', 'right', 'right');
  assert.equal(await text(), 'Play all');
  const first = await text('.grid .caption');
  await press('ok');
  await wait('state === "PLAYING"');
  await press('up');
  await includes('.watch-name', first);
  await press('back', 'back');
  await see('.tools .selected .play');
  const start = server.queries.length;
  await press('right', 'ok');
  await wait('state === "PLAYING"');
  assert.ok(server.queries.slice(start).some(q => q.get('sortBy') === 'Random'));
  await press('back', 'back');
  await see('.tools .selected .shuffle');
  console.log('A short list has no letters, plays in order and can be shuffled');
}

async function shufflePlaylist() {
  onTV = true;
  page = await openBrowser(browser, server.origin, { early: tv });
  await signIn();
  await bar('Music');
  await see('.grid .card.selected');
  await press('up', 'up', 'right', 'right', 'right', 'ok');
  await includes('.grid .card.selected', 'Quiet Evening');
  await press('ok');
  await includes('.playlist .entry.selected', 'Morning Mood');
  const songs = await run("Array.from(document.querySelectorAll('.entries .entry .name'), e => e.textContent)");
  await press('left', 'down', 'ok');
  await see('.listening .playPause.selected');
  await wait("state === 'PLAYING'");
  assert.ok(await run("!!document.querySelector('.controls .shuffle.on')"), 'Shuffle must be on for the playlist');
  await press('left', 'left', 'ok', 'left', 'ok');
  await see('.song-queue .type-label');
  assert.deepEqual(await run("Array.from(document.querySelectorAll('.song-queue .type-label'), e => e.textContent)"), songs);
}

async function play() {
  onTV = true;
  // The sample episode also uses a full-screen display rectangle.
  page = await openBrowser(browser, server.origin, { early: videoTV });
  await signIn();
  await see('.home .card.selected');
  await press('right', 'right');
  await run("window.across = document.querySelector('.card.selected')");
  await press('back');
  assert.equal(await text('.bar .selected'), 'Home');
  await press('back');
  await see('.question .selected');
  await press('back', 'down');
  assert.ok(await run("across === document.querySelector('.card.selected')"));
  await press('left', 'left');
  await bar('Search');
  await see('.keyboard .selected');
  await press('2', 'ok');
  assert.match(await text('.search .field'), /(?:^|\D)2$/);
  await see('.search.ready .card.selected');
  await press('back', 'back');
  await bar('Films');
  await see('.grid .card.selected img');
  await press('down', 'down', 'down');
  assert.equal(await run('!!document.querySelector(".grid .card.selected img")'), false);
  await see('.grid .card.selected img');
  await press('back');
  await bar('Music');
  await see('.grid .card.selected');
  await press('up', 'up', 'right', 'right', 'ok');
  await see('.grid .card.selected');
  assert.match(await text(), /Grieg/);
  await press('ok');
  await see('.artist .actions .selected');
  await includes('.artist .viewport', 'Peer Gynt');
  await press('back', 'up', 'up', 'right', 'ok');
  await includes('.grid .card.selected', 'Quiet Evening');
  await press('ok');
  await includes('.playlist .entry.selected', 'Morning Mood');
  await press('back', 'up', 'left', 'left', 'left', 'ok');
  await includes('.grid .card.selected', 'Goldberg');
  await press('ok');
  await includes('.album .play.selected', 'Play');
  await press('ok');
  await see('.music-strip .playing');
  await wait("state === 'PLAYING'");
  await see('.sung');
  await see('.listening.beside .controls .playPause.selected');
  assert.equal(await run("document.querySelectorAll('.controls .button').length"), 9);
  assert.match(await text('.sung'), /First/);
  await press('pause');
  await wait("state === 'PAUSED'");
  await press('up');
  await see('.song-timeline.selected');
  await press('up', 'down');
  assert.match(await text('.verse.reading'), /Second/);
  await press('down', 'ok');
  assert.match(await text('.verse.reading'), /No time/);
  assert.equal(await run('state'), 'PAUSED');
  await press('up');
  await press('ok');
  await wait("state === 'PLAYING'");
  await press('left', 'left', 'left', 'ok', 'up', 'up');
  await see('.song-queue .selected');
  await press('down');
  await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Enter', windowsVirtualKeyCode: 13 });
  await see('.listening .drawer .selected');
  await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Enter', windowsVirtualKeyCode: 13 });
  await press('back', 'left', 'down', 'ok');
  await see('.verse.current');
  await press('right', 'ok');
  await see('.controls .shuffle.on');
  await press('ok', 'right', 'right', ...repeat(4, 'right'), 'ok');
  assert.match(await text('.listening .drawer'), /Sleep timer/);
  await press('down', 'down', 'down', 'ok');
  assert.match(await text('.listening .drawer'), /30 minutes/);
  await press('back', 'left', 'ok');
  await see('.controls .heart.on');
  await press('ok', 'left', 'left', 'left');
  assert.match(await run('result.files[0]'), /\/Audio\//);
  await press('right', 'ok');
  await wait('result.files.length === 2 && state === "PLAYING"');
  assert.notEqual(await text('.record .heading'), 'Aria');
  await press('right', 'ok');
  await see('.controls .selected.on');
  await press('ok', 'ok', 'left', 'left', 'left', 'ok');
  await wait('state === "PLAYING" && result.files.length === 3');
  await includes('.record .heading', 'Aria');
  await press('back', 'back', 'back', 'back');
  await see('.home');
  const reports = server.requests.length;
  await run("window.dispatchEvent(new Event('pagehide'))");
  await wait('state === "NONE"');
  const stops = () => server.requests.slice(reports).filter(path => path === '/Sessions/Playing/Stopped');
  await wait(() => stops().length > 0);
  await run("window.dispatchEvent(new Event('pageshow'))");
  await wait('state === "PLAYING"');
  assert.equal(stops().length, 1);
  await run('document.dispatchEvent(new Event("hide"))');
  await wait('state === "NONE"');
  await run('document.dispatchEvent(new Event("show"))');
  await wait('state === "PLAYING"');
  await press('pause');
  await wait('state === "PAUSED"');
  await run('skip(300001)');
  await see('.black .place-0');
  await run('skip(30001)');
  await see('.black .place-1');
  const before = await text();
  await press('left');
  assert.equal(await text(), before);
  assert.equal(await run('!!document.querySelector(".black")'), false);
  await press('up', 'up', 'ok');
  await see('.listening');
  await press('ok');
  await wait('state === "PLAYING"');
  await press('back');
  console.log('Artists, playlists, selected song, shuffle, lyrics, music on Home and wake-up');

  await press(...repeat(5, 'down'), 'ok');
  await includes('.detail .play', 'S1 E2');
  await see('.detail .seasons .button');
  await press('down', 'ok');
  await includes('.card.selected', 'Gran Dillama');
  await press('ok');
  await see('.play.selected');
  const episodesBefore = server.requests.filter(path => path.endsWith('/Episodes')).length;
  const homeBefore = server.requests.filter(path => path === '/UserItems/Resume').length;
  await press('pause');
  await wait('state === "PAUSED"');
  await see('.detail .play.selected');
  assert.match(await run('result.files[result.files.length - 1]'), /\/Audio\//);
  await press('ok');
  await wait('state === "PLAYING" && result.files[result.files.length-1].includes("/Videos/")');
  assert.equal(await run('!!document.querySelector(".music-strip")'), false);
  await run('position = 16600; listener.oncurrentplaytime(position)');
  await wait('advance(elapsed + 500) && position >= 17500');
  let finishHome;
  server.holdResume = new Promise(resolve => { finishHome = resolve; });
  await press('back', 'back');
  await see('.detail .play');
  assert.ok(server.stop >= 162000000, String(server.stop));
  await press('back');
  await includes('.entry.selected', 'Llamigos');
  await wait(() => server.requests.filter(path => path.endsWith('/Episodes')).length > episodesBefore);
  await press('back');
  await includes('.detail .play', 'S1 E3');
  await see('.detail .seasons .selected');
  await press('back');
  await includes('.home .card.selected', 'Caminandes');
  assert.ok(server.requests.filter(path => path === '/UserItems/Resume').length > homeBefore);
  await run('window.beforeRefresh = [...document.querySelectorAll(".home, .home .card.selected")]');
  finishHome();
  for (let i = 0; i < 20; i++) await run('new Promise(requestAnimationFrame)');
  assert.ok(await run('beforeRefresh.length === 2 && beforeRefresh.every(box => box.isConnected)'), 'Home keeps its cards');
  await includes('.home .card.selected', 'Caminandes');
  console.log('Video ends music and refreshes the season, series and Home in place');

  await bar('Alex');
  await press(...repeat(6, 'down'), 'up', 'ok');
  await see('.address');
  await press('ok', 'ok');
  await see('.sign-in');
  server.approved = true;
  await press('ok');
  await see('.home .card.selected');
  await press('ok');
  await see('.detail');
  await run('document.dispatchEvent(new Event("hide")); skip(601000); document.dispatchEvent(new Event("show"))');
  await see('.people');
  assert.equal(await run('!!document.querySelector(".detail")'), false);
  await press('left', 'ok');
  await see('.home .card.selected');
  assert.equal(await text('.bar .button'), 'Alex');
  console.log('Coming back after ten minutes asks again in the middle of a page');

  await bar('Alex');
  await see('.who .selected');
  await press(...repeat(6, 'down'), 'ok', 'down');
  await see('.people .lock.selected');
  const pin = ['1', '2', '3', '4'];
  await press('ok', ...pin, '4', '4', '4', '4');
  await see('.pin .wrong');
  await press(...pin);
  await see('.people .locked.selected');
  await press('back');
  await see(".people .question");
  await press("back");
  await see('.people .locked.selected');
  await press('ok', ...pin);
  await see('.home .card.selected');
  await run('document.dispatchEvent(new Event("hide")); skip(61000); document.dispatchEvent(new Event("show"))');
  await see('.people .locked.selected');
  await press('ok', '1', '2');
  await run('document.dispatchEvent(new Event("hide")); skip(61000); document.dispatchEvent(new Event("show"))');
  await see('.people .locked.selected');
  await press('right', 'ok');
  await see('.home .card.selected');
  await bar('Sam');
  await press('ok', '9', '9', '9', '9');
  await see('.pin .wrong');
  assert.ok(!await run('document.querySelector(".home") !== null'));
  await press(...pin);
  await see('.home .card.selected');
  assert.equal(await text('.bar .button'), 'Alex');
  await bar('Alex');
  await press(...repeat(6, 'down'), 'ok');
  await see('.people .locked.selected');
  await press('down', 'right', 'right', 'ok', '1', '2', '3', '5');
  await see('.pin .wrong');
  await press('back', 'down', 'right', 'ok', ...pin);
  await see('.people .face.selected:not(.locked)');
  await press('ok');
  await see('.home .card.selected');
  console.log('Setting, repeating, checking and clearing a PIN, switching and returning from TV Home');

  for (const switchPerson of [true, false]) {
    await bar('Music');
    await see('.grid .card.selected');
    await press('ok');
    await see('.album .play.selected');
    await press('right', 'right', 'right', 'right', 'right', 'down', 'ok');
    await see('.music-strip .playing');
    await wait("state === 'PLAYING'");
    await includes('.record .heading', 'Variation 1');
    await press('back', 'back', 'back');
    let release;
    server.holdStop = new Promise(resolve => { release = resolve; });
    await bar(switchPerson ? 'Alex' : 'Settings');
    if (switchPerson) await see('.who .selected');
    else await press('ok', ...repeat(8, 'down'));
    await press('ok');
    if (!switchPerson) {
      await see('.question .selected');
      await press('ok');
    }
    await wait('state === "NONE"');
    assert.equal(await run('!!document.querySelector(".loading")'), true);
    assert.equal(await run('!!document.querySelector(".music-strip")'), false);
    release();
    await see(switchPerson ? '.home .card.selected' : '.people');
    if (switchPerson) assert.equal(await text('.bar .button'), 'Sam');
  }
  await wait(() => server.requests.includes('/Sessions/Logout'));
  console.log('Changing person and signing out stop music and wait for its report');
}

async function lateMusic(dismiss = false) {
  onTV = true;
  page = await openBrowser(browser, server.origin, { early: tv });
  await signIn();
  await bar('Music', true);
  await see('.library.shelves .card.selected');
  await press('down');
  let release;
  server.holdPlayback = new Promise(resolve => { release = resolve; });
  await press('ok');
  await see('.music-strip .cover');
  await press('up', 'up', 'up', 'up');
  await see('.music-strip.selected');
  await press('ok');
  await see('.listening');
  if (dismiss) await press('back');
  release();
  await see('.music-strip .playing');
  await wait("state === 'PLAYING'");
  if (!dismiss) await press('back');
  assert.equal(await run('document.querySelectorAll(".listening").length'), 0);
  await see('.navigation .selected.current');
  await press('down', 'down');
  await see('.library.shelves .card.selected');
  console.log('A late song leaves only the page chosen from the music strip', { dismiss });
}

/** Somebody chooses another size and typeface on another device of theirs. */
const sizes = (display_size, typeface) => ({ display_size: [display_size, Date.now() + 1e9], typeface: [typeface, Date.now() + 1e9] });
const leave = isHidden => run(`Object.defineProperty(document, 'hidden', { configurable: true, get: () => ${isHidden} });
  document.dispatchEvent(new Event('visibilitychange'))`);
const scale = () => run("document.querySelector('#screen').getBoundingClientRect().width / document.querySelector('#screen').offsetWidth");
/** No card of which something is in sight stays without its cover. */
const covered = selector => wait(`(() => {
  const cards = Array.from(document.querySelectorAll('${selector} .card')).filter(card => {
    const { top, bottom } = card.querySelector('.frame').getBoundingClientRect();
    return bottom > 0 && top < innerHeight;
  });
  return cards.length > 0 && cards.every(card => card.querySelector('.art'));
})()`);

async function undisturbed() {
  let songs;
  const other = await serve(process.env.LIGHT_BUILD || 'apps/light/build/Everyfin', 0, {
    prepare({ display, items }) {
      display.CustomPrefs = { homesection0: 'resumeaudio', homesection1: 'latestmedia' };
      songs = items.filter(item => item.Type === 'Audio').slice(0, 3);
    },
    reply({ path, search, json }) {
      if (path !== '/UserItems/Resume' || !/audio/i.test(search)) return;
      const Items = songs.map(({ Pictures, ...song }) => ({ ...song, UserData: { PlaybackPositionTicks: 1e8, Key: song.Id, ItemId: song.Id } }));
      json({ Items, TotalRecordCount: Items.length });
      return true;
    },
  });
  const arrives = async (...choice) => {
    await leave(true);
    other.followed = sizes(...choice);
    await leave(false);
    await wait(`Object.keys(localStorage).some(key => /\\/display_size$/.test(key) && localStorage[key].includes("${choice[0]}"))`);
    for (let i = 0; i < 5; i++) await run('new Promise(requestAnimationFrame)');
  };
  onTV = true;
  page = await openBrowser(browser, other.origin, { early: tv });
  await signIn(other.origin);
  await see('.home .card.selected');
  await run(`new MutationObserver(changes => {
    for (const { addedNodes } of changes) for (const node of addedNodes) if (node.className.split(' ')[0] === 'home') window.homes++;
  }).observe(document.querySelector('#screen'), { childList: true })`);
  await press('ok');
  await see('.listening');
  await arrives('largest', 'readable');
  assert.ok(await run("!!document.querySelector('.listening')"), 'Nobody is thrown out of the page of a song');
  assert.equal(await scale(), 1.5);
  await run('window.homes = 0');
  await press('back');
  await wait("document.querySelector('#screen').offsetWidth === 1024 && !!document.querySelector('.home .card.selected')");
  assert.equal(await run('homes'), 1, 'Home is drawn anew once they are back');

  await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Enter', windowsVirtualKeyCode: 13 });
  await see('.item-menu .selected');
  await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Enter', windowsVirtualKeyCode: 13 });
  await arrives('80', 'ordinary');
  assert.ok(await run("!!document.querySelector('.item-menu .selected')"), 'A menu stays as well');
  await run('window.homes = 0');
  await press('back');
  await wait("document.querySelector('#screen').offsetWidth === 1600 && !!document.querySelector('.home .card.selected')");
  assert.equal(await run('homes'), 1);

  await run('window.homes = 0');
  await arrives('largest', 'readable');
  await wait("document.querySelector('#screen').offsetWidth === 1024 && !!document.querySelector('.home .card.selected')");
  assert.equal(await run('homes'), 1, 'Size and typeface together draw it once');
  onTV = false;
  other.close();
  console.log('What is open over Home stays when that changes, and Home changes once afterwards');
}

async function resized() {
  onTV = false;
  page = await openBrowser(browser, server.origin);
  server.followed = sizes('largest', 'readable');
  await signIn();
  // The page names the typeface as it asks for the letters, and Home is drawn anew once they are there.
  await wait("document.querySelector('#screen').offsetWidth === 1024 && !!document.querySelector('.home .card.selected')");
  assert.equal(await scale(), 1.875, 'Home that is there already is drawn anew');
  assert.match(await run("getComputedStyle(document.querySelector('.home .card.selected')).fontFamily"), /atkinson/);
  await leave(true);
  server.followed = sizes('80', 'readable');
  await leave(false);
  await wait("document.querySelector('#screen').offsetWidth === 1600 && !!document.querySelector('.home .card.selected')");
  await bar('Films');
  await see('.grid .card.selected');
  const columns = await run(`Array.from(document.querySelectorAll('.grid .card'))
    .filter(card => card.style.top === document.querySelector('.grid .card.selected').style.top).length`);
  assert.ok(columns > 4);
  await covered('.grid');
  await press(...repeat(columns - 1, 'right'), 'down');
  await see('.grid .card.selected .caption');
  const chosen = await text('.grid .card.selected .caption');
  await leave(true);
  server.followed = sizes('largest', 'readable');
  await leave(false);
  await wait('Object.keys(localStorage).some(key => /\\/display_size$/.test(key) && localStorage[key].includes("largest"))');
  await press('ok');
  await see('.detail .actions .selected');
  assert.equal(await scale(), 1.875);
  await press('back');
  await see('.grid .card.selected');
  assert.equal(await text('.grid .card.selected .caption'), chosen, 'The same title has the highlight');
  assert.ok(await run(`(() => {
    const card = document.querySelector('.grid .card.selected').getBoundingClientRect();
    return card.left >= 0 && card.right <= innerWidth && card.top >= 0 && card.top < innerHeight;
  })()`), 'and is in sight');
  await leave(true);
  server.followed = sizes('80', 'readable');
  await leave(false);
  await press('back', 'back');
  await wait("document.querySelector('#screen').offsetWidth === 1600 && !!document.querySelector('.home .selected')");
  await bar('Films');
  await see('.grid .card.selected');
  await press('up', 'up');
  await see('.sub-bar .selected');
  const tabs = await run("Array.from(document.querySelectorAll('.sub-bar .button'), b => b.textContent)");
  await press(...repeat(tabs.indexOf('Collections') - tabs.indexOf(await text('.sub-bar .current')), 'right'), 'ok');
  await includes('.grid .card.selected', 'Film collection');
  await press('right', 'ok');
  await includes('.detail .heading', 'Long collection');
  await press('down');
  await covered('.collection');
  await press('down', 'down');
  await covered('.collection');
  server.followed = null;
  console.log('A size and a typeface chosen on another device arrive on the page that is open');
}

try {
  for (const test of [find, play, shufflePlaylist, playLibrary, lateMusic, () => lateMusic(true), resized, undisturbed]) {
    try {
      await test();
      assert.deepEqual(page.problems, []);
    } catch (error) {
      console.error(onTV ? await run('[state,elapsed,result.steps]') : '', await run('document.body.innerText.slice(0,550)'), page.problems, page.logged.slice(-5),
        server.requests.slice(-8), server.queries.slice(-2).map(q => q.toString()));
      throw error;
    } finally {
      await page.close();
    }
  }
} finally {
  server.close();
}
