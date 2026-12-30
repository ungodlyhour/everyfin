// Run like pages.mjs. With WATCH_MEASURE set, use a trial build and its own hands.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';
import { television, watchAnswers, watchLibrary } from './watch_tv.mjs';
import { checkSwitch, checkRows, checkOrder } from './interruptions.mjs';
import { checkPlaylist } from './places.mjs';
import { recordingFixture, checkRecording } from './recording.mjs';

const measuring = !!process.env.WATCH_MEASURE;

const requests = [];
const answer = watchAnswers(requests);
const until = new Date(Date.now() + 86400000).toISOString();
let recording;
let account;
const server = await serve(process.env.LIGHT_BUILD, measuring ? 8231 : 0, {
  prepare(recorded) {
    watchLibrary(recorded);
    if (!measuring) recording = recordingFixture(recorded);
    account = 'everyfin-light:' + recorded.server.Id + '/' + recorded.people[0].Id;
  },
  reply(data) {
    if (!measuring && data.path === '/everyfin/api/about') {
      data.json({ plugin: '1', features: { debug: { v: [1], on: requests.length > 0, until, remainingMs: 86400000, period: 'one' } } });
      return true;
    }
    if (data.path === '/everyfin/api/debug/1/batch') {
      data.json({ state: 'ok' });
      return true;
    }
    return recording?.(data) || answer(data);
  },
});
const page = await openBrowser(process.env.BROWSER, server.origin, {
  early: '(' + television + ')(' + measuring + ',' + JSON.stringify(account) + ')',
  more: ['--disable-dev-shm-usage', '--enable-precise-memory-info', '--disable-background-networking'],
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
async function more(label) {
  await press('Down');
  for (let i = 0; i < 8 && !await run("!!document.querySelector('.options .more.selected')"); i++) await press('Right');
  await press('Enter');
  for (let i = 0; i < 16; i++) {
    if ((await text('.drawer .selected .option-label')) === label) return press('Enter');
    await press('Down');
  }
  assert.fail('Missing ' + label);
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
    if (typeof condition === 'function' ? condition() : await run(condition)) return;
    if (page.problems.length) throw Error(page.problems.join('\n'));
    await run('new Promise(requestAnimationFrame)');
  } while (Date.now() < end);
  throw Error('Not seen: ' + condition);
}
const see = selector => wait(`!!document.querySelector('${selector}')`);
const text = selector => run(`document.querySelector('${selector}').innerText`);
const shot = async name => {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/' + name + '.png');
};
async function advance(ms) {
  const end = await run('performance.now()') + ms;
  for (let i = 0; i < 1000; i++) if (!await run(`advance(${end})`)) return;
  throw Error('The clock did not stop');
}

async function checkHome() {
  await wait("document.querySelector('.selected img') && document.querySelector('.selected img').naturalWidth > 0");
  assert.equal(await text('.spotlight .heading'), 'Spring');
  await advance(299);
  assert.equal(await run("!!document.querySelector('.backdrop img')"), false);
  await advance(1);
  await see('.backdrop img');
  await run("window.behind = document.querySelector('.backdrop img')");
  await press('Right', 'Right', 'Left', 'Left', 'Up');
  await see('.navigation .selected.current');
  await press('Right');
  await advance(299);
  await see('.home .navigation');
  await advance(1);
  await see('.library .navigation .selected');
  assert.ok(await run("!behind.isConnected && !behind.hasAttribute('src')"));
  await press('Left');
  await advance(300);
  await see('.home .navigation .selected');
  await press('Down');
  await see('.home .card.selected');
  await run("window.underMenu = document.querySelector('.card.selected')");
  await keyEvent('Enter', 'keyDown');
  await advance(499);
  await see('.home .card.selected');
  await advance(1);
  await keyEvent('Enter', 'keyUp');
  await see('.item-menu .button.selected');
  assert.ok(await run('underMenu.isConnected'));
  await press('Escape');
  assert.ok(await run("underMenu === document.querySelector('.card.selected')"));
  await see('.home .card.selected');
  assert.equal(await text('.spotlight .heading'), 'Spring');
  const lists = () => server.requests.filter(path => path === '/UserViews').length;
  const initial = lists();
  await advance(29999 - await run('performance.now()'));
  await press('Right');
  await advance(131);
  assert.notEqual(await text('.spotlight .heading'), 'Spring');
  assert.equal(lists(), initial, 'The search index waits while somebody moves through Home');
  await press('Left');
  await advance(5000);
  await wait(() => lists() > initial);
  assert.equal(await text('.spotlight .heading'), 'Spring');
  console.log('Passed delayed library previews, releasing the backdrop and holding OK');
}

async function checkFilm() {
  await press('Enter');
  await see('.detail .play.selected');
  await run('tv.offset = 1');
  await press('Enter');
  await wait("tv.state === 'playing'");
  await run('tv.offset = 0; tv.move(18000)');
  await advance(3000);
  await press('Up');
  await see('.has-bar');
  assert.match(await text('.transport'), /Spring/);
  assert.match(await text('.transport'), /Ends at \d\d:\d\d/);
  assert.equal(await text('.place'), '0:18');
  assert.equal(await text('.length'), '-1:59:42');
  await advance(4100);
  assert.equal(await run("!!document.querySelector('.has-bar')"), false);
  await press('ChannelUp', 'ChannelDown');
  assert.equal(await run('tv.time'), 18000);
  assert.equal(await run("!!document.querySelector('.has-bar')"), false);
  await press('MediaFastForward');
  assert.equal(await text('.place'), '0:25');
  await press('MediaRewind');
  assert.equal(await text('.place'), '0:20');
  await press('Escape');
  const before = await run('tv.times.length');
  await press('Right', 'Right', 'MediaFastForward', 'MediaRewind', 'Left');
  assert.equal(await text('.place'), '0:29');
  await see('.tile:not([hidden])');
  await shot('mark');
  assert.equal(await run('tv.times.length'), before);
  await advance(450);
  assert.equal(await run('tv.times.length'), before + 1);
  assert.equal(await run('tv.time'), 29000);
  await press('Left', 'Escape');
  await advance(500);
  assert.equal(await run('tv.time'), 29000);
  await press(...Array(9).fill('Right'), 'Enter');
  await run('tv.move(93000)');
  await advance(500);
  await see('.offer:not([hidden])');
  assert.equal(await text('.offer'), 'Skip intro');
  await advance(8100);
  assert.ok(await run("document.querySelector('.offer').hidden"));
  await press('Up');
  await see('.offer:not([hidden])');
  await press('Enter');
  assert.equal(await run('tv.time'), 110000);
  await run('tv.move(111000)');
  await advance(500);
  await run('tv.move(120000)');
  await advance(500);
  await press('Enter');
  assert.equal(await run('tv.state'), 'paused');
  const asked = () => server.requests.filter(path => path === '/everyfin/api/about').length;
  const beforePause = asked();
  await advance(60500);
  assert.equal(asked(), beforePause);
  assert.ok(!server.requests.includes('/everyfin/api/debug/1/batch'));
  const reports = server.requests.length;
  let release;
  server.holdProgress = new Promise(resolve => { release = resolve; });
  await press('Enter');
  assert.equal(await run('tv.time'), 117000);
  await run('tv.move(118000)');
  await advance(500);
  await wait(() => server.requests.slice(reports).includes('/Sessions/Playing/Progress'));
  await run("window.dispatchEvent(new Event('pagehide'))");
  await wait("tv.state === 'none'");
  const stops = () => server.requests.slice(reports).filter(path => path === '/Sessions/Playing/Stopped');
  await wait(() => stops().length > 0 && server.stop === 1180000000);
  release();
  await run("visible(false); window.dispatchEvent(new Event('pageshow'))");
  assert.equal(await run('tv.state'), 'none');
  await run('tv.offset = -1; visible(true)');
  await wait("tv.state === 'ready' || tv.state === 'paused'");
  await see('.has-bar .paused');
  await wait(() => server.requests.includes('/everyfin/api/debug/1/batch'));
  assert.equal(asked(), beforePause + 1);
  assert.ok(!await run("document.body.innerText.includes('Sharing debug information')"));
  assert.equal(await run('tv.time'), 117999);
  assert.equal(stops().length, 1);
  await run('tv.offset = 0');
  await press('Enter');
  await wait("tv.state === 'playing'");
  await see('.options .more');
  // Only the button has side padding. A second inset on the heart moves More out of place.
  const heart = ".options .glyph.favoriteBorder, .options .glyph.favorite";
  assert.equal(await run(`parseFloat(getComputedStyle(document.querySelector('${heart}')).paddingLeft)`), 0);
  const favorite = await run("document.querySelector('.options .favoriteBorder, .options .favorite').title");
  await press('Down');
  for (let i = 0; i < 7 && !await run("!!document.querySelector('.options .selected.favoriteBorder, .options .selected.favorite')"); i++) {
    await press('Right');
  }
  await press('Enter');
  await wait(`document.querySelector('.options .selected').title !== ${JSON.stringify(favorite)}`);
  await press('Enter');
  await wait(`document.querySelector('.options .selected').title === ${JSON.stringify(favorite)}`);
  await press('Escape');
  await press('Down', 'Enter', 'Down', 'Enter');
  assert.equal(await run('tv.audio'), 2);
  await more('Picture size');
  await press('Down', 'Enter');
  assert.deepEqual(await run('tv.frames.slice(-1)[0]'), [0, 0, 1920, 1080]);
  await more('Playback information');
  await see('.watch-info');
  assert.match(await text('.watch-info'), /original file/);
  await more('Playback information');
  await press('Down', 'Right', 'Enter', 'Down', 'Enter');
  await wait("document.querySelector('.lower').textContent === 'Across\\nthe river'");
  assert.equal(await run("getComputedStyle(document.querySelector('.captions')).fontSize"), '40px');
  assert.equal(await run("getComputedStyle(document.querySelector('.captions')).color"), 'rgb(255, 228, 92)');
  assert.ok(await run(`document.querySelector('.lower').getBoundingClientRect().top >=
    document.querySelector('.captions').getBoundingClientRect().top - 1`), 'Top subtitles must stay inside the picture');
  await more('Subtitle timing and style');
  await press('Enter', 'Left');
  assert.match(await text('.drawer .selected'), /earlier/i);
  await press('Right', 'Enter');
  await shot('controls');
  await run("window.words = document.querySelector('.lower span')");
  await press('Down', 'Right', 'Enter');
  await press(...Array(10).fill('Down'));
  assert.ok(await run("words === document.querySelector('.lower span')"));
  await shot('tracks');
  assert.match(await text('.drawer .selected'), /Dialogue 11/);
  assert.ok(await run("document.querySelector('.drawer .selected').getBoundingClientRect().bottom < innerHeight"));
  await press('MediaPause', 'Escape', 'Escape');
  assert.equal(await run('tv.state'), 'paused');
  await press(...Array(19).fill('Left'), 'Enter');
  await wait("document.querySelector('.lower').textContent === 'In the valley'");
  assert.match(await text('.upper'), /Above\s+the hills/);
  await advance(9000);
  assert.equal(await text('.lower'), 'In the valley');
  await press('Right', 'Enter');
  assert.equal(await text('.lower'), 'Across\nthe river');
  await press('Down', 'Right', 'Enter', 'Up', 'Enter');
  assert.equal(await text('.lower'), '');
  await keyEvent('Right', 'keyDown');
  for (let i = 0; i < 9; i++) {
    await keyEvent('Right', 'keyDown', true);
    await advance(180);
  }
  assert.match(await text('.aim'), /›/);
  await keyEvent('Right', 'keyUp');
  assert.ok(await run('tv.time < 32000'));
  await press('Enter');
  assert.ok(await run('tv.time > 60000'));
  await press('Down', 'Right', 'Enter', ...Array(13).fill('Down'), 'Enter');
  await wait("tv.opens.some(url => url.includes('.m3u8'))");
  const request = requests.at(-1);
  assert.equal(request.SubtitleStreamIndex, 15);
  assert.ok(request.DeviceProfile.SubtitleProfiles.some(s => s.Format === 'pgssub' && s.Method === 'Encode'));
  await advance(500);
  const converting = server.requests.length;
  await run("window.dispatchEvent(new Event('pagehide'))");
  await wait(() => server.requests.slice(converting).includes('/Videos/ActiveEncodings'));
  await run("window.dispatchEvent(new Event('pageshow'))");
  await press('Escape');
  await see('.detail .play.selected');
  assert.equal(await text('.recording-notice'), 'Sharing debug information');
  console.log('Passed controls, winding, intro, long pause, return, tracks and timed subtitles');
}

async function checkClose() {
  await press('Enter');
  await wait("tv.state === 'playing'");
  await run('tv.hold = true');
  await press('Right', 'Enter');
  await wait('!!tv.reply');
  await press('Escape');
  await see('.detail .play.selected');
  const before = await run('tv.opens.length');
  await press('Enter');
  await see('.watch');
  assert.equal(await run('tv.opens.length'), before);
  await press('Down');
  assert.equal(await run("!!document.querySelector('.options .selected')"), false);
  await run('tv.hold = false; tv.reply()');
  await wait(`tv.opens.length === ${before + 1} && tv.state === 'playing'`);
  await see('.has-bar');
  await run('tv.move(tv.time + 100)');
  await advance(12500);
  await wait(`tv.opens.length === ${before + 2}`);
  await advance(12500);
  await wait("document.body.innerText.includes('Try again')");
  assert.match(await text('.watch-message'), /Spring didn't start playing/);
  await press('Enter');
  await wait("tv.state === 'playing'");
  await press('MediaStop');
  await see('.detail .play.selected');
  assert.deepEqual(await run('tv.invalid'), []);
  assert.equal(await run('tv.opens.length'), await run('tv.closes'));
  console.log('Passed leaving during a jump, a frozen start and Try again');
}

async function checkEpisodes() {
  await press('Escape', 'Down', 'Down', 'Down', 'Down', 'Enter');
  await see('.detail .season');
  assert.match(await text('.detail .play.selected'), /S1 E2/);
  await press('Down', 'Enter');
  await see('.detail .card.selected');
  assert.match(await text('.card.selected'), /Gran Dillama/);
  await press('Enter');
  await see('.detail .play.selected');
  let release;
  server.holdItem = new Promise(resolve => { release = resolve; });
  await press('Enter');
  await wait(() => server.waitingForItem);
  await press('Down');
  assert.equal(await run("!!document.querySelector('.options .selected')"), false);
  await run('visible(false); visible(true)');
  release();
  await see('.has-bar .paused');
  await press('Enter');
  await wait("tv.state === 'playing'");
  await press('Down', 'Enter', 'Down', 'Enter');
  assert.equal(await run('tv.audio'), 2);
  await press('Down', 'Right', 'Enter', 'Down', 'Enter');
  await wait("document.querySelector('.lower').textContent.length > 0");
  await press('ChannelUp');
  assert.equal(await run('tv.state'), 'playing');
  assert.match(await text('.watch-title'), /Gran Dillama/);
  await press('Down', 'Enter');
  await see('.drawer .selected');
  await run('tv.end()');
  await wait("document.body.innerText.includes('Llamigos')");
  assert.equal(await run("!!document.querySelector('.drawer .selected')"), false);
  await press('MediaPause');
  await advance(9000);
  assert.equal(await run('tv.state'), 'none');
  await press('MediaTrackNext');
  await wait("tv.state === 'playing'");
  await wait("document.querySelector('.lower').textContent.length > 0");
  assert.ok(server.requests.some(p => p.includes('/Subtitles/30/')));
  assert.ok(requests.some(request => request.AudioStreamIndex === 22));
  await press('Up');
  assert.match(await text('.watch-title'), /Llamigos/);
  await press('Down', 'Enter', 'Up', 'Enter');
  await wait("tv.state === 'playing' && tv.audio === 1");
  await run('tv.move(24000)');
  await advance(500);
  await press('Escape');
  await see('.detail .following.selected');
  assert.match(await text('.following.selected'), /Resume/);
  await press('MediaPlay');
  await wait("tv.state === 'playing'");
  await press('Up');
  assert.match(await text('.watch-title'), /Llamigos/);
  assert.equal(await run('tv.time'), 21000, 'resume the following episode with one step back');
  await press('Escape');
  await see('.detail .following.selected');
  await press('Escape');
  await see('.detail .card.selected');
  assert.match(await text('.card.selected'), /Llamigos/);
  console.log('Passed next episode and remembered subtitles with different stream numbers');
}

try {
  await see('.address input.selected');
  if (measuring) await page.send('Emulation.setCPUThrottlingRate', { rate: 8 });
  await type(server.origin);
  await press('Enter', 'Enter');
  await see('.sign-in .button.selected');
  await press('Down');
  await type('Alex');
  await press('Enter');
  await type('films');
  await press('Enter', 'Enter');
  await see('.home .card.selected');
  if (measuring) {
    const samples = [];
    const end = Date.now() + 220000;
    while (!server.reports.some(r => r.step === 'end') && Date.now() < end) {
      if (process.env.WATCH_MEMORY && server.reports.length) {
        const stat = readFileSync('/sys/fs/cgroup/memory.stat', 'utf8');
        const used = name => Number(new RegExp('^' + name + ' (\\d+)', 'm').exec(stat)[1]);
        samples.push({ at: await run('performance.now()'), bytes: used('anon') + used('shmem') });
      }
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    const report = server.reports.find(r => r.step === 'watch');
    assert.ok(report && !report.stopped, JSON.stringify(report));
    assert.deepEqual(report.errors, []);
    assert.equal(report.words, true);
    assert.equal(report.arrows.hits, 10);
    assert.equal(report.jumps.length, 10);
    assert.ok(report.jumps.every(jump => jump.ms > 0));
    assert.equal(await run('tv.times.length'), 11); // Resume and ten separate jumps.
    assert.equal(server.requests.filter(p => p.includes('/Trickplay/')).length, 1);
    if (samples.length) {
      const before = samples.filter(s => s.at <= report.film.at).at(-1);
      const peak = Math.max(...samples.filter(s => s.at > report.film.at && s.at <= report.withControls.at).map(s => s.bytes));
      console.log(JSON.stringify({ before, peak, extraMiB: (peak - before.bytes) / 1048576 }));
    }
  } else {
    await checkHome();
    const controls = {run, press, see, text, server, wait, advance};
    await checkRows(controls);
    await checkOrder(controls);
    await checkFilm();
    await checkClose();
    await checkEpisodes();
    await press('Escape', 'Escape');
    await see('.home .card.selected');
    await checkPlaylist({ run, press, wait, see, advance, text, keyEvent, server });
    await checkRecording({ run, press, wait, see, advance, text, server, keyEvent, shot });
    await checkSwitch(controls);
  }
  assert.deepEqual(page.problems, []);
} catch (error) {
  console.error(await run('document.body.innerText.slice(0,650)'), await run('[tv.state,tv.time,tv.times,tv.invalid,tv.opens.length]'), page.problems, page.logged.slice(-4), server.requests.slice(-8));
  await shot('failure');
  throw error;
} finally {
  await page.close();
  server.close();
}
