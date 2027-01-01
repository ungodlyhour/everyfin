// What goes on while nobody touches the remote, or while somebody was away: time, other devices, and a server that comes back.
import assert from 'node:assert/strict';
import { clock } from './hands.mjs';
import { ordinary, walk } from './menus_walk.mjs';

/** The server says what time it is, so its clock goes along with the one here. */
const { now } = Date;
let ahead = 0;
Date.now = () => now() + ahead;

const setHidden = isHidden => `Object.defineProperty(document, 'hidden', { configurable: true, value: ${isHidden} });
  document.dispatchEvent(new Event('visibilitychange'));`;

/** Keeps back the answers to everything that [late] is about, as it was asked, until somebody lets them go. */
function keepsBack() {
  const state = { late: null, held: [], refused: null };
  return Object.assign(state, {
    async letGo() {
      state.late = null;
      for (const answer of state.held.splice(0)) await answer();
    },
    reply({ path, search, method, body, headers, send, json, server }) {
      const asked = `${method} ${path}`;
      if (state.refused?.test(asked)) return send(503), true;
      if (!state.late?.test(asked)) return false;
      state.held.push(() => server.answer({ method, path, search, body, headers: new Headers(headers) })
        .then(({ status, json: found }) => found ? json(found) : send(status)));
      return true;
    },
  });
}

await walk('What is on now stays true while somebody leaves the tab with the programmes open', async app => {
  const { all, goToPlace, lit, press, rest, run, see, wait } = app;
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await press('Up', 'Up', 'Right', 'Enter');
  await see('.live-section .card.selected');
  const names = () => run(`Array.from(document.querySelector('.live-section .row').querySelectorAll('.caption'), one => one.textContent)`);
  const before = await names();
  await run("document.querySelector('.live-section').isOld = true");
  assert.deepEqual((await all('.live-section .row-title')).slice(0, 1), ['On now']);
  // A key now and then keeps the screensaver away.
  for (let i = 0; i < 12; i++) {
    ahead += 4 * 60000;
    await run('sleep(3 * 60000); skip(60000)');
    await press('Left');
  }
  await wait(async () => JSON.stringify(await names()) !== JSON.stringify(before));
  await rest(300);
  assert.ok(await lit(), 'The remote is still on something');
  assert.ok(await run("document.querySelector('.live-section').isOld"), 'The page stays');
}, { early: clock });

await walk('Music goes on for whoever comes back after a while, and the screen is not black', async app => {
  const { find, goToPlace, press, rest, run, see } = app;
  await goToPlace('Music');
  await see('.library.shelves .card.selected');
  await find('Right', 'Peer Gynt');
  await press('Enter');
  await see('.album .play.selected');
  await press('Enter');
  await see('.listening');
  await press('Escape');
  await see('.album .music-strip .glyph.playing');
  await run(`${setHidden(true)} sleep(360000); ${setHidden(false)}`);
  await rest(1200);
  assert.ok(await run("!document.querySelector('.black')"));
  await press('Right');
  await see('.album .shuffle.selected');
  await run('sleep(301000)');
  await see('.black');
}, { early: clock });

{
  const server = keepsBack();
  await walk('The page of a programme stays as it is while something is recorded elsewhere', async app => {
    const { choose, find, goToPlace, it, lit, openMenu, press, rest, run, see, wait } = app;
    const show = ordinary(it);
    await goToPlace('Live TV');
    await see('.guide .live-cell.selected');
    await find('Down', show.now);
    await openMenu();
    await choose('Details');
    await see('.programme .actions .selected');
    await rest(300);
    const first = await lit();
    const planned = () => { for (const line of it.lines) line.say({ MessageType: 'TimerCreated', Data: { Id: 'x', ProgramId: 'y' } }); };
    server.late = /^GET \/LiveTv\/Programs\/\w+$/;
    planned();
    await wait(() => server.held.length > 0);
    await press('Right');
    await see('.programme .actions .selected');
    assert.notEqual(await lit(), first, 'The remote moves meanwhile');
    assert.ok(await run("!document.querySelector('.held')"));
    const second = await lit();
    await server.letGo();
    await rest(300);
    assert.equal(await lit(), second);

    server.refused = /^GET \/LiveTv\/Programs\/\w+$/;
    planned();
    await rest(2500);
    assert.ok(await run("!document.querySelector('.recording-notice .toast-words')"), 'Nobody asked for anything');
    assert.equal(await lit(), second);
    server.refused = null;
    await press('Escape');
    await see('.guide .live-cell.selected');
  }, { reply: server.reply });
}

{
  const server = keepsBack();
  await walk('What there is to choose from at the side of a page comes once the server is back', async app => {
    const { all, choose, find, goTo, goToPlace, isLit, openMenu, press, see, wait } = app;
    await goTo('Continue watching');
    await openMenu();
    server.refused = /^GET \/Sessions/;
    await choose('Play on another device');
    await isLit('Try again');
    server.refused = null;
    await wait(async () => (await all('.drawer .option-label'))[0] === 'This TV');
    await press('Escape');

    await goToPlace('Films');
    await see('.library .card.selected');
    await press('Up', 'Right', 'Enter');
    await see('.drawer .selected');
    server.refused = /^GET \/(Genres|Items\/Filters)/;
    await find('Down', 'Genre');
    await press('Enter');
    await isLit('Try again');
    server.refused = null;
    await wait(async () => !(await app.lit()).startsWith('Try again'));
    await press('Escape');
    await isLit('Genre');
  }, { reply: server.reply });
}

await walk('After a film the rows of Home are asked for once', async app => {
  const { find, goTo, it, press, rest, see } = app;
  await goTo('Continue watching');
  await find('Right', 'Spring');
  await press('MediaPlayPause');
  await see('.watch');
  await rest(600);
  const before = it.server.requests.length;
  await press('Escape');
  await see('.home .card.selected');
  const { Id } = it.titles('Spring');
  for (const line of it.lines) line.say({ MessageType: 'UserDataChanged', Data: { UserId: it.server.people[0].Id, UserDataList: [{ ItemId: Id, Key: Id }] } });
  await rest(3500);
  const asked = it.server.requests.slice(before);
  const count = path => asked.filter(one => one === path).length;
  assert.deepEqual([count('/UserItems/Resume'), count('/Shows/NextUp')], [2, 1], 'for what one watches and for what one hears: ' + asked);
});

await walk('The search goes on with the last letters for whoever opened something before it had asked', async app => {
  const { find, press, rest, see, text, wait } = app;
  await press('Up');
  await find('Left', 'Search');
  await press('Enter');
  await see('.keyboard .selected');
  const word = async () => (await text('.search .field')).trim();
  await press(7);
  await see('.search.ready .card');
  await press(7, 7);
  const typed = await word();
  await press(...Array(6).fill('Right'));
  await see('.search .card.selected');
  await press('Enter');
  await see('.detail .actions .selected');
  await rest(700);
  await press('Escape');
  await see('.search .card.selected');
  assert.equal(await word(), typed);
  await wait("document.querySelector('.search').classList.contains('ready')");
});
