// Run like pages.mjs.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { albumPhotoId, answerPhotos, clipId, folders, libraries, photoId, photoLibrary } from './photo_server.mjs';
import { serve } from './server.mjs';
import { television } from './watch_tv.mjs';

let account, library, person;
const broken = new Set();
/** Which requests wait for somebody to let them go, and those that do. */
let isHeld = () => false;
let held = [];
function holdBack(which) {
  held = [];
  isHeld = which;
}
async function letGo() {
  isHeld = () => false;
  for (const { path, search, json, send, server } of held) {
    if (path.includes('/Images/')) {
      send(200, readFileSync(process.env.LIGHT_BUILD + '/icon.png'), 'image/png');
      continue;
    }
    const headers = new Headers({ Authorization: `MediaBrowser Token="${server.people[0].token}"` });
    json((await server.answer({ method: 'GET', path, search, headers })).json);
  }
}
/** What the server does not want to say for now. */
let refused = null;
/** Set to refuse the next heart, at a moment of the test's choice. */
let onHeart = null;
const server = await serve(process.env.LIGHT_BUILD, 0, {
  sample: true,
  prepare(recorded) {
    recorded.views = [];
    photoLibrary(recorded);
    for (let i = 0; i < 7; i++) recorded.display.CustomPrefs['homesection' + i] = i ? 'none' : 'latestmedia';
    account = 'everyfin-light:' + recorded.server.Id + '/' + recorded.people[0].Id;
  },
  reply(data) {
    const { path, send } = data;
    if (path === refused) {
      send(503);
      return true;
    }
    if (isHeld(data)) return held.push(data);
    if (answerPhotos(data)) return true;
    ({ library, people: [person] } = data.server);
    if (onHeart && path.startsWith('/UserFavoriteItems/')) {
      onHeart(send);
      onHeart = null;
      return true;
    }
    if (![...broken].some(id => path.startsWith('/Items/' + id + '/Images/'))) return false;
    send(404);
    return true;
  },
});
const page = await openBrowser(process.env.BROWSER, server.origin, {
  early: '(' + television + ')(false,' + JSON.stringify(account) + ')',
  more: ['--disable-dev-shm-usage', '--disable-background-networking'],
});
const run = page.run;
const keys = { Enter: 13, Escape: 27, Left: 37, Up: 38, Right: 39, Down: 40 };
async function keyEvent(name, type, autoRepeat = false) {
  const key = keys[name] >= 37 ? 'Arrow' + name : name;
  await page.send('Input.dispatchKeyEvent', { type, key, code: key, windowsVirtualKeyCode: keys[name] || 0, autoRepeat });
}
async function press(...names) {
  for (const name of names) {
    await keyEvent(name, 'keyDown');
    await keyEvent(name, 'keyUp');
  }
}
async function hold(name) {
  await keyEvent(name, 'keyDown');
  await advance(500);
  await keyEvent(name, 'keyUp');
}
async function type(text) {
  for (const key of text) {
    await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key, text: key });
    await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key });
  }
}
async function wait(condition, limit = 5000) {
  const end = Date.now() + limit;
  do {
    if (typeof condition === 'function' ? await condition() : await run(condition)) return;
    if (page.problems.length) throw Error(page.problems.join('\n'));
    await run('new Promise(requestAnimationFrame)');
  } while (Date.now() < end);
  throw Error('Not seen: ' + condition);
}
async function advance(ms) {
  const end = await run('performance.now()') + ms;
  for (let i = 0; i < 1000; i++) if (!await run(`advance(${end})`)) return;
  throw Error('The clock did not stop');
}
const see = selector => wait(`!!document.querySelector('${selector}')`);
const concealed = selector => run(`document.querySelector('${selector}').hidden`);
const count = selector => run(`document.querySelectorAll('${selector}').length`);
const text = selector => run(`document.querySelector('${selector}').innerText.trim()`);
const says = (selector, words) => wait(`(document.querySelector('${selector}') || {innerText: ''}).innerText.trim() === ${JSON.stringify(words)}`);
/** Every address asked for since the last call. */
let read = 0;
function asked() {
  const urls = page.asked.slice(read).map(url => new URL(url));
  read = page.asked.length;
  return urls;
}
const pictures = urls => urls.filter(url => url.pathname.includes('/Images/'));
const large = urls => urls.filter(url => url.searchParams.get('maxWidth') === '1920');
/** One picture at most is on the page, and it is that of the photo with this id. */
const shows = id => wait(`(() => {
  const all = document.querySelectorAll('.stage img');
  return all.length === 1 && all[0].src.includes('/Items/${id}/') && all[0].src.includes('maxWidth=1920');
})()`);

async function checkHome() {
  await see('.home .card.selected');
  assert.equal(await text('.spotlight .heading'), 'Photo 200');
  await wait(async () => {
    await advance(500);
    return await run("[...document.querySelectorAll('.row-title')].map(title => title.innerText).join()") === 'New in Photos,New in Music videos';
  });
  const shape = () => run("(({ clientWidth, clientHeight }) => clientWidth / clientHeight)(document.querySelector('.selected .frame'))");
  assert.equal(await shape(), 1);
  await press('Right', 'Enter');
  await shows(photoId(199));
  await says('.photo-line .type-label', '199 of 200');
  await press('Escape');
  await says('.home .card.selected .caption', 'Photo 199');
  await hold('Enter');
  await wait("(document.querySelector('.item-menu') || document.body).innerText.includes('Details')");
  await press('Enter');
  await wait("(document.querySelector('.photo-info') || document.body).innerText.includes('Northlight N5')");
  await press('Escape');
  await see('.home .card.selected');
  await press('Down');
  assert.ok(await shape() > 1.5);
  await press('Up', 'Left');
  console.log('Passed photos and music videos on Home');
}

async function toTools() {
  for (let i = 0; i < 60 && !await count('.tools .selected'); i++) await press('Up');
  await see('.tools .selected');
}

async function checkList() {
  await press('Up', 'Right');
  await wait("[...document.images].every(image => image.complete)");
  asked();
  await advance(300);
  await see('.photos .navigation .selected');
  assert.deepEqual(await run("[...document.querySelectorAll('.sub-bar .button')].map(tab => tab.innerText)"), ['Folders', 'Photos', 'Albums', 'Videos']);
  await press('Down', 'Down');
  await see('.photo-tile.selected');
  await advance(200);
  await wait("document.querySelectorAll('.photo-tile img').length > 11");
  assert.equal(await text('.photo-tile.selected'), 'By the Lake');
  const small = pictures(asked());
  assert.ok(small.length > 11);
  assert.deepEqual(small.filter(url => !(Number(url.searchParams.get('maxWidth')) <= 320)).map(String), [], 'Pictures in the list are small');
  await press('Up', 'Up', 'Right');
  await advance(500);
  await wait("document.querySelectorAll('.photo-tile').length > 11 && !document.querySelector('.photo-strip .folder')");
  await press('Right');
  await advance(500);
  await wait("document.querySelectorAll('.photo-tile').length === 2");
  await press('Right');
  await advance(500);
  await wait("document.querySelectorAll('.photo-tile').length === 1 && !!document.querySelector('.photo-strip .play')");
  await press('Left', 'Left', 'Left');
  await advance(500);
  await wait("!!document.querySelector('.photo-strip .folder')");
  await press('Down');
  await see('.photo-tile.selected');

  // Held down, the list runs on without asking for what passes by.
  await advance(500);
  asked();
  await keyEvent('Down', 'keyDown');
  for (let i = 0; i < 20; i++) await keyEvent('Down', 'keyDown', true);
  assert.deepEqual(pictures(asked()), []);
  await keyEvent('Down', 'keyUp');
  await advance(200);
  await wait("!!document.querySelector('.photo-tile.selected img')");
  assert.ok(await count('.photo-tile') < 60, 'Only what is near is on the page');
  await toTools();
  await press('Down');
  await see('.photo-tile.selected');
  await advance(200);

  // Where the list has not come yet, there are empty places to go on over.
  holdBack(({ path, search }) => path === '/Items' && Number(new URLSearchParams(search).get('startIndex')) > 0);
  await press('Up', 'Right', 'Right', 'Enter', 'Down', 'Down', 'Enter', 'Down');
  await see('.photo-tile.selected:not(.waiting)');
  for (let i = 0; i < 19; i++) await press('Down');
  await see('.photo-tile.selected.waiting');
  await advance(200);
  assert.ok(held.length > 0 && held.length < 3, 'Asked once for each page');
  assert.equal(await text('.empty'), '');
  await letGo();
  await wait("!document.querySelector('.photo-tile.waiting') && !!document.querySelector('.photo-tile.selected img')");
  await toTools();
  await press('Enter', 'Up', 'Up', 'Enter');
  await says('.tools .button.selected', 'Sort: Name');
  await press('Left', 'Left', 'Down');
  await see('.photo-tile.selected:not(.waiting)');
  await advance(200);
  console.log('Passed the tabs of a photo library, and a list that only asks for what is in sight');
}

async function checkFolder() {
  await press(...Array(6).fill('Left'), 'Enter');
  await see('.alone .photo-tile.selected');
  assert.equal(await text('.tools .type-title'), 'By the Lake');
  await wait("document.querySelectorAll('.photo-tile').length === 9");
  await press('Escape');
  await see('.photos:not(.alone) .photo-tile.selected');
  assert.equal(await text('.photo-tile.selected'), 'By the Lake');
  await press('Enter');
  await see('.alone .photo-tile.selected');
  await press('Up', 'Right', 'Right', 'Enter');
  await says('.drawer .selected .option-label', 'Name');
  await press('Down', 'Down', 'Enter');
  await says('.tools .button.selected', 'Sort: Newest first');
  await wait(() => String(server.queries.slice(-1)).includes('Descending'));

  // The order goes for every list, so the one below has it too.
  await press('Escape');
  await see('.photos:not(.alone) .photo-tile.selected');
  await wait(() => ['Descending', libraries.photos].every(part => String(server.queries.slice(-1)).includes(part)));
  await press('Up', 'Right', 'Right');
  await says('.tools .button.selected', 'Sort: Newest first');
  await press('Enter', 'Up', 'Up', 'Enter');
  await says('.tools .button.selected', 'Sort: Name');
  await press('Right', 'Enter');
  await says('.empty', 'No favourites here yet');
  refused = '/Items';
  await press('Enter', 'Down');
  await tryAgain();
  await see('.photo-tile.selected');
  console.log('Passed a folder with a page of its own, the order and the favourites');
}

async function checkPhoto() {
  await press('Right', 'Right', 'Right');
  await advance(200);
  await wait("!!document.querySelector('.photo-tile.selected img')");
  asked();
  await press('Enter');
  await see('.photo-page');
  await shows(photoId(1));
  assert.equal(await text('.photo-line .type-heading'), 'Photo 001');
  await says('.photo-line .type-label', '1 of 200');
  await wait(() => large(page.asked.slice(read).map(url => new URL(url))).length > 1);
  await advance(100);
  const first = large(asked());
  assert.deepEqual(first.map(url => url.pathname.split('/')[2]).sort(), [photoId(1), photoId(2)]);
  assert.ok(first.every(url => url.searchParams.get('maxHeight') === '1080'), 'No larger than the screen');
  assert.equal(await count('.photo-tile'), 0);

  await run("window.gone = document.querySelector('.stage img')");
  await press('Right');
  await shows(photoId(2));
  await press('Right');
  await shows(photoId(3));
  assert.equal(await run('gone.isConnected || gone.hasAttribute("src")'), false, 'Two away, a picture is let go of');
  await press('Right');
  await see('.photo-play');

  // Held down, only the number runs on.
  await keyEvent('Right', 'keyDown');
  await wait(() => page.asked.slice(read).some(url => url.includes(photoId(6))));
  asked();
  for (let i = 0; i < 12; i++) await keyEvent('Right', 'keyDown', true);
  assert.equal(await count('.stage img'), 0);
  assert.deepEqual(pictures(asked()), []);
  const number = parseInt(await text('.photo-line .type-label'));
  assert.ok(number > 12);
  await keyEvent('Right', 'keyUp');
  await advance(500);
  await shows(photoId(number));
  await advance(5100);
  assert.ok(await concealed('.photo-over'));
  await press('Escape');
  await see('.photo-tile.selected');
  await advance(200);
  await wait(`(document.querySelector('.photo-tile.selected img') || {src: ''}).src.includes('${photoId(number)}')`);
  console.log('Passed one photo after another, with only its neighbours kept');
}

const nothing = 'There is nothing to play here';

async function checkNothingToPlay() {
  await toTools();
  await press('Up', 'Right', 'Right', 'Right');
  await advance(500);
  await wait("document.querySelectorAll('.photo-tile').length === 1");
  await press('Down', 'Up', 'Right', 'Right', 'Right', 'Enter');
  await says('.empty', 'No favourites here yet');
  await press('Left', 'Left', 'Left');
  await says('.tools .selected', 'Play all');
  await press('Enter');
  await says('.recording-notice', nothing);
  await press('Up', 'Left', 'Left', 'Left');
  await advance(500);
  await wait("!!document.querySelector('.photo-strip .folder')");
  await press('Down', 'Right', 'Right');
  await says('.photo-tile.selected', 'Old Slides');
  await hold('Enter');
  await says('.item-menu .selected', 'Play');
  await press('Enter');
  await says('.recording-notice', nothing);
  await says('.photo-tile.selected', 'Old Slides');
  await press('Left', 'Left');
  console.log('Passed videos and a folder with nothing to play in them');
}

const button = async words => {
  for (let i = 0; i < 8; i++) {
    if ((await text('.photo-over .actions .selected')).endsWith(words)) return;
    await press('Right');
  }
  assert.fail('No button ' + words);
};

async function checkButtons() {
  await press('Enter');
  await wait("document.querySelectorAll('.stage img').length === 1");
  const name = await text('.photo-line .type-heading');
  const id = photoId(Number(name.slice(6)));
  await shows(id);
  await press('Down');
  await see('.photo-over .actions .selected');
  await button('Favourite');
  await press('Enter');
  await see('.photo-over .actions .selected.on');
  await wait(() => server.requests.includes('/UserFavoriteItems/' + id));
  await button('Shuffle: Off');
  await press('Enter');
  await says('.photo-over .actions .selected', 'Shuffle: On');
  await shows(id);
  await press('Enter');
  await button('5 seconds');
  await press('Enter');
  await says('.drawer .selected .option-label', '5 seconds');
  await press('Up', 'Enter');
  await says('.photo-over .actions .selected', '3 seconds');
  await button('Details');
  await press('Enter');
  await wait("(document.querySelector('.photo-info') || document.body).innerText.includes('Northlight N5')");
  await press('Down', 'Up', 'Escape');
  await says('.photo-over .actions .selected', 'Details');
  await press('Escape');

  const place = () => run("document.querySelector('.stage').style.transform");
  assert.equal(await place(), '');
  await hold('Enter');
  const close = await place();
  assert.match(close, /scale\(/);
  await press('Down');
  const lower = await place();
  assert.notEqual(lower, close);
  await press('Enter');
  assert.notEqual(await place(), lower);
  asked();
  await press('Escape');
  assert.equal(await place(), '');
  assert.deepEqual(large(asked()), [], 'No finer picture is asked for');
  await see('.photo-page');
  await press('Escape');
  await see('.photo-tile.selected');
  await toTools();
  console.log('Passed the buttons of a photo, what the camera wrote down and a closer look');
}

const connect = isThere => page.send('Network.emulateNetworkConditions', { offline: !isThere, latency: 0, downloadThroughput: -1, uploadThroughput: -1 });
const playing = "tv.state === 'playing'";

async function checkShow() {
  await press('Left', 'Left', 'Left');
  await says('.tools .selected', 'Slideshow');
  await press('Enter');
  // With folders in the list, the pictures in them belong to it, by the day they were taken.
  await shows(albumPhotoId(1));
  await advance(3000);
  await shows(photoId(1));
  await press('Escape');
  await see('.tools .selected');
  await press('Down', ...Array(6).fill('Left'), 'Right', 'Right', 'Right', 'Right');
  await advance(200);
  await press('Enter');
  await shows(photoId(2));
  await advance(10000);
  await shows(photoId(2));
  await says('.photo-line .type-label', '2 of 200');
  await press('MediaPlayPause');
  await run('visible(false)');
  await advance(9000);
  await shows(photoId(2));
  await run('visible(true)');
  await advance(3000);
  await shows(photoId(3));

  // The video among them plays at its turn, and gives way to the next picture.
  await advance(3000);
  await wait(playing);
  assert.equal(await count('.photo-page'), 0);
  assert.match(await run('tv.opens[tv.opens.length - 1]'), new RegExp(photoId(4)));
  await run('tv.move(3000); tv.end()');
  await see('.photo-page');
  await shows(photoId(5));
  await press('Left');
  await wait(playing);
  await press('Escape', 'Escape');
  await see('.photo-page');
  await see('.photo-play');
  await advance(20000);
  await see('.photo-play');
  assert.equal(await run('tv.state'), 'none', 'Leaving a video ends the slideshow');

  // By hand it plays at a press of OK, and comes back to its picture.
  await press('Enter');
  await wait(playing);
  await run('tv.end()');
  await see('.photo-play');
  await press('Escape');
  await see('.photo-tile.selected, .tools .selected');
  asked();
  await advance(10000);
  assert.deepEqual(large(asked()), [], 'It ends with its page');
  console.log('Passed the slideshow, with a video in it, and that it waits while nobody can see it');
}

/** Round and round, each picture stays until the next can be drawn, also where the two are not beside each other. */
async function checkRound() {
  await toTools();
  await press('Down', ...Array(6).fill('Left'), 'Enter');
  await see('.alone .photo-tile.selected');
  await wait("document.querySelectorAll('.photo-tile').length === 9");
  await press('Down', ...Array(6).fill('Right'), 'Enter');
  await shows(albumPhotoId(9));
  await run(`(() => {
    const { decode } = HTMLImageElement.prototype;
    const isReady = new Promise(done => { window.letGo = done; });
    window.coming = '';
    HTMLImageElement.prototype.decode = function () {
      coming = this.src;
      return isReady.then(() => decode.call(this));
    };
    window.gone = document.querySelector('.stage img');
  })()`);
  await press('MediaPlayPause');
  await advance(3000);
  await wait(`coming.includes('${albumPhotoId(1)}')`);
  await advance(300);
  await shows(albumPhotoId(9));
  await run('letGo()');
  await shows(albumPhotoId(1));
  assert.equal(await run('gone.isConnected || gone.hasAttribute("src")'), false, 'It is let go of once another is there');
  await press('Escape');
  await see('.alone .photo-tile.selected');
  await press('Escape');
  await see('.photos:not(.alone) .photo-tile.selected');
  console.log('Passed a slideshow that goes from the last photo to the first');
}

async function checkTrouble() {
  await toTools();
  broken.add(photoId(2));
  await press('Down', ...Array(6).fill('Left'), 'Right', 'Right', 'Right');
  await advance(200);
  await press('Enter');
  await shows(photoId(1));
  await press('Right');
  await says('.photo-middle .type-body', "This picture can't be shown");
  await press('Right');
  await shows(photoId(3));
  await wait(() => large(page.asked.slice(-3).map(url => new URL(url))).length > 0);
  await press('Left', 'Left');
  await shows(photoId(1));
  await connect(false);
  await press('Right');
  await see('.photo-middle .type-body');
  await wait("document.querySelector('.photo-middle').innerText.includes('server')");
  await connect(true);
  broken.clear();
  await advance(5000);
  await shows(photoId(2));

  // What the camera wrote down is asked for again as well, by hand or by itself.
  await press('Down');
  await button('Details');
  const details = "(document.querySelector('.photo-info') || document.body).innerText.includes('Northlight N5')";
  refused = '/Items/' + photoId(2);
  await press('Enter');
  await says('.photo-info .type-heading', "Can't reach your server");
  await says('.photo-info .selected', 'Try again');
  refused = null;
  await press('Enter');
  await wait(details);
  refused = '/Items/' + photoId(2);
  await press('Escape', 'Enter');
  await says('.photo-info .selected', 'Try again');
  refused = null;
  await advance(5000);
  await wait(details);
  await press('Escape', 'Escape');

  // A picture that takes too long is not a broken one.
  holdBack(({ path, search }) => path.includes(photoId(5) + '/Images/') && search.includes('maxWidth=1920'));
  await press('Right', 'Right', 'Right');
  await wait(() => held.length === 1);
  await advance(31000);
  await says('.photo-middle .type-body', "Can't reach your server");
  await letGo();
  await advance(5000);
  await shows(photoId(5));

  // Whoever goes on before the pictures have come does not wait for those they only passed.
  holdBack(({ path, search }) => path.includes('/Images/') && search.includes('maxWidth=1920'));
  await press(...Array(10).fill('Right'));
  await wait(() => held.some(({ path }) => path.includes(photoId(15))));
  await letGo();
  await shows(photoId(15));
  await press('Escape');
  await see('.photo-tile.selected');
  console.log('Passed a broken picture, one that was late, and a server that was away');
}

const names = () => run("[...document.querySelectorAll('.grid .card .caption')].map(name => name.innerText)");
const opened = () => run("tv.opens.map(url => url.split('/')[url.split('/').indexOf('Videos') + 1])");

async function checkClips() {
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  await press('Up', 'Right', 'Right', 'Enter');
  await see('.grid .card.selected');
  await advance(200);
  assert.deepEqual(await run("[...document.querySelectorAll('.sub-bar .button')].map(tab => tab.innerText)"), ['Music videos', 'Suggestions', 'Folders', 'Playlists']);
  assert.equal((await names())[0], 'Air for Six');
  assert.ok(await run("document.querySelector('.selected .frame').clientWidth > document.querySelector('.selected .frame').clientHeight"));

  await press('Enter');
  await see('.detail .play.selected');
  assert.match(await text('.detail .copy'), /Air for Six\s+Johann Sebastian Bach/);
  await press('Escape');
  await see('.grid .card.selected');

  // All of them play one after another.
  const before = (await opened()).length;
  await press('Up', 'Right', 'Right', 'Right', 'Enter');
  await wait(playing);
  await run('tv.move(3000); tv.end()');
  await wait(`tv.opens.length === ${before + 2}`);
  await wait(playing);
  assert.deepEqual((await opened()).slice(before), [clipId(9), clipId(4)]);
  await press('Escape', 'Escape');
  await see('.library .tools .selected');

  // A folder plays what is in it, and has a page of its own.
  await press('Up', 'Right', 'Right');
  await advance(500);
  await says('.grid .caption', 'Live at Home');
  await press('Down');
  await see('.grid .card.selected');
  await hold('Enter');
  await says('.item-menu .selected', 'Play');
  await press('Enter');
  await wait(`tv.opens.length === ${before + 3}`);
  assert.equal((await opened()).pop(), clipId(9));
  await wait(playing);
  await press('Escape', 'Escape');
  await see('.grid .card.selected');
  await press('Enter');
  await see('.alone .grid .card.selected');
  assert.equal(await text('.tools .type-title'), 'Live at Home');
  assert.deepEqual(await names(), ['Air for Six', 'Raindrops']);
  await press('Escape', 'Escape', 'Escape');
  await see('.home .card.selected');
  console.log('Passed music videos, one after another and in folders');
}

/** Goes down to the row with this name, and says what its first card is called. */
async function under(title) {
  await wait(`!!document.querySelector('.row .card.selected')`);
  // One row comes after the other.
  for (const end = Date.now() + 8000; Date.now() < end;) {
    const [name, first] = await run("(row => [row.querySelector('.row-title').innerText, row.querySelector('.card .caption').innerText])(document.querySelector('.card.selected').closest('.row'))");
    if (name === title) return first;
    await press('Down');
    await advance(200);
  }
  assert.fail('No row ' + title);
}

const rowNames = () => run("[...document.querySelectorAll('.row .row-title')].map(title => title.innerText)");
const songs = () => run("[...document.querySelectorAll('.song-line .type-label')].map(name => name.innerText)");
const song = '.song-line.selected .type-label';

/** Goes down a menu until [name] is lit. */
async function goTo(name) {
  for (let i = 0; i < 12 && (await run("document.querySelector('.item-menu .selected').innerText.trim()")) !== name; i++) await press('Down');
  await says('.item-menu .selected', name);
}

async function checkArtist() {
  await press('Up', 'Right', 'Right', 'Enter');
  await see('.grid .card.selected');
  await press('Right');
  await hold('Enter');
  await see('.item-menu .selected');
  await goTo('Go to Edvard Grieg');
  await press('Enter');
  await see('.artist .actions .selected');
  assert.deepEqual(await run("[...document.querySelectorAll('.artist .actions .button')].map(button => button.innerText)"), ['Play', 'Shuffle', 'Instant mix', 'All songs', 'Favourite', 'More']);
  assert.match(await text('.artist-words'), /^Edvard Grieg\s+Classical, Romantic\s+Wrote music/);
  assert.deepEqual((await rowNames()).slice(0, 2), ['Songs', 'Albums']);

  // The key held down stops at the last song, and the next press goes on.
  await keyEvent('Down', 'keyDown');
  for (let i = 0; i < 12; i++) await keyEvent('Down', 'keyDown', true);
  await keyEvent('Down', 'keyUp');
  await says(song, 'In the Hall of the Mountain King');
  await press('Down');
  await says('.card.selected .note', '1888');
  await hold('Enter');
  await says('.item-menu .selected', 'Play');
  await press('Enter');
  await says('.listening .record .heading', 'Morning Mood');
  await press('Escape');
  await says('.artist .card.selected .note', '1888');
  await press('Down');
  await says('.card.selected .caption', 'Anitra on the Roof');
  await advance(200);
  assert.ok(await run("document.querySelector('.card.selected .frame').clientWidth > document.querySelector('.card.selected .frame').clientHeight"));
  await press('Enter');
  await see('.detail .play.selected');
  await press('Escape');
  await says('.artist .card.selected .caption', 'Anitra on the Roof');
  await press('Up', 'Up', 'Up', 'Up');
  assert.equal(await text(song), 'The Death of Åse');
  await press('Enter');
  await says('.listening .record .heading', 'The Death of Åse');
  await press('Escape');
  await see('.song-line.selected.playing .glyph.playing');
  await wait(playing);
  await run('tv.move(3000); tv.end()');
  await says('.song-line.playing .type-label', "Anitra's Dance");
  assert.equal(await count('.song-line.playing'), 1);
  assert.equal(await text(song), 'The Death of Åse');

  // The heart stays as it is when the server does not take it.
  await press('Up', 'Up', 'Right', 'Right', 'Right', 'Right');
  await see('.actions .selected .favoriteBorder');
  await press('Enter');
  await see('.actions .selected .favorite');
  await wait(() => server.requests.some(path => path.startsWith('/UserFavoriteItems/') && library.items.get(path.split('/')[2])?.Name === 'Edvard Grieg'));
  const asked = new Promise(resolve => onHeart = resolve);
  await press('Enter');
  (await asked)(403);
  await see('.actions .selected .favorite');
  await says('.recording-notice', "Your account isn't allowed to do that");
  console.log('Passed an artist with songs, albums, videos and the heart');
}

/** What a list has in its middle when the server did not give it. */
async function tryAgain() {
  await says('.empty .button.selected', 'Try again');
  await see('.empty .glyph.error');
  refused = null;
  await press('Enter');
}

async function checkSongs() {
  await press('Left', 'Enter');
  await see('.songs .song-line.selected');
  assert.equal(await text('.songs-name'), 'Edvard Grieg');
  assert.equal(await text('.songs .count'), '4 songs');
  assert.deepEqual(await run("[...document.querySelectorAll('.songs .tools .button')].map(button => button.innerText)"), ['Play', 'Shuffle', 'Instant mix', 'Sort: Album', 'Filter']);
  await press('Down', 'Left', 'Right', 'Right', 'Right', 'Enter');
  await says('.drawer .selected .option-label', 'Album');
  await press('Down', 'Enter');
  await says('.songs .tools .selected', 'Sort: Title');
  await wait(() => String(server.queries.slice(-1)).includes('sortBy=Name'));
  await press('Enter', 'Up', 'Enter');
  await says('.songs .tools .selected', 'Sort: Album');
  await press('Enter', 'Enter');
  await wait(async () => (await songs())[0] === 'In the Hall of the Mountain King');
  await press('Right', 'Enter');
  await says('.drawer .selected .option-label', 'Favourites');
  await press('Enter', 'Enter', 'Escape', 'Escape');
  await says('.songs .empty .type-heading', 'Nothing matches');
  assert.equal(await text('.songs .empty .button'), 'Clear filters');
  refused = '/Items';
  await press('Down', 'Enter');
  await tryAgain();
  await see('.songs .song-line.selected');
  await hold('Enter');
  await see('.item-menu .selected');
  const links = [];
  for (let name; (name = await text('.item-menu .selected')) !== links[links.length - 1]; await press('Down')) links.push(name);
  assert.ok(links.includes('Go to the album') && !links.includes('Go to Edvard Grieg'), 'These are the songs of that artist: ' + links);
  for (let i = 0; i < links.length && await text('.item-menu .selected') !== 'Add to favourites'; i++) await press('Up');
  await press('Enter');
  await see('.song-line.selected .song-heart .favorite');
  await press('Enter');
  await says('.listening .record .heading', 'In the Hall of the Mountain King');
  await press('Escape');

  // What was marked meanwhile is asked for once more, and waits for whoever has opened the page of a song.
  holdBack(({ path }) => path === '/Items');
  await press('Escape');
  await see('.artist .actions .selected');
  await wait(() => held.length > 0);
  await press('Down', 'Enter');
  await says('.listening .record .heading', 'Morning Mood');
  library.change([...library.items.values()].find(item => item.Name === 'The Death of Åse'), person, { IsFavorite: true });
  await letGo();
  for (let i = 0; i < 20; i++) await run('new Promise(requestAnimationFrame)');
  assert.equal(await count('.listening'), 1);
  await press('Escape');
  await see('.artist .song-heart .favorite');
  await says(song, 'Morning Mood');
  await press('Escape');
  await see('.library .grid .card.selected');
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  console.log('Passed all songs of an artist, in another order and narrowed down');
}

/** How many whole songs are in sight above and below the highlight. */
const around = () => run(`(() => {
  const area = document.querySelector('.song-lines').getBoundingClientRect(), at = document.querySelector('.song-line.selected').getBoundingClientRect();
  const all = [...document.querySelectorAll('.song-line')].map(line => line.getBoundingClientRect()).filter(line => line.top >= area.top && line.bottom <= area.bottom);
  return [all.filter(line => line.top < at.top).length, all.filter(line => line.top > at.top).length];
})()`);

async function checkLongList() {
  await press('Up', 'Right', 'Right', 'Enter');
  await see('.grid .card.selected');
  await hold('Enter');
  await see('.item-menu .selected');
  await goTo('Go to Johann Sebastian Bach');
  await press('Enter');
  await see('.artist .actions .selected');
  await press('Right', 'Right', 'Right', 'Enter');
  // They come in the order that somebody chose for the songs of another one.
  await says(song, 'Piece 1500');
  await press('ChannelDown');
  await wait(`!!document.querySelector('${song}') && document.querySelector('${song}').innerText !== 'Piece 1500'`);
  await press('ChannelUp');
  await says(song, 'Piece 1500');
  await press(...Array(20).fill('Down'));
  const [above, below] = await around();
  assert.ok(above > 3 && Math.abs(above - below) < 2, `The highlight stays in the middle, with ${above} above it and ${below} below`);

  // By the end of it the first songs are gone, and Play gets them back.
  await keyEvent('Down', 'keyDown');
  for (let i = 0; i < 90; i++) await keyEvent('Down', 'keyDown', true);
  await keyEvent('Down', 'keyUp');
  await says(song, 'Aria');
  await advance(200);
  await press('Left');
  await says('.songs .tools .selected', 'Play');
  await press('Enter');
  await says('.listening .record .heading', 'Piece 1500');
  await press('Escape', 'Escape', 'Escape', 'Escape', 'Escape');
  await see('.home .card.selected');
  console.log('Passed a long list of songs, by the page and to its end');
}

/** Goes to the end of the row, and says how much wider than high the cards of the page with all of it are. */
async function showAll() {
  await press(...Array(20).fill('Right'));
  await says('.card.selected', 'Show all');
  await press('Enter');
  await see('.library.alone .grid .card.selected');
  const shape = await run("(({ clientWidth, clientHeight }) => clientWidth / clientHeight)(document.querySelector('.selected .frame'))");
  await press('Escape');
  await says('.favorites .card.selected', 'Show all');
  return shape;
}

async function checkFinding() {
  const encores = Array.from({ length: 20 }, (_, i) => {
    const encore = { ...library.items.get(clipId(3)), Id: clipId(100 + i), Name: 'Encore ' + i, SortName: 'encore ' + i };
    library.items.set(encore.Id, encore);
    return encore.Id;
  });
  const photos = Array.from({ length: 30 }, (_, i) => photoId(5 + i));
  for (const id of [photoId(2), ...photos, folders.lake, clipId(3), ...encores]) library.change(library.items.get(id), person, { IsFavorite: true });
  await press('Up', 'Right', 'Right', 'Right', 'Right', 'Enter');
  await see('.favorites .card.selected');
  assert.equal(await under('Music videos'), 'Aria on the Quay');
  assert.ok(await showAll() > 1.5);
  assert.equal(await under('Photo albums'), 'By the Lake');
  assert.equal(await under('Photos'), 'Photo 002');
  await press('Enter');
  await shows(photoId(2));
  await press('Escape');
  await see('.favorites .card.selected');
  assert.equal(await showAll(), 1);
  await press('Escape', 'Escape');
  await see('.home .card.selected');

  await press('Up', 'Left', 'Enter');
  await see('.search .selected');
  await press('Enter');
  await advance(2000);
  await see('.search.ready .card');
  await press(...Array(6).fill('Right'));
  assert.equal(await under('Photo albums'), 'By the Lake');
  await press('Enter');
  await see('.photos.alone .photo-tile.selected');
  await press('Escape');
  await see('.search .card.selected');
  console.log('Passed photos, albums and music videos among the favourites and in the search');
}

try {
  await see('.address input.selected');
  await type(server.origin);
  await press('Enter', 'Enter');
  await wait("document.body.innerText.includes('Someone else')");
  await press('Enter');
  await see('input[type=password]');
  await type('films');
  await press('Enter', 'Enter');
  await see('.home .card.selected, .home .navigation .selected');
  await checkHome();
  await checkList();
  await checkFolder();
  await checkNothingToPlay();
  await checkPhoto();
  await checkButtons();
  await checkShow();
  await checkRound();
  await checkTrouble();
  await checkClips();
  await checkArtist();
  await checkSongs();
  await checkLongList();
  await checkFinding();
  assert.deepEqual(page.problems, []);
} catch (error) {
  console.error(await run('document.body.innerText.slice(0, 650)'), page.problems, page.logged.slice(-4), server.requests.slice(-8));
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/failure.png');
  throw error;
} finally {
  await page.close();
  server.close();
}
