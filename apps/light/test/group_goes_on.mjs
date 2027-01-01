// What a group goes on with while somebody is anywhere in the app: a film, a channel or a song, one after the other.
import assert from 'node:assert/strict';
import { goOnWith, isOn, leave, look, openGroups, startGroup, welcome, world } from './group_walk.mjs';
import { ordinary, walk } from './menus_walk.mjs';

/** How long they stay without a press. */
const CONTROLS = 4000;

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

await walk('A TV that was away for a moment has the channel of the group again', async app => {
  const { it, rest, run, see, toast } = app;
  await startGroup(app);
  await goOnWith(app, 'channel');
  await welcome(it, 'Sam', async sam => {
    await openGroups(sam);
    await sam.press('Enter');
    await sam.see('.live-tv');
    await isOn(sam);
    await run('visible(false)');
    await app.wait("tv.state === 'none'");
    await app.wait(() => it.lines.size === 1);
    it.groups.sweep();
    await sam.says('Alex left');
    await rest(1000);
    await run('visible(true)');
    await toast("You are back in Alex's group");
    await see('.live-tv .live-strip');
    await isOn(app);
    await goOnWith(app, 'film');
    await isOn(sam);
  });
}, world());

await walk('A channel of a group that has ended meanwhile gives way to the guide', async app => {
  const { gone, it, run, see, toast } = app;
  await startGroup(app);
  await goOnWith(app, 'channel');
  await run('visible(false)');
  await app.wait("tv.state === 'none'");
  await app.wait(async () => (it.groups.sweep(), !it.groups.all.length));
  await run('visible(true)');
  await toast('The group has ended');
  await gone('.live-strip');
  await see('.home .selected');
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
