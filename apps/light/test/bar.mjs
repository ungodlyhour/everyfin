// The bar above the pages: the places that somebody has, the time, and the people.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { clock, handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

const it = await serveSimple(process.env.LIGHT_BUILD, { on: false });
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: clock + it.signIn(['Alex', 'Sam']) });
const { see, press, run, wait, text } = handsOn(page);
const lit = () => text('.selected');

/** The server says what time it is, so its clock goes along. */
const { now } = Date;
let ahead = 0;
Date.now = () => now() + ahead;

/** Goes along the bar to the place with this name. */
async function goTo(name) {
  const steps = await run(`(() => {
    const places = Array.from(document.querySelectorAll('.navigation .button'), one => one.textContent);
    return places.indexOf('${name}') - places.indexOf(document.querySelector('.navigation .selected').textContent);
  })()`);
  await press(...Array(Math.abs(steps)).fill(steps < 0 ? 'Left' : 'Right'));
}

/** The time changes when the minute does, and is right as soon as somebody comes back. */
async function checkClock() {
  const minutes = "document.querySelector('.clock').innerText.split(':').reduce((hours, rest) => 60 * hours + +rest)";
  const passed = (before, after) => (after - before + 24 * 60) % (24 * 60);
  ahead = 117000 - now() % 60000;
  await run(`sleep(${ahead})`);
  await goTo('Favourites');
  await press('Enter');
  await see('.favorites .clock');
  const before = await run(minutes);
  await wait(async () => passed(before, await run(minutes)) === 1, 4000);

  const gone = passed(...await run(`(() => {
    const show = isVisible => { Object.defineProperty(document, 'hidden', { configurable: true, value: !isVisible }); document.dispatchEvent(new Event('visibilitychange')); };
    const before = ${minutes};
    show(false);
    sleep(5 * 3600000);
    show(true);
    return [before, ${minutes}];
  })()`));
  assert.ok(gone === 300 || gone === 301, 'The bar says that ' + gone + ' minutes have gone');
}

try {
  await see('.home .card.selected');
  await press('Up');
  assert.equal(await lit(), 'Home');
  await checkClock();
  assert.deepEqual(page.problems, []);
  console.log('The bar has the time as it is');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/bar-problem.png');
  console.error(await run('document.body.innerText.slice(0, 600)'), page.problems, page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
