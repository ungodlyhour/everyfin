// What a group goes on with while somebody is anywhere in the app: a film, a channel or a song, one after the other.
import assert from 'node:assert/strict';
import { isOn, openGroups, startGroup, world } from './group_walk.mjs';
import { ordinary, walk } from './menus_walk.mjs';

/** How long they stay without a press. */
const CONTROLS = 4000;
const PAGES = { film: 'watch', 'another film': 'watch', channel: 'live-tv', album: 'listening', 'another album': 'listening' };

/** Somebody else in the group has chosen this. */
function choose(it, kind) {
  const { library, people, recorded } = it.answers;
  const film = name => [library.all.find(one => one.Name === name).Id];
  const album = name => library.all.filter(one => one.Type === 'Audio' && one.Album === name).map(one => one.Id);
  const queues = {
    film: () => film('Spring'),
    'another film': () => film('Big Buck Bunny'),
    channel: () => [recorded.channels[2].Id],
    album: () => album('Goldberg Variations'),
    'another album': () => album('Peer Gynt'),
  };
  const headers = { authorization: people.find(one => one.Name === 'Alex').token };
  const body = { PlayingQueue: queues[kind](), PlayingItemPosition: 0, StartPositionTicks: 0 };
  it.groups.answer({ method: 'POST', path: '/SyncPlay/SetNewQueue', headers, body });
}

/** The layers that are in sight, and the one in front where a menu would be. */
const look = ({ run }) => run(`(() => {
  const nameOf = layer => layer?.className.split(' ')[0];
  const layers = Array.from(document.querySelectorAll('#screen > *')).filter(one => one.className && !one.matches('.toasts, .corner'));
  return {
    all: layers.filter(one => getComputedStyle(one).display !== 'none').map(nameOf),
    front: nameOf(document.elementFromPoint(innerWidth * 0.8, innerHeight / 2).closest('#screen > *')),
  };
})()`);

/** Each of them has the screen and the remote for itself. */
async function goOnWith(app, ...kinds) {
  const { all, it, wait } = app;
  for (const kind of kinds) {
    choose(it, kind);
    const page = PAGES[kind];
    try {
      await wait(async () => (await look(app)).front === page && it.groups.all[0].state === 'Playing');
    } catch (error) {
      throw Error(`The ${kind} is not in front, but ${JSON.stringify(await look(app))}`, { cause: error });
    }
    await isOn(app);
    if (page === 'listening') {
      await app.see('.listening .controls .selected');
      assert.equal((await all('.selected')).length, 1);
    } else {
      assert.deepEqual((await look(app)).all, [page], 'the picture is below the app');
    }
  }
}

/** Leads back from what plays, and returns what has the remote there. */
async function leave({ gone, leaveVideo, lit, press, run }) {
  if (await run('!!document.querySelector(".watch")')) {
    await leaveVideo();
  } else {
    await press('Escape');
    await gone('.listening');
  }
  return lit();
}

async function openSintel({ find, goTo, press, see }) {
  await press('Down');
  await goTo('Continue watching');
  await find('Right', 'Sintel');
  await press('Enter');
  await see('.detail .play.selected');
}

await walk('A film, a channel and an album follow each other in any order, over the page that somebody is on', async app => {
  const { press, see } = app;
  await startGroup(app);
  await openSintel(app);
  await press('Right');
  const lit = await app.lit();
  await goOnWith(app, 'film', 'album', 'channel', 'another film', 'channel', 'album');
  assert.equal(await leave(app), lit);
  await see('.detail .corner .music-strip');
  await goOnWith(app, 'film');
  assert.equal(await app.text('.watch-name'), 'Spring');
  assert.equal(await leave(app), lit);
}, world());

await walk('What somebody has open is still there after a film and a song of the group', async app => {
  const { choose, gone, goTo, isLit, openMenu, press, see } = app;
  const isKept = async () => {
    const lit = await app.lit();
    await goOnWith(app, 'film', 'album');
    assert.equal(await leave(app), lit);
  };
  const openMore = async () => {
    for (let i = 0; i < 9 && !await app.run('!!document.querySelector(".listening .more.selected")'); i++) await press('Right');
    await press('Enter');
    await see('.listening .drawer .selected');
  };
  await startGroup(app);
  await openGroups(app);
  await isKept();
  await press('Escape', 'Down');
  await goTo('Continue watching');
  await openMenu();
  await isKept();
  await choose('About the file');
  await see('.story');
  await isKept();
  await goOnWith(app, 'another album');
  await openMore();
  await choose('Play on another device');
  await see('.listening .drawer .selected');
  await press('Escape', 'Escape');
  await gone('.listening');
  await press('Escape');
  await gone('.story');

  // The song that plays is on the way.
  await press(...Array(12).fill('Up'), 'Enter');
  await see('.listening .playPause.selected');
  await openMore();
  await choose('About the file');
  await see('.story');
  await goOnWith(app, 'album');
  await gone('.story');
  await press('Escape');
  await gone('.listening');
  await press('Down');
  await isKept();
  await see('.home .card.selected.enlarged');
  await press('Enter');
  await see('.detail .play.selected');
  await press('Up', 'Up', 'Up', 'Right');
  await see('.detail .corner.selected');
  await press('Enter');
  await see('.who .selected');
  await choose('Manage people');
  await see('.people .face.selected');
  await isKept();
  await press('Escape');
  await isLit('');
  await see('.detail .corner.selected');
}, world());

await walk('The guide that a channel was chosen from is there again after what the group goes on with', async app => {
  const { find, goToPlace, it, press, see, text, wait } = app;
  const show = ordinary(it);
  const channel = it.answers.recorded.channels.find(({ Name }) => Name === show.channel).Id;
  const tune = async () => {
    await press('Enter');
    await see('.live-tv.tuned');
    await wait(() => it.groups.all[0].queue[0]?.ItemId === channel && it.groups.all[0].state === 'Playing');
    await isOn(app);
  };
  await startGroup(app);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  for (const kinds of [['film'], ['album'], ['album', 'channel', 'film']]) {
    await tune();
    await goOnWith(app, ...kinds);
    await leave(app);
    await see('.guide .live-cell.selected');
    assert.equal(await text('.navigation .current'), 'Live TV');
  }
}, world());

await walk('The controls stay as they are below what somebody has opened from them', async app => {
  const { find, goTo, goToPlace, isLit, it, leaveVideo, press, rest, see } = app;
  const openPanel = async () => {
    await find('Right', 'More');
    await press('Enter');
    await see('.drawer .selected');
    await find('Down', 'Watch together');
    await press('Enter');
    await see('.drawer .glyph.settings');
  };
  const isBack = async () => {
    await rest(CONTROLS + 500);
    await press('Escape');
    await isLit('More');
    await see('.has-bar');
    await press('Enter');
    await see('.drawer .selected');
    await press('Escape');
    await rest(CONTROLS + 500);
    await app.gone('.has-bar');
  };
  await goTo('Continue watching');
  await press('MediaPlayPause');
  await see('.watch');
  await isOn(app);
  await press('Down');
  await openPanel();
  await isBack();
  await leaveVideo();

  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', ordinary(it).now);
  await press('Enter');
  await see('.live-tv.tuned');
  await isOn(app);
  await press('Enter', 'Down');
  await openPanel();
  await isBack();
}, world());

/** Keeps in mind what waits for its time. */
const waits = `(() => {
  const all = window.waits = new Map(), set = setTimeout.bind(window), clear = clearTimeout.bind(window);
  window.setTimeout = (work, time, ...more) => {
    const timer = set((...given) => { all.delete(timer); work(...given); }, time, ...more);
    all.set(timer, time);
    return timer;
  };
  window.clearTimeout = timer => { all.delete(timer); clear(timer); };
})();`;

await walk('Nothing of the page below a film goes on once somebody else is there', async app => {
  const { choose, find, press, rest, run, see } = app;
  await startGroup(app);
  await goOnWith(app, 'film');
  await press('Down');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await choose('Switch person');
  await see('.people .face.selected');
  await rest(CONTROLS + 500);
  assert.deepEqual(await run('Array.from(window.waits.values()).filter(time => time <= 60000)'), [], 'The clock of the bar waits for the next minute');
}, world({ early: waits }));
