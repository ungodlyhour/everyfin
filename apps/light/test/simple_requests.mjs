// The six places keep quiet about requests. Their search still ends with what the library lacks.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { asks, row } from './requests_walk.mjs';
import { SeerrServer } from './seerr_server.mjs';
import { serveSimple } from './simple_server.mjs';

const seerr = new SeerrServer({ permissions: asks });
const it = await serveSimple(process.env.LIGHT_BUILD, { features: seerr.about().features, reply: request => seerr.reply(request) });
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex', 'Sam']) });
const { see, gone, press, run, wait, text, all, rest } = handsOn(page);

try {
  await see('.six-place.selected');
  // Only from the second start on is it known at once whose first page this is.
  await rest(1000);
  seerr.asked.length = 0;
  await page.send('Page.reload');
  await see('.six-place.selected');
  await rest(1500);
  assert.deepEqual(seerr.asked, [], 'The six places ask for none of it');
  await press(0);
  await see('.large-card');
  await press(...Array(14).fill('Right'), 'Left', 'Enter');
  await see('.search.bare .card');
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
  await see('.search.bare');
  await press('Escape', 'Escape');
  await see('.six .selected');
  await gone('.toasts > *');
  console.log('The six places keep quiet about requests, and their search has what the library lacks');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/simple-requests-problem.png');
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close?.();
  it.server.close?.();
}
