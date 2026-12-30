import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';

const server = await serve(process.env.LIGHT_BUILD);
const address = process.env.LIGHT_PAGE || server.origin;
const browser = await openBrowser(process.env.BROWSER, address);
let page = browser;
const run = code => page.run(code);
const keys = { Enter: 13, Escape: 27, Left: 37, Up: 38, Right: 39, Down: 40 };
async function press(...names) {
  for (const name of names) {
    const key = keys[name] >= 37 ? 'Arrow' + name : name;
    for (const type of ['keyDown', 'keyUp']) {
      await page.send('Input.dispatchKeyEvent', { type, key, code: key, windowsVirtualKeyCode: keys[name] });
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
    if (await run(expression)) return;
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
  await see('.address input.selected');
  await shot('address');
  await type(server.origin + '/silent');
  await press('Enter', 'Enter');
  await wait("document.body.innerText.includes('Nothing answered')");
  await press('Up');
  await run('document.activeElement.select()');
  await type(server.origin);
  await press('Enter', 'Enter');
  await see('.sign-in .button.selected');
  await shot('sign-in');
  await press('Down');
  await type('Alex');
  await press('Enter');
  await type('wrong');
  await press('Enter', 'Enter');
  await wait("document.body.innerText.includes(\"don't match\")");
  await see('input[type=password].selected');
  await type('films');
  await press('Enter', 'Enter');
  await see('.home .card.selected');
  await wait("document.querySelector('.selected img').naturalWidth > 0");
  await shot('home');
  assert.match(await selected(), /Spring/);
  assert.ok(server.requests.includes('/UserViews'));
  assert.ok(!server.requests.some(path => path.startsWith('/LiveTv/')));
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
  await press('Down');
  assert.match(await selected(), /Caminandes/);
  await press('Enter');
  await see('.detail .play.selected');
  await shot('series');
  await press('Down', 'Enter');
  await see('.detail .card.selected');
  assert.match(await selected(), /Gran Dillama/);
  await press('Right');
  const episode = await selected();
  await press('Enter');
  await see('.detail .play.selected');
  assert.match(await run("document.querySelector('.heading').innerText"), /Llamigos/);
  await shot('episode');
  await press('Escape');
  assert.equal(await selected(), episode);
  await press('Escape', 'Escape');
  assert.match(await selected(), /Caminandes/);
  await press('Up', 'Up', 'Up', 'Left', 'Enter');
  await see('.people');
  await press('Right', 'Enter');
  await see('.address');
  await press('Enter', 'Enter');
  await see('.sign-in');
  await press('Enter');
  await see('.quick');
  await wait("document.body.innerText.includes('123456')");
  assert.ok(await run("document.querySelector('.qr').offsetWidth === document.querySelector('.qr').offsetHeight"));
  await shot('code');
  server.approved = true;
  await see('.home');
  assert.equal(await run("document.querySelector('.bar .button').textContent"), 'Sam');
  assert.deepEqual(page.problems, []);
  page = await browser.openTab(address);
  await see('.people');
  await shot('people');
  await press('Left', 'Enter');
  await see('.home');
  await press('Up', 'Right', 'Enter');
  await see('.settings');
  assert.match(await run('document.body.innerText'), /Alex/);
  await press('Enter');
  await see('.people');
  await press('Enter');
  await see('.home');
  assert.equal(await run("document.querySelector('.bar .button').textContent"), 'Sam');
  assert.ok(server.requests.includes('/Sessions/Logout'));
  await press('Up', 'Enter', 'Enter');
  await see('.home .card.selected');
  await press('Down');
  await run("window.firstCover = document.querySelector('.card.selected img')");
  assert.ok(await run("firstCover && firstCover.hasAttribute('src')"));
  await press(...Array(11).fill('Right'));
  assert.ok(await run("!firstCover.isConnected && !firstCover.hasAttribute('src')"));
  assert.equal(await run("document.querySelectorAll('.card.selected').length"), 1);
  assert.ok(await run("document.querySelector('.card.selected').closest('.row').querySelectorAll('.card').length <= 11"));
  assert.ok(await run("document.querySelector('.card.selected').getBoundingClientRect().right <= innerWidth"));
  assert.deepEqual(page.problems, []);
  assert.deepEqual(server.reports, []);
  console.log('Passed sign-in, home, titles, people and settings');
} catch (error) {
  console.error(await run('document.body.innerText.slice(0,900)'), page.logged.slice(-5), page.problems, server.requests.slice(-12));
  await shot('failure');
  throw error;
} finally {
  await browser.close();
  server.close();
}
