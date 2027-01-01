// What the server refuses is explained in the words of the client, wherever somebody asks for it.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

const START = "This account can't be used right now. Its hours may be over.";
const LOAD = "This server doesn't allow that";
const ACT = "Your account isn't allowed to do that";
const PLAY = "Your account isn't allowed to play this";
const GONE = 'This programme is no longer in the guide';

/** What the server refuses for now, by its method and address. */
let refused = null;
let status = 403;
const it = await serveSimple(process.env.LIGHT_BUILD, {
  on: false,
  reply({ path, search, method, send }) {
    if (!refused?.test(`${method} ${path}${search}`)) return false;
    send(status);
    return true;
  },
});
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex', 'Sam']) });
const { see, gone, press, down, up, rest, run, wait, text, says } = handsOn(page);
const lit = () => text('.selected');
const isSelected = selector => run(`!!document.querySelector('${selector}.selected, ${selector} .selected')`);

/** Goes on in one direction until what has [name] is highlighted. */
async function find(key, name) {
  for (let i = 0; i < 30; i++) {
    if (name.test(await lit() ?? '')) return;
    await press(key);
    await rest(60);
  }
  throw new Error(`${name} is not there, but ${await lit()}`);
}
async function goTo(name) {
  for (let i = 0; i < 20 && !await isSelected('.navigation'); i++) await press('Up');
  const places = await run("Array.from(document.querySelectorAll('.navigation .button'), one => one.textContent)");
  const steps = places.indexOf(name) - places.findIndex(one => one === 'Home');
  await find('Left', /Home/);
  await press(...Array(Math.abs(steps)).fill(steps < 0 ? 'Left' : 'Right'), 'Enter');
}
async function menu() {
  await down('Enter');
  await see('.item-menu .selected, .live-options .selected');
  await up('Enter');
}
const toast = words => wait(async () => (await text('.recording-notice')) === words);

async function checkStart() {
  refused = /^GET \/UserViews/;
  await run('location.reload()');
  await see('.failure .heading');
  assert.equal(await text('.failure .heading'), START);
  refused = null;
  await press('Enter');
  await see('.home .card.selected');
}

/** A page that cannot be read says so, and what cannot be changed stays as it is with the reason over it. */
async function checkTitles() {
  await goTo('Films');
  await see('.library .grid .card.selected');
  const film = await lit();
  refused = /^(POST|DELETE) \/User(Favorite|Played)Items\//;
  await menu();
  await find('Down', /favourites$/);
  await press('Enter');
  await wait(async () => (await text('.item-menu')).includes(ACT));
  await press('Escape');
  await gone('.item-menu');

  refused = /^GET \/Items\/[^/?]+(\?|$)/;
  await press('Enter');
  await see('.failure .heading');
  assert.equal(await text('.failure .heading'), LOAD);
  refused = null;
  await press('Enter');
  await see('.detail .actions .selected');

  refused = /^(POST|DELETE) \/User(Favorite|Played)Items\//;
  for (const name of ['Watched', 'Favourite']) {
    await find('Right', new RegExp(name));
    await press('Enter');
    await toast(ACT);
    assert.equal(await lit(), name, 'The page stays as it is');
    await gone('.recording-notice');
  }
  await press('Escape');
  await see('.library .grid .card.selected');
  assert.equal(await lit(), film);

  refused = /^GET \/Items\?.*sortBy=Random/i;
  await press('Up');
  await find('Right', /Surprise me/);
  await press('Enter');
  await says(ACT);
  refused = null;
}

async function checkLive() {
  await goTo('Live TV');
  await see('.guide .live-cell.selected');
  await wait("Array.from(document.querySelectorAll('.live-cell')).every(cell => cell.textContent !== '…')");
  status = 404;
  refused = /^GET \/LiveTv\/Programs\/[^/?]+/;
  await menu();
  await find('Down', /Details/);
  await press('Enter');
  await see('.programme .empty .button.selected');
  assert.equal(await text('.programme .empty .type-heading'), GONE);
  await press('Escape');
  await see('.guide .live-cell.selected');

  status = 403;
  refused = /^(POST|DELETE) \/UserFavoriteItems\//;
  await press('Escape');
  await see('.channels .live-row.selected');
  await menu();
  await find('Down', /favourites$/);
  await press('Enter');
  await wait(async () => (await text('.live-notice')) === ACT);
  refused = null;
}

try {
  await see('.home .card.selected');
  await checkStart();
  await checkTitles();
  await checkLive();
  assert.deepEqual(page.problems, []);
  console.log('Whatever the server refuses has the words that the client has for it');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/refusals-problem.png');
  console.error(await run('document.body.innerText.slice(0, 600)'), page.problems, page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
