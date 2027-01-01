// What a page shows to whoever comes back to it later.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

const date = Date.now.bind(Date);
/** The sample guide is the same every day, and so is the hour of this test. */
let gone = new Date(date()).setHours(3, 11, 0, 0) - date();
Date.now = () => date() + gone;

/** The clock of the page can go ahead while none of its timers does, as on a TV that sleeps. */
const clock = `{ let ahead = ${gone};
  const now = performance.now.bind(performance), date = Date.now;
  performance.now = () => now() + ahead;
  Date.now = () => date() + ahead;
  window.sleep = time => { ahead += time; };
}`;

async function walk(what, steps, { on = true, reply } = {}) {
  const it = await serveSimple(process.env.LIGHT_BUILD, { on, reply });
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: clock + it.signIn(['Alex']) });
  const hands = handsOn(page);
  const show = isVisible => hands.run(`Object.defineProperty(document, 'hidden', { configurable: true, value: ${!isVisible} }); document.dispatchEvent(new Event('visibilitychange'))`);
  try {
    await steps({
      ...hands, it, page,
      async sleep(hours) {
        await show(false);
        gone += hours * 3600000;
        await hands.run(`sleep(${hours * 3600000})`);
        await show(true);
      },
    });
    console.log(what);
  } catch (error) {
    if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/later-problem.png`);
    throw Error(what, { cause: error });
  } finally {
    await page.close();
    it.server.close();
  }
}

/** What the server says to those who want a picture. */
let refusal = 503;
const pictures = [];

await Promise.all([
  walk('The guide begins with the present again for whoever comes back hours later', async ({ page, press, rest, run, see, sleep, text, wait }) => {
    await see('.home .card.selected');
    await wait(async () => (await text('.navigation')).includes('Live TV'));
    await press('Up');
    for (let i = 0; i < 9 && await text('.navigation .selected') !== 'Live TV'; i++) await press('Right');
    await press('Down');
    await see('.live-cell');
    for (let i = 0; i < 4 && !await run("!!document.querySelector('.live-cell.selected')"); i++) await press('Down');
    await see('.live-cell.selected');
    await rest(1500);
    await press('Down');
    await rest(1500);
    await sleep(3);
    await wait(async () => await text('.live-time') === '06:00');
    const isRight = () => run(`(() => {
      const lit = document.querySelectorAll('.selected');
      return lit.length === 1 && lit[0].matches('.on-air') && lit[0].innerText.startsWith(document.querySelector('.live-title').innerText);
    })()`);
    await wait(isRight);
    const name = await text('.selected');
    await press('Down');
    await wait(isRight);
    assert.notEqual(await text('.selected'), name);
    assert.deepEqual(page.problems, []);
  }, { on: false }),

  walk('The pictures of the six places come once the server is there', async ({ it, rest, run, see, wait }) => {
    const count = () => run("document.querySelectorAll('.six-frame img, .six-logo img').length");
    await see('.six-place.selected');
    await wait(() => pictures.length > 5);
    await rest(6000);
    assert.equal(await count(), 0);
    refusal = null;
    await wait(async () => await count() === 5);
    const asked = pictures.length;
    await rest(6000);
    assert.equal(pictures.length, asked, 'Nobody asks for one that is not there any more');
  }, {
    reply({ path, send, state }) {
      if (!path.includes('/Images/')) return false;
      pictures.push(path);
      const isBroken = path.includes(state.titles('Caminandes').Id);
      if (!refusal && !isBroken) return false;
      send(refusal ?? 404);
      return true;
    },
  }),
]);
