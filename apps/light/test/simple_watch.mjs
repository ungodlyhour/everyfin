// Watching with the simple home page, on a pretended TV: few large buttons, and Back always leads to the six places.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serveSimple } from './simple_server.mjs';
import { handsOn } from './hands.mjs';
import { television } from './watch_tv.mjs';

const REQUEST = '0'.repeat(31) + '1';
/** How often the server still has nothing of a recording that has only just begun. */
let notYet = 0;
const it = await serveSimple(process.env.LIGHT_BUILD, {
  reply({ path, search, body, method, headers, json, server }) {
    if (notYet && path === '/LiveTv/Recordings' && /isInProgress=true/i.test(search)) return notYet--, json({ Items: [], TotalRecordCount: 0 }), true;
    // A channel shows whichever film is on at this hour, and some of those have subtitles.
    if (path === `/Items/${it.titles('Northlight').Id}/PlaybackInfo`) {
      server.answer({ method, path, search, body, headers: new Headers(headers) }).then(({ json: found }) => json({ ...found,
        MediaSources: found.MediaSources.map(source => ({ ...source, MediaStreams: source.MediaStreams.filter(({ Type }) => Type !== 'Subtitle') })) }));
    } else if (path.includes('/Subtitles/')) json({ TrackEvents: [{ StartPositionTicks: 0, EndPositionTicks: 72000000000, Text: 'Good morning' }] });
    else if (path.startsWith('/MediaSegments/')) json({ Items: path.includes(it.titles('Spring').Id) ? [{ Type: 'Intro', StartTicks: 6300000000, EndTicks: 7200000000 }] : [] });
    else return false;
    return true;
  },
});
const { titles, pageOf } = it;
const me = it.server.people[0].Id;
for (const name of ['Gran Dillama', 'Llamigos']) titles(name).RunTimeTicks = titles(name).Source.RunTimeTicks = 1800 * 10000000;
for (const name of ['Spring', 'Gran Dillama', 'Llamigos']) {
  titles(name).Source.HasSegments = true;
  titles(name).Source.MediaStreams.push({ Type: 'Subtitle', Index: 5, Language: 'eng', DisplayTitle: 'English', Codec: 'srt', IsExternal: true, IsTextSubtitleStream: true, SupportsExternalStream: true });
}
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: '(' + television + ')(true);' + it.signIn(['Alex', 'Sam']) });
const { see, gone, press, run, wait, text, all, says, rest, down, up } = handsOn(page);
const hold = async key => { await down(key); await rest(900); await up(key); };
const names = () => all('.six-name');
const buttons = () => run("Array.from(document.querySelectorAll('.simple-bar .large-button')).filter(one => one.offsetParent).map(one => one.innerText.trim())");
const state = expected => wait(`tv.state === '${expected}'`);
const isBare = () => wait("!!document.querySelector('.simple-watch') && !document.querySelector('.simple-watch.has-bar')");
const chosen = () => text('.simple-watch .selected');
const asks = path => it.server.requests.filter(one => one === path).length;
const FILM = ['Carry on', 'Subtitles', 'Start again', 'Home'];

async function checkFilm() {
  await wait(async () => (await names())[0] === 'Spring');
  Object.assign(pageOf(me), { subtitles: 'large', rev: 2 });
  const read = it.asked.length;
  await wait(() => it.lines.size > 0);
  it.tell('simple');
  await wait(() => it.asked.length > read);
  await rest(300);
  await press(1);
  await state('playing');
  assert.ok(await run('tv.time >= 360000'), 'It goes on where they left it');
  await isBare();
  await wait(async () => (await text('.lower')) === 'Good morning');
  const large = await run("parseFloat(getComputedStyle(document.querySelector('.captions')).fontSize)");
  await press(2, 'Up', 'Down');
  await isBare();
  await press('Enter');
  await state('paused');
  await see('.simple-watch.has-bar');
  assert.deepEqual(await buttons(), FILM);
  assert.equal(await chosen(), 'Carry on');
  assert.equal(await text('.simple-name'), 'Spring');
  assert.equal(await text('.simple-left'), '24 minutes left');
  await press('Left', 'Right', 'Enter');
  await see('.drawer .selected');
  assert.deepEqual(await all('.drawer .option-label'), ['Off', 'On', 'On and large']);
  assert.equal(await text('.drawer .selected'), 'On and large');
  await press('Up', 'Enter');
  await gone('.drawer');
  assert.equal(await chosen(), 'Subtitles');
  assert.ok(Math.abs(large / 1.5 - await run("parseFloat(getComputedStyle(document.querySelector('.captions')).fontSize)")) < 0.1);
  await press('Enter', 'Up', 'Enter');
  await wait(async () => (await text('.lower')) === '');
  await press('Left', 'Enter');
  await state('playing');
  await isBare();
  await rest(300);
  await isBare();
}

async function checkWinding() {
  await press('Right');
  await see('.simple-watch.winding');
  assert.deepEqual(await buttons(), [], 'Only the line shows where it goes');
  assert.match(await text('.simple-left'), /minutes left/);
  await press('Enter');
  await wait('tv.times.length > 1');
  await isBare();
  await press('MediaPlayPause');
  await state('paused');
  assert.deepEqual(await buttons(), FILM);
  await press('MediaPlayPause');
  await state('playing');
  await isBare();
}

async function checkOffer() {
  // Right after a jump the app would take this for a miss.
  await rest(2500);
  await run('tv.move(640000)');
  await see('.offer .selected');
  assert.equal(await text('.offer'), 'Skip intro');
  await press('Down');
  await see('.simple-watch.has-bar');
  assert.equal(await run('tv.state'), 'playing', 'Going there stops nothing');
  assert.equal(await chosen(), 'Carry on');
  await press('Up');
  await see('.offer .selected');
  assert.equal(await run("document.querySelectorAll('.simple-watch .selected').length"), 1);
  await press('Enter');
  await wait('tv.time >= 720000');
  await wait(async () => (await chosen()) === 'Carry on');
  await press('Enter');
  await isBare();
  await press('Enter');
  await state('paused');
  await press('Right', 'Right', 'Enter');
  await state('playing');
  await wait('tv.time < 60000');
  await isBare();
  await press('Escape');
  await see('.six');
  await state('none');
  assert.match(await text('.six .selected'), /^1/);
}

/** The next episode is offered before this one ends, and can be told to wait. */
async function checkEpisodes() {
  await press(5);
  await state('playing');
  await run('tv.getDuration = () => 1800000');
  await rest(2500);
  await run('tv.move(1775000)');
  await see('.offer-card .selected');
  assert.match(await text('.offer'), /Llamigos/);
  await press('Right');
  assert.equal(await chosen(), 'Hide');
  await press('Enter');
  await wait("document.querySelector('.offer').hidden");
  await run('tv.end()');
  await see('.between .play');
  assert.equal(await chosen(), 'Play');
  await press('Enter');
  await wait('tv.opens.length === 3');
  await state('playing');
  await press('Enter');
  await wait(async () => (await text('.simple-name')) === 'Llamigos');
  await press('Right', 'Right', 'Right', 'Enter');
  await see('.six');
}

/** OK starts an episode however long somebody holds it, and the keys for the next and the last one work here too. */
async function checkSeries() {
  const plays = title => wait(`tv.opens.slice(-1)[0].includes('${titles(title).Id}')`);
  await press(0);
  await see('.large-card');
  await press('Right', 'Enter');
  await wait(async () => (await text('.large-title')) === 'All series, from A to Z');
  await see('.large-card');
  await press('Down', 'Enter');
  await wait(async () => (await all('.large-button')).length === 3);
  await press('Right', 'Enter');
  await wait(async () => (await text('.large-title')) === 'Caminandes');
  await see('.large-card');
  await press('Down');
  const first = (await text('.large-card.selected')).split('\n')[0];
  await hold('Enter');
  await see('.simple-watch');
  await state('playing');
  await plays(first);
  await press('MediaTrackNext');
  await plays('Gran Dillama');
  await state('playing');
  await press('MediaTrackPrevious');
  await plays(first);
  await press('Escape');
  await see('.six');
}

async function checkChannel() {
  await press(2);
  await state('playing');
  await isBare();
  await press('Enter');
  await see('.simple-watch.has-bar');
  assert.equal(await run('tv.state'), 'playing', 'A channel goes on');
  assert.deepEqual(await buttons(), ['Subtitles', 'Home']);
  assert.equal(await text('.simple-name'), 'Northlight');
  await press('Enter');
  await says('There are no subtitles in your language.');
  const before = await run('tv.opens.length');
  await press('Up');
  await isBare();
  await wait(`tv.opens.length === ${before + 1}`);
  await press('Down', 'Down', 'Up');
  await wait(`tv.opens.length === ${before + 2}`);
  await state('playing');
  await press('Enter');
  await wait(async () => (await text('.simple-name')) === 'Northlight');
  await press(3);
  await see('.live-dial');
  await press('Escape');
  await gone('.live-dial');
  await press('MediaStop');
  await see('.six');
  await press(3);
  await state('playing');
  await run('visible(false)');
  await state('none');
  await run('visible(true)');
  await see('.six .selected');
  assert.match(await text('.six .selected'), /^3/, 'Whoever comes back finds the six places');
}

/** The menu of a channel says what else there is to do with it. */
async function checkChannelMenu() {
  await press(0);
  await see('.large-card');
  await press('Right', 'Right', 'Enter');
  await wait(async () => (await text('.large-title')) === 'Channels');
  await see('.large-card .large-frame');
  await press('Down');
  const name = (await text('.large-card.selected')).split('\n')[0];
  await hold('Enter');
  await see('.item-menu .selected');
  assert.deepEqual(await all('.item-menu .button'), ['Watch', 'Add to favourites', "Put on somebody's home page", "What's coming up"]);
  await press('Down', 'Enter');
  await see('.large-card.selected');
  assert.ok(it.answers.library.dataOf(titles(name), it.server.people[0]).IsFavorite);
  await hold('Enter');
  await see('.item-menu .selected');
  await press('Enter');
  await state('playing');
  await press('Enter');
  await wait(async () => (await text('.simple-name')) === name);
  await press('Escape', 'Escape');
  await see('.six');
}

/** What is on now starts at once. While it is being recorded, they are asked from where. */
async function checkProgramme() {
  const id = titles.onNow('Harbour One');
  const { name } = it.answers.guide.find(id);
  const word = name.toLowerCase().match(/[a-z]+/g).sort((a, b) => b.length - a.length)[0].slice(0, 5);
  const open = async () => {
    await press(0);
    await see('.large-card');
    await press(...Array(14).fill('Right'), 'Left', 'Enter');
    await see('.keyboard .selected');
    let column = 0, row = 0;
    for (const letter of word) {
      const at = letter.charCodeAt() - 97, across = at % 6 - column, down = Math.floor(at / 6) - row;
      await press(...Array(Math.abs(down)).fill(down < 0 ? 'Up' : 'Down'), ...Array(Math.abs(across)).fill(across < 0 ? 'Left' : 'Right'), 'Enter');
      column += across;
      row += down;
    }
    await see('.search.ready .card');
    await press(...Array(6 - column).fill('Right'));
    await see('.card.selected');
    for (let i = 0; i < 8 && !(await run("document.querySelector('.card.selected').closest('.row').innerText")).startsWith('Programmes'); i++) await press('Down');
    // At some hours others with the same word in their name come first.
    for (let i = 0; i < 8 && !(await text('.card.selected')).includes(name); i++) await press('Right');
    await wait(async () => (await text('.card.selected')).includes(name));
    await press('Enter');
  };
  const planned = it.answers.recordings.noteOf(id).TimerId;
  if (planned) it.answers.recordings.drop(planned);
  await open();
  await state('playing');
  await press('Enter');
  await wait(async () => (await text('.simple-name')) === 'Harbour One');
  await press('Escape', 'Escape');
  await see('.six');
  it.answers.recordings.add(id);
  await open();
  await see('.question .selected');
  assert.deepEqual(await all('.question .button'), ['Live', 'From the start']);
  const recording = it.answers.recordings.made.map(one => it.answers.recordings.describe(one)).find(one => one.Name === name);
  notYet = 2;
  await press('Right', 'Enter');
  await says('The recording is only just starting…');
  await wait(`tv.opens.slice(-1)[0].includes('${recording.Id}')`);
  await see('.simple-watch');
  await press('Escape');
  await see('.six');
}

/** A film that a helper starts comes over whatever is on, and a new first page waits until it is over. */
async function checkFromAfar() {
  assert.match((await all('.six-note')).join(), /New from Anna/);
  await press(4);
  await state('playing');
  await wait(() => it.asked.some(({ what }) => what === 'opened'));
  await press('Escape');
  await see('.six');
  await wait(async () => !/Anna/.test((await all('.six-note')).join()));
  await press(0);
  await see('.large-card');
  await press('Down', 'Enter');
  await see('.simple-title .large-button.selected');
  it.wish = titles('Charge').Id;
  it.tell('simple-ready', REQUEST);
  await state('playing');
  assert.equal(it.taken, REQUEST);
  await press('Enter');
  await wait(async () => (await text('.simple-name')) === 'Charge');
  it.wish = titles('Coffee Run').Id;
  it.tell('simple-ready', REQUEST);
  await wait(`tv.opens.slice(-1)[0].includes('${titles('Coffee Run').Id}')`);
  await state('playing');
  it.on = false;
  it.tell('simple-switch');
  const asked = asks('/everyfin/api/about');
  await wait(() => asks('/everyfin/api/about') >= asked);
  await rest(1500);
  await see('.simple-watch');
  await press('Escape');
  await see('.home .card');
  await run('visible(false)');
  it.on = true;
  await run('visible(true)');
  await see('.six-place.selected');
}

/** The film stands still while the TV shows its own start page, and says so afterwards. */
async function checkReturn() {
  await press(1);
  await state('playing');
  await run('visible(false)');
  await state('none');
  await run('visible(true)');
  await see('.simple-watch.has-bar');
  assert.equal(await chosen(), 'Carry on');
  await press('Enter');
  await state('playing');
  await isBare();
  await press('Escape');
  await see('.six');
}

/** A film from a phone among the photos of a place has the large buttons too, and gives way to the photos at its end. */
async function checkPhotos() {
  const film = titles('Big Buck Bunny');
  it.answers.library.items.set('clip', { ...film, Id: 'clip', Name: 'At the beach', SortName: 'at the beach', Type: 'Video', ParentId: 'album',
    RunTimeTicks: 18000000000, Source: { ...film.Source, Id: 'clip', RunTimeTicks: 18000000000 } });
  await press(6);
  await see('.photo-page .stage');
  for (let i = 0; i < 4 && !await run("!!document.querySelector('.photo-play')"); i++) {
    await press('Right');
    await rest(300);
  }
  const from = it.server.requests.length;
  await run('tv.getDuration = () => 1800000');
  await press('Enter');
  await state('playing');
  await isBare();
  await press('Enter');
  assert.deepEqual(await buttons(), FILM);
  await press('Enter');
  await rest(2500);
  await run('tv.move(1790000)');
  await rest(1500);
  await run('tv.end()');
  await see('.photo-page .stage');
  await rest(500);
  assert.ok(!it.server.requests.slice(from).includes('/Items/Latest'), 'Nobody sees the rows of Home');
  await press('Enter');
  await state('playing');
  await press('Escape');
  await see('.six-place.selected');
}

try {
  await checkFilm();
  await checkWinding();
  await checkOffer();
  await checkEpisodes();
  await checkSeries();
  await checkChannel();
  await checkChannelMenu();
  await checkProgramme();
  await checkFromAfar();
  await checkReturn();
  await checkPhotos();
  assert.deepEqual(await run('tv.invalid'), []);
  console.log('Films, episodes and channels have the large buttons, and Back leads to the six places');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/simple-watch-problem.png');
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
