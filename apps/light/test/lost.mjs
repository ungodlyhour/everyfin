// What stands there instead of a list that the server did not give.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

let refused = () => false;
const it = await serveSimple(process.env.LIGHT_BUILD, { on: false, reply: ({ path, send }) => refused(path) && (send(500), true) });
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex']) });
const { all, press, rest, run, see, text, wait } = handsOn(page);

const everything = () => true;
const nothing = () => false;

/** Goes on with one key until the remote is on that. */
async function goTo(key, selector, name) {
  const lit = async () => await text(`${selector}.selected, ${selector} .selected`) ?? '';
  for (let i = 0; i < 15 && !(await lit()).startsWith(name); i++) {
    await press(key);
    await rest(150);
  }
  assert.ok((await lit()).startsWith(name), `${name} is not there, but ${await lit()}`);
}

/** With the remote on the button, pressed once in vain and once more when the server is there. */
async function tryAgain(place, arrived) {
  const lit = `${place} .empty .button.selected`;
  await see(lit);
  assert.deepEqual(await all(`${place} .empty > *`), ['', 'Something went wrong', 'Try again']);
  await see(`${place} .empty .glyph.error`);
  if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/lost${place}.png`);
  await press('Enter');
  await rest(300);
  await see(lit);
  refused = nothing;
  await press('Enter');
  await wait(async () => (await text(`${place} .selected`) ?? '').startsWith(arrived));
  assert.ok(!(await text(place)).includes('Something went wrong'));
  console.log(`Passed trying again in ${place}`);
}

async function open(name) {
  for (let i = 0; i < 6 && !await run("!!document.querySelector('.home')"); i++) {
    await press('Escape');
    await rest(500);
  }
  await see('.home .card.selected');
  await press('Up');
  await goTo('Right', '.navigation', name);
}

try {
  await see('.home .card.selected');
  await rest(1000);
  refused = everything;
  await press('Up');
  await goTo('Right', '.navigation', 'Films');
  await press('Down');
  await goTo('Down', '.empty', 'Try again');
  await tryAgain('.library', 'Big Buck Bunny');
  await press('Up', 'Right', 'Enter');
  await see('.drawer .selected');
  refused = everything;
  await goTo('Down', '.drawer', 'Genre');
  await press('Enter');
  await tryAgain('.drawer', 'Action');
  await press('Escape', 'Escape');
  await see('.library .tools .selected');
  await press('Up');
  await goTo('Right', '.sub-bar', 'Suggestions');
  refused = everything;
  await press('Enter');
  await tryAgain('.shelves', 'Spring');

  refused = nothing;
  await open('Live TV');
  await see('.live-cell');
  for (let i = 0; i < 4 && !await text('.live-cell.selected'); i++) await press('Down');
  await see('.live-cell.selected');
  await press('Up', 'Right', 'Enter');
  await see('.drawer .selected');
  refused = path => path === '/LiveTv/Channels';
  await goTo('Down', '.drawer', 'Favourites');
  await press('Enter');
  await tryAgain('.live-tv', 'All channels');
  await press('Enter');
  await see('.live-cell.selected');
  await press('Up', 'Up');
  await goTo('Right', '.sub-bar', 'Recordings');
  refused = everything;
  await goTo('Down', '.empty', 'Try again');
  await press('Up');
  assert.equal(await text('.sub-bar .selected'), 'Recordings');
  await press('Down');
  await tryAgain('.live-section', '');
  await see('.live-section .card.selected');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/lost-problem.png`);
  throw error;
} finally {
  await page.close();
  it.server.close();
}
