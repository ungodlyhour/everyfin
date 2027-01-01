// A page about one thing stays as the library has it while somebody is on it, whoever changes that, and the remote stays
// where it is.
import assert from 'node:assert/strict';
import { walk } from './titles_walk.mjs';

const ANSWERS = /^\/(Items|Shows|Artists|Persons|Playlists)/;

/** Counts the pages that open from here on. */
const watchPages = `(() => {
  window.opened = [];
  new MutationObserver(all => all.forEach(one => one.addedNodes.forEach(node => { if (!/held|toasts/.test(node.className)) opened.push(node.className); })))
    .observe(document.querySelector('#screen'), { childList: true });
})()`;

const heart = { act: 'UserFavoriteItems', off: 'favoriteBorder', on: 'favorite', keys: ['Right'] };
const tick = { act: 'UserPlayedItems', off: 'check', on: 'watched', keys: ['Left', 'Down'] };

/** The page of [name] with the button that a [mark] changes, and how many [times] that makes it anew. What somebody marks
 * there can take as many [more]: the ticks of the episodes of a season come after its own. */
const pages = {
  film: { name: 'The Lamp', page: '.detail', mark: heart, times: 0 },
  collection: { name: 'Animals with Plans', page: '.detail', mark: heart, times: 1 },
  album: { name: 'Peer Gynt', page: '.album', mark: heart, times: 1 },
  artist: { name: 'Edvard Grieg', page: '.artist', mark: heart, times: 1 },
  season: { name: 'Series 2', page: '.season', mark: tick, times: 1, more: 1 },
  person: { name: 'The Lamp', page: '.detail', mark: heart, times: 1, title: 'person-mara', async lead({ press, rest, see, text }) {
    await see('.detail .play.selected');
    for (let i = 0; i < 9 && !(await text('.row.active .card.selected'))?.startsWith('Mara'); i++) await press('Down'), await rest(100);
    await press('Enter');
    await see('.person-copy');
  } },
};

await Promise.all(Object.entries(pages).flatMap(([what, { name, page, mark: { act, off, on, keys }, times, more = 0, title = name, lead }]) => [
  walk(`What another device marks is on the page of this ${what} at once`, name, async (app, it) => {
    const { rest, run, see } = app;
    await lead?.(app);
    await see(`${page} .button .glyph.${off}, ${page} .option .glyph.${off}`);
    await rest(300);
    await run(watchPages);
    await it.mark(`/${act}/${title}`);
    await see(`${page} .button .glyph.${on}, ${page} .option .glyph.${on}`);
    await rest(400);
    assert.equal(await run('opened.length'), times, 'once for one change');
    await it.mark('/UserFavoriteItems/Spring');
    await rest(400);
    assert.equal(await run('opened.length'), times, 'and not for what the page does not say');
  }),

  walk(`What somebody marks on the page of this ${what} is right also without waiting for it, and the remote stays where it is`, name, async (app, it) => {
    const { press, rest, run, see } = app;
    const isLit = glyph => run(`!!document.querySelector('${page} .selected .glyph.${glyph}')`);
    await lead?.(app);
    await see(`${page} .selected`);
    await rest(300);
    for (const key of keys) {
      for (let i = 0; i < 6 && !await isLit(off); i++) await press(key);
    }
    await see(`.selected .glyph.${off}`);
    const say = it.keepBack(new RegExp(act));
    await press('Enter');
    await see('.held');
    await press('Escape');
    await see(`.selected .glyph.${off}`);
    await run(watchPages);
    say();
    await see(`.selected .glyph.${on}`);
    await rest(300);
    assert.equal(await run('opened.length'), times + more);

    const sayAll = it.keepBack(ANSWERS);
    await press('Enter');
    await see(`.selected .glyph.${off}`);
    for (let i = 0; i < 4 && !await run("!!document.querySelector('.corner.selected')"); i++) await press('Up');
    await see('.corner.selected');
    sayAll();
    await rest(500);
    await see('.corner.selected');
  }),
]));

const CANNOT_REACH = "Can't reach your server";
const byItself = Object.entries({ film: 'Spring', collection: 'Animals with Plans', playlist: 'Quiet Evening', season: 'Series 2', artist: 'Edvard Grieg', album: 'Peer Gynt' })
  .map(([what, name]) => walk(`The page of this ${what} says that the server is out of reach, and comes by itself once it is back`, name, async ({ gone, see, text }, it) => {
    await see('.failure .selected');
    assert.equal((await text('.failure .heading')).split('\n')[0], CANNOT_REACH);
    it.away = null;
    await gone('.failure');
    await see('.selected');
  }, { away: /^\/Items\/(?!Latest)[^/]+$/ }));

const like = ['One', 'Two', 'Three', 'Four', 'Five'].map(word => ({ Id: 'like-' + word, Name: word, Type: 'MusicAlbum', ImageTags: {}, UserData: {}, AlbumArtists: [] }));

/** The same ones in another order each time, as Jellyfin draws lots for music. */
function drawLots() {
  let turn = 0;
  return () => (turn++, [...like.slice(turn % 5), ...like.slice(0, turn % 5)]);
}

const isOnCard = async ({ run }) => run("document.querySelector('.row.active .card.selected .caption')?.textContent");

await Promise.all([
  ...byItself,

  ...[['album', 'Peer Gynt'], ['artist', 'Edvard Grieg']].map(([what, name]) => walk(`What is like this ${what} stays in its order, which the server makes up each time`, name, async (app, it) => {
    const { press, rest, run, see, text } = app;
    for (const album of like) it.library.items.set(album.Id, album);
    await see(`.${what} .selected`);
    await rest(500);
    for (let i = 0; i < 12 && await text('.row.active .row-title') !== 'More like this'; i++) await press('Down'), await rest(120);
    assert.equal(await text('.row.active .row-title'), 'More like this');
    await press('Right', 'Right');
    await rest(200);
    const names = () => run("Array.from(document.querySelectorAll('.row.active .card .caption'), one => one.textContent)");
    const [before, on] = [await names(), await isOnCard(app)];
    const asked = it.asked.length;
    await it.mark('/UserFavoriteItems/Spring');
    await rest(2600);
    assert.ok(it.asked.length > asked, 'They were asked for once more');
    assert.deepEqual([await names(), await isOnCard(app)], [before, on]);

    it.library.items.delete('like-One');
    await it.mark('/UserFavoriteItems/Spring');
    await rest(2600);
    assert.deepEqual(await names(), before.filter(name => name !== 'One'), 'What was deleted goes');
  }, { alike: drawLots() })),

  walk('A season that loses its last episode leaves the remote on what there is to do with it', 'Series 2', async ({ press, rest, see, text, wait }, it) => {
    await see('.season .entry.selected');
    await rest(500);
    const { items } = it.library;
    for (const id of [...items.keys()]) if (id.startsWith('second-')) items.delete(id);
    await it.mark('/UserFavoriteItems/Spring');
    await wait(async () => (await text('.season')).includes('Nothing here yet'));
    assert.equal(await text('.season .selected'), 'Mark as watched');
    await press('Down', 'Up', 'Right');
    await rest(150);
    assert.equal(await text('.season .selected'), 'Mark as watched');
  }),
]);
