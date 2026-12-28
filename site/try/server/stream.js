// What a channel sends, and a recording that is still being made: pieces of one film, over and over, one after the other as time
// goes by. Their clock goes on, so for a player this is one video that grows.

export const PIECE = 3000;
/** So many are there at once when somebody tunes in. */
const AHEAD = 3;

/** One video that grows from [began] on, for as long as [readEnd] says. The film has [count] pieces, and [first] is on when it begins. */
export class Stream {
  constructor({ plays, count, began, readEnd = () => Infinity, isTunedIn = false, first = 0 }) {
    Object.assign(this, { plays, count, began, readEnd, first, ahead: isTunedIn ? AHEAD : 0 });
  }

  /** How many there are by [now]. */
  length(now) {
    return Math.max(1, Math.floor((Math.min(now, this.readEnd()) - this.began) / PIECE) + this.ahead);
  }

  isOver(now) {
    return now >= this.readEnd();
  }

  /** The list that a player reads, whose pieces lie in the folder [folder]. */
  list(now, folder) {
    const entries = Array.from({ length: this.length(now) }, (_, at) => `#EXTINF:${(PIECE / 1000).toFixed(6)},\n${folder}${at}.mp4\n`);
    const head = `#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:${PIECE / 1000}\n#EXT-X-MEDIA-SEQUENCE:0\n#EXT-X-PLAYLIST-TYPE:EVENT\n`;
    return `${head}#EXT-X-MAP:URI="${folder}begin.mp4"\n${entries.join('')}${this.isOver(now) ? '#EXT-X-ENDLIST\n' : ''}`;
  }

  /** Which piece of the film is piece [at], and by how many milliseconds that has to be moved. */
  source(at) {
    const place = (this.first + at) % this.count;
    return { place, shift: (at - place) * PIECE };
  }
}

/** What lies in a box of an MP4, as pairs of its name and the part of [view] that is inside. */
function* boxesIn(view) {
  for (let at = 0; at + 8 <= view.byteLength; ) {
    const size = view.getUint32(at) || view.byteLength - at;
    const name = String.fromCharCode(...[4, 5, 6, 7].map((offset) => view.getUint8(at + offset)));
    yield [name, new DataView(view.buffer, view.byteOffset + at + 8, size - 8)];
    at += size;
  }
}

function* find(view, [name, ...rest]) {
  for (const [found, inside] of boxesIn(view)) {
    if (found === name) yield* rest.length ? find(inside, rest) : [inside];
  }
}

/** How many ticks a second has for each track, by its number. [begin] is what comes before all pieces. */
export function readClocks(begin) {
  const clocks = new Map();
  for (const track of find(new DataView(begin), ['moov', 'trak'])) {
    const [[head], [media]] = [[...find(track, ['tkhd'])], [...find(track, ['mdia', 'mdhd'])]];
    // The two times before what is wanted have 64 bits in version 1.
    clocks.set(head.getUint32(head.getUint8(0) ? 20 : 12), media.getUint32(media.getUint8(0) ? 20 : 12));
  }
  return clocks;
}

/** Moves a [piece] by [shift] milliseconds, in place. */
export function moveTimes(piece, clocks, shift) {
  for (const part of find(new DataView(piece), ['moof', 'traf'])) {
    const [[head], [time]] = [[...find(part, ['tfhd'])], [...find(part, ['tfdt'])]];
    const ticks = BigInt(Math.round((shift / 1000) * clocks.get(head.getUint32(4))));
    const isLong = time.getUint8(0) === 1;
    const moved = (isLong ? time.getBigUint64(4) : BigInt(time.getUint32(4))) + ticks;
    // Sound begins a moment before its piece does, and nothing comes before the beginning.
    const at = moved < 0n ? 0n : moved;
    isLong ? time.setBigUint64(4, at) : time.setUint32(4, Number(at));
  }
  return piece;
}
