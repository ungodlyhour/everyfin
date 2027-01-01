// The six places keep quiet about requests. What everything else leads to has them, wherever somebody was before.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { asks, row } from './requests_walk.mjs';
import { SeerrServer } from './seerr_server.mjs';
import { serveSimple } from './simple_server.mjs';

const seerr = new SeerrServer({ permissions: asks });
const it = await serveSimple(process.env.LIGHT_BUILD, {
  features: seerr.about().features,
  reply(request) {
    request.server.library.items.get(it.titles('Animals with Plans').Id).ProviderIds = { Tmdb: '501' };
    return seerr.reply(request);
  },
});
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex', 'Sam']) });
const { see, gone, press, run, wait, text, all, rest } = handsOn(page);
const isLit = words => wait(async () => ((await text('.selected')) ?? '').startsWith(words));

/** Goes on with [key] until that is lit. */
async function goTo(words, key) {
  for (let i = 0; i < 15 && !((await text('.selected')) ?? '').startsWith(words); i++) {
    await press(key);
    await rest(100);
  }
  await isLit(words);
}

async function checkSettings() {
  await press(0);
  await see('.large-card');
  await press(...Array(14).fill('Right'), 'Enter');
  await see('.setting-name.selected');
  await goTo('Requests', 'Down');
  await wait(async () => ((await text('.setting-text')) ?? '').includes('Set up by your server'));
  await press('Right');
  await goTo('Open Discover', 'Down');
  await press('Enter');
  await see('.large-list .large-card');
  await press('Escape');
  await see('.six .selected');
}

async function checkCollection() {
  await press(0);
  await see('.large-card');
  await goTo('Collections', 'Right');
  await press('Enter');
  await wait(async () => (await all('.large-card')).some(card => card.startsWith('Animals with Plans')));
  await press('Down');
  await isLit('Animals with Plans');
  await press('Enter');
  await see('.hero .button.selected');
  await press('Down');
  await wait(row('Not in your library'));
  await press('Escape', 'Escape');
  await see('.six .selected');
}

try {
  await see('.six-place.selected');
  // Only from the second start on is it known at once whose first page this is.
  await rest(1000);
  seerr.asked.length = 0;
  await page.send('Page.reload');
  await see('.six-place.selected');
  await rest(1500);
  assert.deepEqual(seerr.asked, [], 'The six places ask for none of it');
  await checkSettings();
  await checkCollection();
  await press(0);
  await see('.large-card');
  await press(...Array(14).fill('Right'), 'Left', 'Enter');
  await see('.search.alone .card');
  await rest(1500);
  const names = await all('.row-title');
  assert.ok(names.length && !names.some(name => /^(Your requests|Suggestions for you)/.test(name)), String(names));
  await press('Down', 'Down', 'Down', 'Left', 'Enter');
  await see('.search.ready');
  await press(...Array(6).fill('Right'));
  await see('.card.selected');
  while (!(await text('.row.active .row-title')).startsWith('Not in')) await press('Down');
  await wait(`${row('Not in your library')}?.querySelector('.sign')`);
  const name = await text('.row.active .card.selected .caption');
  await press('Enter');
  await wait(async () => (await text('.hero .heading')) === name);
  await press('Escape');
  await see('.search.alone');
  await press('Escape', 'Escape');
  await see('.six .selected');
  await gone('.toasts > *');
  console.log('The six places keep quiet about requests, and everything else has what the library lacks');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/simple-requests-problem.png');
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close?.();
  it.server.close?.();
}
