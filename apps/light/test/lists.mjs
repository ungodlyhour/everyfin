// Lists that change while somebody is in them: another device takes something out, or the server tells of what has nothing
// to do with them.
import assert from 'node:assert/strict';
import { clock } from './hands.mjs';
import { walk } from './menus_walk.mjs';

const LIST = 'c'.repeat(32);

/** Puts [count] titles like [like] into the library, with what [holds] them under the name of Aaa. */
function add(it, count, { like = 'Morning Mood', type = 'Playlist', word = 'Song' } = {}) {
  const { items, all } = it.answers.library;
  const model = all.find(one => one.Name === like);
  const holder = all.find(one => one.Type === type && (type !== 'Playlist' || (one.Name === 'Quiet Evening') === (word === 'Song')));
  const Holds = Array.from({ length: count }, (_, i) => {
    const Id = 'a' + String(i + 1).padStart(31, '0');
    const Name = `${word} ${String(i + 1).padStart(3, '0')}`;
    items.set(Id, { ...model, Id, Name, SortName: Name, ParentId: 'nowhere', ...(model.Source && { Source: { ...model.Source, Id } }) });
    return Id;
  });
  items.set(LIST, { ...holder, Id: LIST, Name: 'Aaa', SortName: 'aaa', Holds });
  return items.get(LIST);
}

const order = list => list.Holds.map(id => Number(id.slice(1)));

/** What another device did, in the words of the server: something in the library, or a mark on [id]. */
const tell = it => it.lines.forEach(line => line.say({ MessageType: 'LibraryChanged', Data: { FoldersAddedTo: [], FoldersRemovedFrom: [], ItemsAdded: [], ItemsRemoved: [], ItemsUpdated: [], CollectionFolders: [] } }));
const markOther = it => it.lines.forEach(line => line.say({ MessageType: 'UserDataChanged', Data: { UserId: it.server.people[0].Id, UserDataList: [{ ItemId: 'other', Key: 'other' }] } }));

/** The entries on the page from the top: one that is lit begins with >, one that is carried with ^, and one without a name is blank. */
const ENTRIES = `Array.from(document.querySelectorAll('.playlist .entry')).sort((a, b) => parseInt(a.style.top) - parseInt(b.style.top))
  .map(one => (one.classList.contains('selected') ? '>' : '') + (one.classList.contains('lifted') ? '^' : '') + ((one.querySelector('.name') || {}).textContent || 'blank'))`;

async function open({ find, goToPlace, press, rest, see }, place, page) {
  await goToPlace(place);
  await see('.grid .card.selected');
  await find('Right', 'Aaa');
  await press('Enter');
  await see(page);
  await rest(400);
}
const openList = app => open(app, 'Playlists', '.playlist .entry.selected');

/** Keeps the answers to what [late] is about for so many ms, and refuses what is [refused]. */
function slow() {
  const state = { late: null, ms: 0, refused: null, asked: [] };
  return Object.assign(state, {
    reply({ path, search, method, body, headers, json, send, server }) {
      const asked = `${method} ${path}${search}`;
      state.asked.push(asked);
      if (state.refused?.test(asked)) return send(503), true;
      if (!state.late?.test(asked)) return false;
      setTimeout(() => server.answer({ method, path, search, body, headers: new Headers(headers) }).then(answer => json(answer.json)), state.ms);
      return true;
    },
  });
}

/** Notes everything that [what] on the page is, one frame after the other. */
const watch = what => `(() => { window.seen = []; (function see() { const now = JSON.stringify(${what}); if (now !== seen[seen.length - 1]) seen.push(now); requestAnimationFrame(see); })(); })()`;
const seen = async run => (await run('seen')).map(one => JSON.parse(one));

const walks = [
  walk('The last entry of a part goes, and those before it are there', async app => {
    const { choose, it, openMenu, run, text, wait } = app;
    const list = add(it, 61);
    await openList(app);
    await openMenu();
    await choose('Move to the end');
    await wait(async () => (await run(ENTRIES)).includes('>Song 001'));
    assert.equal(order(list).at(-1), 1);
    await openMenu();
    await choose('Remove from this playlist');
    await wait(async () => (await text('.playlist .facts')).startsWith('60 items'));
    await wait(async () => (await run(ENTRIES)).includes('>Song 061'));
    assert.ok(!(await run(ENTRIES)).includes('blank'));
  }),

  walk('Back while an entry is on its way to the end leads to the start, and that is there', async app => {
    const { choose, it, openMenu, press, rest, run, see } = app;
    add(it, 200);
    await openList(app);
    await openMenu();
    await choose('Move to the end');
    await see('.held');
    await press('Escape');
    await rest(2500);
    const entries = await run(ENTRIES);
    assert.ok(entries.length > 5 && !entries.some(one => one.endsWith('blank')), entries.join());
  }, slowed(/^POST \/Playlists\/.*\/Move/, 600)),

  (() => {
    const server = slow();
    return walk('A long list stays as it is when something else was marked', async app => {
      const { it, press, rest, run } = app;
      add(it, 130);
      await openList(app);
      for (let i = 0; i < 57; i++) await press('Down');
      await rest(800);
      Object.assign(server, { late: /^GET \/Playlists\/c+\/Items/, ms: 300 });
      await run(`document.querySelector('.playlist').isOld = true; ${watch(ENTRIES)}`);
      server.asked.length = 0;
      markOther(it);
      await rest(3500);
      assert.ok(server.asked.some(one => /^GET \/Playlists\/c+\/Items/.test(one)), 'It was asked for once more');
      assert.equal((await seen(run)).length, 1, 'Nothing has changed in sight');
      assert.ok(await run("document.querySelector('.playlist').isOld"));
      for (let i = 0; i < 9; i++) await press('Down');
      await rest(900);
      const entries = await run(ENTRIES);
      assert.ok(entries.includes('>Song 067') && !entries.includes('blank'), entries.join());
    }, server);
  })(),

  walk('An entry that somebody carries stays with them when another one goes', async app => {
    const { choose, it, openMenu, press, rest, run, wait } = app;
    const list = add(it, 5);
    await openList(app);
    await press('Down', 'Down', 'Down', 'Down');
    await openMenu();
    await choose('Move');
    await wait(async () => (await run(ENTRIES)).includes('>^Song 005'));
    list.Holds.splice(1, 1);
    tell(it);
    await rest(2600);
    assert.ok((await run(ENTRIES)).includes('>^Song 005'));
    await press('Up');
    await rest(200);
    assert.deepEqual(await run(ENTRIES), ['Song 001', 'Song 002', 'Song 003', '>^Song 005', 'Song 004']);
    await press('Escape');
    await wait(async () => JSON.stringify(await run(ENTRIES)) === JSON.stringify(['Song 001', 'Song 003', 'Song 004', '>Song 005']));
    await press('Up');
    await rest(200);
    assert.deepEqual(await run(ENTRIES), ['Song 001', 'Song 003', '>Song 004', 'Song 005'], 'Nobody carries anything any more');
    assert.deepEqual(order(list), [1, 3, 4, 5]);
  }),

  (() => {
    const server = slow();
    return walk('Play does nothing while an entry is carried', async app => {
      const { choose, it, openMenu, press, rest, run } = app;
      add(it, 5, { like: 'Spring', word: 'Film' });
      await openList(app);
      await openMenu();
      await choose('Move');
      await press('Down', 'Down', 'MediaPlayPause');
      await rest(600);
      assert.ok((await run(ENTRIES)).includes('>^Film 001'));
      assert.ok(!server.asked.some(one => one.includes('/PlaybackInfo')));
    }, server);
  })(),

  (() => {
    const server = slow();
    return walk('What was moved stays so when the list cannot be had right after it, and OK plays what is lit', async app => {
      const { choose, gone, it, openMenu, press, rest, run, see, text, wait } = app;
      const list = add(it, 8);
      await openList(app);
      await press('Down');
      await openMenu();
      await choose('Move');
      await press('Down', 'Down');
      server.refused = /^GET \/Items\/c+/;
      await press('Enter');
      await wait(() => order(list)[3] === 2);
      await gone('.held');
      const isMoved = async () => (await run(ENTRIES)).slice(0, 5).join() === 'Song 001,Song 003,Song 004,>Song 002,Song 005';
      assert.ok(await isMoved());
      await press('Enter');
      await see('.listening');
      assert.match(await text('.listening'), /Song 002/);
      await press('Escape');
      await gone('.listening');
      await press('MediaStop');
      server.refused = null;
      await wait(async () => await isMoved());
      await rest(5500);
      assert.ok(await isMoved());
      await press('Down');
      await rest(200);
      assert.ok((await run(ENTRIES)).includes('>Song 005'));
    }, server);
  })(),

  (() => {
    const server = slow();
    return walk('A move that the server refuses leaves the list as it was, and what is lit is what OK means', async app => {
      const { choose, gone, it, openMenu, press, rest, run, toast, wait } = app;
      const list = add(it, 6);
      await openList(app);
      await press('Down');
      await openMenu();
      await choose('Move');
      await press('Down', 'Down');
      server.refused = /^POST \/Playlists\/.*\/Move/;
      await press('Enter');
      await wait(() => server.asked.some(one => server.refused.test(one)));
      await gone('.held');
      await rest(300);
      assert.deepEqual(await run(ENTRIES), ['Song 001', '>Song 002', 'Song 003', 'Song 004', 'Song 005', 'Song 006']);
      await press('Down');
      await openMenu();
      await choose('Remove from this playlist');
      await wait(() => list.Holds.length === 5);
      assert.deepEqual(order(list), [1, 2, 4, 5, 6]);
    }, server);
  })(),

  walk('An entry stands where somebody put it, also when another device took out the first meanwhile', async app => {
    const { choose, it, openMenu, press, rest, run, wait } = app;
    const list = add(it, 6);
    await openList(app);
    await press(...Array(5).fill('Down'));
    await openMenu();
    await choose('Move');
    await press('Up', 'Up', 'Up');
    await wait(async () => (await run(ENTRIES)).join().startsWith('Song 001,Song 002,>^Song 006,Song 003'));
    list.Holds.shift();
    tell(it);
    await rest(2600);
    await press('Enter');
    await wait(async () => (await run(ENTRIES)).join() === 'Song 002,>Song 006,Song 003,Song 004,Song 005');
    assert.deepEqual(order(list), [2, 6, 3, 4, 5]);
  }),

  ...[['Playlists', 'playlist', {}, 85, 2500, 20], ['Collections', 'collection', { like: 'Spring', type: 'BoxSet', word: 'Film' }, 12, 1200, 70]].map(([place, what, made, steps, ms, pace]) => {
    const server = slow();
    return walk(`Whoever flies down a long ${what} while it is asked for once more gets what is there`, async app => {
      const { it, lit, press, rest, wait } = app;
      add(it, 520, made);
      await open(app, place, what === 'playlist' ? '.playlist .entry.selected' : '.detail .actions .selected');
      for (let i = 0; i < 8; i++) await press('Down'), await rest(60);
      await rest(600);
      Object.assign(server, { late: /^GET \/(Playlists\/c+\/Items|Items\?.*parentId=c{32}.*startIndex=[1-9])/i, ms });
      markOther(it);
      await wait(() => server.asked.filter(one => /^GET \/Items\/c+/.test(one)).length > 1);
      for (let i = 0; i < steps; i++) await press('Down'), await rest(pace);
      await wait(async () => /^(Song|Film) \d/.test(await lit() ?? ''), 9000);
      await rest(400);
      assert.match(await lit(), /^(Song|Film) \d/);
    }, server);
  }),

  (() => {
    const server = slow();
    return walk('OK counts also when the list changes while it is down', async app => {
      const { down, it, press, rest, see, text, up, wait } = app;
      const list = add(it, 9);
      await openList(app);
      await press('Down');
      Object.assign(server, { late: /^GET \/Playlists\/c+\/Items/, ms: 250 });
      server.asked.length = 0;
      list.Holds.pop();
      tell(it);
      await wait(() => server.asked.some(one => server.late.test(one)));
      await down('Enter');
      await rest(400);
      assert.match(await text('.playlist .facts'), /^9 items/, 'The page waits');
      await up('Enter');
      await see('.listening');
      assert.match(await text('.listening'), /Song 002/);
    }, server);
  })(),

  walk('The screensaver stays on while the list below it changes, and the list is right afterwards', async app => {
    const { it, press, rest, run, see, text } = app;
    const list = add(it, 5);
    await openList(app);
    await run('skip(3600000)');
    await see('.saver');
    list.Holds.shift();
    tell(it);
    await rest(3000);
    assert.ok(await run("!!document.querySelector('.saver')"));
    await press('Down');
    await app.gone('.saver');
    await app.wait(async () => (await text('.playlist .facts')).startsWith('4 items'));
    assert.deepEqual(await run(ENTRIES), ['>Song 002', 'Song 003', 'Song 004', 'Song 005']);
    // The sample server knows nothing of what the screensaver asks for.
    it.answers.unanswered.length = 0;
  }, { early: clock }),

  walk('A list goes from a song to a film and on to another song, over its own page', async app => {
    const { gone, it, leaveVideo, lit, press, see, text, wait } = app;
    const list = add(it, 1);
    const of = name => it.answers.library.all.find(one => one.Name === name).Id;
    const [song] = list.Holds;
    list.Holds = [song, of('Spring'), song, of('Sintel')];
    await openList(app);
    const before = await lit();
    await press('Enter');
    await see('.listening .playPause.selected');
    await press('MediaTrackNext');
    await see('.watch');
    await wait('tv.state === "playing"');
    assert.equal(await text('.watch-name'), 'Spring');
    await gone('.listening');
    await press('MediaTrackNext');
    await see('.listening .playPause.selected');
    await gone('.watch');
    await press('MediaTrackNext');
    await see('.watch');
    await wait('tv.state === "playing"');
    assert.equal(await text('.watch-name'), 'Sintel');
    await leaveVideo();
    await see('.playlist .entry.selected');
    assert.equal(await lit(), before);
  }, { onTv: true }),

  walk('In a collection the remote stays on its title when another row comes or goes', async app => {
    const { it, lit, press, rest, run, text, wait } = app;
    const list = add(it, 0, { type: 'BoxSet' });
    const of = name => it.answers.library.all.find(one => one.Name === name).Id;
    const on = async () => `${await text('.row.active .row-title')}: ${(await lit()).split('\n')[0]}`;
    list.Holds = ['Caminandes', 'Llama Drama', 'Gran Dillama'].map(of);
    await open(app, 'Collections', '.detail .actions .selected');
    await press('Down');
    await rest(150);
    await press('Down');
    await rest(150);
    await press('Right');
    await rest(200);
    const before = await on();
    assert.match(before, /^Episodes/);
    const isAnew = async () => {
      await run("document.querySelector('.detail').isOld = true");
      tell(it);
      await wait("!document.querySelector('.detail').isOld");
      assert.equal(await on(), before);
    };
    list.Holds.push(of('Spring'));
    await isAnew();
    list.Holds.pop();
    await isAnew();
  }),

  walk('A collection of films keeps the remote on its film when a series comes, and when that goes', async app => {
    const { it, lit, press, rest, see, wait, gone } = app;
    const list = add(it, 9, { like: 'Spring', type: 'BoxSet', word: 'Film' });
    const films = [...list.Holds];
    await open(app, 'Collections', '.detail .actions .selected');
    await press('Down');
    await rest(200);
    await press('Right', 'Right');
    assert.match(await lit(), /^Film 003/);
    list.Holds = [...films, it.answers.library.all.find(one => one.Name === 'Caminandes').Id];
    tell(it);
    await see('.detail .row-title');
    await wait(async () => /^Film 003/.test(await lit()));
    list.Holds = films;
    tell(it);
    await gone('.detail .row-title');
    await wait(async () => /^Film 003/.test(await lit()));
  }),

  (() => {
    const server = slow();
    return walk('A collection of hundreds does not blink when something else was marked', async app => {
      const { it, press, rest, run } = app;
      add(it, 520, { like: 'Spring', type: 'BoxSet', word: 'Film' });
      await open(app, 'Collections', '.detail .actions .selected');
      for (let i = 0; i < 20; i++) {
        await press('Down');
        await rest(60);
      }
      await rest(700);
      Object.assign(server, { late: /^GET \/Items\?.*parentId=c{32}/i, ms: 250 });
      await run(watch("[document.querySelectorAll('.collection .card').length, (document.querySelector('.selected') || {}).innerText]"));
      server.asked.length = 0;
      markOther(it);
      await rest(3500);
      assert.ok(server.asked.some(one => server.late.test(one)), 'It was asked for once more');
      assert.equal((await seen(run)).length, 1, JSON.stringify(await seen(run)));
    }, server);
  })(),
];

function slowed(late, ms) {
  return Object.assign(slow(), { late, ms });
}

await Promise.all(walks);
