// The film in the pieces that Cloudflare hands out, for browsers that do not read their list by themselves.

/** In seconds: how much is there before it is needed. Who stops early has not fetched the rest. */
const AHEAD = 12;
/** In milliseconds: how long to wait before each time that a piece is asked for once more. */
const WAITS = [1000, 3000, 6000];
/** So much more a large piece weighs than a small one, with something to spare. */
const HEAVIER = 2.5;

export const pause = (time) => new Promise((done) => setTimeout(done, time));
/** Done once one of [types] happens. */
export const comes = (target, ...types) =>
  new Promise((done) => {
    const ends = new AbortController();
    const end = () => {
      ends.abort();
      done();
    };
    types.forEach((type) => target.addEventListener(type, end, { signal: ends.signal }));
  });

async function load(address, waits = WAITS) {
  try {
    const answer = await fetch(address);
    if (!answer.ok) throw new Error(`${address} did not come`);
    return await answer.arrayBuffer();
  } catch (error) {
    if (!waits.length) throw error;
    await pause(waits[0]);
    return load(address, waits.slice(1));
  }
}
const loadText = async (address) => new TextDecoder().decode(await load(address));

/** The sizes of the film, the smaller one first. */
export const readSizes = (list) => [...list.matchAll(/CODECS="(.+)"\n(.+)/g)].map(([, codecs, address]) => ({ codecs, address }));

/** What comes before all pieces, and the pieces, each with the seconds that are in it. */
export function readPieces(list) {
  let end = 0;
  const pieces = [...list.matchAll(/#EXTINF:([\d.]+),\n(.+)/g)].map(([, seconds, address]) => ({ address, from: end, to: (end += Number(seconds)) }));
  return { begin: /#EXT-X-MAP:URI="(.+)"/.exec(list)[1], pieces, seconds: end };
}

/** The piece to fetch next for whoever is at the second [now], if there is any. At the very end that is the last one. */
export const findNext = (pieces, now) => pieces.find(({ isHere, from, to }) => !isHere && to > Math.min(now, pieces.at(-1).from) && from < now + AHEAD);

/** Gives [video] what stands in [list], as far as somebody watches. It can be told at once to play. Done when all of it is there. */
export async function feed(video, list, { isLarge, now }) {
  const media = new MediaSource();
  video.src = URL.createObjectURL(media);
  const sizes = loadText(list);
  await comes(media, 'sourceopen');
  URL.revokeObjectURL(video.src);
  const films = await Promise.all(readSizes(await sizes).slice(0, isLarge ? undefined : 1).map(async ({ codecs, address }) => {
    const folder = new URL(address, list);
    return { codecs, folder, ...readPieces(await loadText(folder)) };
  }));
  const best = films.at(-1);
  // Both are cut at the same places.
  const { pieces, seconds } = best;
  const buffer = media.addSourceBuffer(`video/mp4; codecs="${best.codecs}"`);
  const add = async (name, { folder }) => {
    buffer.appendBuffer(await load(new URL(name, folder)));
    await comes(buffer, 'updateend');
  };
  // The first piece is a small one, so that the film begins in half the time. It also shows how fast the line is.
  let [film] = films;
  await add(film.begin, film);
  media.duration = seconds;
  video.currentTime = now;

  while (!pieces.every(({ isHere }) => isHere)) {
    const next = findNext(pieces, video.currentTime);
    if (next) {
      const since = performance.now();
      await add(film.pieces[pieces.indexOf(next)].address, film);
      next.isHere = true;
      const seconds = (performance.now() - since) / 1000;
      if (film !== best && seconds * HEAVIER < next.to - next.from) {
        film = best;
        await add(film.begin, film);
      }
    } else {
      await comes(video, 'timeupdate', 'seeking');
    }
    if (pieces.at(-1).isHere && media.readyState === 'open') media.endOfStream();
  }
}
