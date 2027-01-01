// What a helper starts on the TV of somebody with the simple home page, over whatever is on, and music there.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { novel, sendPart } from './book_server.mjs';
import { serveSimple } from './simple_server.mjs';
import { handsOn } from './hands.mjs';
import { television } from './watch_tv.mjs';

const REQUEST = '0'.repeat(31) + '1';

/** While it is held, the server does not say yet what there is to start. */
let held = null;
const it = await serveSimple(process.env.LIGHT_BUILD, {
  reply(data) {
    const { path, json } = data;
    if (path === '/Items/book/File') return sendPart(novel(), data), true;
    if (path === '/Playlists/mixed/Items') return json({ Items: mixed, TotalRecordCount: mixed.length }), true;
    if (!held || !path.startsWith('/everyfin/api/simple/1/start/')) return false;
    const title = path.split('/').pop();
    held.then(() => json({ title, start: title, version: null }));
    return true;
  },
});
const { titles, place } = it;
const me = it.server.people[0].Id;
let album, song, mixed;

const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: '(' + television + ')(true);' + it.signIn(['Alex', 'Sam']) });
const { see, gone, press, run, wait, text, all, says, rest } = handsOn(page);
/** What the sample library has none of: a list of films and songs, a folder of pictures, and a book. */
function addTitles() {
  const { items } = it.answers.library;
  album = [...items.values()].find(item => item.Type === 'MusicAlbum');
  song = [...items.values()].find(item => item.Type === 'Audio' && item.AlbumId === album.Id);
  mixed = [titles('Charge'), song, titles('Coffee Run')];
  items.set('mixed', { Id: 'mixed', Name: 'A bit of everything', SortName: 'mixed', Type: 'Playlist', MediaType: 'Unknown', IsFolder: true, ChildCount: 3 });
  items.set('folder', { ...items.get('album'), Id: 'folder', Name: 'Holidays', SortName: 'holidays', Type: 'Folder' });
  items.set('aloud', { Id: 'aloud', Name: 'Read Aloud', SortName: 'read aloud', Type: 'AudioBook', MediaType: 'Audio', RunTimeTicks: song.RunTimeTicks, Source: { ...song.Source, Id: 'aloud' } });
  items.set('book', { Id: 'book', Name: 'A Long Walk', SortName: 'a long walk', Type: 'Book', MediaType: 'Book', Path: '/books/A Long Walk.epub', RunTimeTicks: 10000000 });
}

const names = () => all('.six-name');
const state = expected => wait(`tv.state === '${expected}'`);
const opens = () => run('tv.opens.length');
const plays = item => wait(`(tv.opens.slice(-1)[0] || '').includes('${item.Id}')`);
const ask = title => {
  it.taken = null;
  it.wish = title.Id;
  it.tell('simple-ready', REQUEST);
};
const put = async (number, id, name) => {
  it.pageOf(me).places[number - 1] = place(id);
  it.pageOf(me).rev++;
  it.tell('simple');
  await wait(async () => (await names())[number - 1] === name);
};
/** Whether two things on the page have nothing of each other. */
const areApart = (one, other) => run(`(() => {
  const [a, b] = [${JSON.stringify(one)}, ${JSON.stringify(other)}].map(name => document.querySelector(name).getBoundingClientRect());
  return a.right <= b.left || b.right <= a.left || a.bottom <= b.top || b.bottom <= a.top;
})()`);

/** Whoever presses Stop does not want what somebody has only just asked for either. */
async function checkStop() {
  let answer;
  held = new Promise(done => { answer = done; });
  ask(titles('Charge'));
  await wait(() => it.server.requests.some(path => path.includes('/start/')));
  await press('MediaStop');
  held = null;
  answer();
  await rest(1500);
  await see('.six .selected');
  assert.equal(await opens(), 0, 'Stop is newer than what the helper wants');
  ask(titles('Charge'));
  await state('playing');
  await press('Escape');
  await see('.six .selected');
}

/** Pictures take the place of a film, and a folder opens as one album. */
async function checkPictures() {
  await press(1);
  await state('playing');
  const before = await opens();
  ask({ Id: 'album' });
  await see('.photo-page');
  await gone('.simple-watch');
  await wait(async () => (await text('.photo-line .type-heading')) === 'Beach');
  assert.equal(await text('.photo-line .type-label'), '1 of 2');
  assert.deepEqual([await run('tv.state'), await opens()], ['none', before], 'The film is over');
  await press('Escape');
  await see('.six .selected');
  await put(2, 'folder', 'Holidays');
  await press(2);
  await wait(async () => (await text('.photo-line .type-heading')) === 'Lighthouse');
  await press('Escape');
  await see('.six .selected');
}

/** A book takes the place of a film. */
async function checkBook() {
  await press(1);
  await state('playing');
  const before = await opens();
  ask({ Id: 'book' });
  await see('.book-sheet');
  await gone('.simple-watch');
  assert.ok((await text('.book-sheet')).startsWith('Chapter 1'));
  assert.deepEqual([await run('tv.state'), await opens()], ['none', before], 'The film is over');
  await press('Escape');
  await see('.six .selected');
}

/** One that is read aloud has the page of what plays, also as the first sound that is not of a film. */
async function checkAudiobook() {
  await press(1);
  await state('playing');
  ask({ Id: 'aloud' });
  await see('.listening');
  await gone('.simple-watch');
  assert.equal(await text('.record .heading'), 'Read Aloud');
  await press('MediaStop');
  await gone('.listening');
  await see('.six .selected');
}

/** An album takes the place of a film, with the page of what plays, as if somebody had pressed it on a place. */
async function checkAlbum() {
  await press(1);
  await state('playing');
  ask(album);
  await see('.listening');
  await gone('.simple-watch');
  await wait(async () => (await text('.record .heading')) === song.Name);
  await plays(song);
  await press('Escape');
  await see('.six .selected');
  await see('.music-strip');
  await state('playing');
  await press('MediaStop');
  await gone('.music-strip');
  await state('none');
}

/** What plays has the corner to itself, beside the clock and beside the search. */
async function checkCorner() {
  ask(album);
  await see('.listening');
  await press('Escape');
  await see('.music-strip');
  await wait(() => areApart('.music-strip', '.type-hour'));
  assert.ok(await areApart('.music-strip', '.six-today'));
  await press(0);
  await see('.large-card');
  await press(...Array(14).fill('Right'));
  await see('.large-button.quiet.selected');
  await rest(300);
  assert.ok(await areApart('.music-strip', '.large-button.quiet'), 'Nothing lies over the settings');
  assert.ok(await areApart('.music-strip', '.large-clip + .large-button'), 'or the search');
  await press('Escape');
  await see('.six .selected');
  await press('MediaStop');
  await gone('.music-strip');
}

/** A list can hold a film, a song and another film. Each has its own page. */
async function checkMixed() {
  await put(3, 'mixed', 'A bit of everything');
  await press(3);
  await plays(titles('Charge'));
  await state('playing');
  await press('MediaTrackNext');
  await see('.listening');
  await gone('.simple-watch');
  await plays(song);
  await press('MediaTrackNext');
  await see('.simple-watch');
  await gone('.listening');
  await plays(titles('Coffee Run'));
  await state('playing');
  await press('Enter');
  await wait(async () => (await text('.simple-name')) === 'Coffee Run');
  await press('Escape');
  await see('.six .selected');
  await state('none');
}

/** The page of what plays stays, also when the one below has to be loaded first. */
async function checkOrdinary() {
  await run('visible(false)');
  it.on = false;
  await run('visible(true)');
  await see('.home .card.selected');
  await press('Enter');
  await see('.detail .selected');
  await press('Enter');
  await state('playing');
  await see('.watch');
  ask(album);
  await see('.listening');
  await see('.detail');
  await rest(300);
  assert.equal(await text('.listening .record .heading'), song.Name);
  await press('Escape');
  await gone('.listening');
  await see('.detail .selected');
  await state('playing');
  await press('Escape');
  await see('.home .card.selected');
  const row = () => run("document.querySelector('.home .card.selected').closest('.row').innerText");
  for (let i = 0; i < 8 && !(await row()).startsWith('On now'); i++) await press('Down');
  const before = await opens();
  await press('Enter');
  await wait(async () => await opens() > before);
  await state('playing');
  await rest(300);
  await see('.live-tv');
  await gone('.watch');
}

try {
  await wait(async () => (await names())[0] === 'Spring');
  await wait(() => it.lines.size > 0);
  addTitles();
  await checkStop();
  await checkPictures();
  await checkBook();
  await checkAudiobook();
  await checkAlbum();
  await checkCorner();
  await checkMixed();
  await checkOrdinary();
  assert.deepEqual(await run('tv.invalid'), []);
  console.log('What a helper starts comes over what is on, and Stop calls it off');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/simple-afar-problem.png');
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
