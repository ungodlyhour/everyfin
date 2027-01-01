// What the pages about one thing say and do, in the order and the words of the client.
import assert from 'node:assert/strict';
import { ALL, LIT, walk } from './titles_walk.mjs';

/** Whether what the remote is on lies on the screen, from edge to edge. */
const isInSight = `(() => {
  const [at, all] = [document.querySelector('.selected'), document.querySelector('#screen')].map(one => one.getBoundingClientRect());
  return at.left >= all.left && at.right <= all.right + 1 && at.top >= all.top - 1 && at.bottom <= all.bottom + 1;
})()`;

await Promise.all([
  walk('A film opens before what belongs to it is there, and then has all of that in the order of the client', 'The Lamp', async ({ all, asked, goes, press, reads, see, text, wait }, it) => {
    await reads('.detail .play.selected', 'Resume from 37:00');
    assert.deepEqual(await all('.hero .button'), ['Resume from 37:00', 'Play from the start', 'Watched', 'Favourite', 'More', 'Version: 4K', 'Audio: English, stereo']);
    assert.deepEqual(await all(ALL), [], 'parts come first, so the rest waits for them');
    it.release();
    await reads(ALL, 'The other parts');
    await goes('Up', 'The nights are long');
    await press('Enter');
    await see('.story .story-facts');
    assert.match(await text('.story'), /It was made with a crew of nine/);
    await press('Escape');
    await reads('.detail .story-stop.selected', 'The nights are long');
    await goes('Down', 'Resume from 37:00');
    await goes('Down', 'Version: 4K');
    await goes('Right', 'Audio: English, stereo');
    await press('Enter');
    await see('.drawer .selected');
    assert.deepEqual(await all('.drawer .option-label'), ['English, stereo', 'German, stereo']);
    await press('Down', 'Enter');
    await reads('.detail .selected', 'Audio: German, stereo');
    await goes('Left', 'Version: 4K');
    await press('Enter', 'Down', 'Enter');
    await reads('.detail .selected', 'Version: HD');
    assert.match(await text('.hero .choices'), /Audio: English, stereo/, 'another file has sounds of its own');
    await press('Right', 'Enter', 'Down', 'Enter');
    await reads('.detail .selected', 'Audio: German, stereo');
    const before = asked(/^\/Items$/);
    await goes('Down', 'Part 2');
    await wait(() => asked(/^\/Items$/) > before);
    await goes('Down', 'Mara');
    assert.deepEqual(await all('.row.active .caption'), ['Mara', 'Nora']);
    await goes('Down', 'Joan');
    await goes('Down', 'Lamp\n30:00');
    await goes('Down', 'Four winters\nBehind the scenes');
    await goes('Down', 'Hollow');
    await press('Down');
    await reads('.row.active .row-title', 'More like this');
    await press('Up', 'Up', 'Up', 'Right');
    await reads(LIT, 'Voice');
    await press('Enter');
    await wait(() => it.plays.length > 0);
    assert.deepEqual([it.plays[0].MediaSourceId, it.plays[0].AudioStreamIndex], ['rich-hd', 2], 'what was chosen is what plays');
    await see('.watch');
  }, { late: /^\/Items\/rich\/Similar$/ }),

  walk('A film of which nothing is known leaves no gaps and no dead ends', 'Tape 4', async ({ all, press, rest, run, see, text }) => {
    await see('.detail .play.selected');
    await rest(300);
    assert.equal(await text('.story-stop'), null);
    assert.equal(await run(`document.querySelector('.hero .choices').childElementCount`), 0);
    assert.ok(!(await all(ALL)).some(name => ['Cast and crew', 'Guest stars', 'Chapters', 'Extras', 'Collections'].includes(name)));
    await press('Up');
    await see('.detail .corner.selected');
    await press('Down');
    await see('.detail .play.selected');
  }),

  walk('The seasons of a series lead to their episodes, and from one to the next Back leads out in one step', 'Caminandes', async ({ all, asked, goes, press, reads, see, text, wait }) => {
    await reads('.detail .play.selected', 'S1 E2');
    await see('.seasons .button.current');
    assert.deepEqual(await all('.seasons .button'), ['Series 1', 'Series 2']);
    await goes('Down', 'Series 1');
    await goes('Right', 'Series 2');
    await goes('Down', 'Salt');
    assert.equal(await text('.seasons .current'), 'Series 2');
    assert.equal(asked(/^\/Shows\/.*\/Episodes/), 2, 'each season is asked for once');
    await goes('Right', 'Low Tide');
    await press('Enter');
    await reads('.detail .type-heading', 'Low Tide');
    await see('.seasons .button.current');
    await goes('Down', 'Series 2');
    await goes('Down', 'Low Tide');
    await goes('Right', 'The Log');
    await press('Enter');
    await reads('.detail .type-heading', 'The Log');
    await press('Escape');
    await reads('.detail .heading', 'Caminandes');
    await wait(`!document.querySelector('.copy-lines .type-heading')`);
  }),

  walk('A season begins with the episode to watch, and says what each is about', 'Series 1', async ({ all, goes, press, reads, text }) => {
    await reads('.season .entry.selected', '2. Gran Dillama');
    assert.match(await text('.entry.selected .entry-story'), /\w/);
    assert.match(await text('.split-info'), /^Caminandes\s+Series 1\s+.*3 episodes/);
    assert.deepEqual(await all('.entry-actions .button'), ['Play', 'Shuffle', 'Mark as watched', 'More']);
    await goes('Left', 'Play');
    await goes('Down', 'Shuffle');
    await goes('Right', 'Gran Dillama');
    await goes('Left', 'Shuffle');
    await press('Down', 'Enter');
    await reads('.entry-actions .selected', 'Mark as unwatched');
    await goes('Right', 'Gran Dillama');
    await goes('Down', 'Llamigos');
    await press('Enter');
    await reads('.detail .type-heading', 'Llamigos');
    await press('Escape');
    await reads('.season .entry.selected', 'Llamigos');
  }),

  walk('An album has its discs, and the remote goes between its songs, its buttons and what is below', 'Peer Gynt', async ({ all, goes, press, reads, run, see, text }) => {
    await reads('.album .button.selected', 'Play');
    assert.match(await text('.album-side'), /Peer Gynt\s+Edvard Grieg\s+.*4 songs/);
    assert.deepEqual(await all('.song-heading'), ['Disc 1', 'Disc 2']);
    assert.deepEqual(await all('.song-line .type-track'), ['1', '2', '3', '4']);
    await press('Right', 'Right', 'Right', 'Right');
    await see('.album .more.selected');
    await goes('Right', 'Morning Mood');
    await goes('Down', 'The Death');
    await press('Left');
    await see('.album .more.selected');
    await goes('Right', 'The Death');
    await press('Enter');
    await reads('.listening .record', 'The Death');
    await press('Escape');
    await reads('.song-line.selected.playing', 'The Death');
    assert.equal(await run(`document.querySelectorAll('.song-line .glyph.playing').length`), 1);
  }),

  walk('A collection and a playlist with nothing in them say so, and offer nothing that leads nowhere', 'Hollow', async ({ all, press, see, text, run }) => {
    await see('.detail .favoriteBorder.selected');
    assert.equal(await run(`document.querySelector('.story-stop')`), null);
    assert.deepEqual(await all('.hero .button'), ['Favourite', 'More']);
    assert.match(await text('.detail .row-title'), /^Nothing in it yet/);
    await press('Down');
    await see('.detail .favoriteBorder.selected');
  }),

  walk('An empty playlist has its name, its sign and its menu', 'Later', async ({ all, text, see }) => {
    await see('.playlist .entry-actions .selected');
    assert.deepEqual(await all('.entry-actions .button'), ['More']);
    assert.match(await text('.split-empty'), /^Nothing in it yet/);
  }),

  walk('A programme that is gone says so, and can be tried again', 'programme', async ({ asked, goes, gone, menu, press, reads, run, see, text }, it) => {
    await see('.programme .empty .button.selected');
    assert.equal(await text('.programme .empty .type-heading'), 'This programme is no longer in the guide');
    it.isGone = false;
    await press('Enter');
    await see('.programme .hero .button.selected');
    assert.ok(await run(`[...document.querySelectorAll('.programme .hero .button .glyph')].every(sign => sign.offsetHeight > 0)`));
    await goes('Up', 'The nights are long');
    await press('Enter');
    await reads('.story .story-facts', 'Drama');
    const before = asked(/^\/LiveTv\/Programs\/\w+$/);
    await press('Escape');
    await reads('.programme .story-stop.selected', 'The nights are long');
    await press('Down');
    await see('.programme .hero .button.selected');
    await goes('Down', 'Mara');
    await goes('Right', 'Nora');
    await press('Enter');
    await gone('.programme');
    await reads('.type-title, .heading', 'Nora');
    await press('Escape');
    await reads('.programme .selected', 'Nora');
    assert.equal(asked(/^\/LiveTv\/Programs\/\w+$/), before, 'the page was there all along');
    await menu('Details');
    await gone('.programme');
    await reads('.type-title, .heading', 'Nora');
  }),

  ...[80, 125].flatMap(zoom => ['The Lamp', 'Series 1', 'Peer Gynt', 'Caminandes'].map(name =>
    walk(`${name} at ${zoom} percent has whatever the remote is on in sight`, name, async ({ press, rest, run, see, text }) => {
      await see('.detail .selected, .season .selected');
      await rest(500);
      for (const key of ['Up', 'Down', 'Right', 'Right', 'Right', 'Right', 'Right', 'Down', 'Down', 'Down', 'Left', 'Down', 'Down', 'Down', 'Down']) {
        await press(key);
        await rest(260);
        assert.ok(await run(isInSight), `${await text(LIT)} after ${key}`);
      }
    }, { zoom }))),
]);
