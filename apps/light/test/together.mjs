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
