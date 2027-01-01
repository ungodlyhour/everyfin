// A page about a title begins with what its card knows, and nothing of that moves when the rest comes.
import assert from 'node:assert/strict';
import { walk } from './titles_walk.mjs';

const ITEM = /^\/Items\/(?!Latest)[^/]+$/;
/** Of the page alone. The person in the corner has a picture once the server has said so. */
const pictured = page => `Array.from(document.querySelectorAll('${page} img')).filter(one => !one.closest('.corner'))`;
const box = one => `(({ left, top }) => [Math.round(left), Math.round(top)])(${one}.getBoundingClientRect())`;

/** Opens [name], looks at what is there before the server has answered, and whether that stays as it is. */
const opens = (what, name, { page, heading = '.heading', pictures, first, late = ITEM, zoom }) => walk(what, name, async ({ all, press, rest, run, see, text, wait }, it) => {
  await see(page);
  assert.equal(await text(`${page} ${heading}`), name);
  assert.deepEqual(await all(`${page} .button, ${page} .selected`), [], 'There is nothing to do with it yet');
  await wait(`${pictured(page)}.filter(one => one.complete && one.naturalWidth > 0).length === ${pictures}`);
  await run(`window.known = ${pictured(page)}.map(one => ({ one, at: ${box('one')} })); window.place = ${box(`document.querySelector('${page} ${heading}')`)}`);
  await press('Down', 'Right', 'Enter');
  it.release();
  await see(`${page} .selected`);
  assert.equal((await text(`${page} .selected`)).split('\n')[0], first);
  assert.deepEqual(await run(`${box(`document.querySelector('${page} ${heading}')`)}`), await run('place'));
  assert.deepEqual(await run(`known.filter(({ one, at }) => !(one.isConnected && one.complete && String(at) === String(${box('one')}))).map(({ one }) => one.getAttribute('src'))`), [], 'The same pictures are still there');
  await rest(600);
  await press('Escape');
  await see('.home .card.selected');
}, { late, zoom });

await Promise.all([
  opens('A film has its name, its facts and its pictures before anything else is there', 'The Lamp', { page: '.detail', pictures: 2, first: 'Resume from 37:00' }),
  opens('A series has its name and its picture from the start, and begins with the button to go on', 'Caminandes', { page: '.detail', pictures: 2, first: 'Play S1 E2', zoom: 125 }),
  opens('A season has its cover beside the fins', 'Series 2', { page: '.season', heading: '.name', pictures: 1, first: '1. Salt' }),
  opens('An album has its cover and its name from the start', 'Goldberg Variations', { page: '.album', heading: '.name', pictures: 2, first: 'Play' }),
  opens('A playlist has its cover and its name from the start', 'Quiet Evening', { page: '.playlist', heading: '.name', pictures: 1, first: 'Morning Mood' }),
  opens('A collection is there before what is in it', 'Animals with Plans', { page: '.detail', pictures: 0, first: 'Play' }),

  walk('A title that could not be had is there after another attempt', 'The Lamp', async ({ gone, press, see, text }, it) => {
    await see('.failure .selected');
    it.away = null;
    await press('Enter');
    await see('.detail .play.selected');
    assert.equal(await text('.detail .heading'), 'The Lamp');
    await press('Escape');
    await see('.home .card.selected');
    await gone('.detail');
  }, { away: /^\/Items\/rich$/ }),

  walk('Whoever goes back before a title is there is not taken to it', 'The Lamp', async ({ press, rest, run, see }, it) => {
    await see('.detail .heading');
    await press('Escape');
    await see('.home .card.selected');
    it.release();
    await rest(400);
    assert.equal(await run("document.querySelectorAll('.detail').length"), 0);
  }, { late: ITEM }),

  walk('An artist has their photo at once, and the name as soon as it is known where that stands', 'Johann Sebastian Bach', async ({ all, reads, run, see, text, wait }, it) => {
    await see('.artist-about .cover');
    await reads('.artist-words .heading', 'Johann Sebastian Bach');
    assert.deepEqual(await all('.button'), [], 'All they have made is still on its way');
    const place = () => run(`String((({ top, left }) => [Math.round(top), Math.round(left)])(document.querySelector('.artist-words .heading').getBoundingClientRect()))`);
    const before = await place();
    it.release();
    await reads('.artist .selected', 'Play');
    assert.equal(await place(), before);
  }, { late: /^\/Items$/ }),

  walk('Somebody from the cast is there with their name at once', 'The Lamp', async ({ all, goes, reads, press, see, text }, it) => {
    await reads('.detail .play.selected', 'Resume');
    await goes('Down', 'Version');
    await goes('Down', 'Part 2');
    await goes('Down', 'Mara');
    await goes('Right', 'Nora');
    it.release = it.keepBack(ITEM);
    await press('Enter');
    await see('.person-words');
    assert.equal(await text('.person-words .heading'), 'Nora');
    assert.deepEqual(await all('.button'), []);
    it.release();
    await reads('.selected', 'Favourite');
  }),
]);
