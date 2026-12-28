// The film about Everyfin: its pieces, and what hands them to the browser (site/public/film/pieces.js). Run by tool/test_site.sh.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { mock, test } from 'node:test';
import { feed, findNext, readPieces, readSizes } from '../site/public/film/pieces.js';

const folder = new URL('../site/public/film/play/', import.meta.url);
const read = (path) => readFileSync(new URL(path, folder), 'utf8');
const sizes = readSizes(read('film.m3u8'));
const lists = sizes.map(({ address }) => ({ address, ...readPieces(read(address)) }));

const LIST = 'https://everyfin.org/film/play/film.m3u8';
/** Long enough for everything that needs no time. */
const settle = async () => {
  for (let turn = 0; turn < 50; turn++) await new Promise((done) => setImmediate(done));
};

test('has every piece that its lists name, and no other file', () => {
  const named = lists.flatMap(({ address, begin, pieces }) => [address, ...[begin, ...pieces.map((piece) => piece.address)].map((name) => address.replace(/[^/]+$/, name))]);
  const files = readdirSync(folder, { recursive: true, withFileTypes: true }).filter((entry) => entry.isFile()).map(({ parentPath, name }) => `${parentPath}/${name}`.split(/\/film\/play\/+/)[1]);

  assert.deepEqual(files.sort(), ['film.m3u8', ...named].sort());
  assert.equal(sizes.length, 2);
});

test('is cut at the same places in both sizes, and as long as the page says', () => {
  const [small, large] = lists;
  const getCuts = ({ pieces }) => pieces.map(({ from, to }) => [from, to]);

  assert.deepEqual(getCuts(small), getCuts(large));
  assert.match(readFileSync(new URL('../index.html', folder), 'utf8'), new RegExp(`aria-label="The film about Everyfin, ${Math.round(large.seconds)} seconds"`));
});

test('knows which piece comes next', () => {
  const pieces = [{ from: 0, to: 4 }, { from: 4, to: 8 }, { from: 8, to: 12 }, { from: 12, to: 16 }];

  assert.equal(findNext(pieces, 0), pieces[0]);
  assert.equal(findNext(pieces, 9), pieces[2], 'not what lies before the place somebody has gone to');
  pieces.slice(0, 3).forEach((piece) => { piece.isHere = true });
  assert.equal(findNext(pieces, 0), undefined, 'not what is far ahead');
  assert.equal(findNext(pieces, .1), pieces[3]);
  assert.equal(findNext(pieces, 16), pieces[3], 'also for whoever has gone to the very end');
  pieces[3].isHere = true;
  assert.equal(findNext(pieces, 9), undefined);
  assert.equal(findNext(pieces, 16), undefined);
});

/** A browser that takes pieces and says which it has asked for. The first [failures] of the piece "1.m4s" do not come. */
function pretend(context, { failures = 0 } = {}) {
  const asked = [];
  const media = Object.assign(new EventTarget(), {
    readyState: 'closed',
    ends: 0,
    endOfStream() {
      this.readyState = 'ended';
      this.ends++;
    },
    addSourceBuffer(type) {
      this.type = type;
      const buffer = new EventTarget();
      buffer.appendBuffer = () => {
        this.readyState = 'open';
        setImmediate(() => buffer.dispatchEvent(new Event('updateend')));
      };
      return buffer;
    },
  });
  context.mock.method(URL, 'createObjectURL', () => {
    setImmediate(() => {
      media.readyState = 'open';
      media.dispatchEvent(new Event('sourceopen'));
    });
    return 'blob:film';
  });
  context.mock.method(URL, 'revokeObjectURL', () => {});
  context.mock.method(globalThis, 'fetch', async (address) => {
    const path = String(address).split('/play/')[1];
    asked.push(path);
    if (path.endsWith('/1.m4s') && failures-- > 0) return new Response(null, { status: 503 });
    return new Response(readFileSync(new URL(path, folder)));
  });
  globalThis.MediaSource = class {
    constructor() {
      return media;
    }
  };
  context.after(() => { delete globalThis.MediaSource });
  const video = Object.assign(new EventTarget(), { currentTime: 0 });
  const go = async (second, type) => {
    video.currentTime = second;
    video.dispatchEvent(new Event(type));
    await settle();
  };
  return { video, media, go, takePieces: () => asked.splice(0).filter((path) => path.endsWith('.m4s')) };
}

test('fetches a little more than what somebody watches, and all of it only for whoever stays', async (context) => {
  const { video, media, go, takePieces } = pretend(context);
  const all = feed(video, LIST, { isLarge: true, now: 0 });
  assert.equal(video.src, 'blob:film', 'at once, so that it can be told to play within the press');

  await settle();
  assert.deepEqual(takePieces(), ['720/0.m4s', '1080/1.m4s', '1080/2.m4s'], 'a small one first, because somebody waits for that');
  assert.equal(media.type, `video/mp4; codecs="${sizes[1].codecs}"`);
  assert.equal(media.duration, lists[1].seconds);

  await go(3, 'timeupdate');
  assert.deepEqual(takePieces(), ['1080/3.m4s']);

  await go(41, 'seeking');
  assert.deepEqual(takePieces(), ['1080/10.m4s', '1080/11.m4s']);
  assert.equal(media.ends, 1, 'so that the film can come to its end');

  for (const second of [16, 28]) await go(second, 'seeking');
  await all;
  assert.equal(takePieces().length, 6);
  assert.equal(media.readyState, 'ended');
});

test('stays with the small film where large pieces would come too late', async (context) => {
  const { video, go, takePieces } = pretend(context);
  let [time, takes] = [0, 2000];
  context.mock.method(performance, 'now', () => (time += takes));
  feed(video, LIST, { isLarge: true, now: 0 });
  await settle();
  assert.deepEqual(takePieces(), ['720/0.m4s', '720/1.m4s', '720/2.m4s']);

  takes = 100;
  await go(9, 'timeupdate');
  assert.deepEqual(takePieces(), ['720/3.m4s', '1080/4.m4s', '1080/5.m4s'], 'until the line gets better');
});

test('has the end for whoever goes there before the last piece has come', async (context) => {
  const { video, media, go, takePieces } = pretend(context);
  feed(video, LIST, { isLarge: true, now: 0 });
  await settle();
  takePieces();

  await go(lists[1].seconds, 'seeking');
  assert.deepEqual(takePieces(), ['1080/11.m4s']);
  assert.equal(media.readyState, 'ended');
});

test('takes the small film where that is enough, and goes on where somebody was', async (context) => {
  const { video, takePieces } = pretend(context);
  feed(video, LIST, { isLarge: false, now: 37 });
  await settle();

  assert.equal(video.currentTime, 37);
  assert.deepEqual(takePieces(), ['720/9.m4s', '720/10.m4s', '720/11.m4s']);
});

test('asks again for a piece that did not come, and gives up after some time', async (context) => {
  context.mock.timers.enable({ apis: ['setTimeout'] });
  const wait = async () => {
    context.mock.timers.tick(10_000);
    await settle();
  };
  const patient = pretend(context, { failures: 2 });
  feed(patient.video, LIST, { isLarge: true, now: 0 });
  await settle();
  await wait();
  await wait();
  assert.deepEqual(patient.takePieces(), ['720/0.m4s', '1080/1.m4s', '1080/1.m4s', '1080/1.m4s', '1080/2.m4s']);

  mock.restoreAll();
  const broken = pretend(context, { failures: 9 });
  const end = assert.rejects(feed(broken.video, LIST, { isLarge: true, now: 0 }), /1\.m4s did not come/);
  await settle();
  for (let turn = 0; turn < 3; turn++) await wait();
  await end;
});
