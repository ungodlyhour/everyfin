import assert from 'node:assert/strict';
import { asks, decides, hurry, hurryFrom, openDiscover, row, walk } from './requests_walk.mjs';
import { SeerrServer } from './seerr_server.mjs';

await Promise.all([
  walk('Nothing of requests without the plugin', null, async ({ rest, read, server }) => {
    await rest(1000);
    assert.doesNotMatch(await read('.navigation'), /Discover/);
    assert.ok(!server.requests.some(path => path.includes('/requests/')));
  }, { seerr: null }),

  walk('Discover shows what the library lacks and what waits', decides, async (app, seerr) => {
    const { press, read, reads, see, wait, run } = app;
    await reads('.navigation', 'Discover3');
    await openDiscover(app);
    assert.match(await read('.row-title'), /Waiting for approval/);
    assert.match(await read('.card.selected .note'), /Ann/);
    await press('Down');
    await wait(`${row('Your requests')}?.querySelector('.card .progress')`);
    await press('Down', 'Down', 'Down');
    await see('.strip .selected');
    await wait(`${row('Popular films')}?.querySelector('.sign.add')`);
    const about = await read('.heading');
    seerr.isAway = true;
    await press('Right', 'Right', 'Enter');
    await reads('.list-name', 'Comedy');
    await reads('.empty .glyph.error + .type-heading', "Can't reach the service for requests");
    seerr.isAway = false;
    await reads('.empty .button.selected', 'Try again');
    await press('Enter');
    await wait(`document.querySelectorAll('.outside-list .card').length > 7`);
    const first = await read('.card.selected');
    await press('PageDown');
    await wait(`document.querySelector('.card.selected').offsetTop > document.querySelector('.card').offsetTop`);
    await press('PageUp');
    await reads('.card.selected', first);
    await press('Escape');
    await reads('.strip .selected', 'Comedy');
    assert.equal(await read('.heading'), about, 'What the page is about is still there');
    assert.ok(await run(`document.querySelectorAll('.card').length < 60`), 'Only what is in sight has cards');
  }),

  walk('Whoever only asks has nothing to decide', asks, async (app, seerr) => {
    const { press, read, reads } = app;
    await openDiscover(app);
    assert.match(await read('.row-title'), /Your requests/);
    assert.doesNotMatch(await read('.navigation'), /Discover\d/);
    assert.ok(!seerr.asked.includes('request'), 'Nobody asks for a list that is not theirs');
    await press('Down', 'Down');
    await reads('.row.active .row-title', 'Trending');
  }),

  walk('A film is asked for, and taken back', asks, async (app, seerr) => {
    const { press, read, reads, see, wait } = app;
    await openDiscover(app);
    await press('Down', 'Down');
    await reads('.card.selected', 'Low Tide');
    await press('Enter');
    await see('.standing-text');
    await reads('.stand-note', 'Not in your library.');
    await reads('.hero .button.selected', 'Request');
    await press('Up', 'Enter');
    await reads('.story.outside .type-title', 'Low Tide');
    await press('Escape');
    await see('.hero .story-stop.selected');
    await press('Down');
    await reads('.hero .button.selected', 'Request');
    assert.ok(!seerr.asked.some(path => path === 'movie/101/recommendations'), 'Nobody looks further before somebody goes down');
    await press('Enter');
    await reads('.recording-notice', 'approve');
    await reads('.stand-note', 'waiting for approval');
    assert.ok(seerr.asked.some(path => path.startsWith('request {') && path.includes('"mediaId":101')));
    await reads('.hero .button.selected', 'Take back');
    await press('Enter');
    await reads('.asking', 'Take back your request for Low Tide?');
    await press('Escape');
    await reads('.hero .button.selected', 'Take back');
    await press('Enter', 'Right', 'Enter');
    await reads('.stand-note', 'Not in your library.');
    await press('Down');
    await wait(row('Not in your library'));
    await press('Down');
    await reads('.row.active .row-title', 'Not in your library');
    await press('Enter');
    await reads('.hero .heading', 'Second Shore');
    await press('Escape');
    await reads('.row.active .card.selected', 'Second Shore');
    await press('Escape');
    await reads('.home .card.selected', 'Low Tide');
  }),

  walk('Seasons are chosen before a series is asked for', asks, async (app, seerr) => {
    const { press, read, reads, see, wait } = app;
    await openDiscover(app);
    await press('Down', 'Down', 'Down', 'Down', 'Down', 'Down');
    await reads('.card.selected', 'Harbour Lights');
    await press('Enter');
    await reads('.stand-note', 'Seasons 4–5');
    await press('Down', 'Right', 'Enter');
    await reads('.season-side', '1 season');
    await reads('.season-line.selected', 'Request');
    await press('Left');
    await reads('.season-line.selected', 'Season 2');
    await press('Down', 'Enter');
    await reads('.season-side', '2 seasons');
    await press('Down', 'Enter');
    await reads('.season-note', 'Season 4 is requested');
    await press('Right', 'Enter');
    await reads('.recording-notice', 'approve');
    const sent = seerr.asked.find(path => path.startsWith('request {'));
    assert.deepEqual(JSON.parse(sent.slice('request '.length)).seasons, [2, 3]);
    await wait(`document.querySelectorAll('.strip .glyph.schedule').length === 4`);
    assert.match(await read('.strip .selected'), /Season 2/);
  }),

  walk('Whoever decides says yes or no', decides, async (app, seerr) => {
    const { press, read, reads, see, wait } = app;
    await openDiscover(app);
    await press('Right');
    await reads('.card.selected .note', 'Ben');
    await press('Enter');
    await reads('.stand-note', 'Ben would like Seasons 4–5.');
    await reads('.stand-note', '21 episodes');
    await press('Up', 'Enter');
    await reads('.story.outside .type-title', 'Harbour Lights');
    await press('Escape', 'Down');
    await reads('.hero .button.selected', 'Approve');
    await reads('.hero .button.selected', 'Approve');
    await press('Down');
    await reads('.strip .selected', 'Season 4 · 10 episodes');
    await press('Up', 'Enter');
    await reads('.recording-notice', 'Approved');
    await see('.home');
    await reads('.navigation', 'Discover2');
    await wait(`${row('Waiting for approval')}?.querySelectorAll('.card .note').length === 2`);
    await reads('.card.selected .note', 'Alex');
    await press('Right', 'Enter');
    await reads('.request-line.selected', 'Night Ferry');
    await reads('.sub-bar .current', 'Waiting2');
    // Somebody else was quicker.
    seerr.wishes.find(wish => wish.number === 107).status = 3;
    await press('Down', 'Enter');
    await reads('.stand-note', 'Someone has already decided');
    await reads('.hero .button.selected', 'Details');
    await press('Escape');
    await wait("document.querySelectorAll('.request-line').length === 1");
    await press('Enter', 'Right', 'Enter');
    await reads('.empty', 'Nothing is waiting');
    await wait("document.querySelector('.tab-count').textContent === ''");
    await press('Up', 'Right', 'Down');
    await reads('.request-line.selected', 'Night Ferry');
    await reads('.request-line.selected', 'Declined');
    await press('Down', 'Down');
    await reads('.request-line.selected', 'On its way · 40%');
    await see('.request-line.selected .request-progress');
    await press('Enter');
    await reads('.hero .heading', 'Paper Moons');
    await press('Escape');
    await reads('.request-line.selected', 'Paper Moons');
    await press('Escape');
    await reads('.home .row-title', 'Your requests');
    assert.doesNotMatch(await read('.navigation'), /Discover\d/);
  }),

  walk('Whoever only asks has one list', asks, async app => {
    const { press, reads, see, run } = app;
    await openDiscover(app);
    await press(...Array(8).fill('Down'));
    await reads('.strip .selected', 'Show all');
    await press('Enter');
    await reads('.list-name', 'Your requests');
    await see('.request-line.selected .request-progress');
    assert.ok(!await run("!!document.querySelector('.sub-bar')"));
    await press('Escape');
    await reads('.strip .selected', 'Show all');
  }),

  walk('Home has what somebody asked for, and says when it has come', asks, async (app, seerr) => {
    const { press, read, reads, rest, see, wait } = app;
    await reads('.navigation', 'Discover');
    const first = await read('.card.selected');
    await wait(() => seerr.asked.some(path => path.startsWith('movie/107')));
    assert.equal(await read('.card.selected'), first, 'The highlight stays where it was');
    await wait(row('On now'));
    await press('Down');
    await wait(row('Next up'));
    await press('Down');
    await wait(row('Your requests'));
    await press('Down');
    await reads('.row.active .row-title', 'Your requests');
    await reads('.card.selected', 'Paper Moons');
    await see('.card.selected .progress');
    // It has another name in this library.
    seerr.library[103] = seerr.library[106];
    Object.assign(seerr.wishes.find(wish => wish.number === 103), { status: 5, downloads: [], changed: 0 });
    await reads('.recording-notice', 'Charge has arrived');
    await reads('.recording-notice', 'You requested it');
    await see('.arrival-cover .art');
    // As long as the highlight is on it the row stays as it is.
    seerr.wishes = [];
    const { length } = seerr.asked;
    await wait(() => seerr.asked.slice(length).includes('user/1/requests'));
    await rest(700);
    await reads('.row.active .row-title', 'Your requests');
    await press('Up');
    await wait(`!${row('Your requests')}`);
    await see('.card.selected');
  }, { early: hurryFrom(50000) }),

  walk('The settings lead to it, and turn it off', asks, async (app, seerr) => {
    const { press, read, reads, wait, run } = app;
    const goTo = async name => {
      for (let i = 0; i < 14 && !(await read('.setting-name.selected')).includes(name); i++) await press('Down');
      await reads('.setting-pane .type-title', name);
    };
    await reads('.navigation', 'Discover');
    await press('Up');
    for (let i = 0; i < 16 && !await run("!!document.querySelector('.navigation .selected[data-settings]')"); i++) await press('Right');
    await press('Down');
    await goTo('Requests');
    await reads('.setting-text', 'Set up by your server');
    await reads('.setting-text', '2 of 5');
    await press('Enter', 'Down', 'Down');
    await reads('.setting.selected', 'Your requests');
    await press('Enter');
    await reads('.request-line.selected', 'Paper Moons');
    await press('Escape');
    await reads('.setting.selected', 'Your requests');
    await press('Up', 'Up', 'Enter');
    await reads('.setting-text', 'Turn it on');
    await wait(`!document.querySelector('.navigation').textContent.includes('Discover')`);
    await press('Enter');
    await reads('.navigation', 'Discover');
    await reads('.setting-text', '2 of 5');
    await press('Down', 'Enter');
    await reads('.navigation .current', 'Discover');
    await reads('.home .row-title', 'Your requests');
    assert.ok(!seerr.asked.some(path => path.startsWith('auth/logout')));
  }, { seerr: new SeerrServer({ permissions: asks, quota: { movie: { limit: 5, used: 3, remaining: 2, days: 7 } } }) }),

  walk('Whoever has no account for requests reads who can add them', asks, async (app, seerr) => {
    const { press, read, reads, rest, see, wait, run } = app;
    const goTo = async place => {
      for (let i = 0; i < 16 && !await run(`!!document.querySelector('.navigation ${place}')`); i++) await press('Right');
      await see(`.navigation ${place}`);
    };
    await reads('.navigation', 'Discover');
    await press('Up', 'Right');
    await reads('.navigation .selected', 'Discover');
    await reads('.failure .heading', 'Whoever runs your server can add you');
    await goTo('.selected[data-settings]');
    await press('Down');
    for (let i = 0; i < 14 && !(await read('.setting-name.selected')).includes('Requests'); i++) await press('Down');
    await reads('.setting-text', "don't have an account for requests yet");
    assert.deepEqual(await run("Array.from(document.querySelectorAll('.setting'), row => row.textContent)"), ['Discover and requests', 'Try again']);
    seerr.isClosed = false;
    seerr.isAway = true;
    await press('Right', 'Down', 'Enter');
    await reads('.setting-text', "Can't reach the service for requests");
    await press('Escape', 'Escape', 'Escape');
    await see('.home .card.selected');
    await press('Up', 'Right');
    await reads('.failure .heading', "Can't reach the service for requests");
    seerr.isAway = false;
    await press('Down');
    await reads('.failure .button.selected', 'Try again');
    await press('Enter');
    await see('.home .row .sign.add');
    await wait(() => seerr.asked.some(path => path.startsWith('user/1/requests')));
    await rest(800);
    await press('Up');
    if (await read('.row.active .row-title') === 'Suggestions for you') await press('Up');
    await reads('.row.active .row-title', 'Your requests');
  }, { early: hurry, seerr: Object.assign(new SeerrServer({ permissions: asks }), { isClosed: true }) }),

  walk('A film of ours has what is missing around it, and more of it is decided there', decides, async (app, seerr) => {
    const { event, press, read, reads, rest, see, wait } = app;
    seerr.facts = { movie4kEnabled: true };
    seerr.wishes.push({ id: 30, number: 106, asker: 2, days: 1, is4k: true });
    await openDiscover(app);
    await press('Down');
    await reads('.card.selected', 'Charge');
    await event('keyDown', 'Enter');
    await reads('.item-menu', 'Decline · In 4K');
    await event('keyUp', 'Enter');
    const { length } = seerr.asked;
    const looked = () => seerr.asked.slice(length).includes('movie/106/recommendations');
    await press('Escape', 'Enter');
    await reads('.row-title', 'Cast and crew');
    await rest(500);
    assert.ok(!looked(), 'Whoever only presses Play costs nothing');
    await press('Down');
    await wait(looked);
    for (let i = 0; i < 9 && !(await read('.row.active .row-title')).startsWith('Not in'); i++) {
      await rest(300);
      await press('Down');
    }
    await reads('.row.active .card.selected', 'A Room of Rain');
    await press('Enter');
    await reads('.hero .heading', 'A Room of Rain');
    await press('Escape');
    await reads('.row.active .card.selected', 'A Room of Rain');
    for (let i = 0; i < 9 && await app.run("!!document.querySelector('.row.active')"); i++) await press('Up');
    await press(...Array(5).fill('Right'));
    await reads('.hero .button.selected', 'More');
    await press('Enter');
    await reads('.item-menu', 'Approve · In 4K');
    await press('Enter');
    await reads('.recording-notice', 'Approved');
    assert.equal(seerr.wishes.at(-1).status, 2);
    await see('.detail:not(.outside)');
  }),

  walk('A collection and a person of ours have what is missing as well', asks, async (app, seerr) => {
    const { press, read, reads, rest, see, wait, run } = app;
    await reads('.navigation', 'Discover');
    await press('Up');
    for (let i = 0; i < 12 && await read('.navigation .selected') !== 'Collections'; i++) await press('Right');
    await see('.library .card');
    for (let i = 0; i < 5 && !await run("!!document.querySelector('.library .card.selected')"); i++) {
      await press('Down');
      await rest(300);
    }
    await press('Enter');
    await reads('.hero .button.selected', 'Play');
    assert.ok(!seerr.asked.includes('collection/501'));
    await press('Down');
    await wait(row('Not in your library'));
    await press('Down');
    await reads('.row.active .card.selected', 'Low Tide');
    await press('Right', 'Enter');
    await reads('.hero .heading', 'Second Shore');
    await press('Escape');
    await reads('.row.active .card.selected', 'Second Shore');
    await press('Up');
    await reads('.collection .card.selected', 'Big Buck Bunny');
    await press('Enter');
    await wait(row('Cast and crew'));
    await press('Down', 'Enter');
    await see('.person-words');
    const name = await read('.person-words .heading');
    await reads('.hero .button.selected', 'Favourite');
    await wait(row('Films'));
    await press('Down');
    await reads('.row.active .row-title', 'Films');
    await wait(row('Not in your library'));
    await press('Down', 'Enter');
    await see('.stand-note');
    await press('Escape');
    await reads('.row.active .row-title', 'Not in your library');
    assert.equal(await read('.person-words .heading'), name);
    await press('Escape');
    await reads('.row.active .row-title', 'Cast and crew');
  }),

  walk('A series of ours says what is on its way, and what more there is', asks, async (app, seerr) => {
    const { press, read, reads, rest, wait, run } = app;
    await reads('.navigation', 'Discover');
    await press('Up');
    for (let i = 0; i < 12 && await read('.navigation .selected') !== 'Series'; i++) await press('Right');
    await reads('.library .card', 'Caminandes');
    for (let i = 0; i < 5 && !await run("!!document.querySelector('.library .card.selected')"); i++) {
      await press('Down');
      await rest(300);
    }
    await press('Enter');
    await reads('.seasons .button:last-child', '3 more seasons');
    await wait(`${row('Episodes')}.textContent.includes('S1 E9 · On its way')`);
    await press('Down');
    await wait(`${row('Season 2, on its way')}?.querySelector('.number')?.textContent === '1'`);
    await press('Right');
    await reads('.seasons .button.selected', '3 more seasons');
    await press('Down');
    await reads('.row.active .row-title', 'Episodes');
    await press('Right', 'Right', 'Right', 'Enter');
    await reads('.recording-notice', 'Season 1 · Episode 9');
    // It arrives while somebody looks at another one, and the next is on its way.
    await press('Down');
    await reads('.row.active .row-title', 'Season 2, on its way');
    seerr.wishes.at(-1).downloads.shift();
    await wait(`!${row('Episodes')}.textContent.includes('S1 E9')`);
    await reads('.row.active .card.selected', 'Back Again');
    await press('Up', 'Up', 'Enter');
    await reads('.asking', 'Which seasons?');
    await reads('.season-list', 'In your library');
    await press('Down', 'Down', 'Down', 'Enter', 'Right', 'Enter');
    await reads('.recording-notice', 'approve');
    await reads('.seasons .button.selected', '2 more seasons');
    assert.ok(await run("!document.querySelector('.asking')"));
  }, {
    early: hurry,
    seerr: (() => {
      const seerr = new SeerrServer({ permissions: asks, here: { 202: [1] } });
      const file = (id, done, episode) => seerr.file(id, done, 24, episode);
      seerr.wishes.push({ id: 20, number: 202, status: 2, days: 2, seasons: [2], downloads: [
        file('a', 40, { seasonNumber: 1, episodeNumber: 9, title: 'The Long Way' }),
        file('b', 10, { seasonNumber: 2, episodeNumber: 1, title: 'Back Again' }),
        file('c', 0, { seasonNumber: 2, episodeNumber: 2 }),
      ] });
      return seerr;
    })(),
  }),

  walk('The search has what the library lacks at the end', asks, async (app, seerr) => {
    const { press, read, reads, see, wait, run } = app;
    await reads('.navigation', 'Discover');
    await press('Up', 'Left');
    await wait(`${row('Suggestions for you')}?.querySelector('.sign.add')`);
    assert.equal(await read('.row-title'), 'Your requests');
    await press('Down', ...Array(7).fill('Right'));
    await reads('.card.selected', 'Paper Moons');
    await press('Enter');
    await reads('.hero .heading', 'Paper Moons');
    await press('Escape');
    await reads('.row.active .card.selected', 'Paper Moons');
    await press('Down');
    await reads('.row.active .row-title', 'Suggestions for you');
    await press('Left');
    seerr.isAway = true;
    await reads('.button.selected', 'f');
    await press('Down', 'Down', 'Down', 'Left', 'Enter');
    await reads('.search .field', 'w');
    await see('.search.ready');
    await press('Right', 'Right');
    await see('.card.selected');
    const goTo = async title => {
      for (let i = 0; i < 8 && !(await read('.row.active .row-title')).startsWith(title); i++) await press('Down');
    };
    await goTo('People');
    const somebody = await read('.card.selected .caption');
    await press('Enter');
    await reads('.person-words .heading', somebody);
    await press('Escape');
    await reads('.row.active .card.selected', somebody);
    await goTo('Not in');
    await reads('.row.active .row-note', 'reach the service');
    seerr.isAway = false;
    await press('Enter');
    await wait(`${row('Not in your library')}?.querySelector('.sign')`);
    assert.doesNotMatch(await run(`${row('Not in your library')}.textContent`), /Wing It/);
    const name = await read('.card.selected .caption');
    await press('Enter');
    await see('.stand-note');
    await reads('.hero .heading', name);
    await press('Escape');
    await reads('.row.active .card.selected', name);
  }),

  walk('What has arrived makes way for its own page', asks, async (app, seerr) => {
    const { press, reads, see } = app;
    await openDiscover(app);
    await press('Enter');
    await see('.detail:not(.outside)');
    await reads('.hero .heading', 'Charge');
    await press('Escape');
    await reads('.home .card.selected', 'Charge');
    await press('Right');
    await reads('.card.selected', 'Paper Moons');
    await press('Enter');
    await see('.standing-line');
    seerr.library[103] = seerr.library[106];
    Object.assign(seerr.wishes.find(wish => wish.number === 103), { status: 5, downloads: [] });
    await reads('.hero .button.selected', 'Open');
    await press('Enter');
    await reads('.hero .heading', 'Charge');
    await press('Escape');
    await see('.home .card.selected');
  }, { early: hurry }),
]);
