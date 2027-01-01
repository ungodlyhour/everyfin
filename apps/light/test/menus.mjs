// What can be done with a title, a song, a list, a person or a channel, from its card and from its own page.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';
import { television } from './watch_tv.mjs';

const only = process.argv[2];

/** The app of Alex, in a [world] with a policy, features of our plugin and answers of its own. */
async function walk(what, steps, world = {}) {
  if (only && !what.includes(only)) return;
  const it = await serveSimple(process.env.LIGHT_BUILD, { on: false, ...world });
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: (world.onTv ? `(${television})(true);` : '') + it.signIn(['Alex']) });
  const hands = handsOn(page);
  const { all, down, press, rest, run, see, text, up, wait } = hands;
  const lit = () => text('.selected');
  const app = {
    ...hands, it, lit,
    isLit: words => wait(async () => (await lit() ?? '').startsWith(words)),
    shot: async name => process.env.LIGHT_SHOTS && (await rest(500), await page.shoot(`${process.env.LIGHT_SHOTS}/${name}.png`)),
    /** Moves on by [key] until [name] is lit. */
    async find(key, name) {
      for (let i = 0; i < 30; i++) {
        if ((await lit() ?? '').startsWith(name)) return;
        await press(key);
        await rest(150);
      }
      throw Error(`${name} is not there, but ${await lit()}`);
    },
    async goTo(row) {
      for (let i = 0; i < 20 && !(await text('.row.active .row-title') ?? '').startsWith(row); i++) {
        await press('Down');
        await rest(200);
      }
    },
    async goToPlace(name) {
      for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
      await app.find('Right', name);
      await press('Enter');
    },
    async openMenu() {
      await down('Enter');
      await see('.drawer .selected');
      await up('Enter');
      // What only the server knows comes a moment later.
      await rest(300);
    },
    /** Goes through a menu, which only has the lines that are in sight, and comes back. */
    async choices() {
      const names = [];
      for (let name; (name = await text('.drawer .selected .option-label')) !== names.at(-1); await press('Down')) names.push(name);
      await press(...names.map(() => 'Up'));
      return names;
    },
    async choose(name) {
      const label = () => text('.drawer .selected .option-label');
      for (let before; (await label()) !== name; await press('Down')) {
        if (before === await label()) throw Error(`${name} is not there, but ${before}`);
        before = await label();
      }
      await press('Enter');
    },
    toast: words => wait(async () => (await all('.recording-notice .toast-words')).includes(words)),
  };
  try {
    await see(world.start ?? '.home .card.selected');
    await steps(app);
    assert.deepEqual(it.answers.unanswered, []);
    console.log(what);
  } catch (error) {
    if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/menus-problem.png`);
    throw Error(what, { cause: error });
  } finally {
    await page.close();
    it.server.close();
  }
}

/** A series that is on now, and a later one on the same channel, neither of which anybody records, whatever the time is. */
function ordinary({ answers: { guide, recorded } }) {
  const isPlain = ({ name }) => recorded.programmes[name].IsSeries && !['Harbour Lights', 'Night Ferry'].includes(name);
  const now = Date.now();
  for (const { Id, Name } of recorded.channels) {
    const [show, ...next] = guide.list([Id], now, now + 86400000);
    const later = next.find(one => isPlain(one) && one.name !== show.name);
    if (isPlain(show) && later) return { channel: Name, now: show.name, later: later.name };
  }
  throw Error('There is always one');
}

const holds = (it, name) => it.answers.library.all.find(one => one.Name === name)?.Holds ?? [];

await walk('A film goes into a list that is there, and into a new one', async app => {
  const { choices, choose, find, gone, isLit, it, openMenu, press, see, shot, toast, type } = app;
  await app.goTo('New in Series');
  await openMenu();
  assert.deepEqual(await choices(), [
    'Play', 'Shuffle', 'Details', 'Mark as watched', 'Add to favourites', 'Play on another device', 'Add to a playlist',
    'Add to a collection',
  ]);
  await shot('menu-film');
  await choose('Add to a playlist');
  await see('.drawer .selected');
  await app.rest(300);
  assert.deepEqual(await choices(), ['New playlist', 'Quiet Evening', 'Short Films for Tonight']);
  await shot('choose-playlist');
  await choose('Short Films for Tonight');
  await toast('Added to Short Films for Tonight');
  await gone('.drawer');
  assert.equal(holds(it, 'Short Films for Tonight').length, 7, 'Each episode of a series is in it');
  await openMenu();
  await choose('Add to a collection');
  await isLit('New collection');
  await press('Enter');
  await see('.credentials input');
  await type('Winter');
  await press('Enter', 'Enter');
  await toast('Added to Winter');
  await see('.home .card.selected');
  assert.deepEqual(holds(it, 'Winter'), [it.titles('Caminandes').Id]);
  await press('Enter');
  await see('.detail .actions .selected');
  await app.rest(500);
  await press('Down', 'Down');
  await see('.detail .row .card.selected');
  await openMenu();
  const names = await choices();
  assert.ok(names.includes('Go to the season') && !names.includes('Go to the series'), 'Nothing leads to where somebody is: ' + names);
});

const admin = { IsAdministrator: true, EnableSubtitleManagement: true };

/** Notes what is asked for a file, which the sample server has no answer for. */
function answerAsAdmin({ path, method, search, headers, json, send, server, state }) {
  const film = state.titles('Spring').Id;
  state.sent ??= [];
  if (path === `/Items/${film}` && method === 'GET') {
    const files = state.sent.some(one => one.includes('RemoteSearch')) ? ['Spring.eng.srt', 'Spring.2.eng.srt'] : ['Spring.eng.srt'];
    const streams = [...state.titles('Spring').Source.MediaStreams, ...files.map((file, i) => (
      { Type: 'Subtitle', Index: 2 + i, Codec: 'srt', Language: 'eng', IsExternal: true, IsTextSubtitleStream: true, Path: '/films/' + file }))];
    server.answer({ method, path, search, headers: new Headers(headers) })
      .then(({ json: one }) => json({ ...one, CanDelete: true, MediaSources: [{ ...one.MediaSources[0], MediaStreams: streams }] }));
  } else if (path === `/Items/${film}/RemoteSearch/Subtitles/eng`) {
    json([{ Id: 'found', Name: 'Spring.2019.srt', ProviderName: 'Open', Format: 'srt', DownloadCount: 120, IsHashMatch: true }]);
  } else if (method !== 'GET' && (path.startsWith(`/Items/${film}`) || path.startsWith(`/Videos/${film}`))) {
    state.sent.push([method, path.replace(film, 'film') + search.replace(/[?&]userId=\w+/, '')].join(' '));
    send(204);
  } else return false;
  return true;
}

await walk('Whoever looks after the server has everything that can be done with a file', async app => {
  const { choices, choose, find, isLit, openMenu, press, rest, see, shot, toast } = app;
  await app.goTo('Continue watching');
  await find('Right', 'Spring');
  await openMenu();
  assert.deepEqual(await choices(), [
    'Resume', 'Play from the start', 'Details', 'Mark as watched', 'Remove from favourites', 'Play on another device',
    'Remove from Continue watching', 'Add to a playlist', 'Add to a collection', 'About the file', 'Search for subtitles', 'Delete subtitles',
    'Refresh information', 'Delete',
  ]);
  await shot('menu-admin');
  await choose('About the file');
  await see('.story');
  await shot('media-info');
  await press('Escape');
  await see('.home .card.selected');
  await openMenu();
  await choose('Refresh information');
  await see('.drawer .selected');
  await shot('refresh');
  await choose('Find what is missing');
  await toast('Your server is looking. This can take a while');
  await openMenu();
  await choose('Search for subtitles');
  await isLit('English');
  await press('Enter');
  await isLit('Spring.2019.srt');
  await shot('subtitles');
  await press('Enter');
  await toast('Your server is fetching the subtitles');
  await toast('The subtitles were added');
  await openMenu();
  await choose('Delete subtitles');
  await isLit('English');
  await press('Enter');
  await see('.asking');
  await isLit('Keep');
  await press('Right', 'Enter');
  await rest(300);
  await openMenu();
  await choose('Delete');
  await see('.asking');
  await shot('delete');
  await isLit('Keep');
  await press('Right', 'Enter');
  await toast('Spring was deleted');
  assert.deepEqual(app.it.sent, [
    'POST /Items/film/Refresh?metadataRefreshMode=FullRefresh&imageRefreshMode=FullRefresh&replaceAllMetadata=false&replaceAllImages=false',
    'POST /Items/film/RemoteSearch/Subtitles/found', 'DELETE /Videos/film/Subtitles/2', 'DELETE /Items/film',
  ]);
}, { policy: admin, reply: answerAsAdmin });

/** The names of what is in a list, in the order on the page. */
const entries = app => app.all('.entry .name');

await walk('A playlist gets another name, shows who can see it, and changes what is in it', async app => {
  const { choices, choose, find, goToPlace, isLit, it, openMenu, press, run, see, shot, text, type, wait } = app;
  await goToPlace('Playlists');
  await see('.grid .card.selected');
  await find('Right', 'Short Films');
  await press('Enter');
  await see('.playlist .entry.selected');
  const before = await entries(app);
  await openMenu();
  assert.deepEqual((await choices()).slice(0, 5), ['Resume', 'Play from the start', 'Play from here', 'Move', 'Remove from this playlist']);
  await shot('playlist-entry');
  await choose('Remove from this playlist');
  await wait(async () => (await entries(app)).length === before.length - 1);
  assert.deepEqual(await entries(app), before.slice(1));
  await press('Left');
  await find('Down', 'More');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await choices(), [
    'Add to favourites', 'Rename', 'Who can see it', 'Play on another device', 'Show on the home screen', 'Add to a playlist', 'Delete',
  ]);
  await shot('playlist-more');
  await choose('Rename');
  await see('.credentials input');
  assert.equal(await run("document.querySelector('.credentials input').value"), 'Short Films for Tonight');
  await shot('playlist-name');
  await type('!');
  await press('Enter', 'Enter');
  await wait(async () => (await text('.split-info .name')) === 'Short Films for Tonight!');
  await press('Left');
  await find('Down', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await choose('Who can see it');
  await isLit('Everyone on this server');
  await shot('playlist-access');
  await press('Enter');
  await see('.setting.selected .flag.on');
  await press('Escape');
  await see('.playlist .entry-actions');
}, {
  reply({ path, method, body, state, json }) {
    if (!/^\/Playlists\/\w+$/.test(path)) return false;
    if (method === 'POST' && 'IsPublic' in body) state.isPublic = body.IsPublic;
    if (method !== 'GET') return false;
    json({ OpenAccess: state.isPublic ?? false, Shares: [], ItemIds: [] });
    return true;
  },
});

await walk('A collection lets go of what is in it, and says how to fill it', async app => {
  const { choose, find, goToPlace, holds, openMenu, press, rest, says, see, shot, text } = app;
  await goToPlace('Collections');
  await see('.grid .card.selected');
  await press('Enter');
  await see('.detail .actions .selected');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await app.choices(), [
    'Play on another device', 'Show on the home screen', 'Add to a playlist', 'Add to a collection', 'Delete',
  ]);
  await shot('collection-more');
  await press('Escape', 'Down');
  for (let left = 12; left > 0 && !(await text('.detail')).includes('Nothing in it yet'); left--) {
    await see('.detail .card.selected');
    await openMenu();
    await choose('Remove from this collection');
    await rest(600);
    if (await app.run("!document.querySelector('.card.selected')")) await press('Down');
  }
  await says('Nothing in it yet. Hold OK on a film to add it');
  await shot('collection-empty');
});

await walk('People and artists have a menu as well', async app => {
  const { choices, find, goTo, goToPlace, press, see, shot } = app;
  await goTo('Continue watching');
  await press('Enter');
  await see('.detail .actions .selected');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await choices(), ['Play on another device', 'Remove from Continue watching', 'Add to a playlist', 'Add to a collection', 'About the file',
    'Search for subtitles', 'Refresh information'], 'Nothing leads to where somebody is, and nothing is there twice');
  await shot('film-more');
  await press('Escape');
  await goTo('Cast and crew');
  await app.openMenu();
  assert.deepEqual((await choices()).slice(0, 5), ['Play', 'Shuffle', 'Details', 'Add to favourites', 'Play on another device']);
  await shot('person-menu');
  await press('Escape');
  await press('Enter');
  await see('.person-copy');
  await shot('person');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await choices(), ['Play on another device', 'Refresh information']);
  await press('Escape', 'Escape', 'Escape');
  await see('.home .card.selected');
  await goToPlace('Music');
  await see('.suggestions .card.selected, .library .card.selected');
  const heart = async () => (await app.openMenu(), (await choices()).find(name => name.endsWith('favourites')));
  const before = await heart();
  await app.choose(before);
  await app.rest(300);
  assert.notEqual(await heart(), before, 'A row that is not loaded again knows it as well');
  await find('Down', 'Go to');
  await press('Enter');
  await see('.artist .actions .selected');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await choices(), ['Play on another device', 'Add to a playlist', 'Add to a collection', 'Refresh information']);
  await shot('artist-more');
}, { policy: admin });

await walk('A channel has a page with what comes up on it', async app => {
  const { choices, choose, find, goToPlace, isLit, it, lit, openMenu, press, rest, see, shot, text, wait } = app;
  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await openMenu();
  assert.deepEqual(await choices(), ['Watch', 'Record', 'Record the series', 'Details', 'More on this channel']);
  await shot('programme-menu');
  await choose('More on this channel');
  await see('.channel-page .planned');
  assert.equal(await text('.channel-page .name'), show.channel);
  await rest(500);
  await shot('channel-page');
  await press('Down');
  await isLit('Add to favourites');
  await press('Enter');
  await isLit('Remove from favourites');
  await press('Right');
  await see('.planned.selected');
  await shot('channel-page-list');
  for (let i = 0; i < 30 && !(await lit()).includes(show.later); i++) await press('Down'), await rest(100);
  await openMenu();
  assert.deepEqual(await choices(), ['Record', 'Record the series', 'Details', 'More on this channel']);
  await choose('Record the series');
  await see('.planned.selected .plan');
  assert.ok((await lit()).includes(show.later), 'The highlight stays where it was');
  await openMenu();
  assert.deepEqual(await choices(), ["Don't record", 'Recording options', 'Series recording options', "Don't record the series", 'Details', 'More on this channel']);
  await choose('Recording options');
  await see('.drawer .selected');
  await rest(300);
  await shot('recording-options');
  await press('Escape');
  await press('Enter');
  await see('.programme .actions .selected');
  await press('Escape');
  await wait(async () => (await lit())?.includes(show.later));
  await press('Escape');
  await see('.guide .live-cell.selected');
  await isLit(show.now);
});

await walk('A channel goes on below the page about another one', async app => {
  const { choose, find, gone, goToPlace, isLit, it, openMenu, press, run, see, text, wait } = app;
  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('Enter');
  await see('.live-tv.tuned');
  await wait('tv.state === "playing"');
  await press('Up');
  await see('.channel-list .selected');
  await press('Down');
  await openMenu();
  await choose("What's coming up");
  await see('.channel-page .planned');
  const name = await text('.channel-page .name');
  assert.notEqual(name, show.channel);
  assert.equal(await run('tv.state'), 'playing', 'The page is over the picture');
  await app.shot('channel-page-over');
  await press('Down', 'Enter');
  await isLit('Remove from favourites');
  await press('Right');
  await see('.planned.selected');
  await press('Down', 'Enter');
  await see('.programme .actions .selected');
  await app.shot('programme-over');
  await find('Right', 'More on this channel');
  await press('Enter');
  await wait(async () => (await app.all('.channel-page')).length === 2);
  await press('Escape', 'Escape', 'Escape');
  await see('.channel-list .favorite');
  await wait(async () => (await text('.channel-list .selected'))?.includes(name));
  assert.equal(await run('tv.state'), 'playing');
  await openMenu();
  await choose("What's coming up");
  await see('.channel-page .planned');
  await press('Enter');
  await gone('.channel-page');
  await wait(async () => (await text('.live-strip .eyebrow')).endsWith(name));
  await see('.live-tv.tuned');
  await wait('tv.state === "playing"');
}, { onTv: true });

await walk('A list stands on Home for as long as somebody wants it there', async app => {
  const { all, choose, find, goToPlace, openMenu, press, rest, see, shot, text, toast, wait } = app;
  const rows = () => all('.home .row-title');
  await goToPlace('Playlists');
  await see('.grid .card.selected');
  await find('Right', 'Quiet Evening');
  await openMenu();
  await choose('Show on the home screen');
  await toast('Now at the bottom of the home screen. You can move it in the settings for Home');
  await shot('home-pinned');
  await press('Escape');
  await see('.home .card.selected');
  for (let i = 0; i < 15 && (await text('.row.active .row-title')) !== 'Quiet Evening'; i++) await press('Down'), await rest(200);
  assert.equal(await text('.row.active .row-title'), 'Quiet Evening');
  await openMenu();
  await press('Escape');
  await see('.home .card.selected');
  await goToPlace('Playlists');
  await see('.grid .card.selected');
  await find('Right', 'Quiet Evening');
  await openMenu();
  await choose('Remove from the home screen');
  await press('Escape');
  await see('.home .card.selected');
  await wait(async () => !(await rows()).includes('Quiet Evening'));
});

await walk('What somebody leaves halfway goes from Home, and the server forgets the place', async app => {
  const { all, choose, goTo, it, openMenu, see, wait } = app;
  await goTo('Continue watching');
  await openMenu();
  await choose('Remove from Continue watching');
  await wait(async () => !(await all('.home .row .caption')).slice(0, 2).some(name => name.startsWith('Spring')));
  await see('.home .card.selected');
  assert.equal(it.answers.library.dataOf(it.titles('Spring'), it.server.people[0]).PlaybackPositionTicks, 0);
});

/** Whatever is deleted is gone, and everything may be. */
function deleting({ path, method, search, headers, json, send, server, state }) {
  const [, id] = /^\/Items\/([^/]+)$/.exec(path) ?? [];
  if (!id || !(state.dead ??= new Set()).has(id) && !server.library.items.has(id)) return false;
  if (method === 'DELETE') {
    state.dead.add(id);
    server.library.items.delete(id);
    return send(204), true;
  }
  if (state.dead.has(id)) return send(404), true;
  server.answer({ method, path, search, headers: new Headers(headers) }).then(({ json: one }) => json({ ...one, CanDelete: true }));
  return true;
}

await walk('What is suggested in the search is as it stands once somebody has changed it', async app => {
  const { all, choices, choose, openMenu, press, run, see, shot, text, toast, wait } = app;
  for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
  await press('Left', 'Enter');
  await see('.search .card');
  for (let i = 0; i < 12 && !await run('!!document.querySelector(".card.selected")'); i++) await press('Right');
  await openMenu();
  const isWatched = (await choices()).includes('Mark as unwatched');
  await choose(isWatched ? 'Mark as unwatched' : 'Mark as watched');
  const ticks = () => run("Array.from(document.querySelectorAll('.card.selected'), card => card.querySelector('.watched') !== null).join()");
  await wait(async () => (await ticks()) === String(!isWatched));
  await openMenu();
  const name = await text('.drawer .name');
  await choose('Delete');
  await see('.asking');
  await press('Right', 'Enter');
  await toast(`${name} was deleted`);
  await wait(async () => !(await all('.card .caption')).includes(name));
  await see('.card.selected');
  await shot('search-deleted');
}, { policy: admin, reply: deleting });

await walk('A song that plays, and the ones that follow it, have a menu of their own', async app => {
  const { all, choices, choose, down, gone, goToPlace, it, press, see, shot, text, toast, type, up, wait } = app;
  const queue = () => all('.song-queue .type-label');
  await goToPlace('Playlists');
  await see('.grid .card.selected');
  await press('Enter');
  await see('.playlist .entry.selected');
  await press('Enter');
  await see('.listening .controls .selected');
  await wait(async () => (await text('.listening .heading')) !== '');
  await press(...Array(4).fill('Right'), 'Enter');
  await see('.drawer .selected');
  await shot('playing-more');
  const names = await choices();
  assert.deepEqual(names.slice(0, 4), ['Instant mix', 'Save the queue as a playlist', 'Clear the queue', 'Sleep timer']);
  assert.ok(names.includes('Stop the music') && names.includes('Add to a playlist') && names.some(name => name.startsWith('Go to')));
  await choose('Save the queue as a playlist');
  await see('.credentials input');
  await type('Night');
  await press('Enter', 'Enter');
  await toast('Added to Night');
  await see('.listening .controls .selected.more');
  assert.deepEqual(holds(it, 'Night'), holds(it, 'Quiet Evening'));
  await press('Enter');
  await see('.drawer .selected');
  await choose('About the file');
  await see('.story-text');
  await shot('playing-file');
  await press('Up', 'Escape');
  await see('.listening .controls .selected.more');
  await press(...Array(7).fill('Left'), 'Enter');
  await wait(async () => (await queue()).length > 2);
  const before = await queue();
  await press('Up', 'Up', 'Down');
  await shot('queue');
  await down('Enter');
  await see('.drawer .selected');
  await up('Enter');
  await shot('queue-entry');
  assert.deepEqual((await choices()).slice(0, 5), ['Play', 'Play next', 'Move', 'Take out of the queue', 'Add to favourites']);
  await press('Escape', 'Down');
  await down('Enter');
  await see('.drawer .selected');
  await up('Enter');
  await choose('Play next');
  await wait(async () => (await queue())[1] === before[2]);
  assert.ok((await text('.song-line.selected')).startsWith(before[2]), 'The highlight stays on its song');
  await down('Enter');
  await see('.drawer .selected');
  await up('Enter');
  await choose('Move');
  await press('Down', 'Enter');
  await press('Up');
  assert.deepEqual(await queue(), before);
  await down('Enter');
  await see('.drawer .selected');
  await up('Enter');
  await choose('Move');
  await see('.song-line.selected .glyph.move');
  await press('Down');
  await shot('queue-moving');
  assert.deepEqual((await queue()).slice(0, 3), [before[0], before[2], before[1]]);
  await press('Escape');
  assert.deepEqual(await queue(), before);
  await down('Enter');
  await see('.drawer .selected');
  await up('Enter');
  await choose('Take out of the queue');
  await wait(async () => (await queue()).length === before.length - 1);
  await press('Enter');
  await wait(async () => (await text('.listening .heading')) === before[2]);
  await press('Escape');
  await gone('.listening');
  await see('.playlist .entry.selected');
});

await walk('Play in the menu of a song plays that song, and Instant mix goes on from it', async app => {
  const { all, choices, choose, gone, goToPlace, openMenu, press, see, text, type, wait } = app;
  const isPlaying = name => wait(async () => (await text('.listening .heading')) === name);
  await goToPlace('Music');
  await see('.suggestions .card.selected');
  let names;
  for (let left = 8; left > 0; left--) {
    await openMenu();
    names = await choices();
    if (!names.includes('Details')) break;
    await press('Escape', 'Down');
  }
  const song = await text('.drawer .name');
  assert.deepEqual(names.slice(0, 2), ['Play', 'Instant mix']);
  await choose('Play');
  await see('.listening .controls .selected');
  await isPlaying(song);
  await press(...Array(3).fill('Left'), 'Enter');
  await wait(async () => (await all('.song-queue .type-label')).length === 1);
  await press('Escape');
  await openMenu();
  assert.deepEqual((await choices()).slice(0, 4), ['Play', 'Play next', 'Add to the queue', 'Instant mix'], 'While music plays, others can follow it');
  await choose('Add to the queue');
  await app.toast('Added to the queue');
  await openMenu();
  await choose('Instant mix');
  await see('.listening .controls .selected');
  await press(...Array(3).fill('Left'), 'Enter');
  await wait(async () => (await all('.song-queue .type-label')).length > 1);
  await press(...Array(7).fill('Right'), 'Enter');
  await see('.drawer .selected');
  await choose('Save the queue as a playlist');
  await see('.credentials input');
  await type('Night');
  await press('Enter', 'MediaStop');
  await gone('.listening');
  await press('Enter');
  await app.toast('Added to Night');
  await see('.suggestions .card.selected');
});

const COMMANDS = ['MoveUp', 'MoveDown', 'MoveLeft', 'MoveRight', 'Select', 'Back', 'SendString', 'DisplayMessage', 'GoHome', 'SetVolume',
  'Mute', 'Unmute', 'SetRepeatMode', 'SetShuffleQueue', 'SetAudioStreamIndex', 'SetSubtitleStreamIndex'];

/** A TV in the bedroom that does what it is told, and notes it. */
function answerAsBedroom({ path, method, search, body, json, send, server, state }) {
  state.told ??= [];
  const bed = state.bed ??= {
    Id: 'bed', DeviceId: 'bed', DeviceName: 'Bedroom', Client: 'Jellyfin Web', UserId: server.people[0].Id, UserName: server.people[0].Name,
    SupportsRemoteControl: true, SupportedCommands: COMMANDS, PlayState: { CanSeek: true, VolumeLevel: 50, IsMuted: false },
  };
  state.find ??= id => [...server.library.all, ...server.recorded.channels].find(one => one.Id === id);
  state.report ??= () => { for (const line of state.lines) line.say({ MessageType: 'Sessions', Data: state.isGone ? [] : [bed] }); };
  const query = new URLSearchParams(search);
  const change = (fields = {}) => {
    Object.assign(bed.PlayState, fields);
    send(204);
    setTimeout(state.report, 50);
  };
  if (path === '/Sessions' && method === 'GET') return json(state.isGone ? [] : [bed]), true;
  if (!path.startsWith('/Sessions/bed/')) return false;
  const order = path.slice('/Sessions/bed/'.length);
  if (order === 'Playing') {
    const ids = query.get('itemIds').split(',');
    const item = state.find(ids[Number(query.get('startIndex') ?? 0)]);
    state.told.push(`${query.get('playCommand')} ${item.Name} of ${ids.length}`);
    const { Source: source, ...facts } = item;
    bed.NowPlayingItem = { ...facts, MediaStreams: source?.MediaStreams ?? [] };
    change({ PositionTicks: Number(query.get('startPositionTicks') ?? 0), IsPaused: false });
  } else if (order === 'Command') {
    const { Name, Arguments: words = {} } = body;
    state.told.push([Name, ...Object.values(words)].join(' '));
    change(Name === 'SetVolume' ? { VolumeLevel: Number(words.Volume) } : Name === 'SetRepeatMode' ? { RepeatMode: words.RepeatMode } : {});
  } else {
    state.told.push(order.replace('Playing/', ''));
    if (order === 'Playing/Stop') delete bed.NowPlayingItem;
    change(order === 'Playing/Pause' ? { IsPaused: true } : order === 'Playing/Unpause' ? { IsPaused: false } : {});
  }
  return true;
}

await walk('A film goes to another TV, which is controlled from here, and comes back', async app => {
  const { all, choices, choose, down, find, gone, goTo, it, openMenu, press, run, see, shot, text, type, up, wait } = app;
  const told = words => wait(() => it.told.at(-1)?.startsWith(words));
  await goTo('Continue watching');
  await find('Right', 'Spring');
  await openMenu();
  assert.equal((await choices())[5], 'Play on another device');
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).length === 2);
  assert.deepEqual(await all('.drawer .option-words'), ['This TV', 'Bedroom\nJellyfin Web']);
  await shot('devices');
  await choose('Bedroom');
  await see('.remote-controls .other-time.selected');
  await told('PlayNow Spring of 1');
  assert.ok(await run('!document.querySelector(".watch")'), 'Nothing plays here');
  await wait(async () => (await text('.other-at')).startsWith('6:0'));
  await shot('control');
  await press('Enter');
  await told('Pause');
  await press('Right');
  assert.ok((await text('.other-time .aim')).startsWith('6:'));
  await told('Seek');
  await press('Down');
  assert.equal(await run('document.querySelector(".selected").title'), 'Play');
  await press(...Array(7).fill('Right'), 'Enter');
  await told('SetVolume 55');
  await wait(async () => (await text('.other-level')) === 'Volume 55%');
  await press('Down');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await choices(), ['Repeat', 'Shuffle', 'Use this remote there', 'Type text there', 'Send a message', 'Go to home']);
  await press('Enter');
  await told('SetRepeatMode RepeatAll');
  await wait(async () => (await text('.drawer .selected')).includes('Everything in the queue'));
  await shot('control-more');
  await choose('Use this remote there');
  await see('.pad');
  await press('Left');
  await told('MoveLeft');
  await shot('control-pad');
  await press('Enter');
  await told('Select');
  await down('Enter');
  await told('Back');
  await up('Enter');
  await press('Escape');
  await choose('Send a message');
  await see('.typing input');
  await shot('control-message');
  await type('Supper');
  await press('Enter', 'Enter');
  await told('DisplayMessage Message from Alex Supper');
  await press('Escape', 'Escape');
  await gone('.remote-controls');
  await see('.home .card.selected');
  await press('Enter');
  await see('.detail .actions .selected');
  await press('Enter');
  await see('.remote-controls');
  assert.ok(await run('!document.querySelector(".watch")'), 'It still goes there');
  await find('Down', 'Continue on this TV');
  await press('Enter');
  await told('Stop');
  await see('.watch');
  await press('Escape');
  await see('.detail .actions .selected');
}, { reply: answerAsBedroom });

await walk('Whoever lets go of another TV plays here again', async app => {
  const { all, choose, find, gone, goToPlace, it, press, see, shot, text, wait } = app;
  await goToPlace('Playlists');
  await see('.grid .card.selected');
  await press('Enter');
  await see('.playlist .entry.selected');
  await press('Enter');
  await see('.listening .controls .selected');
  await wait(async () => (await text('.listening .heading')) !== '');
  const song = await text('.listening .heading');
  await press(...Array(4).fill('Right'), 'Enter');
  await see('.drawer .selected');
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).length === 2);
  await choose('Bedroom');
  await see('.remote-controls .other-main .square');
  await gone('.listening');
  assert.match(it.told[0], new RegExp(`^PlayNow ${song} of \\d+$`), 'What plays here moves there with all that follows');
  await find('Down', 'Queue');
  await press('Enter');
  await see('.drawer .selected');
  await shot('control-queue');
  await press('Escape');
  await find('Down', 'Continue on this TV');
  await find('Right', 'Disconnect');
  await press('Enter');
  await gone('.remote-controls');
  await see('.playlist .entry.selected');
  await press('Enter');
  await see('.listening .controls .selected');
}, { reply: answerAsBedroom });

/** Sends what is lit to the bedroom, and comes back to the page it was on. */
async function send({ all, choose, gone, openMenu, press, see, wait }) {
  await openMenu();
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await choose('Bedroom');
  await see('.remote-controls .selected');
  await press('Escape');
  await gone('.remote-controls');
}

await walk('The keys for playing are for the other TV on every page here', async app => {
  const { find, gone, goTo, goToPlace, it, press, rest, see, wait } = app;
  const told = (...words) => wait(() => it.told.slice(-words.length).join() === words.join());
  await goTo('Continue watching');
  await find('Right', 'Spring');
  await send(app);
  await see('.home .card.selected');
  await find('Left', 'Sintel').catch(() => find('Right', 'Sintel'));
  await press('MediaPlayPause');
  await told('PlayNow Spring of 1', 'Pause');
  await press('Enter');
  await see('.detail .actions .selected');
  await rest(1200);
  await press('MediaPlayPause');
  await told('PlayNow Spring of 1', 'Pause', 'Unpause');
  await press('MediaTrackNext', 'MediaStop');
  await told('Unpause', 'Stop');
  await rest(1200);
  await press('MediaPlayPause');
  await told('Stop', 'PlayNow Sintel of 1');
  await see('.remote-controls');
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('MediaPlayPause');
  await told('PlayNow Sintel of 1', 'Pause');
  await press('Enter');
  await see('.remote-controls');
  await told('Pause', `PlayNow ${show.channel} of 1`);
  await press('Escape');
  await gone('.remote-controls');
  await rest(1200);
  await press('MediaPlayPause');
  await told(`PlayNow ${show.channel} of 1`, 'Pause');
  await press('Down');
  await rest(1200);
  await press('MediaPlayPause');
  await wait(() => /^PlayNow/.test(it.told.at(-1)) && !it.told.at(-1).includes(show.channel));
}, { reply: answerAsBedroom });

await walk('The list of devices stays when what is below it changes', async app => {
  const { all, choose, goTo, it, openMenu, press, rest, run, see, text, wait } = app;
  await goTo('Continue watching');
  await press('MediaPlayPause');
  await see('.watch');
  await rest(1000);
  let answer;
  it.held = new Promise(done => { answer = done; });
  await press('Escape');
  await see('.home .card.selected');
  await openMenu();
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await press('Down');
  answer();
  await rest(1500);
  assert.equal(await text('.drawer .selected .option-label'), 'Bedroom');
  await press('Enter');
  await see('.remote-controls .selected');
  assert.match(it.told[0], /^PlayNow .* of 1$/);
  await press('Escape');
  await see('.home .card.selected');
  assert.ok(await run('!document.querySelector(".drawer")'));
}, {
  reply(data) {
    const { path, state, method, search, headers, body, server, json } = data;
    if (answerAsBedroom(data)) return true;
    if (!state.held || path !== '/UserItems/Resume') return false;
    state.held.then(() => server.answer({ method, path, search, body, headers: new Headers(headers) })).then(({ json: found }) => json(found));
    return true;
  },
});

await walk('A channel of the six places goes to the other TV as well', async app => {
  const { all, choose, down, find, gone, it, press, run, see, up, wait } = app;
  const told = words => wait(() => it.told.at(-1)?.startsWith(words));
  await press(0);
  await find('Down', 'Films');
  await press('Down', 'Right');
  await see('.large-list .large-card.selected, .large-list .card.selected');
  await down('Enter');
  await see('.drawer .selected');
  await up('Enter');
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await choose('Bedroom');
  await see('.remote-controls .selected');
  for (let i = 0; i < 5 && !await run('!!document.querySelector(".six-name")'); i++) {
    await press('Escape');
    await app.rest(600);
  }
  await press(2);
  await told('PlayNow Northlight of 1');
  await see('.remote-controls .selected');
  assert.ok(await run('!document.querySelector(".watch")'), 'There is nothing to see of it here');
  await press('Escape');
  await see('.six-name');
  await press(2);
  await see('.remote-controls .selected');
  await find('Down', 'Continue on this TV');
  await press('Enter');
  await told('Stop');
  await see('.simple-watch');
  await wait('tv.state === "playing"');
  await press('Escape');
  await see('.six-name');
  await gone('.watch');
}, { on: true, onTv: true, start: '.six-name', reply: answerAsBedroom });

await walk('A TV that is switched off is let go of', async app => {
  const { all, choose, gone, goTo, it, openMenu, see, wait } = app;
  await goTo('Continue watching');
  await openMenu();
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).length === 2);
  await choose('Bedroom');
  await see('.remote-controls');
  delete it.bed.NowPlayingItem;
  it.report();
  await app.says('Nothing is playing there');
  await app.shot('control-idle');
  it.isGone = true;
  it.report();
  // The server can miss it for a moment.
  await wait(async () => (await all('.recording-notice .toast-words')).includes('Bedroom is no longer connected'), 20000);
  await gone('.remote-controls');
  await see('.home .card.selected');
}, { reply: answerAsBedroom });

await walk('What is on here goes to another TV from the menu over it, and a channel as well', async app => {
  const { all, choose, find, gone, goTo, goToPlace, it, press, run, see, shot, text, wait } = app;
  const sendToBedroom = async () => {
    await choose('Play on another device');
    await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
    await shot('devices-' + (it.told?.length ?? 0));
    await choose('Bedroom');
    await see('.remote-controls .selected');
  };
  await goTo('Continue watching');
  await press('Enter');
  await see('.detail .actions .selected');
  await press('Enter');
  await see('.watch');
  await wait('tv.state === "playing"');
  await press('Down');
  await see('.options .button.selected');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await sendToBedroom();
  assert.equal(it.told[0], 'PlayNow Spring of 1');
  assert.ok(await run('!document.querySelector(".watch")'), 'It has gone from here');
  await press('Escape');
  await see('.detail .actions .selected');
  await press('Escape');
  await see('.home .card.selected');
  await press('Up', 'Left', 'Left', 'Enter');
  await see('.people.side');
  await find('Up', 'Play on another device');
  assert.equal(await text('.person-action.selected .option-detail'), 'Bedroom');
  await shot('person-panel');
  await press('Enter');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await choose('Bedroom');
  await see('.remote-controls .selected');
  await find('Down', 'Continue on this TV');
  await find('Right', 'Disconnect');
  await press('Enter');
  await gone('.remote-controls');
  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('Enter');
  await see('.live-tv.tuned');
  await wait('tv.state === "playing"');
  await press('Enter', 'Down');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await sendToBedroom();
  assert.match(it.told.at(-1), /^PlayNow .* of 1$/);
  await shot('control-channel');
  await press('Escape');
  await see('.guide .live-cell.selected');
  await press('Enter');
  await see('.remote-controls .selected');
  assert.ok(await run('!document.querySelector(".live-tv.tuned")'), 'The next one goes there as well');
  await find('Down', 'Continue on this TV');
  await press('Enter');
  await see('.live-tv.tuned');
  await wait(() => it.told.at(-1) === 'Stop');
}, { reply: answerAsBedroom, onTv: true });
