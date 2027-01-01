import { randomBytes } from 'node:crypto';
import { deflateRawSync, deflateSync } from 'node:zlib';

const hex = (letter, number) => (letter + String(number).padStart(4, '0')).padStart(32, '0');
export const libraryId = hex('c', 9);
export const novelId = hex('b', 1);
export const sequelId = hex('b', 2);
export const brokenId = hex('b', 3);
export const lockedId = hex('b', 4);
export const foreignId = hex('b', 5);
export const mirroredId = hex('b', 6);
export const issueId = number => hex('c', 100 + number);
export const stripId = hex('c', 200);
export const fileId = number => hex('a', 900 + number);

const crcs = Array.from({ length: 256 }, (_, n) => {
  for (let i = 0; i < 8; i++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1;
  return n >>> 0;
});
const crc = bytes => (bytes.reduce((sum, byte) => crcs[(sum ^ byte) & 255] ^ (sum >>> 8), 0xffffffff) ^ 0xffffffff) >>> 0;

/** A zip file with these files in it. Their names are the keys. */
export function zip(files) {
  const bodies = [], list = [];
  let place = 0;
  for (const [name, content] of Object.entries(files)) {
    const plain = Buffer.from(content), packed = deflateRawSync(plain), title = Buffer.from(name);
    const facts = Buffer.alloc(26);
    facts.writeUInt16LE(20, 0);
    facts.writeUInt16LE(8, 4);
    facts.writeUInt32LE(crc(plain), 10);
    facts.writeUInt32LE(packed.length, 14);
    facts.writeUInt32LE(plain.length, 18);
    facts.writeUInt16LE(title.length, 22);
    bodies.push(Buffer.from('PK\x03\x04', 'latin1'), facts, title, packed);
    const rest = Buffer.alloc(14);
    rest.writeUInt32LE(place, 10);
    list.push(Buffer.from('PK\x01\x02\x14\0', 'latin1'), facts, rest, title);
    place += 30 + title.length + packed.length;
  }
  const index = Buffer.concat(list), end = Buffer.alloc(22);
  end.write('PK\x05\x06', 'latin1');
  end.writeUInt16LE(Object.keys(files).length, 8);
  end.writeUInt16LE(Object.keys(files).length, 10);
  end.writeUInt32LE(index.length, 12);
  end.writeUInt32LE(place, 16);
  return Buffer.concat([...bodies, index, end]);
}

/** A picture in one colour with a bar across it, whose place says which page it is. With [clear] only the bar is there, and that is black. */
export function png(width, height, [red, green, blue], { bar = 0, clear = false } = {}) {
  const line = Buffer.alloc(1 + width * 4);
  for (let x = 0; x < width; x++) line.set([red, green, blue, clear ? 0 : 255], 1 + x * 4);
  const marked = Buffer.alloc(line.length, 255);
  for (let at = 0; at < marked.length; at++) if (!at || clear && at % 4) marked[at] = 0;
  const from = Math.floor(height * bar), to = from + Math.ceil(height / 20);
  const rows = Buffer.concat(Array.from({ length: height }, (_, y) => (y >= from && y < to ? marked : line)));
  const part = (kind, content) => {
    const body = Buffer.concat([Buffer.from(kind), content]), size = Buffer.alloc(4), sum = Buffer.alloc(4);
    size.writeUInt32BE(content.length);
    sum.writeUInt32BE(crc(body));
    return Buffer.concat([size, body, sum]);
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(width);
  head.writeUInt32BE(height, 4);
  head.set([8, 6], 8);
  return Buffer.concat([Buffer.from('\x89PNG\r\n\x1a\n', 'latin1'), part('IHDR', head), part('IDAT', deflateSync(rows, { level: 1 })), part('IEND', Buffer.alloc(0))]);
}

const sentence = (chapter, n) => `This is sentence ${n} of chapter ${chapter}, and the lamp went round as it always did.`;
const paragraph = (chapter, from, count) => `<p>${Array.from({ length: count }, (_, i) => sentence(chapter, from + i)).join(' ')}</p>`;
const page = body => `<html xmlns="http://www.w3.org/1999/xhtml"><body>${body}</body></html>`;

/** A text with everything that the pages of one can have. */
export function novel({ title = 'The Lamp', chapters = 4, extra = '', locked = false, isMirrored = false } = {}) {
  const files = { mimetype: 'application/epub+zip', 'META-INF/container.xml': '<container><rootfiles><rootfile full-path="book.opf"/></rootfiles></container>' };
  const numbers = Array.from({ length: chapters }, (_, i) => i + 1);
  files['book.opf'] = `<package><metadata><title>${title}</title><language>${isMirrored ? 'he' : 'en'}</language></metadata><manifest>
    <item id="toc" href="toc.xhtml" media-type="application/xhtml+xml" properties="nav"/>
    ${numbers.map(n => `<item id="c${n}" href="c${n}.xhtml" media-type="application/xhtml+xml"/>`).join('')}
    <item id="plate" href="plate.png" media-type="image/png"/></manifest>
    <spine${isMirrored ? ' page-progression-direction="rtl"' : ''}>${numbers.map(n => `<itemref idref="c${n}"/>`).join('')}</spine></package>`;
  files['toc.xhtml'] = page(`<nav epub:type="toc"><ol>${numbers.map(n => `<li><a href="c${n}.xhtml">Chapter ${n}</a>${n === 2 ? '<ol><li><a href="c2.xhtml#storm">The storm</a></li></ol>' : ''}</li>`).join('')}</ol></nav>`);
  for (const n of numbers) {
    const middle = n === 1 ? `${extra}<ul><li>A rope</li><li>A tin of oil</li></ul><hr/><p>Then <i>it</i> was <b>dark</b><sup>1</sup>.</p>` : n === 2 ? '<h2 id="storm">The storm</h2><p><img src="plate.png" alt="A drawing"/></p>' : '';
    files[`c${n}.xhtml`] = page(`<h1>Chapter ${n}</h1>${paragraph(n, 1, 9)}${middle}${[10, 22, 34, 46, 58].map(from => paragraph(n, from, 12)).join('')}`);
  }
  files['plate.png'] = png(400, 300, [0, 0, 0], { bar: 0.4, clear: true });
  if (locked) files['META-INF/encryption.xml'] = '<encryption><EncryptedData><CipherData><CipherReference URI="c1.xhtml"/></CipherData></EncryptedData></encryption>';
  return zip(files);
}

const tones = [[200, 85, 61], [88, 139, 139], [255, 213, 194], [242, 143, 59], [45, 48, 71], [147, 183, 190]];
/** Twelve pages. The fourth one goes over two, and the sixth cannot be read. */
export const comic = () => zip(Object.fromEntries(Array.from({ length: 12 }, (_, i) => [`page ${i + 1}.png`, i === 5 ? 'nothing' : png(i === 3 ? 800 : 400, 600, tones[i % 6], { bar: i / 12 })])));
/** Three long pages, so far from each other in the file that each has to be asked for. */
export const strip = () => zip(Object.fromEntries([0, 1, 2].flatMap(i => [[`page ${i + 1}.png`, png(300, 1800, tones[i], { bar: 0.5 })], [`between ${i + 1}`, randomBytes(2 ** 20)]])));

/** The part of a [file] that was asked for. */
export function sendPart(file, { headers, response }, { isQuiet = false } = {}) {
  if (!headers.range) return response.writeHead(200, { 'Content-Length': file.length }).end(file);
  const [, from, to] = headers.range.match(/bytes=(\d+)-(\d+)/).map(Number);
  const part = file.subarray(from, to + 1);
  response.writeHead(206, { 'Content-Type': 'application/octet-stream', 'Access-Control-Allow-Origin': '*', 'Access-Control-Expose-Headers': 'Content-Range',
    ...(!isQuiet && { 'Content-Range': `bytes ${from}-${from + part.length - 1}/${file.length}` }) });
  response.end(part);
}

const writers = Array.from({ length: 12 }, (_, i) => ({ Id: hex('d', 200 + i), Name: 'Author ' + (i + 1), Type: 'Person' }));

/** A library of books, and what the server has to do with them. [files] are in the place of those made here. */
export function bookLibrary(recorded, { files = {}, facts = {} } = {}) {
  const said = { ParentId: libraryId, ProductionYear: 1907, DateCreated: new Date(Date.UTC(2026, 3, 1)).toISOString() };
  const book = (Id, Name, extension, more) => ({ ...said, Id, Name, SortName: Name.toLowerCase(), Type: 'Book', MediaType: 'Book', Path: `/books/${Name}.${extension}`, RunTimeTicks: 10000000, ...more, ...facts[Id] });
  const writer = { Id: hex('d', 90), Name: 'Ada Berg', Type: 'Author' };
  recorded.views.push({ Id: libraryId, Name: 'Books', Type: 'CollectionFolder', CollectionType: 'books', IsFolder: true });
  recorded.items.push(
    { Id: writer.Id, Name: writer.Name, Type: 'Person' },
    book(novelId, 'The Lamp', 'epub', { SeriesName: 'The Island', IndexNumber: 1, People: [writer], Overview: 'A keeper, a lamp and nine winters.' }),
    book(sequelId, 'The Radio', 'epub', { SeriesName: 'The Island', IndexNumber: 2, People: [writer] }),
    book(brokenId, 'Torn', 'epub'),
    book(lockedId, 'Locked', 'epub'),
    book(foreignId, 'Foreign', 'mobi'),
    book(mirroredId, 'Mirrored', 'epub'),
    ...[1, 2, 3].map(number => book(issueId(number), 'Moon Patrol ' + number, 'cbz', { SeriesName: 'Moon Patrol', IndexNumber: number, RunTimeTicks: 120000 })),
    book(stripId, 'Long Way Down', 'cbz', { RunTimeTicks: 30000 }),
    ...[1, 2, 3].map(number => ({
      ...said, Id: fileId(number), Name: 'Winter ' + number, SortName: 'winter ' + number, Type: 'AudioBook', MediaType: 'Audio', Album: 'Nine Winters', IndexNumber: number, Artists: ['Ada Berg'],
      AlbumArtist: 'Ada Berg', People: [writer], RunTimeTicks: 600000000, Path: `/books/winter ${number}.mp3`,
      Chapters: [0, 20, 40].map((second, i) => ({ Name: 'Part ' + (i + 1), StartPositionTicks: second * 10000000 })),
      Source: { Id: fileId(number), Name: 'Winter ' + number, Container: 'mp3', Bitrate: 64000, RunTimeTicks: 600000000, MediaStreams: [{ Type: 'Audio', Index: 0, Codec: 'mp3', Channels: 1, SampleRate: 44100 }] },
      ...facts[fileId(number)],
    })),
  );
  const made = {};
  const makers = {
    [novelId]: novel, [sequelId]: () => novel({ title: 'The Radio', chapters: 1 }), [brokenId]: () => Buffer.from('This is no book at all, whatever its name says.'), [lockedId]: () => novel({ locked: true }),
    [foreignId]: () => Buffer.from('MOBI'), [mirroredId]: () => novel({ title: 'Mirrored', isMirrored: true }), [stripId]: strip, ...Object.fromEntries([1, 2, 3].map(number => [issueId(number), comic])),
  };
  const fileOf = id => (made[id] ??= files[id] ?? makers[id]?.());
  let isPrepared = false;
  const state = {
    /** What was asked of the files, and what was said about where somebody is. */
    asked: [], said: [],
    /** How far somebody is in a book, by its ID. */
    places: {},
    /** Set to refuse the files. */
    refusal: null,
    /** Set where nobody is told which part of a file came. */
    isQuiet: false,
    /** Says what the part of a file that was asked for last waits for. */
    holdOn: () => null,
    answer(data) {
      const { method, path, body, server } = data;
      if (!isPrepared) prepare(server);
      isPrepared = true;
      if (method === 'GET' && path.endsWith('/File')) {
        state.asked.push(data.headers.range);
        const give = () => state.refusal ? data.send(state.refusal) : sendPart(fileOf(path.split('/')[2]), data, state);
        const hold = state.holdOn();
        hold ? hold.then(give) : give();
        return true;
      }
      if (path === '/Persons' && data.search.includes('personTypes=Author')) {
        data.json({ Items: writers, TotalRecordCount: writers.length, StartIndex: 0 });
        return true;
      }
      const id = body?.ItemId ?? (path.startsWith('/UserItems/') && path.endsWith('/UserData') && path.split('/')[2]);
      const item = server.library.items.get(id);
      if (!['Book', 'AudioBook'].includes(item?.Type)) return false;
      const ticks = body?.PositionTicks ?? body?.PlaybackPositionTicks;
      state.said.push([path.split('/').at(-1), id, ticks]);
      if (path === '/Sessions/Playing/Stopped') {
        server.library.change(item, server.people[0], { PlaybackPositionTicks: ticks, LastPlayedDate: new Date().toISOString() });
        data.send(204);
        return true;
      }
      return false;
    },
  };
  function prepare(server) {
    for (const [id, ticks] of Object.entries(state.places)) server.library.change(server.library.items.get(id), server.people[0], { PlaybackPositionTicks: ticks, LastPlayedDate: new Date().toISOString() });
  }
  return state;
}
