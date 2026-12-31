// The six places when something is missing or in the way: the server, the plugin, whoever sits there.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serveSimple } from './simple_server.mjs';
import { handsOn } from './hands.mjs';

const REQUEST = '0123456789abcdef0123456789abcdef';
const PIN = [1, 2, 3, 4];

/** No library, or no answer about them. */
let views = null;
const it = await serveSimple(process.env.LIGHT_BUILD, {
  reply({ path, json, send }) {
    if (path !== '/UserViews' || !views) return false;
    views === 'away' ? send(503) : json({ Items: [], TotalRecordCount: 0 });
    return true;
  },
});
let answer;
it.hold = new Promise(done => { answer = done; });

/** Whatever takes minutes waits until [skip] says that they are over. While the TV is asleep nothing happens. */
const clock = `(() => {
  let ahead = 0;
  const long = new Map(), now = performance.now.bind(performance), date = Date.now, set = setTimeout, clear = clearTimeout;
  const again = setInterval, end = clearInterval;
  performance.now = () => now() + ahead;
  Date.now = () => date() + ahead;
  window.setTimeout = (work, time, ...more) => {
    const timer = set(work, time, ...more);
    if (time >= 60000) long.set(timer, { work, at: performance.now() + time });
    return timer;
  };
  window.clearTimeout = timer => { long.delete(timer); clear(timer); };
  window.setInterval = (work, time, ...more) => {
    const timer = again(work, time, ...more);
    if (time >= 60000) long.set(timer, { work, at: performance.now() + time, every: time });
    return timer;
  };
  window.clearInterval = timer => { long.delete(timer); end(timer); };
  window.sleep = time => { ahead += time; };
  window.skip = time => {
    ahead += time;
    for (const [timer, one] of [...long]) if (one.at <= performance.now() && long.has(timer)) {
      one.every ? one.at = performance.now() + one.every : clearTimeout(timer);
      one.work();
    }
  };
})();`;
const early = clock + it.signIn(['Alex', 'Sam'], {}, { pins: { Sam: PIN.join('') }, device: { screensaver: 'clock', screensaver_minutes: '5' } });
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early });
const { see, gone, press, run, wait, text, all, rest } = handsOn(page);
const names = () => all('.six-name');
const lit = () => text('.six .selected');
const show = isVisible => run(`Object.defineProperty(document, 'hidden', { configurable: true, value: ${!isVisible} }); document.dispatchEvent(new Event('visibilitychange'))`);
const place = (selector, side) => run(`document.querySelector('${selector}').getBoundingClientRect().${side}`);
const claims = () => it.asked.filter(({ who }) => who === 'ready').length;

async function checkLoading() {
  await see('.simple .fins');
  await press('Enter', 'Right', 3);
  await rest(600);
  assert.equal(await run("getComputedStyle(document.querySelector('.fins')).visibility"), 'visible', 'The fins come once it takes a while');
  it.hold = null;
  answer();
  await see('.six-place.selected');
  await gone('.fins');
  assert.match(await lit(), /^1/, 'What was pressed before there was anything does nothing');
}

/** Whoever wakes the screen has not seen yet what is on it. */
async function checkScreensaver() {
  for (const key of ['Enter', 4]) {
    await run('skip(5 * 60000)');
    await see('.saver .moving');
    await press(key);
    await gone('.saver');
    await rest(200);
    await see('.six-place.selected');
  }
  await run('skip(5 * 60000)');
  await see('.saver');
  it.pageOf(it.server.people[0].Id).places[1] = null;
  it.pageOf(it.server.people[0].Id).rev++;
  it.tell('simple');
  await wait(async () => (await names())[1] === 'Choose something');
  await see('.saver');
  await press('Right');
  assert.match(await lit(), /^1/);
}

/** The time is the largest thing at the top, so it is right as soon as somebody looks. */
async function checkClock() {
  const passed = await run(`(() => {
    const show = isVisible => { Object.defineProperty(document, 'hidden', { configurable: true, value: !isVisible }); document.dispatchEvent(new Event('visibilitychange')); };
    const minutes = () => document.querySelector('.type-hour').innerText.split(':').reduce((hours, rest) => 60 * hours + +rest);
    const before = minutes();
    show(false);
    sleep(5 * 3600000);
    show(true);
    return (minutes() - before + 24 * 60) % (24 * 60);
  })()`);
  assert.ok(passed === 300 || passed === 301, 'The page says that ' + passed + ' minutes have gone');
}

/** The highlight stays where it is while the app goes on asking for the server. */
async function checkFailure() {
  const reads = () => it.asked.filter(({ what, who }) => !what && who === it.server.people[0].Id).length;
  it.isAway = true;
  // An answer that is still on its way would be kept again before the page has gone.
  const source = "localStorage.removeItem(Object.keys(localStorage).find(key => key.endsWith('/simple')))";
  const { identifier } = await page.send('Page.addScriptToEvaluateOnNewDocument', { source });
  await page.send('Page.reload');
  await see('.large-failure .selected');
  await page.send('Page.removeScriptToEvaluateOnNewDocument', { identifier });
  await press('Right', 'Right');
  assert.equal(await text('.large-failure .selected'), 'Switch person');
  await rest(600);
  const before = reads();
  await run('skip(61000)');
  await wait(() => reads() > before);
  await rest(300);
  assert.equal(await text('.large-failure .selected'), 'Switch person');
  it.isAway = false;
  await press('Left', 'Left', 'Enter');
  await see('.six-place.selected');
}

async function checkEverything() {
  await press(0);
  await see('.large-card');
  const top = await place('.large-button.quiet', 'top');
  await press('Escape');
  await see('.six');
  views = 'away';
  await press(0);
  await see('.large-area .button');
  assert.equal(await text('.large-button.selected'), 'Search');
  assert.equal(await place('.large-button.quiet', 'top'), top, 'Nothing moves for want of a library');
  views = 'none';
  await press('Down', 'Enter');
  await gone('.large-area .button');
  assert.deepEqual(await all('.large-button'), ['Search', '']);
  await see('.large-button.selected');
  assert.equal(await text('.large-button.selected'), 'Search');
  views = null;
  await press('Escape');
  await see('.six');
}

/** Without the plugin there is the ordinary first page, once nobody is in the middle of something. */
async function checkPlugin() {
  await press(0);
  await see('.large-card');
  it.isOffered = false;
  it.tell('simple-switch');
  await see('.home .card');
  await press('Escape');
  await page.send('Page.reload');
  await see('.home .card');
  await gone('.six');
  it.isOffered = true;
  await show(false);
  await show(true);
  await see('.six-place.selected');
}

/** Nothing starts for somebody else, and nobody gets past a PIN. */
async function checkPin() {
  const before = claims();
  await press('Up', 'Enter');
  await see('.who');
  it.wish = it.titles('Charge').Id;
  it.tell('simple-ready', REQUEST);
  await rest(400);
  assert.equal(claims(), before, 'It is not clear who will be there');
  await press('Enter');
  await see('.pin');
  it.tell('simple-ready', REQUEST);
  await rest(400);
  await press(1, 1, 1, 1);
  await see('.pin .wrong');
  assert.equal(claims(), before);
  await press('Escape');
  await see('.six');
  assert.match(await lit(), /^Good/);
  await press('Enter');
  await see('.who');
  await press('Enter');
  await see('.pin');
  await press(...PIN);
  await wait(async () => /, Sam$/.test(await text('.six-greeting')));
  await see('.six-place.selected');
  await show(false);
  await run('skip(9 * 3600000)');
  await show(true);
  await see('.people .locked.selected');
  it.tell('simple-ready', REQUEST);
  await rest(400);
  assert.equal(claims(), before);
  await press('Enter');
  await see('.pin');
  await press(...PIN);
  await see('.six-place.selected');
}

try {
  await checkLoading();
  await checkScreensaver();
  await checkClock();
  await checkFailure();
  await checkEverything();
  await checkPlugin();
  await checkPin();
  console.log('The six places cope with a server, a plugin and a person that are not there');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/simple_states-problem.png');
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
