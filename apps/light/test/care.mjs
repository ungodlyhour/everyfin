// Looking after the home page of somebody else, from Settings and from More on a title.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serveSimple } from './simple_server.mjs';
import { handsOn } from './hands.mjs';

const it = await serveSimple(process.env.LIGHT_BUILD, { on: false });
const [me, sam, robin, kim] = it.server.people;
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex']) });
const { see, gone, press, down, up, repeat, type, run, wait, text, all, says, rest } = handsOn(page);
const lit = () => text('.selected');
const isLit = words => wait(async () => (await lit() ?? '').trim().startsWith(words));
const asks = path => it.server.requests.filter(one => one === path).length;
const names = () => all('.care-name');
const changes = () => it.asked.filter(({ method, who }) => method === 'PUT' && who === sam.Id).map(({ body }) => body);
const show = isVisible => run(`Object.defineProperty(document, 'hidden', { configurable: true, value: ${!isVisible} }); document.dispatchEvent(new Event('visibilitychange'))`);
const GONE = 'You can no longer look after this home page.';

async function hold() {
  await down('Enter');
  await rest(700);
  await up('Enter');
}

async function openSettings() {
  await see('.home .card.selected');
  await press('Up', ...Array(12).fill('Right'), 'Enter');
  await see('.setting-name.selected');
  await press('Down');
  await isLit('Home');
  await press('Enter');
  await see('.setting.selected');
}

/** Somebody who looks after nobody sees nothing of it, and nothing was asked. */
async function checkNobody() {
  await openSettings();
  // The server can say so after the page has opened. The highlight stays where it was then.
  await wait(async () => (await all('.setting .option-label')).includes('Simple home page'));
  if (await text('.setting.selected .option-label') !== 'Simple home page') await press('Up');
  assert.equal(await text('.setting.selected .option-label'), 'Simple home page');
  assert.ok(!(await all('.setting .option-label')).includes('People I look after'));
  assert.ok(!it.asked.some(({ what }) => what === 'care'));
}

async function checkHelpers() {
  it.care.hasHelpers = true;
  it.helpers[me.Id] = [robin.Id, kim.Id];
  await show(false);
  await show(true);
  await wait(async () => (await all('.setting .option-label')).includes('Who looks after my home page'));
  await press('Down', 'Enter');
  await see('.question');
  assert.match(await text('.question'), /Who looks after my home page\s+Robin\s+Kim/);
  await press('Enter');
  await gone('.question');
}

/** With just one person their page opens straight away. */
async function checkPage() {
  it.care.looksAfter = true;
  it.helpers[sam.Id] = [me.Id];
  await show(false);
  await show(true);
  await wait(async () => (await all('.setting .option-label')).includes('People I look after'));
  await press('Up', 'Up', 'Down', 'Enter');
  await see('.care .care-place.selected');
  assert.equal(await text('.type-display'), "Sam's home page");
  assert.deepEqual(await names(), ['Carry on', 'Northlight', 'Harbour One', 'Wing It!', 'Caminandes', 'Family photos']);
  assert.ok(!(await all('.care-choice')).some(row => row.startsWith('Who looks after')), 'Only an administrator changes who helps');
  await press('Down', 'Right', 'Enter');
  await see('.drawer .selected');
  assert.equal(await text('.drawer .name'), 'Caminandes');
  await press('Down', 'Down', 'Enter');
  await wait(async () => (await names())[4] === 'Empty');
  await isLit('Empty');
  await press('Enter');
  await see('.drawer');
  assert.deepEqual(await all('.drawer .option-label'), ['Put something there', 'Carry on']);
  await press('Down', 'Enter');
  await wait(async () => (await names())[4] === 'Carry on');
  await press('Right', 'Right');
  await isLit('Subtitles');
  await press('Enter');
  await see('.drawer .chosen.selected');
  await press('Down', 'Down', 'Enter');
  await says('On, large');
  await press('Up', 'Enter');
  await gone('.care .flag.on');
  await press('Enter');
  await see('.care .flag.on');
  assert.deepEqual(changes().map(({ rev, ...change }) => change), [
    { number: 5, title: 'empty' }, { number: 5, title: 'carry' }, { subtitles: 'large' }, { on: false }, { on: true },
  ]);
}

/** Somebody else was faster, so their page comes first, with a button for the same change. */
async function checkRetry() {
  it.pageOf(sam.Id).rev++;
  await press('Enter');
  await says('Someone changed the page. Here it is now.');
  await see('.care .flag.on');
  await isLit('Simple home page');
  await press('Up', 'Up', 'Up');
  await isLit('Try again');
  await press('Enter');
  await gone('.care .flag.on');
  assert.ok(!(await text('.care')).includes('Try again'));
  await isLit('Put something there');
  await press('Down', 'Down');
  await isLit('Simple home page');
  await press('Enter');
  await see('.care .flag.on');
}

/** A title from one's own library, with a few words, while somebody else changes the page. */
async function checkPut() {
  await press('Up', 'Up');
  await isLit('Put something there');
  await press('Enter');
  await see('.drawer .selected');
  await press('Down', 'Enter');
  await see('.large-list .card.selected');
  await press('Right', 'Right', 'Enter');
  await see('.care-cover');
  assert.equal(await text('.care-title .type-title'), 'Coffee Run');
  await press(...Array(4).fill('Down'));
  await isLit("Put it on Sam's home page");
  await press('Enter');
  await says('Choose a place');
  await press('Up', 'Up');
  await isLit('Wing It!');
  await press('Enter');
  await says('Wing It! makes room for it.');
  assert.deepEqual((await names())[3], 'Coffee Run');
  await press('Down', 'Enter');
  await see('input.selected');
  await type('With tea');
  await press('Enter', 'Enter');
  await see('.care-cover');
  await isLit('With tea');
  await press('Down');
  it.pageOf(sam.Id).rev++;
  await press('Enter');
  await says('Someone changed the page. Here it is now.');
  assert.equal((await names())[3], 'Coffee Run', 'The choice is still there');
  await isLit("Put it on Sam's home page");
  await press('Enter');
  await says("On Sam's home page now.");
  await see('.care .type-display');
  await isLit('Put something there');
  await wait(async () => (await names())[3] === 'Coffee Run');
  assert.deepEqual(changes().slice(-1)[0].words, 'With tea');
}

/** Something starts on their TV, if that is there and they may see it. */
async function checkPlay() {
  await press('Down', 'Enter');
  await see('.drawer .selected');
  await press('Enter');
  await see('input.selected');
  await type('spring');
  await press('Enter', 'Enter');
  await see('.large-list .card.selected');
  assert.equal(await text('.pick-title'), 'spring');
  await hold();
  await says("On its way to Sam's TV.");
  assert.equal(it.asked.find(({ what }) => what === 'play').body.title, it.titles('Spring').Id);
  for (const [answer, words] of [['away', "Sam's TV is off or showing something else."], ['not_visible', 'Sam cannot see this film.']]) {
    it.answer = answer;
    await isLit('Start something');
    await press('Enter');
    await see('.drawer .selected');
    await press('Down', 'Enter');
    await see('.large-list .card.selected');
    await press('Enter');
    await says(words);
  }
}

async function checkAdministrator() {
  it.care.administrator = true;
  const asked = asks('/everyfin/api/about');
  await show(false);
  await show(true);
  await wait(() => asks('/everyfin/api/about') > asked);
  await rest(300);
  await press('Escape');
  await see('.settings .setting.selected');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await all('.drawer .option-label'), ['Sam', 'Robin', 'Kim']);
  await press('Enter');
  await see('.care .care-place.selected');
  await press('Down', 'Right', 'Right', 'Right', 'Down');
  await isLit('Who looks after this page');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await all('.drawer .chosen'), ['Alex']);
  await press('Down', 'Enter');
  await wait(async () => (await all('.drawer .chosen')).length === 2);
  assert.match(await text('.drawer .selected'), /^Robin/);
  await press('Escape');
  await wait(async () => /Alex, Robin/.test(await lit()));
  it.care.administrator = false;
}

/** Whoever is no longer wanted hears so with the next change, or when they look again. */
async function checkOver() {
  it.helpers[sam.Id] = [];
  await press('Up', 'Up', 'Enter');
  await says(GONE);
  await see('.settings .setting.selected');
  it.helpers[sam.Id] = [me.Id];
  it.care.looksAfter = true;
  await rest(300);
  await press('Enter');
  await see('.care .care-place.selected');
  it.helpers[sam.Id] = [];
  await show(false);
  await show(true);
  await says(GONE);
  await see('.settings .setting.selected');
  await press('Escape', 'Escape', 'Escape');
  await see('.home .card, .home .selected');
}

/** More on a film: one's own page and those of others. */
async function checkMore() {
  it.on = true;
  for (const person of [sam, robin, kim]) it.helpers[person.Id] = [me.Id];
  await show(false);
  await show(true);
  await see('.six .selected');
  await press(0);
  await see('.large-card');
  await press('Down', 'Right');
  await hold();
  await see('.item-menu .selected');
  assert.ok((await all('.item-menu .button')).some(label => /Put on somebody's home page/.test(label)));
  for (let i = 0; i < 9 && !(await lit()).startsWith('Put on'); i++) await press('Down');
  await press('Enter');
  await wait(async () => (await lit()) === 'My home page');
  assert.deepEqual(await all('.drawer .option-label'), ['My home page', 'Sam', 'Robin', 'Kim']);
  await down('Down');
  await repeat('Down');
  await repeat('Down');
  await up('Down');
  await isLit('Kim');
  await press(...Array(3).fill('Up'), 'Enter');
  await see('.care-cover');
  assert.ok(!(await text('.care')).includes('A few words'), 'Nobody writes to themselves');
  await press('Down', 'Right', 'Right', 'Enter', 'Down');
  await isLit('Put it on my home page');
  await press('Enter');
  await says('On my home page now.');
  await see('.large-list .large-card.selected');
  assert.match(await text('.large-card.selected'), /^Charge/);
  await press('Escape');
  await see('.six');
  await wait(async () => (await all('.six-name'))[5] === 'Charge');
  for (const person of [robin, kim]) it.helpers[person.Id] = [];
}

/** More on a channel in Live TV, for a helper whose own first page is the ordinary one. */
async function checkLiveTv() {
  it.on = false;
  it.care.looksAfter = true;
  await show(false);
  await show(true);
  await see('.home .card.selected');
  await wait(async () => (await text('.bar')).includes('Live TV'));
  await press('Up');
  for (let i = 0; i < 6 && (await lit()) !== 'Live TV'; i++) await press('Right');
  await press('Enter');
  await see('.guide .live-cell.selected');
  await press('Up', 'Up', 'Right', 'Right', 'Enter');
  await see('.channels .live-row.selected');
  await hold();
  await see('.item-menu .selected');
  assert.deepEqual(await all('.item-menu .option-label'), ['Watch', 'Add to favourites', "Put on somebody's home page", "What's coming up"]);
  await press('Down', 'Down', 'Enter');
  await see('.care-cover');
  await press('Escape');
  await see('.channels .live-row.selected');
}

try {
  await checkNobody();
  await checkHelpers();
  await checkPage();
  await checkRetry();
  await checkPut();
  await checkPlay();
  await checkAdministrator();
  await checkOver();
  await checkMore();
  await checkLiveTv();
  console.log('A helper changes the page of somebody else, from Settings and from More');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/care-problem.png');
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
