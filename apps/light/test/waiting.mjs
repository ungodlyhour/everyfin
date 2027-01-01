// What stands there while something loads and after it failed, and how Home and the search go on from there.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

/** What the server keeps to itself for now, and what it turns away, by its method and address. */
let late = null, refused = null, bare = null, status = 503;
const held = [];
let sent = '';
const it = await serveSimple(process.env.LIGHT_BUILD, {
  on: false,
  reply({ path, search, method, body, headers, send, json, server }) {
    const asked = `${method} ${path}${search}`;
    if (refused?.test(asked)) return send(status), true;
    if (bare?.test(asked)) return json({ Items: [], TotalRecordCount: 0 }), true;
    if (path === '/ClientLog/Document') {
      sent = String(body);
      json({ FileName: 'upload_everyfin.log' });
      return true;
    }
    const answer = make => server.answer({ method, path, search, body, headers: new Headers(headers) }).then(({ json: found }) => json(make(found)));
    if (late?.test(asked)) {
      held.push(() => answer(found => found));
      return true;
    }
    if (path !== '/LiveTv/Programs/Recommended') return false;
    // As many as the row on Home holds.
    answer(({ Items }) => {
      const all = Array.from({ length: 24 }, (_, i) => ({ ...Items[i % Items.length], Id: Items[i % Items.length].Id.slice(0, -2) + String(i).padStart(2, '0') }));
      return { Items: all, TotalRecordCount: all.length };
    });
    return true;
  },
});
const { origin } = it.server;
const page = await openBrowser(process.env.BROWSER, origin, { early: it.signIn(['Alex', 'Sam'], { home_suggestions: 'on' }) });
const { all, down, repeat, up, press, rest, run, see, gone, text, wait, says } = handsOn(page);
const lit = () => text('.selected');
const isLit = async (name, selector = '.selected') => wait(async () => (await text(selector) ?? '').startsWith(name));
const letGo = async () => {
  late = null;
  for (const answer of held.splice(0)) await answer();
};
const reload = () => run('location.reload()').catch(() => {});

async function goTo(name) {
  for (let i = 0; i < 20 && !await run("!!document.querySelector('.navigation .selected')"); i++) await press('Up');
  const names = await run("Array.from(document.querySelectorAll('.navigation .button'), one => one.textContent)");
  const steps = names.indexOf(name) - await run("Array.from(document.querySelectorAll('.navigation .button')).findIndex(one => one.matches('.selected'))");
  await press(...Array(Math.abs(steps)).fill(steps < 0 ? 'Left' : 'Right'));
}

/** Somebody watches it to its end on another device. */
async function watchElsewhere(name) {
  const film = [...it.answers.library.items.values()].find(item => item.Name === name);
  const { Id: UserId, token } = it.server.people.find(one => one.Name === 'Alex');
  const answer = await fetch(`${origin}/UserPlayedItems/${film.Id}`, { method: 'POST', headers: { Authorization: `MediaBrowser Token="${token}"` } });
  assert.ok(answer.ok);
  for (const line of it.lines) line.say({ MessageType: 'UserDataChanged', Data: { UserId, UserDataList: [{ ItemId: film.Id, Played: true }] } });
}

/** A start that fails says what helps, and goes on by itself once the server is there again. */
async function checkStart() {
  refused = /^GET \/UserViews/;
  await reload();
  await see('.failure .selected');
  assert.equal(await text('.failure .heading'), "Can't reach your server");
  assert.deepEqual(await all('.failure .button'), ['Try again', 'Find the server', 'Switch person']);
  const edges = await run("Array.from(document.querySelectorAll('.failure .button'), one => one.getBoundingClientRect()).map(({ top, height, left }) => [Math.round(top + height / 2), left])");
  assert.ok(edges.every(([middle]) => middle === edges[0][0]) && edges[0][1] < edges[1][1], 'beside each other');
  await press('Right', 'Right', 'Right', 'Enter');
  await see('.who .selected');
  await press('Escape');
  await gone('.who');
  assert.equal(await lit(), 'Switch person');
  refused = null;
  await see('.home .card.selected');

  refused = /^GET \/UserViews/;
  status = 500;
  await reload();
  await see('.failure .selected');
  assert.deepEqual(await all('.failure .button'), ['Try again', 'Switch person', 'Send a report']);
  await press('Right', 'Right', 'Enter');
  await see('.question .selected');
  assert.match(await text('.question'), /upload_everyfin\.log/);
  assert.match(sent, /ERROR Loading failed[^]*500/);
  await press('Enter');
  await gone('.question');
  assert.equal(await lit(), 'Send a report');
  refused = null;
  status = 503;
  await press('Left', 'Left', 'Enter');
  await see('.home .card.selected');
  console.log('A start that failed has every way out, and goes on by itself');
}

/** The rows of Home: suggestions below all others, and a page for all of a row that holds only the start of something. */
async function checkHome() {
  await wait("Array.from(document.querySelectorAll('.home .row-title')).some(title => title.textContent === 'On now')");

  // A row changes where it is, also while the highlight is on the bar, and the page stays.
  const names = () => run("Array.from(document.querySelectorAll('.home .row')).filter(row => row.querySelector('.row-title').textContent === 'Continue watching').map(row => Array.from(row.querySelectorAll('.caption'), one => one.textContent)).flat()");
  assert.ok((await names()).includes('Sintel'));
  await press('Right', 'Escape');
  await isLit('Home');
  await run('window.before = document.querySelector(".home")');
  await watchElsewhere('Sintel');
  await wait(async () => !(await names()).includes('Sintel'));
  await isLit('Home');
  assert.ok(await run('before.isConnected'));
  await press('Down');
  await isLit('Sprite Fright', '.card.selected');

  await press('Down');
  await isLit('On now', '.row.active .row-title');
  await press(...Array(30).fill('Right'));
  await isLit('Show all', '.card.selected');
  await press('Enter');
  await see('.coming-list .selected');
  assert.equal(await text('.coming-list .list-name'), 'On now');
  await press('Escape');
  await isLit('Show all', '.home .card.selected');
  for (let i = 0; i < 40 && !(await text('.row.active .row-title')).startsWith('Because'); i++) {
    await press('Down');
    await rest(100);
  }
  assert.match(await text('.row.active .row-title'), /^Because you (like|watched) /);
  console.log('Home ends with suggestions, and On now leads to all of it');

  // What happens while a channel is on shows once it is over.
  await goTo('Live TV');
  await press('Enter');
  await see('.live-cell.selected:not(.pending)');
  await press('Enter');
  await see('.live-tv.tuned');
  await watchElsewhere('Sprite Fright');
  await rest(2500);
  await press('Escape');
  await see('.live-list');
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  await wait(async () => (await names()).length > 0 && !(await names()).includes('Sprite Fright'));
  console.log('What was watched elsewhere while a channel was on is gone from Home after it');
}

/** Fins stand where something is on its way. What comes late takes the highlight of nobody who has gone on. */
async function checkLate() {
  await goTo('Films');
  late = /^GET \/Items\?.*parentId=/i;
  await press('Enter');
  await see('.library .empty .fins');
  assert.ok(!(await run('document.body.innerText')).includes('…'));
  await rest(600);
  assert.equal(await run("getComputedStyle(document.querySelector('.library .empty .fins')).visibility"), 'visible');
  await goTo('Alex');
  await press('Enter');
  await see('.who .selected');
  await letGo();
  await see('.library .grid .card .caption');
  await see('.library .grid .card img');
  assert.ok(await run("!!document.querySelector('.who .selected') && document.querySelectorAll('.selected').length === 1"), 'They are drawn under the panel');
  await press('Escape');
  await gone('.who');

  // So does what somebody watches elsewhere.
  const card = "Array.from(document.querySelectorAll('.library .card')).find(card => !card.querySelector('.watched') && card.querySelector('.caption'))";
  const film = await run(`${card}.querySelector('.caption').textContent`);
  await watchElsewhere(film);
  await wait(`Array.from(document.querySelectorAll('.library .card')).some(card => card.querySelector('.watched') && card.textContent.includes(${JSON.stringify(film)}))`);
  await isLit('Alex');

  // Down goes into a page that is still empty.
  late = /^GET \/Artists|^GET \/Items.*Audio/i;
  await goTo('Music');
  await see('.library.shelves .empty .fins');
  await press('Down', 'Down');
  await see('.library.shelves .empty.selected');
  await letGo();
  await see('.library.shelves .card.selected');
  assert.ok(await run("!document.querySelector('.navigation .selected')"));
  await press('Escape', 'Escape');
  await see('.home .card.selected');

  // Whoever goes up again meanwhile stays there.
  late = /^GET \/Artists|^GET \/Items.*Audio/i;
  await goTo('Music');
  await press('Enter');
  await see('.library.shelves .empty.selected .fins');
  await press('Up', 'Up');
  await isLit('Music');
  await letGo();
  await see('.library.shelves .card');
  assert.ok(await run("document.querySelector('.navigation .selected').textContent === 'Music'"));
  await press('Escape');
  await see('.home .card.selected');

  // The same goes for the face above a page that is still to come.
  late = /^GET \/Items\/[0-9a-f]{32}(\?|$)/;
  await press('Enter');
  await see('.detail .heading');
  await press('Up');
  await see('.detail .corner.selected');
  assert.equal(await run("document.querySelectorAll('.detail .button').length"), 0);
  await letGo();
  await see('.detail .actions .button');
  await see('.detail .corner.selected');
  await press('Enter');
  await see('.who .selected');
  await press('Escape', 'Down');
  await see('.detail .actions .selected');
  await press('Escape');
  await see('.home .card.selected');
  console.log('Fins stand where something is late, and it takes nothing from whoever has gone on');
}

/** A face that did not come is asked for again, and a sign says that nothing is noted. */
async function checkFace() {
  refused = /^GET \/UserImage/;
  await reload();
  await see('.home .card.selected');
  await wait(() => it.server.requests.includes('/UserImage'));
  await wait("!document.querySelector('.navigation .avatar img')");
  refused = null;
  await wait("!!document.querySelector('.navigation .avatar img') && document.querySelector('.navigation .avatar img').naturalWidth > 0");
  assert.equal(await run("document.querySelector('.navigation .unnoted').offsetWidth"), 0);
  await goTo('Alex');
  await press('Enter');
  await see('.who .selected');
  for (let i = 0; i < 12 && !(await lit()).startsWith("Don't note what I watch"); i++) await press('Down');
  await press('Enter');
  await wait("document.querySelector('.navigation .unnoted').offsetWidth > 0");
  assert.match(await text('.recording-notice'), /^Don't note what I watch\s+Your server keeps nothing/);
  await press('Enter');
  await see('.who .selected');
  for (let i = 0; i < 12 && !(await lit()).startsWith("Don't note what I watch"); i++) await press('Down');
  await press('Enter');
  await wait("document.querySelector('.navigation .unnoted').offsetWidth === 0");
  console.log('A face comes later, and a sign beside the clock says that nothing is noted');
}

/** What the search shows while somebody types. */
async function checkSearch() {
  await goTo('Search');
  await press('Enter');
  await see('.keyboard .selected');
  assert.deepEqual(await run("Array.from(document.querySelectorAll('.keyboard .key-row:last-child .button'), one => one.innerText.trim()).slice(1)"), ['Space', 'Delete']);
  assert.ok(await run("document.querySelector('.search .caret').offsetHeight > 0"));
  await see('.search .row-title');
  const sizes = await run("['.typing-hint', '.search .row-title'].map(one => getComputedStyle(document.querySelector(one)).fontSize)");
  assert.equal(sizes[0], sizes[1], 'The line is as large as a heading');
  await press('Right', 'Right', 'Down', 'Enter');
  await isLit('i', '.search .field');
  await wait("document.querySelectorAll('.keyboard .faint').length > 20");
  assert.ok(await run("!Array.from(document.querySelectorAll('.keyboard .faint')).some(one => /^(Space|Delete|t)$/.test(one.textContent))"));
  await press('Enter', 'Enter', 'Enter');
  await isLit('iiii', '.search .field');
  await press('Down', 'Down', 'Down', 'Down', 'Down');
  if (await lit() === 'Space') await press('Right');
  assert.equal(await lit(), 'Delete');
  await down('Enter');
  for (let i = 0; i < 3; i++) await repeat('Enter');
  await up('Enter');
  await isLit('Search', '.search .field');

  // A channel starts at once.
  const place = letter => letter.charCodeAt() - 97;
  let at = 0;
  await press(...Array(6).fill('Up'), 'Left', 'Left', 'Left', 'Left', 'Left');
  for (const letter of 'harb') {
    const [across, along] = [place(letter) % 6 - at % 6, Math.floor(place(letter) / 6) - Math.floor(at / 6)];
    await press(...Array(Math.abs(along)).fill(along < 0 ? 'Up' : 'Down'), ...Array(Math.abs(across)).fill(across < 0 ? 'Left' : 'Right'), 'Enter');
    at = place(letter);
  }
  await see('.search.ready .card');
  await press(...Array(6).fill('Right'));
  await wait("!!document.querySelector('.search .card.selected')");
  assert.match(await text('.card.selected'), /Harbour/);
  await press('Enter');
  await see('.live-tv.tuned .live-strip, .item-menu .selected');
  await press('Escape');
  await see('.search .card.selected');
  console.log('The search types as in the client, and a channel that it finds starts');
}

/** Live TV has its tabs and tools before its channels, and every tab can be reached whatever becomes of them. */
async function checkLive() {
  const sections = ['Guide', 'Programmes', 'Channels', 'Recordings', 'Schedule', 'Series'];
  await reload();
  await see('.home .card.selected');
  await goTo('Live TV');
  late = /^GET \/LiveTv/;
  await press('Enter');
  await see('.live-tv .empty .fins');
  assert.deepEqual(await all('.sub-bar .button'), sections);
  await press('Up', 'Up', 'Right', 'Enter');
  await see('.live-section .empty.selected .fins');
  assert.equal(await text('.sub-bar .current'), 'Programmes');
  await letGo();
  await see('.live-section .card.selected');

  refused = /^GET \/LiveTv/;
  status = 500;
  await press('Up', 'Right', 'Right', 'Enter');
  await isLit('Try again');
  await press('Up');
  await isLit('Recordings');
  await press('Left', 'Left', 'Left', 'Enter');
  await see('.live-tv');
  refused = null;
  bare = /^GET \/LiveTv\/Programs/;
  await press('Up', 'Up', 'Right', 'Enter');
  await wait(async () => (await text('.empty.selected')) === 'The guide has nothing here at the moment.');
  await press('Enter', 'Up');
  await isLit('Programmes');
  bare = null;

  // Without the server each tab goes on by itself, and nothing moves while it asks.
  status = 503;
  for (const [place, tab] of ['Recordings', 'Schedule'].entries()) {
    refused = /^GET \/LiveTv/;
    await press(...Array(place ? 1 : 2).fill('Right'), 'Enter');
    await isLit('Try again');
    assert.equal(await text('.sub-bar .current'), tab);
    await run("window.before = document.querySelector('.live-section')");
    if (!place) {
      const count = it.server.requests.length;
      await wait(() => it.server.requests.slice(count).some(path => path.startsWith('/LiveTv/')));
      await rest(300);
      await isLit('Try again');
    }
    refused = null;
    await see('.live-section .card.selected, .live-section .empty.selected, .live-section .planned.selected');
    assert.ok(await run('before.isConnected'));
    await press('Up');
    await isLit(tab);
  }

  // Whoever is on the places stays there when something is planned on another device.
  await press('Up');
  await isLit('Live TV');
  await run("window.before = document.querySelector('.live-section')");
  for (const line of it.lines) line.say({ MessageType: 'TimerCreated', Data: { Id: 'x', ProgramId: 'y' } });
  await wait('!before.isConnected');
  await isLit('Live TV');
  assert.equal(await run("document.querySelectorAll('.selected').length"), 1);
  console.log('Live TV has its tabs while it loads, after it failed and with nothing in it');
}

try {
  await see('.home .card.selected');
  await checkHome();
  await checkStart();
  await checkLate();
  await checkFace();
  await checkSearch();
  await checkLive();
  assert.deepEqual(page.problems, []);
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/waiting-problem.png`);
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
