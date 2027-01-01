// Every way to look at a library of music, and what comes back of it.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

const asked = [];
let refused = null, slow = null;
const it = await serveSimple(process.env.LIGHT_BUILD, {
  on: false,
  reply({ path, search, method, body, headers, send, json, server }) {
    asked.push(path + search);
    if (refused?.test(path)) return send(503), true;
    if (!slow?.test(path)) return false;
    slow.end.then(() => server.answer({ method, path, search, body, headers: new Headers(headers) })).then(({ json: found }) => json(found));
    return true;
  },
});
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex', 'Sam']) });
const { all, gone, press, rest, run, see, text, wait } = handsOn(page);
const lit = () => text('.selected');
const isLit = (name, selector = '.selected') => wait(async () => (await text(selector) ?? '').startsWith(name));
const tools = () => all('.tool-buttons .button');
const tabs = ['Suggestions', 'Albums', 'Album artists', 'Artists', 'Playlists', 'Songs', 'Genres'];
/** Whether the last list of this kind was asked for with all of these words. */
const wants = (...words) => wait(() => {
  const last = asked.findLast(one => /^\/(Items|Artists|MusicGenres|Genres)/.test(one) && one.includes('limit'));
  return words.every(word => new RegExp(word, 'i').test(last));
});

async function goTo(tab) {
  await see('.sub-bar');
  for (let i = 0; i < 5 && !await run("!!document.querySelector('.sub-bar .selected')"); i++) await press('Up');
  const steps = tabs.indexOf(tab) - tabs.indexOf(await lit());
  await press(...Array(Math.abs(steps)).fill(steps < 0 ? 'Left' : 'Right'));
  await wait(async () => (await text('.sub-bar .current')) === tab);
}

async function checkTabs() {
  await press('Up');
  for (let i = 0; i < 12 && await lit() !== 'Music'; i++) await press('Right');
  await press('Enter');
  await see('.library.shelves .card.selected');
  assert.deepEqual(await all('.sub-bar .button'), tabs);
  assert.deepEqual((await all('.row-title')).slice(0, 2), ['Recently added', 'Recently played']);

  // What is a favourite since then is among them, and the highlight stays where it is.
  const favourites = () => run("Array.from(document.querySelectorAll('.row')).filter(row => row.querySelector('.row-title').textContent === 'Favourite albums').map(row => Array.from(row.querySelectorAll('.caption'), one => one.textContent)).flat()");
  for (let i = 0; i < 8 && !(await text('.row.active .row-title')).startsWith('Favourite albums'); i++) await press('Down');
  assert.ok(!(await favourites()).includes('Peer Gynt'));
  const before = await text('.card.selected .caption');
  const album = [...it.answers.library.items.values()].find(item => item.Name === 'Peer Gynt');
  const { Id: UserId, token } = it.server.people.find(one => one.Name === 'Alex');
  await fetch(`${it.server.origin}/UserFavoriteItems/${album.Id}`, { method: 'POST', headers: { Authorization: `MediaBrowser Token="${token}"` } });
  for (const line of it.lines) line.say({ MessageType: 'UserDataChanged', Data: { UserId, UserDataList: [{ ItemId: album.Id, IsFavorite: true }] } });
  await wait(async () => (await favourites()).includes('Peer Gynt'));
  assert.equal(await text('.card.selected .caption'), before);

  // Shuffle comes with the albums, and leaves the highlight where it is.
  refused = /^\/Items$/;
  await goTo('Albums');
  await see('.grid .empty .button');
  assert.deepEqual(await tools(), ['Sort: Name', 'Filter']);
  await press('Down', 'Up');
  await isLit('Sort: Name');
  refused = null;
  await see('.grid .card .caption');
  assert.deepEqual(await tools(), ['Shuffle', 'Sort: Name', 'Filter']);
  assert.equal(await lit(), 'Sort: Name');
  await press('Up');
  await goTo('Album artists');
  await see('.grid .card.round');
  await wants('/Artists/AlbumArtists');
  assert.deepEqual(await tools(), ['Filter']);

  // Without anything to choose above it, the list begins below the tabs, and Up leads there.
  await goTo('Playlists');
  await see('.library.bare .grid .card .caption');
  await press('Down');
  await see('.grid .card.selected');
  await press('Up');
  await isLit('Playlists');
  console.log('A library of music has the tabs of the other apps');
}

async function checkOrder() {
  await goTo('Albums');
  await press('Down', 'Up', 'Right', 'Enter');
  await see('.drawer .selected');
  await press('Down', 'Down', 'Down', 'Enter');
  await wants('sortBy=DateCreated', 'sortOrder=Descending');
  await isLit('Sort: Recently added');
  await press('Right', 'Enter');
  await see('.drawer .selected');
  await press('Enter');
  await wait(async () => (await text('.drawer .heading, .drawer .type-title')) !== 'Filter');
  await press('Enter', 'Escape', 'Escape');
  await wait(async () => (await tools()).join() === 'Sort: Recently added,Filter: 1');
  await goTo('Songs');
  await see('.song-line');
  await goTo('Albums');
  await wait(async () => (await tools()).join() === 'Sort: Recently added,Filter: 1');
  await wants('sortBy=DateCreated', 'isFavorite=true|filters=');
  console.log('The order and what a list was narrowed down by come back');
}

async function checkGenre() {
  await goTo('Genres');
  await see('.card .name-picture');
  const [name] = await all('.name-picture');
  assert.match(await run("document.querySelector('.card .frame').style.background"), /--people-/);
  await press('Down', 'Enter');
  await see('.library.titled .card.selected');
  assert.equal(await text('.songs-name'), name);
  assert.deepEqual(await tools(), ['Play', 'Shuffle', 'Instant mix', 'Sort: Name', 'Filter']);
  await wants('genreIds=');
  await press('Up', 'Up');
  await see('.corner.selected');
  await press('Down');

  // While a song plays it is in the way to the face.
  await isLit('Play');
  await press('Enter');
  await see('.listening');
  await press('Escape');
  await gone('.listening');
  await press('Up', 'Up');
  await see('.music-strip.selected');
  await press('Right');
  await see('.corner.selected');
  await press('Left');
  await see('.music-strip.selected');
  await press('Right', 'Enter');
  await see('.who .selected');
  await press('Escape', 'Down');
  await isLit('Play');

  // Whoever has gone to the song while a page is on its way stays there.
  let letGo;
  slow = Object.assign(/^\/Items$/, { end: new Promise(done => { letGo = done; }) });
  await press('Down', 'Enter');
  await see('.loading .fins');
  await press('Up');
  await see('.music-strip.selected');
  slow = null;
  letGo();
  await gone('.loading');
  await rest(300);
  await see('.music-strip.selected');
  await press('Down');
  await gone('.music-strip.selected');
  await press('Escape');
  await see('.library.titled .card.selected');
  await press('MediaStop');
  await wait("!document.querySelector('.with-music')");
  await press('Escape');
  await isLit(name);
  console.log('A genre has its name for a picture, and leads to its albums');
}

async function checkSongs() {
  await goTo('Songs');
  await see('.song-line img');
  assert.deepEqual(await tools(), ['Play', 'Shuffle', 'Sort: Album', 'Filter']);
  assert.match(await text('.count'), /^11 songs$/);

  // Only a song that the remote is on begins to play.
  const count = asked.length;
  const track = () => run("document.querySelector('.song-lines .track').style.transform");
  const top = await track();
  await press('MediaPlayPause', 'PageDown', 'Down', 'Left', 'Right', 'Right');
  await isLit('Sort: Album');
  await press('MediaPlayPause', 'PageDown', 'Enter');
  await see('.drawer .selected');
  await press('MediaPlayPause', 'PageDown');
  assert.equal(await track(), top);
  await press('Escape');
  await gone('.drawer');
  assert.equal(await lit(), 'Sort: Album', 'Back closes only the panel');
  await press('Right', 'Enter');
  await see('.drawer .selected');
  await press('Enter');
  await isLit('Only favourites', '.drawer .selected');
  await press('Escape');
  await isLit('Favourites');
  await press('Escape');
  await gone('.drawer');
  assert.equal(await lit(), 'Filter');
  await rest(300);
  assert.ok(!asked.slice(count).some(path => path.includes('/PlaybackInfo')));
  await press('Down', 'Left', 'Left', 'Left', 'Left', 'Up');
  await isLit('Songs');
  await press('Down', 'Down');
  const song = await text('.song-line.selected .type-label');
  await press('Left', 'Up');
  await isLit('Songs');
  await press('Down');
  assert.equal(await text('.song-line.selected .type-label'), song, 'The highlight comes back to it');
  await press('Enter');
  await see('.listening');
  await wait(async () => (await text('.record .heading')) === song);
  await press('Escape');
  await see('.song-line.playing');
  console.log('All songs of a library are a list, which plays from any of them');
}

/** Each library can be carried to another place, and opens where somebody wants it to. */
async function checkArranging() {
  await press(...Array(4).fill('Escape'), 'Up');
  for (let i = 0; i < 20 && !await run("!!document.querySelector('.navigation .selected[data-settings]')"); i++) await press('Right');
  await press('Enter', 'Down');
  await isLit('Home');
  await press('Right');
  for (let i = 0; i < 20 && !(await lit()).startsWith('Arrange libraries'); i++) await press('Down');
  await press('Enter');
  await see('.library-rows .entry.selected');
  const names = () => run("Array.from(document.querySelectorAll('.library-rows .entry')).sort((a, b) => a.offsetTop - b.offsetTop).map(row => row.querySelector('.type-label').textContent)");
  const before = await names();
  for (let i = 0; i < 9 && await lit() !== 'Music'; i++) await press('Down');
  await press('Enter');
  await isLit('Move');
  await press('Enter');
  await see('.entry.lifted');
  await press('Up', 'Escape');
  assert.deepEqual(await names(), before, 'Back puts it where it was');
  await press('Enter', 'Enter', 'Up', 'Up', 'Enter');
  const moved = before.filter(name => name !== 'Music');
  moved.splice(before.indexOf('Music') - 2, 0, 'Music');
  assert.deepEqual(await names(), moved);

  await press('Enter', 'Down', 'Down', 'Down');
  await isLit('Opens on');
  await press('Enter', 'Down', 'Down', 'Down', 'Enter');
  await wait(async () => (await text('.setting.selected .option-chosen')) === 'Artists');
  await press('Escape');
  await wait(async () => (await text('.entry.selected .note')) === 'Opens on Artists');
  await press('Escape', 'Escape', 'Escape', 'Escape');
  await see('.home .card.selected');
  // The server has to say so first. Whoever is on a place keeps it then, so Music could come to lie behind them.
  await wait(async () => (await all('.navigation .button')).filter(name => before.includes(name)).indexOf('Music') === moved.indexOf('Music'));
  await press('Up');
  for (let i = 0; i < 12 && await lit() !== 'Music'; i++) await press('Right');
  await press('Enter');
  await see('.library .card.round.selected');
  assert.equal(await text('.sub-bar .current'), 'Artists');
  console.log('A library is carried to another place, and opens where somebody wants it to');
}

try {
  await see('.home .card.selected');
  await checkTabs();
  await checkOrder();
  await checkGenre();
  await checkSongs();
  await checkArranging();
  assert.deepEqual(page.problems, []);
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/music-problem.png`);
  console.error(asked.slice(-4).join('\n'), page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
