// What can be done with a title, a song, a list, a person or a channel, from its card and from its own page.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

const only = process.argv[2];

/** The app of Alex, in a [world] with a policy, features of our plugin and answers of its own. */
async function walk(what, steps, world = {}) {
  if (only && !what.includes(only)) return;
  const it = await serveSimple(process.env.LIGHT_BUILD, { on: false, ...world });
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex']) });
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
    await see('.home .card.selected');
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
    'Play', 'Shuffle', 'Details', 'Mark as watched', 'Add to favourites', 'Add to a playlist', 'Add to a collection',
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
    'Resume', 'Play from the start', 'Details', 'Mark as watched', 'Remove from favourites', 'Remove from Continue watching',
    'Add to a playlist', 'Add to a collection', 'About the file', 'Search for subtitles', 'Delete subtitles',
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
  assert.deepEqual(await choices(), ['Add to favourites', 'Rename', 'Who can see it', 'Show on the home screen', 'Add to a playlist', 'Delete']);
  await shot('playlist-more');
  await choose('Rename');
  await see('.credentials input');
  assert.equal(await run("document.querySelector('.credentials input').value"), 'Short Films for Tonight');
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
  assert.deepEqual(await app.choices(), ['Show on the home screen', 'Add to a playlist', 'Add to a collection', 'Delete']);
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
  assert.deepEqual(await choices(), ['Remove from Continue watching', 'Add to a playlist', 'Add to a collection', 'About the file',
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
  assert.deepEqual(await choices(), ['Refresh information']);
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
  assert.deepEqual(await choices(), ['Add to a playlist', 'Add to a collection', 'Refresh information']);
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
  const { all, choices, choose, down, find, goToPlace, it, press, rest, run, see, shot, text, toast, type, up, wait } = app;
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
  await see('.listening .controls .selected');
  assert.deepEqual(holds(it, 'Night'), holds(it, 'Quiet Evening'));
  await press(...Array(3).fill('Left'), 'Enter');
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
});
