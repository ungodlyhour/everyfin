// What somebody sees while Seerr is slow, away or taken from them.
import assert from 'node:assert/strict';
import { asks, decides, hurry, hurryFrom, openDiscover, row, walk } from './requests_walk.mjs';
import { SeerrServer } from './seerr_server.mjs';

/** Has the address of a picture from outside say which one it is. */
const named = `{ const { open } = XMLHttpRequest.prototype, names = new WeakMap, { createObjectURL } = URL;
  XMLHttpRequest.prototype.open = function (method, url, ...more) {
    this.addEventListener('loadend', () => this.responseType === 'blob' && this.response && names.set(this.response, url));
    return open.call(this, method, url, ...more);
  };
  URL.createObjectURL = blob => createObjectURL.call(URL, blob) + '#' + names.get(blob).split('/').pop();
}`;

/** The series of ours, of which some is on its way. */
const someOfSeries = () => {
  const seerr = new SeerrServer({ permissions: asks, here: { 202: [1] } });
  seerr.wishes.push({ id: 20, number: 202, status: 2, days: 2, seasons: [2],
    downloads: [seerr.file('b', 10, 24, { seasonNumber: 2, episodeNumber: 1, title: 'Back Again' })] });
  return seerr;
};

/** Nobody knows that the server offers [seerr] until this is let go. */
const unknownAtFirst = seerr => {
  seerr.hold(/^GET about$/);
  return seerr;
};

/** Opens the first title of a library. */
async function openIn({ press, read, rest, run, see }, library) {
  await press('Up');
  for (let i = 0; i < 12 && await read('.navigation .selected') !== library; i++) await press('Right');
  await see('.library .card .caption');
  for (let i = 0; i < 5 && !await run("!!document.querySelector('.library .card.selected')"); i++) {
    await press('Down');
    await rest(300);
  }
  await press('Enter');
  await see('.hero .button.selected');
}

/** The app goes out of sight and comes back, which has it ask what the server offers. */
const look = ({ run }) => run(`for (const hidden of [true, false]) {
  Object.defineProperty(document, 'hidden', { configurable: true, value: hidden });
  document.dispatchEvent(new Event('visibilitychange'));
}`);

/** Whoever runs the server takes it from this person, and the app hears of that. */
async function take(app, seerr) {
  seerr.isTaken = true;
  const before = app.server.requests.length;
  await look(app);
  await app.wait(() => app.server.requests.slice(before).includes('/everyfin/api/about'));
  await app.rest(500);
}

/** Goes down to the row that begins so. */
async function goTo({ press, read, reads, rest }, name) {
  for (let i = 0; i < 9 && !(await read('.row.active .row-title') || '').startsWith(name); i++) {
    await press('Down');
    await rest(300);
  }
  await reads('.row.active .row-title', name);
}

await Promise.all([
  walk('A request in the list keeps its own picture', decides, async (app, seerr) => {
    const { event, press, read, reads, run, wait } = app;
    const covers = () => run(`Array.from(document.querySelectorAll('.request-line'), line => [
      line.querySelector('.type-label').textContent, (line.querySelector('.cover img')?.src || '').split('#')[1]])`);
    const all = { 'Stone Orchard': 'tears-of-steel', 'Night Ferry': 'coffee-run', 'Harbour Lights': 'caminandes', 'North Window': 'wing-it' };
    const areTheirs = async count => {
      const found = await covers();
      return found.length === count && found.every(([name, picture]) => picture === all[name] + '-poster.jpg');
    };
    const settled = async count => {
      for (let i = 0; i < 40 && !await areTheirs(count); i++) await app.rest(50);
      assert.ok(await areTheirs(count), JSON.stringify(await covers()));
    };
    await openDiscover(app);
    await press('Right', 'Right', 'Right', 'Enter');
    await reads('.request-line.selected', 'Night Ferry');
    await settled(3);
    seerr.wishes.unshift({ id: 50, number: 112, asker: 3, days: 0 });
    await reads('.request-line', 'Stone Orchard');
    await settled(4);
    assert.match(await read('.request-line.selected'), /Night Ferry/);
    await event('keyDown', 'Enter');
    await reads('.item-menu', 'Decline');
    await event('keyUp', 'Enter');
    for (let i = 0; i < 6 && !(await read('.item-menu .selected')).includes('Decline'); i++) await press('Down');
    await press('Enter');
    await reads('.recording-notice', 'Declined');
    await wait("document.querySelectorAll('.request-line').length === 3");
    await settled(3);
  }, { early: named + hurry }),

  walk('A row that comes while a request is sent leaves the highlight where it was', asks, async (app, seerr) => {
    const { event, press, read, reads, rest, run, see, wait } = app;
    const suggestions = seerr.hold(/recommendations$/);
    const sending = seerr.hold(/^POST request$/);
    await openDiscover(app);
    await goTo(app, 'Trending');
    await reads('.card.selected', 'Low Tide');
    await event('keyDown', 'Enter');
    await reads('.item-menu', 'Request');
    await event('keyUp', 'Enter');
    await press('Down', 'Enter');
    await wait(() => sending.count);
    await see('.held .fins');
    suggestions.letGo();
    await rest(1000);
    await press('Down', 'Enter');
    assert.ok(await run("!!document.querySelector('.held') && !document.querySelector('.selected')"), 'No key does anything meanwhile');
    sending.letGo();
    await reads('.recording-notice', 'approve');
    await wait(`!document.querySelector('.held')`);
    await reads('.card.selected', 'Low Tide');
    await rest(800);
    await press('Down');
    await reads('.row.active .row-title', 'Film genres');
    await see('.strip .selected');
    await press('Up');
    await reads('.card.selected', 'Low Tide');
    await goTo({ ...app, press: () => press('Up') }, 'Suggestions for you');
    assert.equal(sending.count, 1);
  }),

  walk('Whoever does not wait for a decision has left', decides, async (app, seerr) => {
    const { press, read, reads, see, wait } = app;
    const deciding = seerr.hold(/approve$/);
    await openDiscover(app);
    await press('Enter');
    await reads('.hero .button.selected', 'Approve');
    await press('Enter');
    await wait(() => deciding.count);
    await press('Escape');
    await see('.home .card.selected');
    assert.doesNotMatch(await read('.toasts'), /Approved/);
    deciding.letGo();
    await reads('.recording-notice', 'Approved');
    await reads('.navigation', 'Discover2');
    await reads('.card.selected .note', 'Ben');
    assert.equal(deciding.count, 1);
  }),

  walk('What was still asked for when somebody went on is there when they come back', asks, async (app, seerr) => {
    const { press, read, reads, rest, see, wait } = app;
    await openDiscover(app);
    await reads('.card.selected', 'Charge');
    let asking = seerr.hold(/recommendations$/);
    await press('Enter');
    await reads('.row-title', 'Cast and crew');
    await goTo(app, 'Cast');
    await wait(() => asking.count);
    await press('Enter');
    await see('.person-words');
    const credits = seerr.hold(/^GET person/);
    await reads('.row-title', 'Films');
    await goTo(app, 'Films');
    await wait(() => credits.count);
    await press('Enter');
    await see('.detail .hero .copy:not(.person-copy)');
    credits.letGo();
    await rest(500);
    await press('Escape');
    await see('.person-words');
    await wait(row('Not in your library'));
    asking.letGo();
    await rest(500);
    await press('Escape');
    await reads('.row.active .row-title', 'Cast and crew');
    await wait(row('Not in your library'));
    assert.equal(await read('.row.active .row-title'), 'Cast and crew');
  }),

  walk('What more there is of a series is there for whoever comes back', asks, async (app, seerr) => {
    const { press, reads, rest, wait } = app;
    await reads('.navigation', 'Discover');
    await rest(800);
    const asking = seerr.hold(/^GET tv\/202/);
    await openIn(app, 'Series');
    await wait(row('Episodes'));
    await wait(() => asking.count);
    await goTo(app, 'Episodes');
    await press('Enter');
    await wait(`${row('Episodes')} === undefined`);
    asking.letGo();
    await rest(500);
    await press('Escape');
    await wait(row('Season 2, on its way'));
    await reads('.row.active .row-title', 'Episodes');
    await reads('.seasons .button:last-child', '3 more seasons');
  }, { seerr: someOfSeries() }),

  walk('What a collection lacks comes also after somebody has come back to it', asks, async (app, seerr) => {
    const { press, reads, rest, run, wait } = app;
    await reads('.navigation', 'Discover');
    const asking = seerr.hold(/^GET collection/);
    await openIn(app, 'Collections');
    await press('Down');
    await wait(() => asking.count);
    await reads('.collection .card.selected', 'Big Buck Bunny');
    await press('Enter');
    await wait(row('Cast and crew'));
    await press('Escape');
    await reads('.collection .card.selected', 'Big Buck Bunny');
    asking.letGo();
    await wait(row('Not in your library'));
    assert.equal(asking.count, 1);
    await press('Down');
    await reads('.row.active .card.selected', 'Low Tide');
    // It goes before the highlight has been there for long enough to fetch the pictures of the row.
    await run('patience = 1500');
    await press('Right');
    seerr.isTaken = true;
    await wait(`!${row('Not in your library')}`);
    await reads('.collection .card.selected', 'Big Buck Bunny');
    await rest(1500);
    await wait('true');
  }, { early: hurry + 'var patience = 0; { const later = setTimeout; setTimeout = (run, time, ...more) => later(run, time < 500 ? Math.max(time, patience) : time, ...more); }' }),

  walk('What a collection lacks comes also when the library changes while a menu is over it', asks, async (app, seerr) => {
    const { event, lines, press, reads, rest, see, wait } = app;
    await reads('.navigation', 'Discover');
    const asking = seerr.hold(/^GET collection/);
    await openIn(app, 'Collections');
    await press('Down');
    await wait(() => asking.count);
    await rest(300);
    await event('keyDown', 'Enter');
    await see('.drawer .selected');
    await event('keyUp', 'Enter');
    for (const line of lines) line.say({ MessageType: 'LibraryChanged', Data: { FoldersAddedTo: [], FoldersRemovedFrom: [], ItemsAdded: [], ItemsRemoved: [], ItemsUpdated: [], CollectionFolders: [] } });
    await rest(2600);
    asking.letGo();
    await rest(500);
    await press('Escape');
    await reads('.detail', 'Not in your library');
  }),

  walk('Nothing of it stays when it is taken from somebody', asks, async (app, seerr) => {
    const { press, read, reads, rest, see, wait, run } = app;
    await reads('.navigation', 'Discover');
    await openIn(app, 'Series');
    await reads('.seasons .button:last-child', '3 more seasons');
    await goTo(app, 'Season 2, on its way');
    await wait(row('Not in your library'));
    for (let i = 0; i < 5 && await run("!document.querySelector('.seasons .button.selected')"); i++) await press('Up');
    await press('Right');
    await reads('.seasons .button.selected', '3 more seasons');
    await press('Enter');
    await reads('.asking', 'Which seasons?');
    seerr.isTaken = true;
    await wait("!document.querySelector('.asking')");
    await wait(`!${row('Not in your library')} && !${row('on its way')}`);
    await reads('.seasons .button.selected', 'Series 1');
    assert.equal(await run("document.querySelectorAll('.seasons .button').length"), 1);
    await press('Escape');
    await see('.navigation');
    assert.doesNotMatch(await read('.navigation'), /Discover/);
  }, { early: hurry, seerr: someOfSeries() }),

  walk('Nobody comes back to a list that was taken from them', asks, async (app, seerr) => {
    const { press, read, reads, see } = app;
    await openDiscover(app);
    await goTo(app, 'Your requests');
    for (let i = 0; i < 9 && !(await read('.selected')).startsWith('Show all'); i++) await press('Right');
    await press('Enter');
    await see('.request-line.selected');
    for (let i = 0; i < 9 && !(await read('.request-line.selected')).includes('Charge'); i++) await press('Down');
    await press('Enter');
    await see('.detail:not(.outside) .hero .button.selected');
    await take(app, seerr);
    await press('Escape');
    await see('.home:not(.outside) .card.selected');
    await reads('.navigation .current', 'Home');
  }),

  walk('What was still on its way when it was taken does not open', asks, async (app, seerr) => {
    const { press, read, reads, rest, run, see, wait } = app;
    for (const isRefused of [true, false]) {
      seerr.isTaken = false;
      await openDiscover(app);
      await goTo(app, 'Trending');
      await reads('.card.selected', 'Low Tide');
      const asking = seerr.hold(/^GET movie\/101$/);
      await press('Enter');
      await wait(() => asking.count);
      await take(app, seerr);
      seerr.isTaken = isRefused;
      asking.letGo();
      await see('.home:not(.outside) .card.selected');
      await rest(500);
      assert.ok(await run("!document.querySelector('.failure')"));
      assert.doesNotMatch(await read('.navigation'), /Discover/);
      seerr.isTaken = false;
      await look(app);
    }
  }),

  walk('A page asks nothing behind a question or the screensaver', asks, async (app, seerr) => {
    const { press, reads, rest, run, see, wait } = app;
    const count = () => seerr.asked.filter(path => path === 'movie/107').length;
    const isQuiet = async () => {
      // What was on its way already may still come.
      await rest(700);
      const before = count();
      await rest(2000);
      assert.equal(count(), before);
    };
    const goesOn = async () => {
      const before = count();
      await wait(() => count() > before + 1);
    };
    await openDiscover(app);
    await goTo(app, 'Trending');
    for (let i = 0; i < 9 && !(await app.read('.card.selected')).includes('North Window'); i++) await press('Right');
    await press('Enter');
    await reads('.hero .button.selected', 'Take back');
    await goesOn();
    await press('Enter');
    await reads('.asking', 'Take back your request');
    await isQuiet();
    await press('Escape');
    await goesOn();
    await run('ahead = 3600000');
    await see('.saver');
    await isQuiet();
    await press('Left');
    await wait("!document.querySelector('.saver')");
    await goesOn();
  }, { early: `var ahead = 0; { const now = performance.now.bind(performance); performance.now = () => now() + ahead; }` + hurry }),

  walk('Pages that were open before it was offered have it all the same', asks, async (app, seerr) => {
    const { press, read, reads, wait } = app;
    assert.doesNotMatch(await read('.navigation'), /Discover/);
    await openIn(app, 'Series');
    await wait(row('Episodes'));
    seerr.held[0].letGo();
    await reads('.seasons .button:last-child', '3 more seasons');
    await goTo(app, 'Season 2, on its way');
  }, { seerr: unknownAtFirst(someOfSeries()) }),

  walk('A search that was open before it was offered has it all the same', asks, async (app, seerr) => {
    const { press, read, reads, see, wait } = app;
    assert.doesNotMatch(await read('.navigation'), /Discover/);
    await press('Up', 'Left');
    await see('.search .card');
    seerr.held[0].letGo();
    await wait(row('Your requests'));
    await wait(row('Suggestions for you'));
  }, { seerr: unknownAtFirst(new SeerrServer({ permissions: asks })) }),

  walk('Discover comes by itself once the service is back, and once somebody is let in', asks, async (app, seerr) => {
    const { press, read, reads, see } = app;
    await reads('.navigation', 'Discover');
    seerr.isAway = true;
    await press('Up', 'Right');
    await reads('.failure .heading', "Can't reach the service for requests");
    await reads('.navigation .selected', 'Discover');
    seerr.isAway = false;
    seerr.isClosed = true;
    await reads('.failure .heading', 'Whoever runs your server can add you');
    await press('Down');
    await reads('.failure .button.selected', 'Try again');
    seerr.isClosed = false;
    await see('.home .card.selected');
    assert.equal(await read('.navigation .current'), 'Discover');
    seerr.isClosed = true;
    await reads('.failure .heading', 'Whoever runs your server can add you');
    assert.equal(await read('.navigation .current'), 'Discover');
    Object.assign(seerr, { isClosed: false, isTaken: true });
    await see('.home .card.selected');
    assert.equal(await read('.navigation .current'), 'Home');
    assert.doesNotMatch(await read('.navigation'), /Discover/);
  }, { early: hurryFrom(5000) }),

  walk('Whoever loses the account there comes back to what a title was opened from', asks, async (app, seerr) => {
    const { press, read, reads, see } = app;
    const openTitle = async name => {
      await see('.card.selected .caption');
      await press(...Array(6).fill('Left'));
      for (let i = 0; i < 9 && !(await read('.card.selected') || '').includes(name); i++) await press('Right');
      await press('Enter');
      await see('.detail.outside .hero .button.selected');
    };
    await reads('.navigation', 'Discover');
    await openIn(app, 'Collections');
    await goTo(app, 'Not in your library');
    await openTitle('Low Tide');
    seerr.isClosed = true;
    await reads('.collection .card.selected', 'Big Buck Bunny');

    seerr.isClosed = false;
    await press('Escape', 'Escape', 'Escape');
    await openDiscover(app);
    await goTo(app, 'Trending');
    await openTitle('North Window');
    seerr.isClosed = true;
    await reads('.failure .heading', 'Whoever runs your server can add you');
    assert.equal(await read('.navigation .current'), 'Discover');

    seerr.isClosed = false;
    await goTo(app, 'Trending');
    await openTitle('North Window');
    seerr.isTaken = true;
    await see('.home .card.selected');
    assert.equal(await read('.navigation .current'), 'Home');
  }, { early: hurry }),

  walk('An empty Discover says so', 0, async (app, seerr) => {
    const { press, read, reads, wait, run } = app;
    await reads('.navigation', 'Discover');
    await press('Up', 'Right');
    await wait("document.querySelector('.nothing-here')?.offsetHeight > 0");
    await reads('.nothing-here', 'Nothing here yet.');
    await press('Down');
    await reads('.strip .selected', 'Show all');
    assert.ok(await run("document.querySelector('.nothing-here').getBoundingClientRect().bottom < document.querySelector('.row-title').getBoundingClientRect().top"));
  }, { seerr: new SeerrServer({ permissions: 0, wishes: [], rows: [] }) }),

  walk('Where nothing is here, what is missing stands below the words that say so', asks, async (app, seerr) => {
    const { press, read, reads, rest, run, see, wait } = app;
    const { reply } = seerr;
    seerr.reply = request => {
      const isInside = /personIds=/i.test(request.search) || /parentId=/i.test(request.search) && !/includeItemTypes=/i.test(request.search);
      if (request.path !== '/Items' || !isInside) return reply.call(seerr, request);
      request.json({ Items: [], TotalRecordCount: 0 });
      return true;
    };
    const edges = selector => run(`(() => { const { top, bottom } = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect(); return { top, bottom }; })()`);
    await reads('.navigation', 'Discover');
    await openIn(app, 'Collections');
    await wait(row('Not in your library'));
    const words = '.track > .row-title';
    assert.equal(await read(words), 'Nothing in it yet. Hold OK on a film to add it');
    const first = await edges(words);
    assert.ok(first.bottom <= (await edges('.row .row-title')).top);
    await press('Down');
    await reads('.row.active .card.selected', 'Low Tide');
    // The rows take a moment to move.
    await rest(500);
    const { top } = await edges('.row .row-title');
    assert.ok((await edges(words)).bottom <= 0);
    assert.ok(await run("document.querySelector('.corner').hidden"));
    await press('Escape', 'Escape', 'Escape');
    await see('.home .card.selected');
    await openIn(app, 'Films');
    await goTo(app, 'Cast and crew');
    await press('Enter');
    await wait(row('Not in your library'));
    assert.equal(await read('.person-empty'), 'There is nothing of theirs on this server');
    await press('Down');
    await reads('.row.active .card.selected', 'Low Tide');
    await wait(`document.querySelector('.row .row-title').getBoundingClientRect().top === ${top}`);
    assert.ok((await edges('.person-empty')).bottom <= top);
  }),

  walk('A row of names has the highlight in its middle', asks, async app => {
    const { press, rest, run } = app;
    await openDiscover(app);
    await goTo(app, 'Studios');
    const place = () => run("(() => { const { left, right } = document.querySelector('.strip .selected').getBoundingClientRect(); return { left, right, middle: (left + right) / 2 }; })()");
    const start = await place();
    for (const key of ['Right', 'Left']) {
      const seen = [];
      for (let i = 0; i < 12; i++) {
        await press(key);
        await rest(30);
        seen.push(Math.round((await place()).middle));
      }
      assert.ok(seen.filter(middle => Math.abs(middle - 640) < 2).length > 2, key + ': ' + seen);
    }
    assert.equal((await place()).left, start.left);
    await press(...Array(12).fill('Right'));
    assert.ok(Math.abs((await place()).right + start.left - 1280) < 2, 'The last one ends where the page does');
  }),
]);
