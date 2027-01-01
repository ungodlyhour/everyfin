// The bar above the pages: the places that somebody has, the time, and the people.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { clock, handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

/** Has the next answers to questions like [about] wait, until whoever asks lets them go. */
let held = null;
/** More than there is room for. */
const more = ['Documentaries', 'Concerts', 'Home videos', 'Classics', 'For the children'];
const it = await serveSimple(process.env.LIGHT_BUILD, {
  on: false,
  reply({ path, search, headers, json, server }) {
    const isHeld = held && path === '/Items' && held.about.test(search);
    if (path !== '/UserViews' && !isHeld) return false;
    const answer = server.answer({ method: 'GET', path, search, headers: new Headers(headers) });
    if (isHeld) {
      held.isAsked = true;
      held.end.then(() => answer).then(({ json: found }) => json(found));
      return true;
    }
    answer.then(({ json: { Items } }) => {
      const films = Items.find(view => view.CollectionType === 'movies');
      const all = [...Items, ...more.map((Name, i) => ({ ...films, Name, Id: String(i).repeat(32) }))];
      json({ Items: all, TotalRecordCount: all.length });
    });
    return true;
  },
});
let page, see, gone, press, down, repeat, up, rest, run, wait, text;
const lit = () => text('.selected');

/** The app as it is for somebody who [chose] these settings. */
async function open(chose = {}) {
  page = await openBrowser(process.env.BROWSER, it.server.origin, { early: clock + it.signIn(['Alex', 'Sam'], chose) });
  ({ see, gone, press, down, repeat, up, rest, run, wait, text } = handsOn(page));
  await see('.home .card.selected');
}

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

/** A TV that is off for [time], which keeps its timers waiting. */
const asleepFor = time => [true, false].map(isHidden => `
  Object.defineProperty(document, 'hidden', { configurable: true, value: ${isHidden} });
  document.dispatchEvent(new Event('visibilitychange'));`).join(`\n  sleep(${time});`);

/** The time changes when the minute does, and is right as soon as somebody comes back. */
async function checkClock() {
  const minutes = "document.querySelector('.clock').innerText.split(':').reduce((hours, rest) => 60 * hours + +rest)";
  ahead = 117000 - now() % 60000;
  await run(`sleep(${ahead})`);
  const next = new Date(Date.now() + 3000).getMinutes();
  await press('Up');
  await goTo('Favourites');
  await press('Enter');
  await see('.favorites .clock');
  await wait(async () => await run(minutes) % 60 === next);

  const gone = await run(`(() => {
    const before = ${minutes};
    ${asleepFor('5 * 3600000')}
    return (${minutes} - before + 24 * 60) % (24 * 60);
  })()`);
  assert.ok(gone === 300 || gone === 301, 'The bar says that ' + gone + ' minutes have gone');
}

/** The place that somebody is on is in the middle of the bar where there is no room for all, and the face stays in front of them. */
async function checkRoom(what) {
  await press('Up');
  assert.equal(await lit(), 'Home');
  // Nothing moves between two looks.
  await run("document.head.insertAdjacentHTML('beforeend', '<style>* { transition: none !important; }</style>')");
  const look = (selector = '.navigation .selected') => run(`(() => {
    const box = one => { const { left, right } = one.getBoundingClientRect(); return { left, right, middle: (left + right) / 2 }; };
    const [face, ...places] = document.querySelectorAll('.navigation .button');
    const clip = box(document.querySelector('.places'));
    return { clip, face: box(face).left, one: box(document.querySelector(${JSON.stringify(selector)})), first: box(places[0]).left, last: box(places[places.length - 1]).right };
  })()`);
  const isInSight = ({ clip, one }) => one.left >= clip.left - 1 && one.right <= clip.right + 1;
  // The browser gives whole numbers for what it measures, and here each of them is half as large again.
  const isInPlace = ({ clip, one, first, last }) => Math.abs(one.middle - clip.middle) < 3 ||
    Math.abs(first - clip.left) < 3 && one.middle < clip.middle || Math.abs(last - clip.right) < 3 && one.middle > clip.middle;
  const names = await run("Array.from(document.querySelectorAll('.navigation .button'), one => one.textContent)");
  const { face } = await look();
  let inTheMiddle = 0;
  const go = async key => {
    await press(key);
    const seen = await look();
    assert.ok(isInSight(seen) && isInPlace(seen), `${what}, ${await lit()}: ${JSON.stringify(seen)}`);
    assert.equal(seen.face, face, 'The face stays');
    if (Math.abs(seen.one.middle - seen.clip.middle) < 3) inTheMiddle++;
  };
  for (let i = names.indexOf('Home'); i < names.length - 1; i++) await go('Right');
  assert.equal(await lit(), 'Settings');
  assert.ok(inTheMiddle > 2, 'There is no room for all of them');
  // A wider time leaves them less room.
  for (const time of ['11, 11', '20, 0']) {
    await run(asleepFor(`new Date(Date.now()).setHours(24 + ${time}) - Date.now()`));
    const seen = await look();
    assert.ok(isInPlace(seen), `${what}, at ${time}: ${JSON.stringify(seen)}`);
  }

  await press('Enter');
  await see('.settings .navigation .current');
  const seesOpen = async () => {
    const open = await look('.navigation .current');
    assert.ok(isInSight(open) && isInPlace(open), 'The sign of an open page is in sight: ' + JSON.stringify(open));
  };
  await seesOpen();

  // Whoever goes back to the face at once leaves the places as they are, and finds the open one again below it.
  await press('Up');
  for (let i = names.length - 1; i > 1; i--) await go('Left');
  const before = await look();
  await press('Left');
  assert.equal(await lit(), 'Alex');
  assert.equal((await look('.navigation .places .button')).one.left, before.one.left);
  await press('Down');
  await see('.setting-name.selected');
  await seesOpen();
  await press('Escape', 'Escape');
  await see('.home .card.selected');
}

/** All keys belong to the panel with the people for as long as it is open, and what comes late leaves the highlight there. */
async function checkPeople() {
  const openPeople = async () => {
    for (let i = 0; i < 9 && !await run("!!document.querySelector('.navigation .selected')"); i++) await press('Up');
    await goTo('Alex');
    await press('Enter');
    await see('.who .selected');
  };
  const isLeftAlone = async (what, behind) => {
    const before = await run(behind);
    await down('Down');
    for (let i = 0; i < 6; i++) await repeat('Down');
    await up('Down');
    await press('PageDown', 'MediaPlayPause', 5);
    await rest(500);
    assert.ok(await run("!!document.querySelector('.who .selected') && document.querySelectorAll('.selected').length === 1"), what + ' takes the highlight');
    assert.deepEqual(await run(behind), before, what);
    await press('Escape');
    await gone('.who');
    assert.equal(await lit(), 'Alex', 'The panel leads back to the face');
  };
  await openPeople();
  await isLeftAlone('Home', "!!document.querySelector('.home') && !document.querySelector('.watch')");

  await goTo('Search');
  await press('Enter');
  await see('.keyboard .selected');
  await openPeople();
  await isLeftAlone('The search', "document.querySelector('.search .field').textContent");

  await goTo('Live TV');
  await press('Enter');
  await see('.live-row.selected, .live-row .selected, .live-cell.selected');
  await openPeople();
  await isLeftAlone('The guide', "Array.from(document.querySelectorAll('.station'), one => one.textContent)");

  const openBefore = async (place, about) => {
    let letGo;
    held = { about, end: new Promise(done => { letGo = done; }) };
    await goTo(place);
    await wait(() => held.isAsked);
    await openPeople();
    held = null;
    letGo();
  };
  await openBefore('Films', /[?&]parentId=/);
  await see('.grid .card .caption');
  await isLeftAlone('A list that comes late', "document.querySelector('.grid .track').style.transform");

  await openBefore('Favourites', /[?&]filters=IsFavorite/);
  await rest(500);
  await isLeftAlone('A page that comes late', "!document.querySelector('.favorites')");
  await see('.favorites');
  assert.equal(await lit(), 'Alex');
}

/** What the panel leads to leads back to the face, above the place that was open. */
async function checkWayBack() {
  for (const place of ['Films', 'Live TV', 'Home']) {
    await goTo(place);
    await press('Enter');
    await see('.library .card.selected, .live-cell.selected, .home .card.selected');
    for (let i = 0; i < 9 && !await run("!!document.querySelector('.navigation .selected')"); i++) await press('Up');
    await goTo('Alex');
    await press('Enter');
    await see('.who .selected');
    for (let i = 0; i < 9 && await lit() !== 'Manage people'; i++) await press('Down');
    await press('Enter');
    await see('.people .selected');
    await press('Escape');
    await see('.navigation .selected');
    assert.equal(await lit(), 'Alex');
    assert.equal(await text('.navigation .current'), place);
  }
  await press('Down');
  await see('.home .card.selected');
}

/** On a page without the bar the face is above it. */
async function checkCorner() {
  await press('Enter');
  await see('.detail .actions .selected');
  const before = await lit();
  await down('Up');
  await repeat('Up');
  await up('Up');
  await press('Down', 'Down', 'Up');
  await repeat('Up');
  await up('Up');
  assert.equal(await lit(), before, 'Whoever holds the key wants to stop at the top');
  const isInCorner = () => run("!!document.querySelector('.detail .corner.selected')");
  for (let i = 0; i < 3 && !await isInCorner(); i++) await press('Up');
  await press(5, 'MediaPlayPause');
  assert.ok(await isInCorner());
  await press('Enter');
  await see('.who .selected');
  for (let i = 0; i < 9 && !(await lit()).startsWith("Don't note"); i++) await press('Down');
  await press('Enter');
  await gone('.who');
  await wait("document.querySelector('.detail .corner.selected .unnoted').offsetWidth > 0");
  await press('Escape');
  assert.ok(!await isInCorner() && await run("!!document.querySelector('.detail .selected')"), 'Back leads to the page first');
  for (let i = 0; i < 3 && await lit() !== before; i++) await press('Down');
  assert.equal(await lit(), before);
  await press('Escape');
  await see('.home .card.selected');
}

try {
  await open();
  await checkPeople();
  await checkWayBack();
  await checkCorner();
  await checkRoom('At the usual size');
  await checkClock();
  assert.deepEqual(page.problems, []);
  await page.close();
  await open({ display_size: 'largest' });
  await checkRoom('At the largest size');
  assert.deepEqual(page.problems, []);
  console.log('The bar has the time as it is, every place in sight that somebody is on, and people who have all the keys');
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/bar-problem.png');
  console.error(await run('document.body.innerText.slice(0, 600)'), page.problems, page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
