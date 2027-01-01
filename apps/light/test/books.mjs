// Run like pages.mjs. What is read, and what is listened to.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { bookLibrary, brokenId, fileId, foreignId, issueId, lockedId, mirroredId, novelId, png, sequelId, stripId, zip } from './book_server.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';

/** The words that somebody sees of a page, line by line, and nothing of what the edges hide. */
const WORDS = `(() => {
  const range = document.createRange(), scale = document.querySelector('#screen').getBoundingClientRect().width / document.querySelector('#screen').offsetWidth;
  return [...document.querySelectorAll('.book-sheet:not(.gone) > .book-lines')].map(lines => {
    const clip = lines.getBoundingClientRect(), walk = document.createTreeWalker(lines, NodeFilter.SHOW_TEXT);
    let seen = '';
    for (let node; node = walk.nextNode();) for (let i = 0; i < node.length; i++) {
      range.setStart(node, i), range.setEnd(node, i + 1);
      const box = range.getClientRects()[0];
      if (!box) continue;
      const middle = (box.top + box.bottom) / 2;
      if (middle > clip.top && middle < clip.bottom) seen += node.data[i];
    }
    return seen;
  }).join('\\n');
})()`;

/** Runs [steps] in an app of its own, where somebody is as far in the books as [places] says. */
async function walk(what, steps, { places = {}, chosen = {}, files = {}, server = {} } = {}) {
  let books;
  const it = await serveSimple(process.env.LIGHT_BUILD, {
    on: false,
    prepare: recorded => {
      books = bookLibrary(recorded, { files });
      Object.assign(books.places, places);
      for (let i = 0; i < 7; i++) recorded.display.CustomPrefs['homesection' + i] = ['resumebook', 'resumeaudio', 'latestmedia'][i] ?? 'none';
    },
    reply: data => books.answer(data),
    ...server,
  });
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex'], chosen) });
  const app = handsOn(page);
  const { press, rest, run, see, text, wait } = app;
  Object.assign(app, {
    it, page, books,
    hold: async (name, times) => {
      await app.down(name);
      for (let i = 0; i < times; i++) await app.repeat(name);
    },
    /** From Home to the library. */
    async enter() {
      await see('.navigation');
      for (let i = 0; i < 8 && !await run(`!!document.querySelector('.navigation .selected')`); i++) await press('Up'), await rest(60);
      for (let i = 0; i < 12 && !(await text('.navigation .selected') ?? '').includes('Books'); i++) await press('Right'), await rest(60);
      await wait(`document.body.innerText.includes('Torn')`);
      for (let i = 0; i < 6 && !await run(`!!document.querySelector('.card.selected')`); i++) await press('Down'), await rest(100);
    },
    /** From Home to the page of a book in the library. */
    async find(name) {
      await app.enter();
      await app.pick(name);
    },
    /** Another one in the same list. */
    async pick(name) {
      const names = await app.all('.card .caption'), to = names.indexOf(name), from = names.indexOf(await text('.card.selected .caption'));
      const across = to % 7 - from % 7, down = Math.floor(to / 7) - Math.floor(from / 7);
      await press(...Array(Math.abs(down)).fill(down > 0 ? 'Down' : 'Up'), ...Array(Math.abs(across)).fill(across > 0 ? 'Right' : 'Left'));
      assert.equal(await text('.card.selected .caption'), name);
      await press('Enter');
      await see('.detail .button.selected');
      await wait(`document.querySelector('.detail .heading').innerText === ${JSON.stringify(name)}`);
    },
    words: async () => (await see('.book-sheet'), run(WORDS)),
    foot: () => run(`[...document.querySelectorAll('.book-sheet:not(.gone) > .book-foot > *')].map(one => one.innerText).join(' | ')`),
    /** Every book of text that somebody turns a page of shows another one after that. */
    async turn(key = 'Right') {
      const before = await run(WORDS);
      await press(key);
      await wait(async () => await run(WORDS) !== before);
    },
    leaf: number => wait(`document.querySelectorAll('.comic-slot .book-picture').length === ${number} && !document.querySelector('.comic-slot .fins, .turning')`),
    at: async () => (await press('Down'), await see('.book-over:not([hidden])'), (await text('.book-words .type-small')) + (await press('Escape'), '')),
  });
  try {
    await see('.home .card.selected, .home .navigation .selected');
    await steps(app);
    assert.deepEqual(page.problems, []);
    console.log('Passed ' + what);
  } catch (error) {
    console.error(what, (await run('document.body.innerText')).slice(0, 600), page.problems, page.logged.slice(-4));
    if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/books-problem.png');
    throw error;
  } finally {
    await page.close();
    it.server.close();
  }
}

await walk('the page of a book and its first pages', async ({ find, press, text, all, words, foot, turn, wait, books, run, see, it }) => {
  await find('The Lamp');
  assert.deepEqual(await all('.hero .button'), ['Read', 'Finished', 'Favourite', 'More']);
  assert.equal(await text('.copy-lines > .type-heading'), 'The Island');
  await wait(`document.querySelectorAll('.card .caption').length > 1`);
  assert.deepEqual(await all('.card .caption'), ['The Lamp', 'The Radio']);
  await press('Down');
  await wait(`[...document.querySelectorAll('.row-title')].map(one => one.innerText).join() === 'The Island,People'`);
  await press('Up');

  await press('Enter');
  const first = await words();
  assert.ok(first.startsWith('Chapter 1\nThis is sentence 1 of chapter 1'), first);
  assert.equal(await foot(), 'Chapter 1 | 0%');
  assert.equal(await run(`document.querySelectorAll('.galley, .fins').length`), 0);

  // Nothing is lost between two pages, and nothing comes twice.
  let all1 = first;
  for (let i = 0; i < 9; i++) {
    await turn();
    all1 += '\n' + await words();
  }
  const numbers = chapter => [...all1.replace(/\s+/g, ' ').matchAll(new RegExp(`sentence (\\d+) of chapter ${chapter},`, 'g'))].map(([, number]) => Number(number));
  assert.deepEqual(numbers(1), Array.from({ length: 69 }, (_, i) => i + 1));
  assert.deepEqual(numbers(2).slice(0, 30), Array.from({ length: 30 }, (_, i) => i + 1));
  for (const part of ['•\nA rope', 'A tin of oil', 'Then it was dark1.']) assert.ok(all1.includes(part), part);

  // The server hears where somebody is, and the app goes on from there.
  const last = await words();
  await wait(() => books.said.length > 2);
  assert.equal(books.said[0][0], 'Playing');
  await press('Escape');
  await wait(() => books.said.at(-1)[0] === 'Stopped');
  assert.ok(books.said.at(-1)[2] > 2000000 && books.said.at(-1)[2] < 10000000);
  await wait(`document.querySelector('.hero .button').innerText === 'Continue reading'`);
  assert.deepEqual(await all('.hero .button'), ['Continue reading', 'Read from the beginning', 'Finished', 'Favourite', 'More']);
  await press('Enter');
  assert.equal(await words(), last);
  await press('Escape');
  await see('.detail');
  await press('Right', 'Enter');
  assert.equal(await words(), first);
  await press('Left');
  assert.equal(await words(), first, 'There is nothing before the first page');
  await press('Escape');

  // The other volume takes the place of this one.
  await see('.detail');
  await press('Down', 'Right', 'Enter');
  await wait(`(document.querySelector('.detail .heading') || {}).innerText === 'The Radio'`);
  await press('Escape');
  await wait(`!document.querySelector('.detail')`);
});

await walk('the buttons over a text', async ({ find, press, text, all, words, foot, hold, up, turn, wait, see, run, rest, says, it }) => {
  await find('The Lamp');
  await press('Enter');
  const begun = await words();
  assert.equal(begun.match(/sentence \d+ of chapter \d/)[0], 'sentence 1 of chapter 3', begun);
  assert.ok((await foot()).startsWith('Chapter 3 | 5'), await foot());

  await press('Down');
  await see('.book-over:not([hidden])');
  assert.equal(await text('.button.selected'), 'Contents');
  assert.equal(await text('.book-words'), 'The Lamp\n' + (await foot()).split(' | ')[1] + '  ·  Chapter 3');
  await press('Up');
  await see('.place-bar.selected');
  await hold('Right', 12);
  await up('Right');
  assert.match(await text('.place-label'), /^6\d%  ·  Chapter 3$/);
  await press('Enter');
  await wait(`document.querySelector('.book-over').hidden`);
  await wait(async () => /\| 6\d%/.test(await foot()));

  await press('Up', 'Enter');
  await says('The storm');
  assert.deepEqual(await all('.drawer .button'), ['Chapter 1', 'Chapter 2', '\u2003The storm', 'Chapter 3', 'Chapter 4'].map(line => line.trim()));
  assert.equal(await text('.drawer .button.selected'), 'Chapter 3');
  await press('Up', 'Enter');
  await wait(async () => (await words()).includes('The storm'));
  await see('.book-plate .grounded canvas');
  assert.ok((await foot()).startsWith('The storm'));

  // What somebody came for stays on the page, however large the words are.
  await press('Down', 'Right', 'Enter');
  await says('Text and colours');
  assert.deepEqual(await all('.drawer .option-label'), ['Text size', 'Colours', 'Two columns']);
  assert.equal(await run(`document.querySelectorAll('.book-lines').length > 1`), true);
  await press('Enter', 'Down', 'Down', 'Down', 'Enter');
  await wait(`[...document.querySelectorAll('.drawer .option-label')].map(one => one.innerText).join() === 'Text size,Colours'`);
  await press('Down', 'Enter', 'Down', 'Enter');
  await see('.book-sheet.of-sepia');
  await press('Escape', 'Escape');
  await wait(`document.querySelector('.book-over').hidden`);
  assert.ok((await words()).includes('The storm'), await words());
  assert.equal(await run(`getComputedStyle(document.querySelector('.book-text:not(.titled)')).fontSize`), '40px');
  const stored = await run(`Object.entries(localStorage).filter(([key]) => /text_size|page_colours/.test(key)).map(([, value]) => value).sort().join()`);
  assert.equal(stored, 'largest,sepia');
}, { places: { [novelId]: 5000000 } });

await walk('the end of a book', async ({ find, press, words, all, text, says, see, wait, it, foot, books }) => {
  await find('The Lamp');
  await press('Enter');
  assert.ok((await words()).includes('sentence 69 of chapter 4'));
  assert.equal(await foot(), 'Chapter 4 | 100%');
  await press('Right');
  await says('You have reached the end');
  assert.deepEqual(await all('.question .button'), ['Read The Radio', 'Close the book']);
  await press('Enter');
  await wait(async () => (await words()).includes('sentence 1 of chapter 1'));
  // Whoever was at the end has read it all.
  await wait(() => it.server.requests.includes('/UserPlayedItems/' + novelId));
  for (let i = 0; i < 12 && !await text('.question'); i++) await press('Right'), await wait('true');
  await see('.question');
  assert.deepEqual(await all('.question .button'), ['Close the book']);
  await press('Enter');
  await see('.detail');
}, { places: { [novelId]: 9999000 } });

await walk('books that cannot be read', async ({ find, pick, press, text, see, books, words }) => {
  await find('The Lamp');
  for (const [name, reason] of [['Torn', 'damaged'], ['Locked', 'locked by the shop'], ['Foreign', 'cannot be read here']]) {
    await press('Escape');
    await see('.card.selected');
    await pick(name);
    await press('Enter');
    await see('.book-missing');
    assert.match(await text('.book-missing .type-heading'), new RegExp(reason), name);
    assert.equal(await text('.book-missing .selected'), 'Back');
    await press('Enter');
    await see('.detail');
  }
  await press('Escape');
  await see('.card.selected');
  await pick('The Lamp');
  books.refusal = 503;
  await press('Enter');
  await see('.failure .button.selected');
  books.refusal = null;
  await press('Enter');
  assert.ok((await words()).startsWith('Chapter 1'));
});

await walk('a book that is read from right to left', async ({ find, press, words, turn, run }) => {
  await find('Mirrored');
  await press('Enter');
  const first = await words();
  await turn('Left');
  await turn('Right');
  assert.equal(await words(), first);
  await press('Down', 'Up', 'Left');
  assert.ok(await run(`document.querySelector('.place-bar.mirrored .place-mark').style.left.startsWith('99.')`));
});

const shown = `(one => one && !one.hidden ? one.innerText : '')(document.querySelector('.comic-number'))`;
/** What is drawn of the pages, from left to right: how far across the screen each begins and how wide it is, in percent. */
const leaves = `[...document.querySelectorAll('.comic-slot > .book-picture')].map(one => one.getBoundingClientRect()).sort((a, b) => a.left - b.left).map(({ left, width, height }) => [left, width, height * innerWidth / innerHeight].map(size => Math.round(100 * size / innerWidth + 0.01)))`;

await walk('a comic', async ({ find, press, leaf, run, text, all, says, wait, see, hold, up, down, repeat, rest, books }) => {
  await find('Moon Patrol 2');
  assert.deepEqual(await all('.row-title'), ['Moon Patrol']);
  assert.equal(await text('.hero .button'), 'Continue reading');
  await press('Enter');
  await leaf(1);
  assert.deepEqual(await run(leaves), [[13, 75, 100]], 'A page over two fills the height');
  await press('Right');
  await leaf(1);
  assert.deepEqual(await run(leaves), [[31, 38, 100]]);
  await press('Down');
  assert.equal(await text('.book-words'), 'Moon Patrol 2\nPage 5 of 12');
  assert.deepEqual(await all('.book-controls .button'), ['View', 'Zoom']);
  await press('Escape', 'Right');
  await says('This page cannot be shown');
  await press('Right');
  await leaf(1);

  // While a key is held only the numbers go by, and nothing is fetched.
  await rest(500);
  const asked = books.asked.length;
  await hold('Left', 4);
  assert.match(await run(shown), /^Page [1-4] of 12$/);
  assert.equal(books.asked.length, asked);
  await up('Left');
  await wait(shown + ` === ''`);
  await leaf(1);
  await hold('PageDown', 4);
  await wait(`/^Page ([7-9]|1[0-2]) of 12$/.test(${shown})`);
  await up('PageDown');
  await wait(shown + ` === ''`);
  await leaf(1);
  await hold('PageUp', 8);
  await up('PageUp');
  await wait(shown + ` === ''`);
  await leaf(1);

  // A remote may have begun to repeat OK before somebody lets go of it.
  const pressLonger = async () => (await down('Enter'), await repeat('Enter'), await up('Enter'));
  await pressLonger();
  await see('.book-over:not([hidden])');
  await press('Escape');

  // Closer, and around.
  await press('Right', 'Right');
  await leaf(1);
  const fitting = await run(leaves);
  await down('Enter');
  await see('.zoom-hint:not([hidden])');
  await up('Enter');
  const size = async () => (await run(leaves))[0][1];
  assert.ok(await size() > fitting[0][1] * 1.9);
  await see('.book-picture .book-picture canvas');
  const place = () => run(`document.querySelector('.comic-sheet').style.transform`);
  const corner = await place();
  await press('Down');
  assert.notEqual(await place(), corner);
  const near = await size();
  await pressLonger();
  assert.ok(await size() > near * 1.5, 'OK comes closer still');
  await press('Escape');
  assert.equal(await run(`document.querySelector('.zoom-hint').hidden`), true);
  assert.deepEqual(await run(leaves), fitting);
  assert.equal(await run(`document.querySelectorAll('.book-picture .book-picture').length`), 0);
}, { places: { [issueId(2)]: 30000 } });

await walk('two pages of a comic beside each other', async ({ find, press, leaf, run, says, text, wait, books, see }) => {
  await find('Moon Patrol 1');
  await press('Enter');
  await leaf(1);
  await press('Right', 'Down', 'Enter');
  await says('Reading direction');
  await press('Enter', 'Down', 'Enter', 'Escape', 'Escape');
  await leaf(2);
  assert.deepEqual(await run(leaves), [[13, 38, 100], [50, 38, 100]], 'They meet in the middle');
  // The mark on each page says which one it is.
  const order = `[...document.querySelectorAll('.comic-slot')].sort((a, b) => a.getBoundingClientRect().left - b.getBoundingClientRect().left).map(one => [...document.querySelectorAll('.comic-slot')].indexOf(one)).join()`;
  assert.equal(await run(order), '0,1');
  await press('Down', 'Enter', 'Down', 'Enter', 'Down', 'Enter', 'Escape', 'Escape');
  await wait(`${order} === '1,0'`);
  await press('Right');
  await leaf(1);
  await press('Left');
  await leaf(2);
  // The fourth page stands alone.
  await press('Left');
  await leaf(1);
  await press('Escape');
  await wait(() => books.said.at(-1)[0] === 'Stopped');
  assert.deepEqual(books.said.at(-1), ['Stopped', issueId(1), 30000]);

  // The same holds for the next one of the series, and as wide as the screen it is gone down bit by bit.
  await see('.detail');
  await press('Down', 'Right', 'Enter');
  await wait(`document.querySelector('.detail .heading').innerText === 'Moon Patrol 2'`);
  await see('.hero .button.selected');
  await press('Enter');
  await leaf(1);
  await press('Down');
  await see('.book-over:not([hidden])');
  await press('Enter', 'Enter', 'Down', 'Enter', 'Escape', 'Escape');
  await wait(`document.querySelector('.comic-sheet.long .book-picture') && ${leaves}[0][1] === 100`);
  const top = () => run(`Math.round(document.querySelector('.long .book-picture').getBoundingClientRect().top)`);
  await wait(async () => await top() === 0);
  await press('Down');
  await wait(async () => await top() < -400);
  await press('Down', 'Down', 'Down');
  await press('Up', 'Down');
  await wait(async () => await top() === 0);
  await press('Escape');
  await wait(() => books.said.at(-1)[0] === 'Stopped');
  assert.deepEqual(books.said.at(-1), ['Stopped', issueId(2), 10000]);
});

await walk('a comic while the server is away', async ({ find, press, leaf, says, books, run, rest }) => {
  await find('Long Way Down');
  await press('Enter');
  await leaf(1);
  books.refusal = 503;
  // The second of three pages is here already, and the third one is not.
  for (let i = 0; i < 20 && !(await run('document.body.innerText')).includes('server'); i++) await press('Down'), await rest(100);
  await says('server');
  books.refusal = null;
  await leaf(1);
});

/** Four pages that are each asked for as a whole. */
const heavy = zip(Object.fromEntries([1, 2, 3, 4].map(number => [`page ${number}.png`, Buffer.concat([png(400, 600, [200, 85, 61], { bar: number / 5 }), randomBytes(2 ** 19)])])));

await walk('a comic whose next page is still on its way', async ({ find, press, leaf, books, see, wait, rest }) => {
  const whole = () => books.asked.filter(range => { const [from, to] = range.match(/\d+/g).map(Number); return to - from > 2 ** 19; });
  await find('Moon Patrol 1');
  await press('Enter');
  await leaf(1);
  await wait(() => whole().length === 2);
  await rest(300);
  let answer;
  const answered = new Promise(done => { answer = done; });
  books.holdOn = () => whole().includes(books.asked.at(-1)) ? answered : null;
  await press('Right');
  await leaf(1);
  await wait(() => whole().length === 3);
  await rest(300);
  await press('Right');
  await see('.comic-sheet:not(.gone) .fins');
  await rest(300);
  answer();
  await leaf(1);
  await wait(() => whole().length >= 4);
  assert.deepEqual(whole(), [...new Set(whole())], 'Nothing is asked for twice');
}, { files: { [issueId(1)]: heavy } });

await walk('a book from a server that keeps quiet about the parts of a file', async ({ find, press, words, books, turn }) => {
  books.isQuiet = true;
  await find('The Lamp');
  await press('Enter');
  const first = await words();
  assert.ok(first.startsWith('Chapter 1\nThis is sentence 1 of chapter 1'), first);
  await turn();
  assert.ok(books.asked.includes(undefined), 'How long it is was asked for');
});

await walk('an audiobook', async ({ find, press, all, text, run, see, wait, gone }) => {
  await find('Winter 1');
  assert.deepEqual(await all('.hero .button'), ['Resume from 0:15', 'Play from the start', 'Finished', 'Favourite', 'More']);
  await press('Down', 'Down', 'Down');
  await wait(`document.querySelector('.row.active .row-title').innerText === 'Chapters'`);
  assert.deepEqual(await all('.row.active .caption'), ['Part 1', 'Part 2', 'Part 3']);

  // A chapter begins where it begins, and the files after this one follow.
  await press('Right', 'Enter');
  await see('.listening');
  await wait(`/^0:2\\d$/.test(document.querySelector('.song-time').innerText)`);
  const signs = () => run(`[...document.querySelectorAll('.controls .button')].filter(one => one.offsetWidth).map(one => one.className.split(' ')[1]).join()`);
  await wait(async () => await signs() === 'chapters,queue,previous,playPause,next,speed,heart,more');
  const label = () => run(`document.querySelector('.controls .selected').getAttribute('data-label')`);
  assert.equal(await run(`document.querySelectorAll('.listening > .cover .lacking').length`), 1);

  await press('Left');
  assert.equal(await label(), 'Previous');
  await press('Left', 'Left', 'Left');
  assert.equal(await label(), 'Chapters');
  await press('Enter');
  await wait(`document.querySelector('.library-options .selected')?.innerText.startsWith('Part 2')`);
  await press('Down', 'Enter');
  await wait(`/^0:4\\d$/.test(document.querySelector('.song-time').innerText)`);

  await press('Right', 'Right', 'Right', 'Right');
  assert.equal(await label(), 'Next');
  await press('Right', 'Enter');
  await wait(`document.querySelector('.library-options .selected')?.innerText.trim() === 'Normal'`);
  await press('Down', 'Down', 'Enter');
  await gone('.library-options');
  const speed = () => run(`document.querySelector('video, audio')?.playbackRate`);
  await wait(async () => (await label()).endsWith('1.5×'));
  assert.equal(await speed(), 1.5);

  // The speed goes with the book into its next file.
  await press('Left', 'Enter');
  await wait(`document.querySelector('.listening .heading').innerText === 'Winter 2'`);
  await wait(async () => await speed() === 1.5);
  await press('Left', 'Left', 'Left', 'Enter');
  await see('.song-queue');
  assert.deepEqual(await all('.song-queue .song-words > :first-child'), ['Winter 1', 'Winter 2', 'Winter 3']);
  await press('Escape');
}, { places: { [fileId(1)]: 150000000 } });

await walk('an audiobook that is stopped and played again', async ({ find, press, text, see, wait, gone, it }) => {
  await find('Winter 1');
  // The page of what plays is there before the server has said how.
  let answer;
  it.server.holdPlayback = new Promise(done => { answer = done; });
  await press('Enter');
  await see('.listening');
  assert.equal(await text('.listening .heading'), 'Winter 1');
  answer();
  await wait(`/^0:(1[7-9]|[2-5]\\d)$/.test(document.querySelector('.song-time').innerText)`);
  const reached = Number((await text('.song-time')).split(':')[1]);

  // Nothing but the app says here how far somebody is by now.
  await press('MediaStop');
  await gone('.listening');
  await wait(`/^Resume from 0:\\d\\d$/.test(document.querySelector('.hero .button').innerText) && document.querySelector('.hero .button').innerText !== 'Resume from 0:15'`);
  const left = Number((await text('.hero .button')).split(':')[1]);
  assert.ok(left >= reached && left < reached + 5, `${left} after ${reached}`);
  await press('Enter');
  await see('.listening');
  await wait(() => it.server.requests.filter(one => one === '/Sessions/Playing').length === 2);
  assert.ok(Math.abs(it.server.start / 1e7 - left) < 1, it.server.start);
}, { places: { [fileId(1)]: 150000000 } });

await walk('the authors of a library', async ({ enter, press, see, says, all, text, run }) => {
  await enter();
  await press('Up', 'Up');
  await see('.sub-bar .selected');
  const tabs = await all('.sub-bar .button');
  await press(...Array(tabs.indexOf('Authors') - tabs.indexOf(await text('.sub-bar .current'))).fill('Right'), 'Enter');
  await says('Author 12');
  const cards = await run(`[...document.querySelectorAll('.grid .card')].map(one => [one.getBoundingClientRect().top, one.querySelector('.frame').offsetWidth, one.querySelector('.frame').offsetHeight])`);
  assert.equal(cards.filter(([top]) => top === cards[0][0]).length, 8);
  const [, width, height] = cards[0];
  assert.ok(height > width && height < width * 1.4, `${width} by ${height} is upright, and not as high as a book`);
});

await walk('books and audiobooks on the other pages', async ({ press, down, up, all, run, see, wait, gone, rest }) => {
  const isIn = (row, title) => wait(`document.querySelector('.row.active .row-title')?.innerText === '${row}' && document.querySelector('.card.selected .caption')?.innerText === '${title}'`);
  const openMenu = async () => {
    await down('Enter');
    await see('.library-options .selected');
    await up('Enter');
    return all('.library-options .option-label');
  };
  const goTo = async (key, place) => {
    const reach = async (key, what) => { for (let i = 0; i < 14 && !await run(`!!document.querySelector('.navigation .selected${what}')`); i++) await press(key), await rest(100); };
    await reach('Up', '');
    await reach(key, ` .${place}`);
    await press('Enter');
  };
  const titles = () => run(`[...document.querySelectorAll('.row')].map(row => row.querySelector('.row-title').innerText + ': ' + [...row.querySelectorAll('.caption')].map(one => one.innerText).join(', '))`);

  await isIn('Continue reading', 'The Lamp');
  assert.deepEqual(await openMenu(), ['Continue reading', 'Read from the beginning', 'Details', 'Mark as finished', 'Add to favourites', 'Add to a collection']);
  await press('Down', 'Down', 'Down', 'Down', 'Enter');
  await gone('.library-options');
  await see('.card.selected');
  await wait(async () => (await titles()).length > 1);
  await press('Down');
  await isIn('Continue listening', 'Winter 1');
  assert.deepEqual((await openMenu()).slice(0, 5), ['Resume', 'Play from the start', 'Details', 'Mark as finished', 'Add to favourites']);
  await press('Escape');
  await gone('.library-options');

  await goTo('Right', 'favorite');
  await wait(async () => (await titles()).join().includes('Books'));
  await see('.card.selected');
  for (let i = 0; i < 5; i++) await press('Down');
  await isIn('Books', 'The Lamp');

  await goTo('Left', 'search');
  await see('.search .selected');
  // The letters are in rows of six.
  let [column, line] = [0, 0];
  for (const letter of 'win') {
    const at = letter.charCodeAt(0) - 97, [across, along] = [at % 6 - column, Math.floor(at / 6) - line];
    await press(...Array(Math.abs(along)).fill(along < 0 ? 'Up' : 'Down'), ...Array(Math.abs(across)).fill(across < 0 ? 'Left' : 'Right'), 'Enter');
    [column, line] = [at % 6, Math.floor(at / 6)];
  }
  await wait(async () => (await titles()).join().includes('Audiobooks: Winter 1, Winter 2, Winter 3'));
}, { places: { [novelId]: 3000000, [fileId(1)]: 150000000 } });
