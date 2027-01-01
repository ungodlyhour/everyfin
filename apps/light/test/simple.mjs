// The first page of somebody whom a helper has set up with six large places, from a server with our plugin.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serveSimple } from './simple_server.mjs';
import { handsOn } from './hands.mjs';
import { enter } from './typing.mjs';

/** Who answers at the address of the server, if not that one. */
let stranger = null;
const it = await serveSimple(process.env.LIGHT_BUILD, {
  reply({ path, json, send }) {
    if (path !== '/System/Info/Public' || !stranger) return false;
    stranger === 'nobody' ? send(500) : json({ Id: 'stranger', ServerName: 'Elsewhere', Version: '12.4.0', ProductName: 'Jellyfin Server', StartupWizardCompleted: true });
    return true;
  },
});
const { pageOf, titles, place } = it;
const me = it.server.people[0].Id;
const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex', 'Sam']) });
const { see, gone, press, type, run, wait, text, all, says, rest } = handsOn(page);
const names = () => all('.six-name');
const lit = () => text('.six .selected');
const restart = () => page.send('Page.reload');
const show = isVisible => run(`Object.defineProperty(document, 'hidden', { configurable: true, value: ${!isVisible} }); document.dispatchEvent(new Event('visibilitychange'))`);
const reads = () => it.asked.filter(({ who, what, method }) => who === me && !what && method === 'GET').length;

async function checkPlaces() {
  await see('.six-place.selected');
  assert.deepEqual(await names(), ['Spring', 'Northlight', 'Harbour One', 'Wing It!', 'Caminandes', 'Family photos']);
  assert.match(await text('.six-greeting'), /^Good (morning|afternoon|evening), Alex$/);
  assert.match(await lit(), /^1\s+Spring\s+24 minutes left$/);
  assert.match(await text('.six-place:nth-child(4)'), /Wing It!\s+A\s+New from Anna\s+For Sunday/);
  assert.match(await text('.six-place:nth-child(5)'), /Next: Gran Dillama/);
  await wait("Array.from(document.querySelectorAll('.six-picture > div > .art')).every(one => one.naturalWidth)");
  await press('Down', 'Right');
  assert.match(await lit(), /^5/);
  await press('Down');
  assert.match(await lit(), /^0\s+Everything else/);
  await press('Up');
  assert.match(await lit(), /^5/, 'Up goes back to the same column');
  await press('Up', 'Left', 'Left', 'Up');
  assert.match(await lit(), /^Good/);
  await press('Down', 7);
  assert.match(await lit(), /^1/, 'Only the seven digits open something');
  await press('Escape');
  assert.equal(await text('.question .selected'), null, 'A browser has no way out');
  await see('.six-place.selected');
}

/** What was there last time stands at once, and has its names once the server has checked them. */
async function checkRestart() {
  const before = reads();
  let answer;
  it.hold = new Promise(done => { answer = done; });
  await restart();
  await see('.six-place.selected');
  await wait(async () => (await names())[0] === 'Spring');
  assert.equal(reads(), before + 1, 'All that before the plugin has answered');
  it.hold = null;
  answer();
}

async function checkPeople() {
  await press('Up', 'Enter');
  await see('.who .selected');
  assert.deepEqual(await all('.who .button'), ['Sam\nHome', 'Add someone', 'Manage people']);
  await press('Escape');
  await gone('.who');
  assert.match(await lit(), /^Good/, 'Back leads to the greeting again');
  await press('Enter', 'Down', 'Down', 'Enter');
  await see('.people:not(.side)');
  await press('Escape');
  await see('.six-place, .six-greeting.selected');
  await press('Down');
}

/** While somebody is in the middle of something, and out of sight, the places stay as they are. */
async function checkChanges() {
  pageOf(me).places[1] = null;
  pageOf(me).places[2] = place('gone');
  pageOf(me).rev++;
  let before = reads();
  await show(false);
  await rest(200);
  assert.equal(reads(), before, 'Nothing is asked out of sight');
  await show(true);
  await wait(async () => (await names())[1] === 'Choose something');
  assert.equal((await names())[2], 'Choose something', 'So does a place whose title is gone');
  assert.match(await lit(), /^1/);
  await press('Right', 'Enter');
  await see('.large-list .selected');
  await press('Escape');
  await see('.six');
  assert.match(await lit(), /^2/, 'The way back leads to the same place');
  await press(3);
  await see('.large-list .selected');
  await press('Escape');
  await see('.six');
  await press('Left', 'Left');
}

async function checkFailure() {
  it.isAway = true;
  await run("localStorage.removeItem(Object.keys(localStorage).find(key => key.endsWith('/simple')))");
  await restart();
  await see('.large-failure .selected');
  assert.deepEqual(await all('.large-failure .large-button'), ['Try again', 'Find the server', 'Switch person']);
  stranger = 'nobody';
  await press('Right', 'Enter');
  await see('.question');
  assert.match(await text('.question'), /^Home doesn't answer/);
  stranger = 'another';
  await press('Enter');
  await says('Another server answers there');
  assert.match(await text('.question-detail'), /belongs to Elsewhere now, not to Home/);
  await press('Right', 'Enter');
  await gone('.question');
  await see('.large-failure .selected');
  stranger = 'nobody';
  await press('Enter');
  await says("Home doesn't answer");
  await press('Right', 'Enter');
  stranger = 'another';
  await enter({ press, type, see }, '');
  await says('That is Elsewhere, not Home.');
  stranger = null;
  await enter({ press, type, see }, '');
  await see('.large-failure .selected');
  await press('Right', 'Right', 'Enter');
  await see('.who .selected');
  await press('Escape');
  await gone('.who');
  await see('.large-failure .selected');
  // The page looks by itself on coming back, and would have the places before anybody presses.
  await rest(500);
  it.isAway = false;
  await press('Left', 'Left', 'Enter');
  await see('.six-place.selected');
}

/** Everything else: every library, Search and Settings. */
async function checkEverything() {
  await press(0);
  await see('.large-card');
  assert.equal(await text('.large-title'), 'All films, from A to Z');
  assert.equal(await text('.large-button.selected'), 'Films');
  assert.ok((await all('.large-button')).includes('Photos'), String(await all('.large-button')));
  assert.ok(!(await all('.large-button')).includes('Books'), 'What cannot be opened here is not offered');
  await press('Down', 'Right');
  assert.match(await text('.large-card.selected'), /^Charge\s+4 minutes$/);
  await press('Down', 'Down', 'Down', 'Down', 'Down');
  assert.match(await text('.large-card.selected'), /^Wing It!/, 'The last row can be shorter');
  assert.ok(await run("document.querySelectorAll('.large-card').length <= 16"), 'Only rows near the screen have cards');
  await wait("Array.from(document.querySelectorAll('.large-card .art')).length >= 6");
  await press('Up', 'Up', 'Up', 'Up');
  assert.equal(await text('.large-button.selected'), 'Films');
  await press('Right', 'Enter');
  await wait(async () => (await text('.large-title')) === 'All series, from A to Z');
  await press('Right', 'Enter');
  await wait(async () => (await text('.large-title')) === 'Channels');
  await see('.large-card .large-frame.whole');
  await press(...Array(14).fill('Right'), 'Enter');
  await see('.settings .settings-title');
  await press('Escape');
  await see('.large-list');
  assert.ok(await run("document.querySelector('.large-button.quiet').classList.contains('selected')"), 'Back leads to where Settings are');
  assert.equal(await text('.large-title'), 'Channels');
  await press('Left', 'Enter');
  await see('.search.alone .card.wide, .search.alone .card .frame');
  await press('Escape', 'Escape');
  await see('.six');
}

/** The page of a title, its episodes, and a place for it among the six. */
async function checkTitles() {
  await press(0);
  await see('.large-card');
  await press('Down', 'Right', 'Right', 'Enter');
  await see('.simple-title .title-story');
  assert.equal(await text('.title-name'), 'Coffee Run');
  assert.equal(await text('.type-simpleFacts'), '3 minutes, 2020');
  assert.deepEqual(await all('.large-button'), ['Watch', 'Keep on my home page']);
  await press('Right', 'Enter');
  await see('.keeping .six-place.selected');
  assert.equal(await text('.six-question'), 'Where do you want to keep Coffee Run?');
  assert.equal(await text('.six-room'), 'Carry on makes room for it.');
  await press(4);
  assert.match(await lit(), /^1/, 'The digits belong to the first page');
  await press('Right');
  assert.equal((await text('.six-room')).trim(), '', 'Nothing has to make room on an empty place');
  await press('Right', 'Down', 'Enter');
  await see('.question');
  await press('Right', 'Enter');
  await gone('.question');
  assert.match(await lit(), /^6/);
  await press('Enter');
  await see('.question');
  pageOf(me).rev++;
  await press('Enter');
  await says('Somebody else has changed this just now');
  await press('Enter');
  await see('.question');
  await press('Enter');
  await see('.six:not(.keeping)');
  await wait(async () => (await names())[5] === 'Coffee Run');
  assert.deepEqual(it.asked.filter(({ method }) => method === 'PUT').map(({ body }) => body.number), [6, 6]);

  await press(0);
  await see('.large-card');
  await press('Right', 'Enter');
  await wait(async () => (await text('.large-title')) === 'All series, from A to Z');
  await see('.large-card');
  await press('Down', 'Enter');
  await wait(async () => (await all('.large-button')).length === 3);
  assert.equal(await text('.title-name'), 'Caminandes');
  await press('Right', 'Enter');
  await see('.large-button.on');
  await see('.large-card');
  assert.deepEqual([await text('.large-button.on'), await text('.large-title')], ['Series 1', 'Caminandes']);
  await press('Down', 'Right');
  assert.match(await text('.large-card.selected'), /^Gran Dillama/);
  await press('Escape');
  await see('.simple-title');
  assert.equal(await text('.large-button.selected'), 'Episodes');
  await press('Escape', 'Escape');
  await see('.six');
}

async function checkSwitch() {
  await press(0);
  await see('.large-card');
  await press(...Array(14).fill('Right'), 'Enter');
  await see('.settings');
  await press('Down', 'Enter');
  await wait(async () => /^Simple home page/.test(await text('.setting.selected')));
  assert.ok(await run("document.querySelector('.setting.selected .flag').classList.contains('on')"));
  await press('Enter');
  await see('.home .card');
  assert.equal(it.on, false);
  it.on = true;
  await show(false);
  await show(true);
  await see('.six-place.selected');
}

try {
  await checkPlaces();
  await checkRestart();
  await checkPeople();
  await checkChanges();
  await checkFailure();
  await checkEverything();
  await checkTitles();
  await checkSwitch();
  console.log('The simple home page opens its six places, everything else and titles');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/simple-problem.png');
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
