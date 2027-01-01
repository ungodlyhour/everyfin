// Watching together: two people at a TV each, in a group that a pretended server leads.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { clock, handsOn } from './hands.mjs';
import { Groups } from './group_server.mjs';
import { ordinary, walk } from './menus_walk.mjs';
import { television } from './watch_tv.mjs';

const BADGE = '.group-badge:not([hidden])';

/** A server with groups, in which everybody [may] start one. */
const world = ({ may = () => 'CreateAndJoinGroups', ...more } = {}) => ({
  onTv: true,
  ...more,
  reply({ method, path, search, headers, body, json, send, server, state }) {
    if (path === '/Users/Me') {
      server.answer({ method, path, search, headers: new Headers(headers) }).then(({ json: person }) => json({ ...person, Policy: { ...person.Policy, SyncPlayAccess: may(person) } }));
      return true;
    }
    state.groups ??= new Groups({ lines: state.lines, people: state.server.people });
    const answer = state.groups.answer({ method, path, headers, body });
    if (answer === undefined) return false;
    answer?.status ? send(answer.status) : answer ? json(answer) : send(204);
    return true;
  },
});

/** Somebody else, at another TV. */
async function welcome(it, name, steps) {
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: `(${television})(true);` + it.signIn([name]) });
  const hands = handsOn(page);
  try {
    await hands.see('.home .card.selected');
    await steps({ ...hands, page });
  } finally {
    await page.close();
  }
}

const asked = (it, what, who) => it.groups.asked.filter(one => one.what === what && (!who || one.who === who));
const told = (it, what, who, count = 1) => async () => asked(it, what, who).length >= count;

/** From the face to the groups. */
async function openGroups(hands) {
  const { press, run, see, text, wait } = hands;
  for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
  await press(...Array(12).fill('Left'), 'Enter');
  await see('.drawer .selected');
  await wait(async () => (await text('.drawer .selected')).startsWith('Watch together'));
  await press('Enter');
  await see('.drawer .glyph.settings');
}

const isOn = (app, state) => app.wait(`tv.state === '${state}'`);

await walk('Somebody starts a group on the TV, and somebody else joins the film from another TV', async app => {
  const { all, gone, goTo, isLit, it, press, rest, run, see, shot, text, toast, wait } = app;
  assert.ok(!it.groups.asked.length, 'nobody asks for groups before somebody wants one');
  await openGroups(app);
  assert.equal(await text('.group-words'), 'Nobody is watching together right now.');
  await shot('none');
  await press('Enter');
  await toast("You joined Alex's group");
  await isLit('');
  await press('Right');
  await see('.navigation .to-group.selected');
  await shot('joined');
  await press('Enter');
  await wait(async () => (await text('.group-words'))?.startsWith("Alex's group"));
  assert.match(await text('.group-words'), /Alex\s+Choose something to watch/);
  assert.deepEqual(await all('.drawer .option-label'), ['Leave the group', 'Settings']);
  await shot('own');
  await press('Escape');
  await see('.navigation .to-group.selected');

  await press('Down');
  await goTo('Continue watching');
  await press('MediaPlayPause');
  await see('.watch');
  await isOn(app, 'playing');
  await wait(told(it, 'Ready', 'Alex'));
  assert.equal(asked(it, 'SetNewQueue').length, 1);

  await welcome(it, 'Sam', async sam => {
    await openGroups(sam);
    assert.deepEqual(await sam.all('.drawer .option-words'), ["Alex's group\nPlaying  ·  Alex", 'Start a group\nOthers can join it from their own screens', 'Settings']);
    await sam.press('Enter');
    await sam.see('.watch');
    await sam.wait(told(it, 'Ready', 'Sam'));
    await isOn(sam, 'playing');
    await toast('Sam joined');
    await isOn(app, 'playing');

    await rest(500);
    await press('MediaPause');
    await isOn(app, 'paused');
    await isOn(sam, 'paused');
    await sam.see(BADGE);
    assert.equal(await sam.text(BADGE), 'Paused  ·  Alex, Sam');
    await shot('paused');
    await sam.press('MediaPlayPause');
    await isOn(app, 'playing');
    await isOn(sam, 'playing');

    await sam.press('MediaStop');
    await sam.gone('.watch');
    await sam.see('.navigation .selected .avatar');
    await isOn(app, 'playing');
  });
  await press('MediaStop');
  await gone('.watch');
  await toast('The group plays on without you. Come back with the group button at the top.');
}, world());

async function goToMusic({ press, run, see, text }) {
  for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
  for (let i = 0; i < 20 && await text('.navigation .selected') !== 'Music'; i++) await press('Right');
  await press('Enter');
  await see('.library .card.selected');
}

/** Joins the only group there is. */
async function join(hands) {
  await openGroups(hands);
  await hands.press('Enter');
  await hands.see('.navigation .to-group, .watch, .live-tv');
}

await walk('What not everybody may watch does not come, and the page does not wait for it', async app => {
  const { gone, goTo, it, press, see, toast } = app;
  await openGroups(app);
  await press('Enter');
  await see('.navigation .to-group');
  it.groups.refuses = () => true;
  await press('Down');
  await goTo('Continue watching');
  await press('Enter');
  await see('.detail .play.selected');
  await press('Enter');
  await see('.watch');
  await toast('Someone in the group may not watch that');
  await gone('.watch');
  await see('.detail .play.selected');

  // Stop is for what is on its way, and the group is not in the way of anything else.
  await press('Enter');
  await see('.watch');
  await press('MediaStop');
  await gone('.watch');
  await see('.detail .play.selected');
}, world());

await walk('A film comes over the page that somebody is on, and leads back to it', async app => {
  const { choose, find, gone, goTo, isLit, it, openMenu, press, see, shot, text, wait } = app;
  await openGroups(app);
  await press('Enter');
  await see('.navigation .to-group');
  await press('Down');
  await goTo('Continue watching');
  await find('Right', 'Sintel');
  await press('Enter');
  await see('.detail .play.selected');
  await press('Right');
  const lit = await app.lit();

  await welcome(it, 'Sam', async sam => {
    await join(sam);
    await sam.press('Down');
    await sam.see('.home .card.selected');
    await sam.press('MediaPlayPause');
    await sam.see('.watch');
    await see('.watch.covering');
    await isOn(app, 'playing');
    await shot('came');
    assert.equal(await app.run('getComputedStyle(document.querySelector(".detail")).display'), 'none', 'the picture is below the app');
    await press('Escape', 'Escape');
    await gone('.watch');
    await isLit(lit);

    // There is a way back to where the others are, also from a page without the bar.
    await press('Up', 'Up', 'Up');
    await see('.detail .corner.selected');
    await press('Enter');
    await see('.who .selected');
    await wait(async () => (await app.all('.who .option-words')).includes("Watch together\nAlex's group"));
    await choose('Watch together');
    await isLit('Watch along again');
    await shot('comeback');
    await press('Enter');
    await see('.watch');
    await isOn(app, 'playing');
    await press('Down');
    await find('Right', 'More');
    await press('Enter');
    await see('.drawer .selected');
    await find('Down', 'Watch together');
    assert.equal(await text('.drawer .selected .option-detail'), "Alex's group");
    await press('Enter');
    await isLit('Leave the group');
    await shot('over-video');
    await press('Enter');
    await app.toast("You left Alex's group");
    await isOn(app, 'playing');
    await gone(BADGE);
    await sam.press('MediaPause');
    await sam.wait(told(it, 'Pause', 'Sam'));
    await app.rest(700);
    await isOn(app, 'playing');
  });
}, world());

await walk('A channel and a song are for everybody in the group as well', async app => {
  const { find, gone, goToPlace, it, press, rest, see, shot, text, wait } = app;
  const show = ordinary(it);
  await openGroups(app);
  await press('Enter');
  await see('.navigation .to-group');
  await welcome(it, 'Sam', async sam => {
    await join(sam);
    await goToPlace('Live TV');
    await see('.guide .live-cell.selected');
    await find('Down', show.now);
    await press('Enter');
    await see('.live-tv.tuned');
    await isOn(app, 'playing');
    await sam.see('.live-tv.tuned');
    await isOn(sam, 'playing');
    assert.match(await sam.text('.live-info'), new RegExp(show.channel));
    assert.equal(asked(it, 'SetNewQueue').length, 1, 'the channel is not sent back to the group');
    await sam.press('MediaPause');
    await isOn(app, 'paused');
    await see(BADGE);
    await shot('channel');
    await press('MediaPlayPause');
    await isOn(sam, 'playing');
    await isOn(app, 'playing');

    // The group goes on with a film, which comes over the guide.
    await sam.press('MediaStop');
    await sam.gone('.live-tv');
    await sam.see('.navigation .selected');
    await sam.press('Down');
    await sam.see('.home .card.selected');
    await sam.press('MediaPlayPause');
    await sam.see('.watch');
    await see('.watch.covering');
    await gone('.live-tv.tuned');
    await isOn(app, 'playing');
    await isOn(sam, 'playing');
    assert.equal(await text('.watch-name'), await sam.text('.watch-name'));

    // And with an album, which puts the film away.
    await sam.press('MediaStop');
    await sam.gone('.watch');
    await goToMusic(sam);
    await sam.press('Enter');
    await sam.see('.detail .play.selected');
    await sam.press('Enter');
    await sam.see('.listening .playPause.selected');
    await see('.listening .playPause.selected');
    await gone('.watch');
    assert.equal(await text('.listening .heading'), await sam.text('.listening .heading'));
    await shot('song');
    await press('Enter');
    await sam.wait(told(it, 'Pause', 'Alex'));
    await sam.see('.listening .playPause .play');
    await press('Escape');
    await gone('.listening');
    await see('.guide .live-cell.selected');
    assert.equal(await app.run(`document.querySelectorAll('.watch, .live-tv.tuned').length`), 0);
  });
}, world());
