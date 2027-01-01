// People who sit together find something that suits all of them.
import assert from 'node:assert/strict';
import { walk } from './menus_walk.mjs';
import { picksWorld } from './picks_server.mjs';

const LOCKED = { pins: { Robin: '1234' } };
const FILMS = ['Big Buck Bunny', 'Charge', 'Coffee Run', 'Cosmos Laundromat', 'Elephants Dream'];
const COUNTS = "Once you've seen it to its end, it counts as watched for all of you.";

const isOnSofa = `document.querySelector('.navigation .selected .sofa') !== null`;
const toSofa = async ({ press, see, wait }) => {
  await see('.navigation .sofa');
  await press('Up', 'Up');
  await see('.navigation .selected');
  await press('Left', 'Left');
  await wait(isOnSofa);
};
const sitDown = async app => {
  await toSofa(app);
  await app.press('Enter');
  await app.see('.picks .selected');
};
const handful = ({ all }) => all('.picks-cards .card .caption');
const found = (app, names = FILMS) => app.wait(async () => (await handful(app)).join() === names.join());
const chosen = ({ all }) => all('.picks .chosen .pick-name');
const name = ({ text }) => text('.picks-words .heading');
const playing = ({ wait }) => wait("window.tv?.state === 'playing' || document.querySelector('video')?.currentTime > 0");
/** The controls can be in sight, and go first. */
const stop = async ({ press, rest, run, see }, before = '.picks .card.selected') => {
  for (let i = 0; i < 3 && await run("document.querySelector('.watch') !== null"); i++) {
    await press('Escape');
    await rest(500);
  }
  await see(before);
};
const notes = ({ all }) => all('.picks-notes > *');

{
  const picks = picksWorld();
  await walk('The sofa leads to five films for those who are ticked', async app => {
    const { all, down, gone, it, press, run, see, shot, text, toast, up, wait } = app;
    await toSofa(app);
    assert.deepEqual(picks.asked, []);
    assert.equal(picks.rounds.size, 0, 'Nothing is asked before somebody sits down');
    await shot('picks-sofa');
    await press('Right');
    await see('.navigation .selected .search');
    await press('Left', 'Left');
    await see('.navigation .selected .avatar');
    await press('Right');
    await wait(isOnSofa);
    await press('Enter');
    await see('.picks .pick-face.selected');
    await app.says('Tick everybody who is here');
    assert.deepEqual(await all('.pick-name'), ['Alex', 'Robin', 'Kim', 'Sam']);
    assert.deepEqual(await all('.picks-tools .button'), ['Series instead', 'Any length']);
    await shot('picks-alone');

    await press('Left', 'Enter');
    await toast("Alex is signed in here, so it plays in their name");
    assert.deepEqual(await chosen(app), ['Alex']);

    await run("document.querySelector('.pick-face .avatar').isFirst = true");
    await press('Right');
    assert.ok(await run("document.querySelector('.pick-face .avatar').isFirst"), 'No picture comes anew for a step of the remote');
    await press('Enter');
    await see('.digits');
    await press(...'1234');
    await gone('.digits');
    await found(app);
    assert.deepEqual(await chosen(app), ['Alex', 'Robin']);
    assert.deepEqual(picks.asked.at(-1), ['Alex Robin', 'film', 0, 0]);
    await see('.picks .backdrop .art');
    await press('Enter');
    await app.says('Tick everybody who is here');
    await gone('.picks .backdrop .art');
    await press('Enter');
    await found(app);
    assert.equal(await run("document.querySelector('.digits')"), null, 'One PIN is enough');
    let letGo;
    picks.held = new Promise(done => { letGo = done; });
    await press('Right', 'Enter');
    await wait(() => picks.asked.at(-1)[0] === 'Alex Kim Robin');
    await see('.picks-words.waiting .fins');
    assert.equal((await all('.picks-cards .card')).length, 5);
    assert.deepEqual(await all('.pick-play'), [], 'There is nothing to play yet');
    await shot('picks-waiting');
    letGo();
    await found(app);

    await press('Down');
    await wait(async () => await name(app) === FILMS[0]);
    assert.ok(await text('.picks-why').then(why => why.endsWith(', which all of you watch')));
    await press('Right');
    await wait(async () => await name(app) === FILMS[1]);
    assert.match(await text('.picks-words .facts'), /2022\s+4m\s+Ends at/);
    assert.deepEqual(await notes(app), [COUNTS]);
    await shot('picks');

    await press('Escape');
    await see('.home');
    await wait(isOnSofa);
    await press('Enter');
    // Robin has to enter the PIN again, and Kim does not.
    await found(app);
    assert.deepEqual(await chosen(app), ['Alex', 'Kim']);
    await see('.picks-cards .card.selected');
  }, { ...picks.world, own: LOCKED });
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam'], atOnce: 7 });
  await walk('There are others with one press, and series, and shorter ones', async app => {
    const { all, choices, choose, find, gone, press, see, shot, text, toast, wait } = app;
    await sitDown(app);
    await found(app);
    await press('Down');
    await app.isLit('Others');
    await press('Enter');
    await wait(async () => (await handful(app)).length === 5 && !(await handful(app)).includes(FILMS[0]));
    await app.isLit('Others');
    for (let i = 0; i < 9 && (await handful(app))[0] !== FILMS[0]; i++) {
      const before = await handful(app);
      await press('Enter');
      await wait(async () => (await handful(app))[0] !== before[0]);
    }
    await toast('Those were all. These are the first ones again.');

    await find('Right', 'Any length');
    await press('Enter');
    await see('.drawer .selected');
    await shot('picks-length');
    assert.equal(await text('.drawer .name'), 'How long may it be?');
    assert.deepEqual(await choices(), ['Any length', 'Up to 1h', 'Up to 1h 30m', 'Up to 1h 45m', 'Up to 2h', 'Up to 2h 30m']);
    await choose('Up to 1h 30m');
    await gone('.drawer');
    await app.isLit('Up to 1h 30m');
    await wait(() => picks.asked.at(-1)[2] === 90);
    await press('Left', 'Enter');
    await wait(async () => (await handful(app)).includes('Caminandes'));
    await app.isLit('Films instead');
    assert.deepEqual(picks.asked.at(-1), ['Alex Sam', 'series', 0, 0]);
    assert.ok((await notes(app))[0].includes('first episode'));
    await shot('picks-series');
  }, picks.world);
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam'] });
  await walk('What they choose plays for both, and is no longer new when they are back', async app => {
    const { down, it, press, rest, see, shot, toast, up, wait } = app;
    await sitDown(app);
    await found(app);
    picks.unsuited.Sam = [FILMS[0]];
    await press('Enter');
    await toast("That one doesn't suit all of you any more");
    await wait(async () => (await handful(app))[0] === FILMS[1]);

    await press('Right', 'Enter');
    await playing(app);
    assert.deepEqual(picks.played.at(-1), [FILMS[2], 'Alex Sam']);
    await stop(app);
    await rest(300);
    assert.equal((await handful(app))[1], FILMS[2], 'It is as new to them as before');
    await press('Enter');
    await playing(app);
    await stop(app);
    it.answers.library.change(it.titles(FILMS[2]), it.server.people[0], { PlaybackPositionTicks: 600000000 });
    for (const line of it.lines) line.say({ MessageType: 'UserDataChanged', Data: { UserId: it.server.people[0].Id, UserDataList: [{ ItemId: it.titles(FILMS[2]).Id }] } });
    await wait(async () => !(await handful(app)).includes(FILMS[2]));
    await shot('picks-after');

    await down('Enter');
    await see('.drawer .selected');
    await up('Enter');
    await rest(300);
    const title = await name(app);
    await app.choose('Play');
    await playing(app);
    assert.deepEqual(picks.played.at(-1), [title, 'Alex Sam']);
    await stop(app);
  }, { ...picks.world, onTv: true });
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam'], atOnce: 5 });
  await walk('Nobody has to wait for others to come', async app => {
    const { all, find, press, run, see, shot, wait } = app;
    const signs = () => run("[...document.querySelectorAll('.fins')].filter(one => one.offsetParent).length");
    await sitDown(app);
    await found(app);
    await app.rest(300);
    let letGo;
    picks.held = new Promise(done => { letGo = done; });
    await press('Down', 'Enter');
    // What was ready already comes first.
    if ((await all('.pick-play')).length) await press('Enter');
    await see('.picks-words.waiting .fins');
    await app.isLit('Others');
    await app.rest(1300);
    assert.equal(await signs(), 1);
    await shot('picks-others');
    await find('Right', 'Series instead');
    await press('Up', 'Up');
    await see('.pick-face.selected');
    letGo();
    await see('.pick-play');
    await see('.pick-face.selected');

    await press('Down', 'Down');
    await find('Left', 'Others');
    picks.fault = 503;
    // Some can be there already.
    for (let i = 0; i < 3 && !(await all('.recording-notice')).length; i++) await press('Enter'), await app.rest(300);
    await see('.recording-notice');
    await app.isLit('Others');
    assert.equal((await handful(app)).length, 5, 'Those from before are there again');
  }, picks.world);
}

{
  const picks = picksWorld({ settings: { display_size: 125 } });
  await walk('Nobody is hidden behind what stands in the corner', async app => {
    const { find, goToPlace, press, rest, run, see, shot } = app;
    const isClear = () => run("[...document.querySelectorAll('.pick-ring')].pop().getBoundingClientRect().right <= document.querySelector('.picks .corner').getBoundingClientRect().left");
    await goToPlace('Music');
    await see('.library.shelves .card.selected');
    await find('Right', 'Peer Gynt');
    await press('Enter');
    await see('.album .play.selected');
    await press('Enter');
    await see('.listening');
    await press('Escape');
    await see('.album .music-strip');
    await press('Up', 'Right');
    await see('.album .corner.selected');
    await press('Enter');
    await app.choose('Pick for us');
    await see('.picks .music-strip');
    await press('Up');
    await see('.picks .music-strip.selected');
    await press('Down', 'Escape');
    await see('.album .corner.selected');
    await see('.album .music-strip');
    await press('Down', 'Escape');
    await see('.library.shelves .card.selected');
    for (let i = 0; i < 9 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
    await press(...Array(14).fill('Left'));
    await see('.navigation .selected .avatar');
    await press('Enter');
    await app.choose("Don't note what I watch");
    await press('Right', 'Enter');
    await see('.picks .music-strip');
    await see('.picks .corner .unnoted:not([hidden])');
    await press('Right', 'Right', 'Right', 'Right');
    await rest(400);
    await shot('picks-beside');
    assert.ok(await isClear());
    await press('MediaStop');
    await app.gone('.music-strip');
    assert.ok(await isClear());
  }, picks.world);
}

{
  const told = [];
  const bed = { Id: 'bed', DeviceId: 'bed', DeviceName: 'Bedroom', Client: 'Jellyfin Web', SupportsRemoteControl: true, SupportedCommands: [], PlayState: { CanSeek: true } };
  const picks = picksWorld({
    people: ['Alex', 'Sam'],
    reply({ json, path, search, send, server, state }) {
      if (path === '/Sessions') return json([Object.assign(bed, { UserId: server.people[0].Id, UserName: 'Alex' })]), true;
      if (path !== '/Sessions/bed/Playing') return false;
      const id = new URLSearchParams(search).get('itemIds');
      told.push(id);
      bed.NowPlayingItem = { ...server.library.items.get(id), Source: undefined, MediaStreams: [] };
      send(204);
      setTimeout(() => state.lines.forEach(line => line.say({ MessageType: 'Sessions', Data: [bed] })), 50);
      return true;
    },
  });
  await walk('It plays from its own page and on another TV as well', async app => {
    const { choose, it, openMenu, press, run, see, shot, toast, wait } = app;
    await sitDown(app);
    await found(app);
    await openMenu();
    await choose('Details');
    await see('.detail .hero .button.selected');
    await press('Enter');
    await playing(app);
    await wait(() => picks.played.length === 1);
    assert.deepEqual(picks.played, [[FILMS[0], 'Alex Sam']]);
    await toast(COUNTS);
    await stop(app, '.detail .button.selected');
    await press('Escape');
    await see('.picks .card.selected');

    await press('Right');
    await openMenu();
    await choose('Play on another device');
    await see('.drawer .option-words');
    await choose('Bedroom');
    await wait(() => told.length);
    assert.deepEqual(told, [it.titles(FILMS[1]).Id]);
    assert.equal(picks.played.length, 1, 'There it counts for one alone');
    assert.ok(await run("!document.querySelector('.watch')"), 'Nothing plays here');
    await see('.remote-controls');
    await press('Escape');
    await see('.picks .card.selected');
    await wait(async () => (await notes(app))[0] === 'This plays on Bedroom, so it counts as watched for Alex alone.');
    await shot('picks-elsewhere');
  }, { ...picks.world, onTv: true });
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam', 'Kim'] });
  await walk('Whoever the server has signed out is there no longer', async app => {
    const { all, press, toast, wait } = app;
    await sitDown(app);
    picks.refused.push('Sam');
    await press('Enter');
    await toast('Your server signed Sam out');
    await wait(async () => (await all('.pick-name')).join() === 'Alex,Kim');
    assert.deepEqual(await chosen(app), ['Alex']);
  }, picks.world);
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam'] });
  picks.fault = 503;
  await walk('A server that is away can be asked again', async app => {
    const { all, press, see, shot, text, wait } = app;
    await sitDown(app);
    await see('.picks-instead .button');
    assert.equal(await text('.picks-instead .button'), 'Try again');
    await shot('picks-away');
    picks.fault = null;
    await press('Up', 'Down', 'Enter');
    await found(app);
    await see('.picks-cards .card.selected');
  }, picks.world);
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam'] });
  picks.left.Sam = 9;
  await walk('That somebody has little time left is said, but not who', async app => {
    await sitDown(app);
    await found(app);
    assert.deepEqual(await notes(app), ['One of you has 9 min left today, so nothing here takes longer.', COUNTS]);
    await app.shot('picks-limit');
  }, picks.world);
}

{
  const picks = picksWorld();
  await walk('It is in the menu of whoever is watching, and leads back there', async app => {
    const { choose, gone, goTo, press, see, wait } = app;
    const sitDown = async () => {
      await see('.drawer .selected');
      await choose('Pick for us');
      await see('.picks .selected');
    };
    await see('.navigation .sofa');
    await press('Up', 'Up');
    await see('.navigation .selected');
    await press('Left', 'Left', 'Left', 'Enter');
    await see('.drawer .selected');
    await app.shot('picks-menu');
    await sitDown();
    await press('Escape');
    await gone('.picks');
    await see('.navigation .selected .avatar');

    await press('Down');
    await see('.home .card.selected');
    await goTo('New in Films');
    await press('Enter');
    await see('.detail .hero .button.selected');
    await press('Up', 'Up');
    await see('.corner.selected');
    await press('Enter');
    await sitDown();
    await press('Escape');
    await gone('.picks');
    await see('.detail .corner.selected');
    await press('Down', 'Escape');
    await wait(async () => (await app.text('.row.active .row-title') ?? '').startsWith('New in Films'));
  }, picks.world);
}

{
  const picks = picksWorld();
  await walk('The evening can begin with it, where everybody says who they are', async app => {
    const { all, find, press, run, see, shot, wait } = app;
    const enter = async () => {
      await see('.digits');
      await press(...'2580');
    };
    assert.equal(await run("document.querySelector('.people .sofa')"), null, 'Nobody knows yet whether the server can do it');
    await press('Enter');
    await enter();
    await see('.home .card.selected');
    await wait("document.querySelector('.navigation .sofa') !== null");

    await run('location.reload()');
    await see('.people .selected');
    await see('.people .sofa');
    await shot('picks-people');
    await find('Down', 'Pick for us');
    await press('Enter');
    await enter();
    await see('.picks .pick-face.selected');
    assert.deepEqual(await chosen(app), ['Alex']);
    await press('Escape');
    await see('.home .card.selected');
  }, { ...picks.world, own: { pins: { Alex: '2580' }, device: { ask_who: 'always' } }, start: '.people .selected' });
}

{
  const picks = picksWorld({ people: ['Alex'] });
  await walk('Whoever is alone on this TV has no sofa', async app => {
    await app.press('Up', 'Up');
    await app.see('.navigation .selected');
    await app.press('Left', 'Left');
    await app.see('.navigation .selected .avatar');
    assert.equal(picks.rounds.size, 0);
  }, picks.world);
}

{
  const picks = picksWorld({ features: { picks: { v: [1], on: false } } });
  await walk('Neither has anybody on a server that does not help with it', async app => {
    await app.press('Up', 'Up');
    await app.see('.navigation .selected');
    await app.press('Left', 'Left');
    await app.see('.navigation .selected .avatar');
  }, picks.world);
}
