// What the pages about one thing do while the server is slow or away, and what is there for whoever comes back to them.
import assert from 'node:assert/strict';
import { ALL, LIT, walk } from './titles_walk.mjs';

const EPISODES = /^\/Shows\/.*\/Episodes$/;
const ALIKE = /^\/Items\/rich\/Similar$/;
const LISTS = /^\/Items$/;

/** Waits for the video to begin, or for the word that this browser cannot play it, and leaves it again. */
async function watch({ leaveVideo, press, see, text, wait }, it) {
  const before = it.starts.length;
  await press('Enter');
  await wait(async () => it.starts.length > before || await text('.between .button'));
  await leaveVideo();
  await see('.detail .hero');
}

/** Where each row begins, from the top down. */
const tops = `Array.from(document.querySelectorAll('.detail .row'), row => parseInt(row.style.top)).sort((a, b) => a - b)`;

/** What somebody did on another device, and what comes of it on the page of [name] that is asked for anew below a menu. Each
 * [sign] stands for one title that is marked. */
const elsewhere = (name, { lead, mark, path, sign }) =>
  walk(`The page of ${name} is as it is on the server, also when that comes below a menu`, name, async ({ asked, down, menu, press, rest, run, see, up, wait }, it) => {
    const count = `document.querySelectorAll(${JSON.stringify(sign)}).length`;
    await lead(press, see);
    const first = await run(count);
    await it.mark(path);
    const lists = /^\/(Items|Shows\/.*\/Episodes)$/;
    const before = asked(lists);
    const release = it.keepBack(lists);
    await menu(mark);
    await wait(() => asked(lists) > before);
    await down('Enter');
    await see('.item-menu .selected');
    await up('Enter');
    release();
    await rest(300);
    await press('Escape');
    await wait(`${count} === ${first + 2}`);
  });

await Promise.all([
  elsewhere('Series 2', { lead: (_, see) => see('.season .entry.selected'), mark: 'Mark as watched', path: '/UserPlayedItems/second-3', sign: '.entry .watched' }),
  elsewhere('Animals with Plans', {
    async lead(press, see) {
      await see('.detail .play.selected');
      await press('Down');
      await see('.collection .card.selected');
      await press('Right');
    },
    mark: 'Mark as watched', path: '/UserPlayedItems/Wing It!', sign: '.collection .watched',
  }),
  elsewhere('Peer Gynt', {
    async lead(press, see) {
      await see('.album .button.selected');
      await press('Right', 'Right', 'Right', 'Right', 'Right');
      await see('.song-line.selected');
    },
    mark: 'Add to favourites', path: "/UserFavoriteItems/Anitra's Dance", sign: '.song-line .favorite',
  }),

  walk('A page that is filled in while a menu is over it has its buttons once that is gone', 'The Lamp', async ({ press, rest, see }, it) => {
    await see('.detail .corner');
    await press('Up');
    await see('.detail .corner.selected');
    await press('Enter');
    await see('.who .selected');
    it.release();
    await rest(300);
    await press('Escape');
    await see('.detail .play');
  }, { late: /^\/Items\/rich$/ }),

  walk('An episode marked as watched hands the button of its series on, also after it was watched here', 'Caminandes', async (app, it) => {
    const { goes, lit, menu, reads, rest, see } = app;
    await reads('.detail .play.selected', 'S1 E2');
    await see('.seasons');
    await watch(app, it);
    await reads('.detail .play.selected', 'S1 E2');
    await goes('Down', 'Series 1');
    await goes('Down', 'Gran Dillama');
    await menu('Mark as watched');
    await see('.detail .card.selected .badge.watched');
    await reads('.detail .play', 'S1 E3');
    await goes('Right', 'Llamigos');
    await menu('Mark as watched');
    await reads('.detail .play', 'S2 E1');
    await rest(300);
    assert.match(await lit(), /Llamigos/, 'the row stays with whoever is in it, also when the series goes on in the next season');
  }),

  walk('A film goes on a little earlier, and a chapter begins where it does', 'The Lamp', async (app, it) => {
    const { goes, press, reads, rest, run, text } = app;
    await reads('.detail .play.selected', 'Resume from 37:00');
    // The oldest browser that these run in has no way to play the sample.
    if (!await run(`document.createElement('video').canPlayType('video/mp4; codecs="avc1.42E01E"')`)) return;
    await watch(app, it);
    assert.equal(it.starts.at(-1), 36.5);
    for (let i = 0; i < 9 && await text('.row.active .row-title') !== 'Chapters'; i++) {
      await press('Down');
      await rest(100);
    }
    await press('Left', 'Left');
    await goes('Right', 'Lamp\n30:00');
    await watch(app, it);
    assert.equal(it.starts.at(-1), 30);
  }, { settings: { resume_step_back: 30 } }),

  walk('A film marked as watched begins at the start, also after it was watched here', 'The Lamp', async (app, it) => {
    const { all, lit, press, reads } = app;
    await reads('.detail .play.selected', 'Resume');
    await watch(app, it);
    for (let i = 0; i < 9 && await lit() !== 'Watched'; i++) await press('Right');
    await press('Enter');
    await reads('.detail .selected.watched', 'Watched');
    assert.deepEqual((await all('.hero .button')).slice(0, 2), ['Play', 'Watched']);
  }),

  walk('Up and Down lead back to the button somebody came from, also after choosing something or reading the description', 'The Lamp', async ({ goes, lit, press, reads, see }) => {
    await reads('.detail .play.selected', 'Resume');
    for (let i = 0; i < 9 && await lit() !== 'More'; i++) await press('Right');
    await goes('Down', 'Version: 4K');
    await press('Enter', 'Down', 'Enter');
    await reads('.detail .selected', 'Version: HD');
    await goes('Up', 'More');
    await goes('Up', 'The nights are long');
    await press('Enter');
    await see('.story');
    await press('Escape');
    await reads('.detail .selected', 'The nights are long');
    await goes('Down', 'More');
  }),

  walk('The episodes that were on their way are there for whoever comes back from the description', 'Caminandes', async ({ goes, press, reads, see }, it) => {
    await reads('.detail .play.selected', 'S1 E2');
    await see('.detail .hero');
    await press('Up', 'Enter');
    await see('.story');
    it.release();
    await press('Escape');
    await see('.detail .story-stop.selected');
    await see('.seasons');
    await goes('Down', 'S1 E2');
    await goes('Down', 'Series 1');
    await goes('Down', 'Gran Dillama');
  }, { late: EPISODES }),

  walk('What comes while a menu is over the page is there below it', 'Caminandes', async ({ goes, lit, press, reads, see }, it) => {
    await reads('.detail .play.selected', 'S1 E2');
    for (let i = 0; i < 9 && await lit() !== 'More'; i++) await press('Right');
    await press('Enter');
    await see('.item-menu .selected');
    it.release();
    await see('.seasons');
    await press('Escape');
    await reads('.detail .selected', 'More');
    await goes('Down', 'Series 1');
    await goes('Down', 'Gran Dillama');
  }, { late: /^\/Shows\/.*\/(Episodes|Seasons)$/ }),

  walk('What failed is asked for again as soon as somebody is back', 'The Lamp', async ({ asked, press, reads, see, wait }, it) => {
    await reads(ALL, 'The other parts');
    await press('Up', 'Enter');
    await see('.story');
    it.away = null;
    await press('Escape');
    await see('.detail .hero');
    await wait(() => asked(ALIKE) === 2, 3000);
  }, { away: ALIKE }),

  walk('What others have in common with a film is asked for once, also when it cannot be had', 'The Lamp', async ({ asked, goes, press, reads, rest }, it) => {
    await reads(ALL, 'The other parts');
    assert.equal(asked(LISTS), 0);
    it.away = LISTS;
    await goes('Down', 'Version');
    await goes('Down', 'Part 2');
    await rest(300);
    const first = asked(LISTS);
    assert.ok(first > 0);
    await press('Down', 'Right', 'Left', 'Down', 'Down', 'Up');
    await rest(300);
    assert.equal(asked(LISTS), first);
  }),

  walk('The episodes have their place while they are on their way, and nothing comes before them', 'Caminandes', async ({ asked, goes, press, reads, rest, run, see, text }, it) => {
    await see('.seasons');
    await rest(300);
    assert.equal(asked(LISTS), 0);
    await goes('Down', 'Series 1');
    await press('Down');
    await see('.card.selected .frame:empty');
    it.release();
    await reads(LIT, 'Gran Dillama');
    await goes('Up', 'Series 1');
    const before = asked(EPISODES);
    const release = it.keepBack(EPISODES);
    await goes('Right', 'Series 2');
    await press('Down');
    await see('.card.selected .frame:empty');
    assert.equal(await text('.seasons .current'), 'Series 2');
    assert.equal(await run(`document.querySelector('.card.selected').style.left`), '0px');
    await press('Up', 'Down', 'Up', 'Down');
    assert.equal(asked(EPISODES), before + 1);
    release();
    await reads(LIT, 'Salt');
  }, { late: EPISODES }),

  walk('A season opened while its episodes were on their way is the one on show on coming back', 'Caminandes', async ({ goes, press, reads, rest, see, text }, it) => {
    await see('.seasons');
    await goes('Down', 'Series 1');
    const release = it.keepBack(EPISODES);
    await goes('Right', 'Series 2');
    await rest(500);
    await press('Enter');
    release();
    await see('.season .entry.selected');
    await press('Escape');
    await reads('.seasons .selected', 'Series 2');
    await reads('.seasons .current', 'Series 2');
    await goes('Down', 'Salt');
  }),

  walk('Each season has the highlight where it was left', 'Caminandes', async ({ goes, reads, see }) => {
    await see('.seasons');
    await goes('Down', 'Series 1');
    await goes('Down', 'Gran Dillama');
    await goes('Right', 'Llamigos');
    await goes('Up', 'Series 1');
    await goes('Right', 'Series 2');
    await reads('.seasons .current', 'Series 2');
    await goes('Left', 'Series 1');
    await goes('Down', 'Llamigos');
  }),

  walk('The version chosen last is the one that counts, however late another answer comes', 'The Lamp', async ({ asked, goes, lit, press, reads, rest, wait }, it) => {
    const LOW = /^\/Items\/rich-hd$/;
    await reads('.detail .play.selected', 'Resume');
    await goes('Down', 'Version: 4K');
    await press('Enter', 'Down', 'Enter');
    await reads(LIT, 'Version: HD');
    await press('Up');
    for (let i = 0; i < 9 && await lit() !== 'Favourite'; i++) await press('Right');
    const release = it.keepBack(LOW);
    const before = asked(LOW);
    await press('Enter');
    await wait(() => asked(LOW) > before);
    await goes('Down', 'Version: HD');
    await press('Enter', 'Up', 'Enter');
    await reads(LIT, 'Version: 4K');
    release();
    await rest(500);
    assert.equal(await lit(), 'Version: 4K');
  }),

  walk('Try again leads to the episode to watch, in a row as high as before', 'Caminandes', async ({ all, goes, press, reads, rest, run, see }, it) => {
    await see('.seasons');
    await goes('Down', 'Series 1');
    await goes('Down', 'Try again');
    await rest(300);
    assert.deepEqual(await all('.failed > *'), ['', 'Something went wrong', 'Try again\nSend a report'], 'There is a sign, and no name of a row');
    const middle = await run("Array.from(document.querySelectorAll('.failed > *')).map(one => { const { left, right } = one.getBoundingClientRect(); return left + right - innerWidth; })");
    assert.ok(middle.every(off => Math.abs(off) <= 2), `All of it is in the middle, not ${middle} beside it`);
    await goes('Right', 'Send a report');
    await goes('Left', 'Try again');
    const before = await run(tops);
    it.away = null;
    await press('Enter');
    await reads(LIT, 'Gran Dillama');
    assert.deepEqual((await run(tops)).slice(0, before.length), before);
  }, { away: EPISODES, refusal: 500 }),

  walk('A long season does not ask for the pictures that somebody only passes', 'Series 2', async ({ asked, goes, lit, rest, repeat, see, up, wait }) => {
    const PICTURES = /^\/Items\/second-\d+\/Images/;
    await see('.season .entry.selected');
    await wait(() => asked(PICTURES) > 0);
    await rest(400);
    const before = asked(PICTURES);
    for (let i = 0; i < 12; i++) await repeat('Down');
    assert.match(await lit(), /^13\. Night 13/);
    assert.equal(asked(PICTURES), before);
    await up('Down');
    await wait(() => asked(PICTURES) > before);
  }),
]);
