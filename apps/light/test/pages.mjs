import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';
import { checkLive } from './live.mjs';
import { enter } from './typing.mjs';

// The other TV has hidden the clock. This TV should read it, then send the newer choice back.
const debug = [];
let report;
const until = new Date(Date.now() + 86400000).toISOString();
let followed = { clock_shown: ['off', 42] };
const server = await serve(process.env.LIGHT_BUILD, 0, {
  reply({ path, search, body, json, send }) {
    if (path === '/everyfin/api/about') {
      json({ plugin: '1', features: { debug: { v: [1], on: !debug.some(batch => batch.off), until, remainingMs: 86400000, period: 'one' } } });
      return true;
    }
    if (path === '/everyfin/api/debug/1/batch') {
      debug.push(body);
      json({ state: 'ok' });
      return true;
    }
    if (path === '/ClientLog/Document') {
      report = body;
      json({ FileName: 'upload_everyfin.log' });
      return true;
    }
    if (path === '/QuickConnect/Authorize') {
      json(new URLSearchParams(search).get('code') === '123456');
      return true;
    }
    if (!path.endsWith('/DisplayPreferences/settings')) return;
    assert.equal(new URLSearchParams(search).get('client'), 'everyfin');
    if (body) {
      followed = JSON.parse(body.CustomPrefs.settings);
      send(204);
    } else json({ Id: 'settings', CustomPrefs: { settings: JSON.stringify(followed) } });
    return true;
  },
});
const address = process.env.LIGHT_PAGE || server.origin;
const browser = await openBrowser(process.env.BROWSER, address);
let page = browser;
const run = code => page.run(code);
const keys = { Backspace: 8, PageUp: 33, PageDown: 34, Home: 36, MediaPlayPause: 10252, '.': 190, Enter: 13, Escape: 27, Left: 37, Up: 38, Right: 39, Down: 40 };
for (let i = 0; i <= 9; i++) keys[i] = 48 + i;
async function press(...names) {
  for (const name of names) {
    const key = keys[name] >= 37 && keys[name] <= 40 ? 'Arrow' + name : name;
    const code = name === '.' ? 'Period' : /^\d$/.test(name) ? 'Digit' + name : key;
    for (const type of ['keyDown', 'keyUp']) {
      await page.send('Input.dispatchKeyEvent', { type, key, code, windowsVirtualKeyCode: keys[name] });
    }
  }
}
async function type(value) {
  for (const key of value) {
    await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key, text: key });
    await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key });
  }
}
const selected = () => run("document.querySelector('.selected').textContent");
async function wait(expression) {
  const end = Date.now() + 14000;
  do {
    if (typeof expression === 'function' ? expression() : await run(expression)) return;
    if (page.problems.length) throw new Error(page.problems.join('\n'));
    await run('new Promise(requestAnimationFrame)');
  } while (Date.now() < end);
  throw new Error('Not seen: ' + expression);
}
const see = selector => wait(`document.querySelector('${selector}') !== null`);
const shot = async name => {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/' + name + '.png');
};

try {
  const hands = { press, type, see };
  await see('.address .selected');
  await shot('address');
  await press('Enter');
  await enter(hands, server.origin + '/silent');
  await wait("document.body.innerText.includes('Nothing answered')");
  await press('Enter');
  await see('.typing');
  await shot('typing');
  for (let i = 0; i < '/silent'.length; i++) await press('Backspace');
  await enter(hands, '');
  await see('.sign-in .avatar');
  await shot('sign-in');
  await press('Enter');
  await enter(hands, 'wrong');
  await wait("document.body.innerText.includes(\"don't match\")");
  await press('Enter');
  let finishOnNow;
  server.holdOnNow = new Promise(resolve => { finishOnNow = resolve; });
  let finishViews;
  server.holdViews = new Promise(resolve => { finishViews = resolve; });
  await enter(hands, 'films');
  try {
    await wait(() => server.requests.includes('/UserViews') && server.requests.some(path => path.startsWith('/DisplayPreferences/')));
    assert.ok(!server.requests.includes('/DisplayPreferences/settings'), 'Home gets the first requests for its rows');
  } finally {
    finishViews();
  }
  try {
    await wait(() => server.requests.includes('/LiveTv/Programs/Recommended'));
    await see('.home .card.selected');
    await wait("document.querySelector('.selected img').naturalWidth > 0");
    assert.ok(!server.requests.some(path => path.startsWith('/LiveTv/Recordings') || path.startsWith('/Playlists/')));
    assert.ok(!server.queries.some(q => q.get('isFavorite') === 'true' || q.get('filters')?.includes('IsFavorite')));
    await run("window.firstTitle = document.querySelector('.home .selected'); window.firstCover = firstTitle.querySelector('img')");
    await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13 });
    await see('.item-menu .selected');
    await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key: 'Enter', code: 'Enter', windowsVirtualKeyCode: 13 });
  } finally {
    finishOnNow();
  }
  await wait("Array.from(document.querySelectorAll('.home .row-title')).some(title => title.textContent === 'On now')");
  await see('.item-menu .selected');
  await press('Escape');
  await wait(() => server.requests.includes('/DisplayPreferences/settings'));
  await wait(() => debug.length > 0);
  assert.match(debug[0].text, /^Everyfin /);
  assert.ok(!debug[0].text.includes(new URL(server.origin).hostname));
  await see('.recording-notice');
  assert.equal(await run("document.querySelector('.recording-notice').textContent"), 'Sharing debug information');
  assert.ok(server.requests.indexOf('/UserItems/Resume') < server.requests.indexOf('/DisplayPreferences/settings'));
  assert.ok(await run("firstTitle === document.querySelector('.home .selected')"), 'Late rows keep the first card in place');
  assert.ok(await run("firstCover === document.querySelector('.selected img')"), 'Late rows leave the first cover in place');
  console.log('Home opens before On now answers and keeps the menu and selected cover');
  const bright = () => run(`Array.from(document.querySelectorAll('.home .card .caption'))
    .every(label => getComputedStyle(label).color === getComputedStyle(
      document.querySelector(label.closest('.selected') ? '.row.active .row-title' : '.home .note')).color)`);
  assert.ok(await bright(), 'Only the highlighted card has a bright title');
  await press('Right');
  assert.ok(await bright(), 'The bright title moves with the highlight');
  await press('Left');
  await shot('home');
  assert.match(await selected(), /Spring/);
  assert.ok(server.requests.includes('/UserViews'));
  await checkLive({ live: server.live, reload: () => page.send('Page.reload'), run, press, wait, see, selected, shot });
  assert.equal(await run("document.querySelectorAll('.selected').length"), 1);
  await press('Right', 'Right');
  const film = await selected();
  await press('Enter');
  await see('.detail .play.selected');
  assert.match(await selected(), /Resume from/);
  await shot('film');
  if (await run('document.createElement("video").canPlayType(\'video/mp4; codecs="avc1.4D401F"\')')) {
    await press('Enter');
    await wait("document.querySelector('video') && document.querySelector('video').currentTime > 15");
    await press('Enter');
    await wait("document.querySelector('video').paused");
    await press('Escape');
    await see('.detail .play.selected');
    assert.ok(server.start > 140000000 && server.start < 150000000);
    assert.ok(server.stop > server.start);
    assert.equal(await run("document.querySelectorAll('video').length"), 0);
    console.log('Passed MP4 playback, resume, pause and reporting');
  }
  await press('Escape');
  assert.equal(await selected(), film);
  await press('Down', 'Right');
  const poster = await selected();
  await press('Up');
  assert.equal(await selected(), film);
  await press('Down');
  assert.equal(await selected(), poster);
  await press('Down', 'Down', 'Down');
  assert.match(await selected(), /Caminandes/);
  await press('Enter');
  await see('.detail .play.selected');
  await see('.detail .seasons .button');
  assert.match(await selected(), /S1 E2/);
  await shot('series');
  await press('Down', 'Enter');
  await see('.season .entry.selected');
  assert.match(await selected(), /Gran Dillama/);
  await press('Down');
  const episode = await selected();
  await press('Enter');
  await see('.detail .play.selected');
  assert.match(await run("document.querySelector('.copy').innerText"), /Llamigos/);
  await shot('episode');
  await press('Escape');
  assert.equal(await selected(), episode);
  await press('Escape', 'Escape');
  assert.match(await selected(), /Caminandes/);
  await press('Up', 'Up', 'Up', 'Up', 'Up', 'Left', 'Left', 'Enter');
  await see('.who .selected');
  await press(...Array(5).fill('Down'), 'Up', 'Enter');
  await see('.address');
  assert.equal(await run("document.querySelector('.navigation')"), null, 'It is about nobody yet');
  await press('Enter');
  await wait("document.body.innerText.includes('123 456')");
  await see('.sign-in .qr:not([hidden])');
  assert.ok(await run("document.querySelector('.qr').offsetWidth === document.querySelector('.qr').offsetHeight"));
  await shot('code');
  const asked = server.requests.length;
  server.live.denyAccess();
  server.approved = true;
  await see('.home');
  assert.equal(await run("document.querySelector('.bar .button').textContent"), 'Sam');
  assert.deepEqual(page.problems, []);
  assert.equal(await run("document.querySelector('.bar').innerText.includes('Live TV')"), false);
  assert.ok(!server.requests.slice(asked).includes('/LiveTv/Channels'));
  page = await browser.openTab(address);
  await see('.people');
  await shot('people');
  await press('Left', 'Enter');
  await see('.home');
  await press('Up', ...Array(10).fill('Right'), 'Enter');
  await see('.settings');
  assert.equal(await run("document.querySelectorAll('.setting-name').length"), 9);
  assert.equal(await selected(), 'Profile');
  const open = () => run("document.querySelector('.setting-name.open').textContent");
  const heading = () => run("document.querySelector('.setting-pane .type-title').textContent");
  const goes = async name => {
    if (!await run("!!document.querySelector('.setting-name.selected')")) await press('Escape');
    const names = await run("Array.from(document.querySelectorAll('.setting-name'), n => n.textContent)");
    const steps = names.indexOf(name) - names.indexOf(await selected());
    await press(...Array(Math.abs(steps)).fill(steps < 0 ? 'Up' : 'Down'), 'Enter');
    await see('.setting.selected');
    assert.equal(await open(), name);
  };
  await press('Down', 'Down');
  assert.equal(await open(), 'Profile', 'A page that is only passed must not open');
  await wait("document.querySelector('.setting-name.open').textContent === 'Display'");
  assert.equal(await selected(), 'Display', 'The remote stays on the names');
  assert.equal(await heading(), 'Display');
  await press('Right');
  const size = async (name, ...keys) => {
    assert.match(await selected(), /Text and picture size/);
    await press('Enter');
    await see('.drawer .chosen.selected');
    await press(...keys, 'Enter');
    await wait(() => followed.display_size?.[0] === name);
    assert.equal(await heading(), 'Display');
    return run(`(() => {
      const box = selector => document.querySelector(selector).getBoundingClientRect();
      const { width, height } = box('#screen');
      return { width, height, name: box('.setting-name').height, right: box('.setting-card').right };
    })()`);
  };
  const larger = await size('largest', 'Down', 'Down');
  assert.match(await selected(), /125%/);
  const usual = await size(null, 'Up', 'Up');
  assert.deepEqual([larger.width, larger.height], [1920, 1080], 'The page still fills the screen');
  assert.ok(Math.abs(larger.name / usual.name - 1.25) < .01, 'Everything on it is larger');
  assert.ok(larger.right < 1920, 'and nothing is beside it');
  const letters = () => run("getComputedStyle(document.querySelector('.setting-pane .type-title')).fontFamily");
  assert.match(await letters(), /figtree/);
  await press('Down', 'Enter');
  await see('.drawer .chosen.selected');
  await press('Down', 'Enter');
  await wait(() => followed.typeface?.[0] === 'readable');
  await wait("(document.querySelector('.setting.selected') || {}).textContent === 'TypefaceEasier to read'");
  assert.match(await letters(), /atkinson/);
  assert.ok(await run("document.fonts.check('600 1em atkinson')"), 'The page is measured with its own letters');
  await press('Enter');
  await see('.drawer .chosen.selected');
  await press('Up', 'Enter');
  await wait("(document.querySelector('.setting.selected') || {}).textContent === 'TypefaceOrdinary'");
  assert.match(await letters(), /figtree/);
  await press('Down', 'Down', 'Down');
  assert.match(await selected(), /Clock above/);
  assert.ok(await run("!document.querySelector('.setting.selected .flag').classList.contains('on')"));
  await press('Enter');
  await wait(() => followed.clock_shown[0] === null && followed.clock_shown[1] > 42);
  assert.ok(await run("document.querySelector('.setting.selected .flag').classList.contains('on')"));
  await press('Left');
  assert.equal(await selected(), 'Display');
  await press('Up', 'Enter');
  assert.match(await selected(), /Rows/);
  await press('Enter');
  await see('.alone .setting.selected');
  assert.equal(await heading(), 'Rows');
  await press('Escape');
  assert.match(await selected(), /Rows/);
  assert.equal(await open(), 'Home');
  await press(...Array(4).fill('Down'), 'Enter');
  await see('.drawer .chosen.selected');
  await press('Up', 'Enter');
  await wait(() => followed.next_up_days?.[0] === '180');
  assert.match(await run("document.querySelector('.setting.selected .option-chosen').textContent"), /180/);
  await goes('Playback');
  assert.match(await selected(), /Quality at home/);
  await press('Enter');
  await see('.drawer .chosen.selected');
  await press('Escape');
  await press(...Array(20).fill('Down'));
  assert.ok(await run(`(() => {
    const row = document.querySelector('.setting.selected').getBoundingClientRect();
    return row.bottom <= innerHeight && row.top > innerHeight / 2;
  })()`), 'The last row of a long page must be in sight');
  await goes('Subtitles');
  assert.match(await selected(), /Show subtitles/);
  assert.ok(await run("document.querySelector('.subtitle-example .lower').textContent.includes('look like')"));
  await press('Down', 'Enter');
  await wait("document.querySelector('.drawer') && document.querySelector('.drawer').innerText.includes('No preference')");
  await press('Escape');
  await goes('Music');
  assert.match(await selected(), /Quality of music/);
  await press('Down', 'Enter');
  await wait(() => followed.lyrics?.[0] === 'off');
  await goes('Screensaver');
  await press('Enter', 'Down', 'Enter', ...Array(6).fill('Down'));
  assert.match(await selected(), /Show it now/);
  await press('Enter');
  await see('.saver .moving');
  await press('Escape');
  assert.match(await selected(), /Show it now/);
  await goes('Server');
  await wait("document.querySelector('.setting-head').innerText.includes('Jellyfin')");
  assert.ok(!/_/.test(await run("document.querySelector('.setting-head').innerText")), 'A text is missing');
  await press('Down');
  assert.ok((await selected()).includes(new URL(server.origin).host));
  await goes('About Everyfin');
  assert.match(await run('document.body.innerText'), /Mozilla Public License/);
  assert.match(await selected(), /Sharing debug information with your server until.*Turn off on this device/);
  await press('Enter');
  await wait(() => debug.some(batch => batch.off));
  assert.ok(!await run("document.querySelector('.setting-pane').innerText.includes('Sharing debug information')"));
  assert.match(await selected(), /Send a report/);
  // As from a part of the app that nobody waits for.
  const words = await run('Object.values(localStorage).join()');
  const token = /"token":"([^"]+)"/.exec(words)[1];
  page.problems.length = 0;
  // An old browser does not say what went wrong in a script that has no address of its own.
  const broken = `setTimeout(() => { throw new TypeError('Broken at ${server.origin}/Items with ${token}'); }); Promise.reject(new Error('Given up'));`;
  await run(`document.head.appendChild(Object.assign(document.createElement('script'), { textContent: ${JSON.stringify(broken)} })); 0`);
  while (page.problems.length < 2) await run('new Promise(requestAnimationFrame)');
  page.problems.length = 0;
  await press('Enter');
  await see('.question .selected');
  assert.equal(await run("document.querySelector('.question-title').textContent"), 'The report is on your server');
  assert.match(await run('document.body.innerText'), /under Logs: upload_everyfin.log/);
  assert.match(report, /^Everyfin [\d.]+ on TV, software Mozilla/);
  assert.ok(report.includes('with Jellyfin') && !report.includes('films'), 'and it has no password');
  for (const words of ['Broken at ', 'Given up']) assert.match(report, new RegExp(`ERROR Unhandled error\\n.*${words}`));
  assert.ok(!report.includes(token), 'What opens the door stays here');
  await press('Escape', 'Down', 'Enter');
  await see('.alone .qr');
  assert.match(await run("document.querySelector('.qr').dataset.text"), /everyfin\.org\/privacy/);
  await press('Escape', 'Down', 'Enter');
  await see('.alone .setting.selected');
  const names = await run("Array.from(document.querySelectorAll('.setting .option-label'), name => name.textContent)");
  assert.deepEqual(names, ['Atkinson Hyperlegible Next', 'Dart', 'Figtree', 'Material Icons', 'web']);
  await press('Down', 'Down', 'Enter');
  await see('.licence');
  assert.match(await run("document.querySelector('.licence').textContent"), /Figtree Project Authors[\s\S]*SIL OPEN FONT LICENSE/);
  await press(...Array(20).fill('Down'));
  await wait("document.querySelector('.licence').getBoundingClientRect().bottom <= innerHeight + 1");
  await press('Escape');
  assert.equal(await selected(), 'Figtree');
  await press('Escape');
  assert.match(await selected(), /Licences/);
  assert.ok(await run("[...document.querySelectorAll('.setting-pane div')].every(p => p.scrollWidth <= p.clientWidth)"));
  await goes('Profile');
  assert.match(await run('document.body.innerText'), /Alex/);
  const reach = async name => {
    for (let i = 0; i < 9 && !(await selected()).startsWith(name); i++) await press('Down');
  };
  await reach('Sign in another device');
  await press('Enter');
  await see('.approval');
  await press(...'123456');
  await see('.question .selected');
  assert.match(await run('document.body.innerText'), /signing in as Alex/);
  await press('Enter');
  await see('.setting.selected');
  assert.match(await selected(), /Sign in another device/, 'Whoever comes back is where they were');
  await press(...Array(8).fill('Down'));
  assert.equal(await selected(), 'Sign out');
  await press('Enter');
  await see('.question .selected');
  assert.equal(await run("document.querySelector('.question-title').textContent"), 'Sign out Alex?');
  await press('Enter');
  await see('.people');
  await press('Enter');
  await see('.home');
  assert.equal(await run("document.querySelector('.bar .button').textContent"), 'Sam');
  assert.ok(server.requests.includes('/Sessions/Logout'));
  await press('Up', 'Left', 'Left', 'Enter', 'Escape');
  await see('.bar .button.selected');
  assert.equal(await selected(), 'Sam', 'The panel leads back to the face');
  await see('.home .row + .row .card img');
  await press('Down', 'Down');
  await run("window.firstCover = document.querySelector('.card.selected img')");
  assert.ok(await run("firstCover && firstCover.hasAttribute('src')"));
  await press(...Array(11).fill('Right'));
  assert.ok(await run("!firstCover.isConnected && !firstCover.hasAttribute('src')"));
  assert.equal(await run("document.querySelectorAll('.card.selected').length"), 1);
  assert.ok(await run("document.querySelector('.card.selected').closest('.row').querySelectorAll('.card').length <= 11"));
  assert.ok(await run("document.querySelector('.card.selected').getBoundingClientRect().right <= innerWidth"));
  assert.deepEqual(page.problems, []);
  assert.deepEqual(server.reports, []);
  await press('Up', 'Up', 'Left', 'Left', 'Enter', ...Array(5).fill('Down'), 'Enter');
  await see('.people .face-actions');
  await press('Down', 'Right', 'Enter');
  await see('.question .selected');
  await press('Right', 'Enter');
  await wait("!document.querySelector('.question') && !!document.querySelector('.people .face-actions .selected')");
  await press('Enter', 'Enter');
  await see('.address');
  assert.deepEqual(page.problems, []);
  console.log('Passed sign-in, home, titles, people and settings');
} catch (error) {
  console.error(await run('document.body.innerText.slice(0,900)'), page.logged.slice(-5), page.problems, server.requests.slice(-12));
  await shot('failure');
  throw error;
} finally {
  await browser.close();
  server.close();
}
