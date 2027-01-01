// What somebody sees who may only watch for so long each day.
import assert from 'node:assert/strict';
import { clock } from './hands.mjs';
import { walkLimited } from './limits_walk.mjs';
import { ordinary, walk } from './menus_walk.mjs';

const state = expected => `window.tv?.state === '${expected}'`;
const openFilm = async ({ goTo, press, see }) => {
  await goTo('New in Films');
  await press('Enter');
  await see('.detail .hero .button.selected');
};

await walkLimited('How much is left stands beside the clock, and follows', async app => {
  const { limit, press, run, shot, text, wait } = app;
  await wait(async () => await text('.navigation .time-left') === '48 min left today');
  await shot('time-home');
  Object.assign(limit, { left: 3.2 });
  await run('skip(5 * 60000)');
  // It may have been dark by now.
  await press('Right');
  await wait(async () => await text('.navigation .time-left') === '4 min left today');
  limit.hear({ state: 'over', left: 0 });
  await wait(async () => await text('.navigation .time-left') === 'No time left today');
}, { early: clock, own: { device: { screensaver: 'clock' } } });

await walk('Nobody without a limit sees or costs anything of it', async app => {
  const { it, openMenu, press, rest, run, see } = app;
  for (const line of it.lines) line.say({ MessageType: 'Playstate', Data: { Command: 'Stop' } });
  await openFilm(app);
  await rest(300);
  assert.ok(await run("!document.querySelector('.time-left:not([hidden]), .title-note:not(:empty)')"));
  assert.deepEqual(it.server.requests.filter(path => path.includes('/limits/')), []);
}, { features: { limits: { v: [1], on: true, minutes: null } } });

await walkLimited('A title says why it does not end today, from where somebody goes on', async app => {
  const { find, goTo, limit, press, run, see, shot, text, wait } = app;
  await see('.navigation .time-left:not([hidden])');
  await goTo('Continue');
  await press('Enter');
  await see('.detail .hero .button.selected');
  await wait(async () => await text('.title-note') === 'This takes 24 min. You have 20 min left today.');
  await shot('time-title');
  const top = () => run("document.querySelector('.hero .button').getBoundingClientRect().top");
  const before = await top();
  limit.hear({ state: 'over', left: 0 });
  await wait(async () => await text('.title-note') === "That's it for today. There's more tomorrow.");
  limit.hear({ state: 'on', left: 60 });
  await wait(async () => await text('.title-note') === '');
  assert.ok(await top() < before);
  await see('.hero .button.selected');
}, { left: 20 });

const watchFilm = async app => {
  await app.see('.navigation .time-left:not([hidden])');
  await app.goTo('Continue');
  await app.press('Enter');
  await app.see('.detail .hero .button.selected');
  await app.press('Enter');
  await app.wait(state('playing'));
};

await walkLimited('Little is left while a film plays, and then it waits for more', async app => {
  const { all, gone, limit, press, rest, run, see, shot, text, toast, wait } = app;
  const isOn = button => wait(async () => await text('.time-over .selected') === button);
  await watchFilm(app);
  await press('Down');
  await see('.transport:not([hidden])');
  assert.ok(await run("!document.querySelector('.watch .time-left:not([hidden])')"));
  limit.hear({ left: 10 });
  await toast('10 min left today');
  await wait(async () => await text('.watch .time-left') === '10 min left today');
  const line = await run(`['.watch-names', '.watch .time-left', '.watch .ending'].map(one => document.querySelector(one).getBoundingClientRect()).map(({ left, right, bottom }) => ({ left, right, bottom }))`);
  const [names, left, ending] = line;
  assert.ok(Math.abs(left.bottom - ending.bottom) < 1, JSON.stringify(line));
  assert.ok(left.left - names.right > 20 && ending.left - left.right > 20, JSON.stringify(line));
  await shot('time-controls');
  assert.ok(await run(state('playing')));
  limit.hear({ state: 'finishing', left: 0 });
  await toast('This is the last one for today.');
  assert.ok(await run(state('playing')));

  const at = await run('tv.time');
  limit.end();
  await see('.time-over');
  await wait(async () => (await all('.over-words > :not(.cover):not(.answers)')).join('|') ===
    "That's it for today, Alex|There's more tomorrow. It waits where you stopped.|Spring|2019");
  await isOn('Back');
  assert.deepEqual(await all('.over-words .button'), ['Back']);
  assert.ok(await run("!['playing', 'paused'].includes(tv.state)"));
  await shot('time-over');
  limit.hear({ state: 'on', left: 15 });
  await isOn('Keep watching');
  assert.deepEqual((await all('.over-words > :not(.cover):not(.answers)')).slice(0, 2), ['You have more time, Alex', '15 min left today']);
  await shot('time-more');
  await press('Enter');
  await gone('.time-over');
  await wait(state('playing'));
  assert.ok(Math.abs(await run('tv.time') - at) < 5000, 'It goes on where it was stopped');

  limit.end();
  await see('.time-over');
  await press('Escape');
  await see('.detail .hero .button.selected');
  await wait(async () => await text('.title-note') === "That's it for today. There's more tomorrow.");
  await rest(300);
  assert.ok(await run("!document.querySelector('.time-over')"));

  // Whoever presses Play after that sees the same.
  await press('Enter');
  await see('.time-over');
  await wait(async () => await text('.over-words .type-body') === "There's more tomorrow. It waits where you stopped.");
  await isOn('Back');
  await press('Enter');
  await see('.detail .hero .button.selected');
}, { onTv: true });

await walkLimited('What says that it is over stays as it is while nothing changes', async app => {
  const { limit, press, run, see, text, wait } = app;
  await watchFilm(app);
  limit.end();
  await wait(async () => await text('.over-words .type-body') === "There's more tomorrow. It waits where you stopped.");
  await see('.time-over .cover img');
  await app.rest(300);
  await run("document.querySelectorAll('.time-over .cover img, .time-over .selected').forEach(one => one.isOld = true)");
  const asked = limit.asked.length;
  await run('skip(61000)');
  await wait(() => limit.asked.length > asked);
  await app.rest(300);
  assert.ok(await run("document.querySelector('.time-over .cover img').isOld && document.querySelector('.time-over .selected').isOld"));
  await press('Enter');
  await see('.detail .hero .button.selected');
}, { onTv: true, early: clock, own: { device: { screensaver: 'off' } } });

await walkLimited('The last episode may finish, and the next one waits as well', async app => {
  const { goTo, gone, limit, press, run, see, text, wait } = app;
  await see('.navigation .time-left:not([hidden])');
  await goTo('New in Series');
  await press('Enter');
  await see('.detail .hero .button.selected');
  await press('Enter');
  await wait(state('playing'));
  limit.hear({ state: 'finishing', left: 0 });
  await app.toast('This is the last one for today.');
  await run('tv.move(1790000)');
  assert.ok(await run("!document.querySelector('.offer:not([hidden])')"));
  await run('tv.end()');
  await see('.time-over');
  await wait(async () => await text('.over-words .type-body') === "There's more tomorrow.");
  const [, next] = (await app.text('.over-name.type-small')).split(' · ');
  limit.hear({ state: 'on', left: 60 });
  await gone('.time-over');
  await app.says(next);
  await press('Enter');
  await wait(state('playing'));
}, { onTv: true });

await walkLimited('A channel stops, and Back leads to where it was chosen', async app => {
  const { find, goToPlace, it, limit, press, rest, run, see, text, wait } = app;
  const show = ordinary(it);
  await see('.navigation .time-left:not([hidden])');
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('Enter');
  await wait(state('playing'));
  limit.end();
  await see('.time-over');
  await wait(async () => await text('.over-words .type-body') === "There's more tomorrow.");
  const opened = it.server.live?.opens.length;
  await press('PageUp', 'Up', 7);
  await rest(300);
  assert.equal(await text('.time-over .selected'), 'Back');
  assert.equal(it.server.live?.opens.length, opened);
  await press('Enter');
  await see('.guide .live-cell.selected');
  assert.ok(await run("!document.querySelector('.time-over, .live-tv.tuned')"));
}, { onTv: true });

for (const from of ['the guide', 'a card']) await walkLimited(`The time is over on a channel from ${from}, and the TV was off for a moment`, async app => {
  const { find, gone, goTo, goToPlace, it, limit, press, rest, run, see, wait } = app;
  await see('.navigation .time-left:not([hidden])');
  if (from === 'a card') await goTo('On now');
  else {
    await goToPlace('Live TV');
    await see('.guide .live-cell.selected');
    await find('Down', ordinary(it).now);
  }
  await press('Enter');
  await wait(state('playing'));
  limit.end();
  await see('.time-over');

  await run('visible(false)');
  await rest(500);
  await run('visible(true)');

  await gone('.time-over');
  await see('.guide .live-cell.selected');
  await press('Up', 'Down');
  await see('.guide .live-cell.selected');
}, { onTv: true });

const give = { asked: [], who: [] };
const beside = {
  onTv: true,
  people: ['Alex', 'Sam', 'Robin', 'Kim'],
  own: { pins: { Sam: '1234', Robin: '4321', Kim: '1111' } },
  reply({ method, path, headers, body, json, server }) {
    const person = server.people.find(one => headers.authorization?.includes(one.token));
    if (path === '/Users/Me') {
      const user = server.describePerson(person);
      return json({ ...user, Policy: { ...user.Policy, IsAdministrator: give.who.includes(person.Name) } }), true;
    }
    if (method !== 'POST' || !path.startsWith('/everyfin/api/limits/1/people/')) return false;
    give.asked.push([person.Name, path.split('/')[6] === server.people[0].Id, body.more]);
    Object.assign(give.limit, { state: 'on', left: 15 });
    json({ id: server.people[0].Id, name: 'Alex', minutes: 120, days: {}, rev: '120', today: { state: 'on', minutes: 135, left: 900, next: null, used: 7200, extra: 900 } });
    return true;
  },
};

for (const [what, parents, steps] of [
  ['A parent beside them gives more with a PIN, and it goes on from there', ['Sam'], async ({ press, shot, text, wait }) => {
    await shot('time-ask');
    await press('Enter');
    await wait(async () => await text('.time-over .digits .type-title') === 'PIN for Sam');
    await shot('time-ask-pin');
    await press(1, 2, 3, 5);
    await wait(async () => (await text('.digits-message')) !== '');
    await press('Escape');
    await wait(async () => await text('.time-over .selected') === '15 more minutes');
    assert.deepEqual(give.asked, []);
    await press('Enter');
    await wait(async () => await text('.time-over .digits .type-title') === 'PIN for Sam');
    await press(1, 2, 3, 4);
    await wait(async () => await text('.time-over .selected') === 'Keep watching');
    assert.deepEqual(give.asked, [['Sam', true, 15]]);
    await press('Enter');
    await wait(state('playing'));
  }],
  ['One of several parents says who they are first', ['Sam', 'Robin'], async ({ choose, press, see, text, wait }) => {
    await press('Enter');
    await see('.drawer .selected');
    await choose('Robin');
    await wait(async () => await text('.time-over .digits .type-title') === 'PIN for Robin');
    await press(4, 3, 2, 1);
    await wait(async () => await text('.time-over .selected') === 'Keep watching');
    assert.deepEqual(give.asked, [['Robin', true, 15]]);
  }],
]) {
  await walkLimited(what, async app => {
    Object.assign(give, { asked: [], who: parents, limit: app.limit });
    await watchFilm(app);
    app.limit.end();
    await app.wait(async () => await app.text('.time-over .selected') === '15 more minutes');
    await steps(app);
  }, beside);
}

await walkLimited('The six places come back after a film that ended for today', async app => {
  const { limit, press, rest, run, see, text, wait } = app;
  // Nothing stands above the six places, and the time is known all the same.
  await wait(() => limit.asked.length > 0);
  await press(1);
  await wait(state('playing'));
  limit.hear({ left: 10 });
  await app.toast('10 min left today');
  limit.end();
  await wait(async () => await text('.time-over .selected') === 'Back');
  await rest(300);
  await press('Escape');
  await see('.six .selected');
  const asked = limit.asked.length;
  await run('skip(61000)');
  await wait(() => limit.asked.length > asked);
}, { on: true, start: '.six .selected', onTv: true, early: clock });
