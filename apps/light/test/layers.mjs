// A film of the group, "Pick for us", a PIN and the page about children over each other, and over whatever is below.
import assert from 'node:assert/strict';
import { PEOPLE, family } from './family.mjs';
import { choose, goOnWith, isOn, leave, look, startGroup, world } from './group_walk.mjs';
import { clock } from './hands.mjs';
import { ordinary, walk } from './menus_walk.mjs';
import { picksWorld } from './picks_server.mjs';
import { READY, fromFace, openFilm, pickFrom } from './picks_walk.mjs';

/** A server on which several people watch together, choose together, and have a PIN. */
function everything({ isParent = false, pins = {}, reply, ...more } = {}) {
  const home = isParent ? family() : null;
  const picks = picksWorld({ people: ['Alex', 'Robin', 'Kim', 'Sam'], policy: home?.policy, features: home?.features });
  const shared = world({
    ...picks.world,
    ...more,
    own: { pins },
    reply: request => home && request.path.startsWith(PEOPLE) ? home.reply(request) : picks.world.reply(request),
  });
  return { picks, world: { ...shared, reply: request => reply?.(request) || shared.reply(request) } };
}

/** The group has somebody else, who goes on while this TV is away. */
function addVisitor({ it }) {
  const line = { address: 'somebody', say() {} };
  it.lines.add(line);
  it.groups.all[0].members.push({ person: { Name: 'Visitor' }, line, isWaited: false, isIgnored: true });
}

const toFace = async ({ press, run }) => {
  for (let i = 0; i < 20 && !await run("!!document.querySelector('.navigation .selected')"); i++) await press('Up');
  await press(...Array(14).fill('Left'));
};

for (const [line, go] of Object.entries({
  places: async app => {
    await toFace(app);
    await app.press('Right', 'Right', 'Right', 'Right');
    await app.rest(900);
  },
  tabs: async app => {
    await app.goToPlace('Films');
    await app.see('.library .card');
    for (let i = 0; i < 6 && !await app.run("!!document.querySelector('.sub-bar .selected')"); i++) await app.press('Up');
  },
})) await walk(`A film of the group comes while somebody goes along the ${line}`, async app => {
  const { leaveVideo, lit, press, rest } = app;
  await startGroup(app);
  await go(app);
  await press('Right');
  const next = await lit();
  choose(app.it, 'film');
  await goOnWith(app, 'film');
  await rest(600);
  assert.equal((await look(app)).front, 'watch');
  await leaveVideo();
  await rest(600);
  assert.equal(await lit(), next);
  assert.ok(await app.run("!!document.querySelector('.current.selected')"), 'What they went to is open now');
}, everything().world);

await walk('A film of the group comes after an album, with "Pick for us" below', async app => {
  const { press, see } = app;
  await startGroup(app);
  await press('Down');
  await openFilm(app);
  await pickFrom(app, '.picks .selected');
  await goOnWith(app, 'album');
  await leave(app);
  await goOnWith(app, 'film');
  await leave(app);
  await see('.picks .corner .music-strip, .picks .selected');
}, everything().world);

{
  const { picks, world } = everything();
  await walk('What the server suggests during a film is there afterwards', async app => {
    const { all, leaveVideo, press, rest, see } = app;
    await startGroup(app);
    await press('Down');
    await openFilm(app);
    await pickFrom(app, '.picks .selected');
    let answer;
    picks.held = new Promise(done => answer = done);
    await press('Enter');
    await rest(300);
    await goOnWith(app, 'film');
    answer();
    await rest(500);
    await leaveVideo();
    await see('.picks-cards .card .caption');
    assert.ok((await all('.picks-cards .card .caption')).every(Boolean));
    await press('Down');
    await see(READY);
  }, world);
}

for (const [name, { open, below }] of Object.entries({
  'somebody else': { open: app => fromFace(app, 'Sam'), below: '.detail .corner.selected' },
  'picking together': {
    async open(app) {
      await pickFrom(app, '.picks .selected');
      for (let i = 0; i < 4 && !(await app.lit() ?? '').includes('Sam'); i++) await app.press('Right');
      await app.press('Enter');
    },
    below: '.picks .pick-face.selected',
  },
})) await walk(`The TV is off for a moment during a film over the PIN for ${name}`, async app => {
  const { gone, leaveVideo, press, rest, run, see } = app;
  await startGroup(app);
  addVisitor(app);
  await press('Down');
  await openFilm(app);
  await open(app);
  await see('.pin .selected');
  await press('1');
  await goOnWith(app, 'film');
  await run('visible(false)');
  await rest(1500);
  await run('visible(true)');
  await isOn(app);
  assert.equal((await look(app)).front, 'watch');
  await leaveVideo();
  await gone('.pin');
  await see(below);
}, everything({ pins: { Sam: '1234' } }).world);

await walk('The remote can go up from the sofa and the group, and OK still opens them', async app => {
  const { press, see, shot } = app;
  await startGroup(app);
  await toFace(app);
  await press('Right', 'Right', 'Up');
  await see('.navigation .to-group.selected');
  await press('Enter');
  await see('.drawer .glyph.settings');
  await press('Escape');
  await toFace(app);
  await press('Right', 'Up');
  await see('.navigation .to-sofa.selected');
  await press('Enter');
  await see('.picks .selected');
  await press('Escape');
  await see('.navigation .to-sofa.selected');
  await press('Left');
  await see('.navigation .button.symbol.selected');
  await press('Right', 'Right', 'Right');
  await see('.navigation .places .selected');
  await shot('layers-signs');
}, everything().world);

{
  const { picks, world } = everything({
    reply({ path, headers, send, server }) {
      const person = server.people.find(({ token }) => headers.authorization?.includes(token));
      return path === '/Users/Me' && picks.refused.includes(person?.Name) && (send(401, '{}'), true);
    },
  });
  await walk('Nobody is left to pick with, and OK on the face opens the people', async app => {
    const { choose, press, see, toast } = app;
    await see('.navigation .to-sofa');
    await toFace(app);
    picks.refused.push('Sam');
    await press('Right', 'Enter');
    await see('.picks .selected');
    await toast('Your server signed Sam out');
    await press('Escape');
    await app.gone('.to-sofa');
    await see('.navigation .button.symbol.selected');
    await press('Enter');
    await see('.drawer .selected');
    await choose('Manage people');
    await see('.people .selected');
  }, { ...world, people: ['Alex', 'Sam'] });
}

await walk('All of the panel of the group is in sight after a film', async app => {
  const { leaveVideo, press, rest, run, see, shot } = app;
  const inSight = () => run(`(list => Array.from(list.querySelectorAll('.choices > *'), row => row.getBoundingClientRect())
    .every(({ top, bottom }) => top >= list.getBoundingClientRect().top - 1 && bottom <= list.getBoundingClientRect().bottom + 1))(document.querySelector('.drawer .clip'))`);
  await startGroup(app);
  addVisitor(app);
  await press('Down');
  await openFilm(app);
  await fromFace(app, 'Watch together');
  await see('.drawer .glyph.settings');
  assert.ok(await inSight());
  await goOnWith(app, 'film');
  await leaveVideo();
  await app.says('Watch along again');
  await rest(300);
  assert.ok(await inSight());
  await shot('layers-panel');
}, everything().world);

await walk('A channel goes on below picks and the details of one of them', async app => {
  const { choose, find, goToPlace, it, openMenu, press, see } = app;
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', ordinary(it).now);
  await press('Enter');
  await isOn(app);
  await press('Up');
  await see('.channel-list .selected');
  await openMenu();
  await choose("What's coming up");
  await see('.channel-page .planned');
  await pickFrom(app, '.picks .selected');
  await press('Enter');
  await see('.picks-cards .card .caption');
  await press('Down');
  await see(READY);
  await openMenu();
  await choose('Details');
  await see('.detail .hero .button.selected');
  await isOn(app);
  await press('Escape');
  await see(READY);
  await press('Escape');
  await see('.channel-page .selected');
  await isOn(app);
  await press('Down', 'Escape');
  await see('.channel-list .selected');
  await isOn(app);
}, everything().world);

{
  const six = { on: true, start: '.six .selected' };
  const LARGE = '.watch.simple-watch';
  /** From the page of an artist, the only one of theirs with a face. */
  const join = async app => {
    const { choose, find, openMenu, press, run, see } = app;
    await press('0');
    await app.says('Music videos');
    await app.wait(async () => await app.lit() === 'Films');
    await find('Right', 'Music');
    await press('Enter');
    await app.says('Peer Gynt');
    for (let i = 0; i < 6 && !await run("!!document.querySelector('.card.selected')"); i++) await press('Down');
    await openMenu();
    await choose('Go to Johann Sebastian Bach');
    await fromFace(app, 'Watch together');
    await see('.drawer .glyph.add');
    await press('Enter');
    for (let i = 0; i < 9 && !await run("!!document.querySelector('.six .selected')"); i++) await press('Escape'), await app.rest(500);
    await see('.six .selected');
  };
  await walk('A channel in a group has the large buttons as well', async app => {
    const { press, rest, run, see, shot, wait } = app;
    await join(app);
    addVisitor(app);
    await press('2');
    await see(LARGE);
    await isOn(app);
    await rest(500);
    assert.ok(await run(`!document.querySelector('.live-tv') && !!document.querySelector('${LARGE}')`));
    for (const kind of ['film', 'channel']) {
      choose(app.it, kind);
      await wait(async () => (await app.text(LARGE) ?? '').includes(kind === 'film' ? 'Spring' : app.it.answers.recorded.channels[2].Name));
      await isOn(app);
    }
    assert.equal(await run("document.querySelectorAll('.live-tv, .group-badge:not([hidden])').length"), 0);
    await shot('layers-six-channel');
    await run('visible(false)');
    await wait("tv.state === 'none'");
    await rest(500);
    await run('visible(true)');
    await see(LARGE);
    await isOn(app);
    await press('Escape');
    await see('.six .selected');
  }, everything(six).world);
}

await walk('The places stay where they are during a long film', async app => {
  const { goToPlace, leaveVideo, press, rest, run, see, wait } = app;
  const current = () => run(`(({ left, right }, line) => left >= line.left - 1 && right <= line.right + 1)(
    document.querySelector('.navigation .current').getBoundingClientRect(), document.querySelector('.navigation .places').getBoundingClientRect())`);
  await startGroup(app);
  await goToPlace('Series');
  await see('.library .card.selected');
  await wait(current);
  await goOnWith(app, 'film');
  await run('skip(61000)');
  await rest(300);
  await press('Escape');
  if (await run("!!document.querySelector('.watch')")) await leaveVideo();
  await see('.library .card.selected');
  assert.ok(await current());
}, everything({ early: clock, settings: { display_size: '125' } }).world);

await walk('The song is in reach on the page about the children too', async app => {
  const { press, run, see } = app;
  await startGroup(app);
  await press('Down');
  await openFilm(app);
  await goOnWith(app, 'album');
  await leave(app);
  await see('.detail .corner .music-strip');
  // The song stands before the face.
  for (let i = 0; i < 9 && !await run("!!document.querySelector('.corner .music-strip.selected, .corner .selected')"); i++) await press('Up');
  await press('Right');
  await see('.detail .corner.selected');
  await fromFace(app, 'Screen time for children');
  await see('.settings.alone .corner .music-strip');
  assert.equal(await run("document.querySelectorAll('.music-strip').length"), 1);
  await press('Escape');
  await see('.detail > .corner .music-strip');
}, everything({ isParent: true }).world);
