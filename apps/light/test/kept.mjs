// Home begins with what stood there last time while a slow server has yet to say what belongs there now.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveTitles } from './titles_server.mjs';

const it = await serveTitles(process.env.LIGHT_BUILD);
it.show('The Lamp', 'Caminandes', 'Spring', 'programme');
const page = await openBrowser(process.env.BROWSER, it.server.origin, { width: 1280, height: 720, early: it.signIn({}) });
const { all, press, rest, run, see, text, wait } = handsOn(page);

/** The names of the files with what stood on somebody's home screen. */
const files = () => run(`new Promise(done => { const ask = indexedDB.open('everyfin-light', 1); ask.onsuccess = () => { const all = ask.result.transaction('files').objectStore('files').getAllKeys(); all.onsuccess = () => { ask.result.close(); done(all.result); }; }; })`);

/** Starts the app once more, with a server that keeps back what [late] is about. */
async function startAgain(late, { change } = {}) {
  const release = it.keepBack(late);
  await run(`window.isOld = true; ${change ?? ''}`);
  await page.send('Page.reload');
  await wait('!window.isOld && !!document.querySelector("#screen > *")');
  return release;
}

/** Goes on with one key until the remote is on that. */
async function goTo(key, selector, name) {
  for (let i = 0; i < 20 && await text(selector) !== name; i++) {
    await press(key);
    await rest(150);
  }
}

async function check(name, work) {
  try {
    await work();
  } catch (error) {
    console.error(name);
    throw error;
  }
  console.log('Passed: ' + name);
}

const ROWS = /^\/(Items\/Latest|LiveTv\/Programs\/Recommended)$/;
const names = async () => (await all('.home .card .placeholder')).filter(Boolean);

try {
  await see('.home .card.selected');
  await wait(async () => (await files()).length === 1);

  await check('The places are there before the server has named them, and none of them opens before that', async () => {
    const release = await startAgain(/^\/UserViews$/);
    await see('.navigation .button.current');
    assert.deepEqual(await all('.navigation .button'), ['Alex', 'Search', 'Home', 'Films', 'Live TV', 'Favourites', 'Settings']);
    await see('.fins');
    if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/kept-places.png`);
    await press('Up', 'Right');
    await rest(900);
    assert.equal(await text('.navigation .current.selected'), 'Films');
    await press('Down');
    await rest(200);
    assert.deepEqual(await all('.library, .home, .navigation .selected'), []);
    release();
    await see('.library .selected');
    assert.equal(await text('.navigation .current'), 'Films');
    await press('Escape', 'Escape');
    await see('.home .card.selected');
  });

  await check('Home is the open place once the one that somebody had gone to is not there any more', async () => {
    it.lacks = 'Films';
    const release = await startAgain(/^\/UserViews$/);
    await see('.navigation .button.current');
    await press('Up', 'Right');
    await rest(500);
    assert.equal(await text('.navigation .current.selected'), 'Films');
    release();
    await see('.home .navigation .button.current');
    assert.deepEqual(await all('.navigation .current'), ['Home']);
    await press('Down');
    await see('.home .card.selected');
    it.lacks = null;
    (await startAgain(/^$/))();
    await see('.home .card.selected');
  });

  await check('Home comes in the size that somebody chose on another device while it was on its way', async () => {
    const release = await startAgain(/^\/UserViews$/);
    await see('.navigation .button.current');
    await press('Up', 'Left', 'Left', 'Enter');
    await see('.who .selected');
    it.server.followed = { display_size: ['130', Date.now() + 9e7] };
    release();
    await wait("Object.keys(localStorage).some(key => key.endsWith('/display_size') && localStorage[key] === '130')");
    await press('Escape');
    await see('.home .card');
    assert.match(await run("document.querySelector('#screen').style.transform"), /scale\(1\.3\)|scale\(1\.25\)/);
    it.server.followed = { display_size: ['100', Date.now() + 9.1e7] };
    (await startAgain(/^$/))();
    await see('.home .card.selected');
    await wait("/scale\\(1\\)/.test(document.querySelector('#screen').style.transform)");
  });

  await check('What stood there is shown while the rows take long, without what this person may no longer see', async () => {
    it.unseen = 'Caminandes';
    it.asked.length = 0;
    const release = await startAgain(ROWS);
    await see('.home .card.selected');
    assert.equal(it.asked.length, 1, 'The server says first what may be shown');
    assert.deepEqual(await names(), ['The Lamp', 'Spring']);
    assert.deepEqual(await all('.home .row-title'), ['New in Films', 'On now'], 'What is on TV has its place, and nothing in it');
    await wait("document.querySelector('.home .card.selected img').naturalWidth > 0");
    if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/kept-rows.png`);
    await press('Right');
    assert.equal(await text('.home .selected .placeholder'), 'Spring');
    it.show('Elephants Dream', 'Spring', 'The Lamp', 'programme');
    release();
    await wait("document.querySelectorAll('.home .card.selected').length === 1 && Array.from(document.querySelectorAll('.home .placeholder')).some(one => one.textContent === 'Elephants Dream')");
    assert.equal(await text('.home .selected .placeholder'), 'Spring', 'The remote stays on the same title');
    it.unseen = null;
  });

  await check('Nobody else gets to see it, and it goes with the person', async () => {
    const other = JSON.stringify(it.server.people[1]);
    const change = `const all = JSON.parse(localStorage['everyfin-light:accounts']); all.push({ ...all[0], userId: ${other}.Id, userName: ${other}.Name, token: ${other}.token }); localStorage['everyfin-light:accounts'] = JSON.stringify(all); localStorage['everyfin-light:active_account'] = 'x/' + ${other}.Id; if (window.sessionStorage) sessionStorage.clear()`;
    const release = await startAgain(/^\/(UserViews|Items\/Latest)$/, { change });
    await see('.fins');
    await rest(1500);
    assert.deepEqual(await all('.navigation, .card'), []);
    release();
    await see('.home .navigation');
    await wait(async () => (await files()).length === 2);
    await press('Up');
    await goTo('Right', '.navigation .selected', 'Settings');
    await see('.settings');
    await press('Down');
    await goTo('Down', '.settings .selected', 'Profile');
    await press('Right');
    await goTo('Down', '.settings .selected', 'Sign out');
    await press('Enter');
    await see('.question .selected');
    await press('Enter');
    await wait(async () => (await files()).length === 1);
    assert.match((await files())[0], new RegExp(it.server.people[0].Id));
  });
} finally {
  await page.close();
  it.server.close();
}
