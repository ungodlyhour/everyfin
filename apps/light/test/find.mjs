import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';

const server = await serve(process.env.LIGHT_BUILD || 'apps/light/build/Everyfin');
const tv = readFileSync(new URL('player/fake_av_play.js', import.meta.url), 'utf8');
const browser = process.env.BROWSER || 'chromium';
const keys = { ok: 13, back: 27, left: 37, up: 38, right: 39, down: 40, pause: 10252 };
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
    if (await run(expression)) return;
    if (onTV) await run('advance(elapsed + 5000)');
    await run('new Promise(requestAnimationFrame)');
  } while (Date.now() < end);
  throw Error('Missing ' + expression);
}
const see = selector => wait(`!!document.querySelector('${selector}')`);
const includes = (selector, word) => wait(`document.querySelector('${selector}') && document.querySelector('${selector}').textContent.includes('${word}')`);
async function signIn() {
  await see('.address input.selected');
  await type(server.origin);
  await press('ok', 'ok');
  await see('.sign-in');
  await press('down');
  await type('Alex');
  await press('ok');
  await type('films');
  await press('ok', 'ok');
}
async function bar(name) {
  await see('.home .selected');
  for (let i = 0; i < 12 && !await run('!!document.querySelector(".bar .selected")'); i++) await press('up');
  const delta = await run(`(function(){
    const buttons = Array.from(document.querySelectorAll('.bar .button'));
    return buttons.findIndex(b => b.textContent === '${name}') - buttons.indexOf(document.querySelector('.selected'));
  })()`);
  await press(...repeat(Math.abs(delta), delta > 0 ? 'right' : 'left'));
  assert.equal(await text(), name);
  await press('ok');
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

  await bar('Films');
  await see('.grid .card.selected img');
  assert.equal(await text('.count'), '1 / 5000');
  await wait('document.querySelector(".grid .card.selected img").naturalWidth > 0');
  assert.ok(server.queries.some(q => q.get('startIndex') === '60'));
  await run('window.firstImage = document.querySelector(".grid .card.selected img")');
  await press(...repeat(30, 'down'), ...repeat(6, 'right'));
  await see('.grid .card.selected');
  assert.equal(await text('.count'), '217 / 5000');
  assert.ok(await run('!firstImage.isConnected && !firstImage.hasAttribute("src")'));
  assert.ok(await run('document.querySelectorAll(".grid .card").length <= 28'));
  await press('right', ...repeat(12, 'down'));
  assert.equal(await text(), 'M');
  await press('ok');
  await see('.grid .card.selected');
  assert.match(await text(), /^M/);
  await press('up');
  assert.match(await text(), /^L/);
  const place = await text();
  await press('ok');
  await see('.detail');
  await press('back');
  assert.equal(await text(), place);
  await press('back');
  await bar('Films');
  await see('.grid .card.selected');
  await press('up', 'right', 'ok');
  await see('.grid .card.selected');
  assert.ok(server.queries.some(q => q.get('sortBy')?.includes('DateCreated') && q.get('sortOrder') === 'Descending'));
  await press('up', 'right', 'ok');
  await see('.grid .card.selected');
  assert.ok(server.queries.some(q => q.get('filters') === 'IsUnplayed'));
  assert.doesNotMatch(await text('.count'), /5000/);
  await press('up', 'right', 'right', 'ok');
  await see('.keyboard .selected');
  const scoped = server.queries.length;
  await press(...spring);
  await see('.search.ready .card');
  const local = server.queries.slice(scoped).filter(q => q.get('searchTerm'));
  assert.ok(local.length && local.every(q => q.get('parentId') && q.get('searchTerm') === 'spri'));
  await press(...repeat(6, 'down'));
  assert.equal(await text(), 'Everywhere');
  const everywhere = server.queries.length;
  await press('ok');
  await see('.search.ready .card');
  assert.ok(server.queries.slice(everywhere).some(q => q.get('searchTerm') === 'spri' && !q.has('parentId')));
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
  assert.match(await text('.row'), /Films.*Spring/);
  const queries = server.queries.map(q => q.get('searchTerm')).filter(Boolean);
  assert.deepEqual([...new Set(queries)], ['spri']);
  await press('right', 'right', 'right', 'right', 'ok');
  await includes('.detail .heading', 'Spring');
  await press('back');
  await see('.search.ready .card.selected');
  await press('back');
  await bar('Search');
  await see('.keyboard');
  assert.match(await text('.keyboard'), /spri/);
  await press('7', '7', '7', '4');
  await includes('.field', 'spri');
  await includes('.row', 'Spring');
  await press('ok');
  await includes('.card.selected', 'Spring');
  await press('back');
  assert.match(await text('.field'), /777$/);
  await press('back', 'back', 'back', 'back');
  await see('.home');
  console.log('On-screen keyboard, settled results, history and predictive digits');

  server.expired = true;
  await page.send('Page.reload');
  await see('.people .selected');
  assert.match(await text(), /Sign in again/);
  server.expired = false;
  await press('ok');
  await see('.sign-in');
  assert.equal(await run('document.querySelector("input").value'), 'Alex');
  console.log('A revoked sign-in offers the same person a fresh sign-in');
}

async function play() {
  onTV = true;
  // The sample episode also uses a full-screen display rectangle.
  page = await openBrowser(browser, server.origin, { early: tv + "\nwebapis.avplay.setDisplayMethod = mode => check(/AUTO_ASPECT_RATIO|FULL_SCREEN/.test(mode));" });
  await signIn();
  await bar('Search');
  await see('.keyboard .selected');
  await press('2');
  assert.match(await text('.search .field'), /(?:^|\D)2$/);
  await press('back', 'back');
  await bar('Films');
  await see('.grid .card.selected img');
  await press('down', 'down', 'down');
  assert.equal(await run('!!document.querySelector(".grid .card.selected img")'), false);
  await see('.grid .card.selected img');
  await press('back');
  await bar('Music');
  await see('.grid .card.selected');
  await press('up', 'right', 'ok');
  await see('.grid .card.selected');
  assert.match(await text(), /Grieg/);
  await press('ok');
  await includes('.grid .card.selected', 'Peer Gynt');
  await press('back', 'up', 'right', 'ok');
  await includes('.grid .card.selected', 'Quiet Evening');
  await press('ok');
  await see('.song.selected');
  await press('back', 'up', 'left', 'left', 'ok');
  await includes('.grid .card.selected', 'Goldberg');
  await press('ok');
  await includes('.song.selected', 'Aria');
  await press('ok');
  await see('.music-strip.playing');
  await see('.sung');
  assert.match(await text('.sung'), /First/);
  assert.match(await run('result.files[0]'), /\/Audio\//);
  await press('right', 'ok');
  await wait('result.files.length === 2 && state === "PLAYING"');
  assert.notEqual(await text('.record .heading'), 'Aria');
  await press('right', 'ok');
  await see('.controls .selected.on');
  await press('ok', 'left', 'left', 'left', 'ok');
  await wait('state === "PLAYING" && result.files.length === 3');
  await includes('.record .heading', 'Aria');
  await press('back', 'back', 'back');
  await see('.home');
  await run('document.dispatchEvent(new Event("hide"))');
  await wait('state === "NONE"');
  await run('document.dispatchEvent(new Event("show"))');
  await wait('state === "PLAYING"');
  await press('pause');
  await wait('state === "PAUSED"');
  await run('elapsed += 300001; for (const timer of timers.values()) timer.due += 300001');
  await see('.black .place-0');
  await run('elapsed += 30001; for (const timer of timers.values()) timer.due += 30001');
  await see('.black .place-1');
  const before = await text();
  await press('left');
  assert.equal(await text(), before);
  assert.equal(await run('!!document.querySelector(".black")'), false);
  await press('up', 'ok');
  await see('.listening');
  await press('ok');
  await wait('state === "PLAYING"');
  await press('back');
  console.log('Artists, playlists, selected song, shuffle, lyrics, music on Home and wake-up');

  await press('down', 'down', 'down', 'ok');
  await includes('.following', 'Gran Dillama');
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
  await press('back');
  await see('.detail .play');
  assert.ok(server.stop >= 162000000, String(server.stop));
  await press('back');
  await includes('.card.selected', 'Gran Dillama');
  assert.ok(server.requests.filter(path => path.endsWith('/Episodes')).length > episodesBefore);
  await press('back');
  await includes('.following', 'Llamigos');
  await see('.detail .card.selected');
  await press('back');
  await includes('.home .card.selected', 'Caminandes');
  assert.ok(server.requests.filter(path => path === '/UserItems/Resume').length > homeBefore);
  await run('window.beforeRefresh = document.querySelector(".home")');
  finishHome();
  await wait('!beforeRefresh.isConnected');
  await includes('.home .card.selected', 'Caminandes');
  console.log('Video ends music and refreshes the season, series and Home in place');

  await bar('Alex');
  await press('right', 'ok');
  await see('.address');
  await press('ok', 'ok');
  await see('.sign-in');
  server.approved = true;
  await press('ok');
  await see('.home .card.selected');
  await press('ok');
  await see('.detail');
  await run('document.dispatchEvent(new Event("hide")); elapsed += 601000; document.dispatchEvent(new Event("show"))');
  await see('.people');
  assert.equal(await run('!!document.querySelector(".detail")'), false);
  await press('left', 'ok');
  await see('.home .card.selected');
  assert.equal(await text('.bar .button'), 'Alex');
  console.log('Coming back after ten minutes asks again in the middle of a page');

  for (const switchPerson of [true, false]) {
    await bar('Music');
    await see('.grid .card.selected');
    await press('ok');
    await see('.song.selected');
    await press('down', 'ok');
    await see('.music-strip.playing');
    await includes('.record .heading', 'Variation 1');
    await press('back', 'back', 'back');
    let release;
    server.holdStop = new Promise(resolve => { release = resolve; });
    await bar(switchPerson ? 'Alex' : 'Settings');
    if (switchPerson) await press('right');
    await press('ok');
    await wait('state === "NONE"');
    assert.equal(await run('!!document.querySelector(".loading")'), true);
    assert.equal(await run('!!document.querySelector(".music-strip")'), false);
    release();
    await see(switchPerson ? '.home .card.selected' : '.people');
    if (switchPerson) assert.equal(await text('.bar .button'), 'Sam');
  }
  assert.ok(server.requests.includes('/Sessions/Logout'));
  console.log('Changing person and signing out stop music and wait for its report');
}

try {
  for (const test of [find, play]) {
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
