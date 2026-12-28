// The rules of the page for Chromecasts, without a browser. Run by tool/test_site.sh. tool/test_cast_page.sh tries the whole.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { suite, test } from 'node:test';
import { describe, keepContrast } from '../site/public/cast/abilities.js';
import { watchOffers } from '../site/public/cast/offers.js';
import { reportTo } from '../site/public/cast/reports.js';
import { hideToken, isServer, reach, Refused } from '../site/public/cast/server.js';
import { findLines, findStrength, readLines, readStyled } from '../site/public/cast/subtitles.js';
import { findNextTry, markWords, openTitle, rememberTracks } from '../site/public/cast/title.js';
import { speak, t } from '../site/public/cast/words.js';
import { findHeaders } from './cast_page/site.mjs';

const folder = new URL('../site/public/cast/', import.meta.url);
const read = (name) => readFileSync(new URL(name, folder), 'utf8');
const TICKS = 1e7;
const scripts = readdirSync(folder).filter((name) => name.endsWith('.js'));

/** A device that knows what is [known], up to so many lines of a picture and pictures in a second. */
const newDevice = (known, { lines = 1080, rate = 30 } = {}) => (type, codecs = type, width = 0, height = 0, speed = 0) =>
  known.some((it) => codecs.startsWith(it)) && height <= lines && speed <= rate;
const first = newDevice(['avc1.640029', 'avc1.640028', 'avc1.64001F', 'mp4a', 'audio/', 'vp8']);
const bright = newDevice(['avc1', 'hvc1', 'mp4a', 'ac-3', 'ec-3', 'audio/', 'vp09'], { lines: 2160, rate: 60 });
const describeFor = (can, more) => describe({ can, limit: 1e8, ...more }).profile;
const findRule = ({ CodecProfiles }, codec, property) =>
  CodecProfiles.find(({ Type, Codec, ApplyConditions }) => Type === 'Video' && Codec === codec && !ApplyConditions)
    ?.Conditions.find(({ Property }) => Property === property)?.Value;

suite('abilities', () => {
  test('asks for nothing that the first ones do not know', () => {
    const profile = describeFor(first);
    assert.equal(findRule(profile, 'h264', 'VideoLevel'), '41');
    assert.equal(findRule(profile, 'h264', 'Height'), '1080');
    assert.equal(findRule(profile, 'h264', 'VideoBitDepth'), '8');
    assert.equal(findRule(profile, 'h264', 'VideoRangeType'), 'SDR|DOVIWithSDR');
    assert.equal(findRule(profile, 'hevc', 'Width'), undefined);
    const [video] = profile.TranscodingProfiles.filter(({ Type }) => Type === 'Video');
    assert.deepEqual([video.VideoCodec, video.AudioCodec, video.MaxAudioChannels], ['h264', 'aac', '2']);
    // It manages no more than half as many pictures in full size.
    const fast = profile.CodecProfiles.find(({ Conditions }) => Conditions[0].Property === 'VideoFramerate');
    assert.deepEqual(fast.ApplyConditions[0], { Property: 'Width', Condition: 'GreaterThanEqual', Value: '1281', IsRequired: false });
  });

  test('takes high contrast where the device says so or the player knows it', () => {
    const says = describe({ can: bright, limit: 1e8, facts: { is_hdr_supported: true } });
    assert.ok(says.hdr.includes('HDR10') && !says.hdr.includes('DOVI'));
    assert.ok(describe({ can: bright, limit: 1e8, facts: { is_hdr_supported: true, is_dv_supported: true } }).hdr.includes('DOVI'));
    assert.match(findRule(says.profile, 'hevc', 'VideoRangeType'), /HDR10\|/);
    const isDull = (type, codecs = '', ...size) => !codecs.includes('smpte2084') && bright(type, codecs || type, ...size);
    assert.deepEqual(describe({ can: isDull, limit: 1e8, facts: {} }).hdr, []);
    assert.equal(findRule(describeFor(bright, { facts: { is_hdr_supported: true }, without: ['hdr'] }), 'hevc', 'VideoRangeType'), 'SDR|DOVIWithSDR');
  });

  test('leaves out what did not work', () => {
    assert.deepEqual(describeFor(bright, { without: ['file'] }).DirectPlayProfiles, []);
    const [, video] = describeFor(bright, { without: ['file', 'copy'] }).TranscodingProfiles;
    assert.deepEqual([video.VideoCodec, video.AudioCodec], ['h264', 'aac']);
  });

  test('leaves subtitles to the server when it is to draw them', () => {
    assert.equal(describeFor(first).SubtitleProfiles.length, 3);
    assert.deepEqual(describeFor(first, { areWordsDrawn: true }).SubtitleProfiles, []);
  });

  test('asks for no pictures where there is no screen', () => {
    const { DirectPlayProfiles, TranscodingProfiles } = describeFor(first, { facts: { display_supported: false } });
    assert.deepEqual([...new Set([...DirectPlayProfiles, ...TranscodingProfiles].map(({ Type }) => Type))], ['Audio']);
  });

  test('keeps only the pictures in high contrast, and says nothing of it to a player that sees none', () => {
    const list = ['#EXTM3U', '#EXT-X-STREAM-INF:BANDWIDTH=9,VIDEO-RANGE=PQ,CODECS="hvc1.2.4.L150.B0"', 'deep', '#EXT-X-STREAM-INF:VIDEO-RANGE=SDR,CODECS="avc1"', 'flat', ''].join('\n');
    assert.deepEqual(keepContrast(list, { isUnseen: false }).split('\n'), list.split('\n').filter((line) => !/SDR|flat/.test(line)));
    assert.equal(keepContrast(list, { isUnseen: true }).includes('VIDEO-RANGE'), false);
    assert.match(keepContrast(list, { isUnseen: true }), /BANDWIDTH=9,CODECS="hvc1/);
    const flat = '#EXTM3U\n#EXT-X-STREAM-INF:VIDEO-RANGE=SDR\nflat';
    assert.equal(keepContrast(flat, { isUnseen: true }), flat);
  });
});

suite('offers', () => {
  const part = (Type, start, end) => ({ Type, StartTicks: start * TICKS, EndTicks: end * TICKS });
  const parts = [part('Intro', 10, 60), part('Recap', 70, 100), part('Outro', 1100, 1200)];
  const film = { end: 1200, hasNext: true };
  const watch = (actions, isEpisode = false) => watchOffers(parts, { actions, isEpisode });

  for (const actions of [{ Intro: 'ask' }, { Intro: 'ask', Recap: 'none' }]) {
    test(`offers the intro when the overlapping recap is ${actions.Recap || 'unset'}`, () => {
      const sut = watchOffers([part('Intro', 10, 60), part('Recap', 10, 30)], { actions, isEpisode: true });
      assert.equal(sut.follow(15, film).type, 'Intro');
    });
  }

  test('offers what is asked for, and not for the last moment of it', () => {
    const sut = watch({ Intro: 'ask' });
    assert.deepEqual(sut.follow(5, film), {});
    assert.deepEqual(sut.follow(10, film), { type: 'Intro', offered: 60, isLast: false });
    assert.deepEqual(sut.follow(58, film), {});
    assert.deepEqual(sut.follow(75, film), {});
  });

  test('passes over a part once, but not for those who go back into it', () => {
    const sut = watch({ Intro: 'skip' });
    sut.follow(9, film);
    assert.deepEqual(sut.follow(10.2, film), { to: 60, isLast: false });
    sut.follow(60, film);
    sut.jump(60, 20);
    assert.equal(sut.follow(20, film).to, undefined);
  });

  test('knows when the credits are the last thing worth seeing', () => {
    const alone = { end: 1200, hasNext: false };
    const find = (credits, others = [], end = 1200) => watchOffers([credits, ...others], { actions: { Outro: 'skip' } }).follow(1100, Object.assign({}, alone, { end })).isLast;
    assert.equal(find(part('Outro', 1100, 1200)), true);
    assert.equal(find(part('Outro', 1100, 1190)), true);
    assert.equal(find(part('Outro', 1100, 1189)), false);
    assert.equal(find(part('Outro', 1100, 1190), [part('Preview', 1190, 1200)]), false);
  });

  test('ends nothing with credits when nobody knows how long it is', () => {
    const [unknown, credits] = [{ end: 0, hasNext: true }, [part('Outro', 1100, 1200)]];
    assert.deepEqual(watchOffers(credits, { actions: { Outro: 'skip' } }).follow(1100, unknown), { to: 1200, isLast: false });
    assert.deepEqual(watchOffers(credits, { actions: { Outro: 'ask' } }).follow(1100, unknown), { type: 'Outro', offered: 1200, isLast: false });
  });

  test('offers the next one with the credits, and an episode without them as well', () => {
    assert.equal(watch({ Outro: 'ask' }).follow(1101, film).type, 'Next');
    assert.equal(watch({ Outro: 'ask' }).follow(1101, { end: 1200, hasNext: false }).type, 'Outro');
    assert.equal(watch({}, true).follow(1171, film).type, 'Next');
    assert.equal(watch({}, false).follow(1171, film).type, undefined);
  });
});

suite('subtitles', () => {
  test('reads what the server makes of plain ones', () => {
    const event = (Text, start, end) => ({ Text, StartPositionTicks: start * TICKS, EndPositionTicks: end * TICKS });
    const { lines } = readLines({ TrackEvents: [event('<i>One</i>\\Ntwo', 1, 2), event('{\\an8}High', 2, 3), event('', 3, 4), event('No time', 5, 5)] });
    assert.deepEqual(lines, [
      { start: 1, end: 2, isTop: false, text: 'One\ntwo' },
      { start: 2, end: 3, isTop: true, text: 'High' },
    ]);
    assert.deepEqual(findLines(lines, 2), [lines[1]]);
  });

  const write = (text, style = '') => `[Script Info]
PlayResX: 1920
PlayResY: 1080
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, OutlineColour, Bold, Italic, ScaleX, Angle, Outline, Alignment, MarginL, MarginR, MarginV
Style: Sign,Arial,60,&H0000FFFF,&H80000000,-1,0,100,${style || 0},3,8,20,30,40
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 1,0:00:01.50,0:01:02.00,Sign,,0,0,0,,${text}`;

  test('reads where a styled one stands and how it looks', () => {
    const { width, height, isBeyond, lines } = readStyled(write('{\\pos(100,200)\\an5\\i1\\fad(500,1000)}Here, there'));
    assert.deepEqual({ width, height, isBeyond }, { width: 1920, height: 1080, isBeyond: false });
    const [{ start, end, text, spot, place, size, edge, thick, fadeIn, fadeOut, parts }] = lines;
    assert.deepEqual({ start, end, text, spot, place }, { start: 1.5, end: 62, text: 'Here, there', spot: 5, place: [100, 200] });
    assert.deepEqual({ size, edge, thick, fadeIn, fadeOut }, { size: 60, edge: 'rgba(0,0,0,0.5)', thick: 3, fadeIn: 0.5, fadeOut: 1 });
    assert.deepEqual(parts, [{ text: 'Here, there', isSlanted: true, isBold: true, colour: 'rgba(255,255,0,1)' }]);
    assert.equal(findStrength(lines[0], 1.75), 0.5);
    assert.equal(findStrength(lines[0], 61.5), 0.5);
    assert.equal(findStrength(lines[0], 30), 1);
  });

  test('changes how it looks in the middle of a line', () => {
    const [{ parts, text }] = readStyled(write('Then the {\\i1\\b0}last{\\i0\\b1\\c&H0000FF&} boat{\\r}\\Nhome')).lines;
    const yellow = 'rgba(255,255,0,1)';
    assert.equal(text, 'Then the last boat\nhome');
    assert.deepEqual(parts, [
      { text: 'Then the ', isSlanted: false, isBold: true, colour: yellow },
      { text: 'last', isSlanted: true, isBold: false, colour: yellow },
      { text: ' boat', isSlanted: false, isBold: true, colour: 'rgba(255,0,0,1)' },
      { text: '\nhome', isSlanted: false, isBold: true, colour: yellow },
    ]);
  });

  test('knows what it cannot draw', () => {
    for (const text of ['{\\k20}La', '{\\kf20}La', '{\\p1}m 0 0', '{\\clip(0,0,1,1)}a', '{\\frz30}a', '{\\t(0,5,\\fs20)}a', '{\\move(1,2,3,4)}a']) {
      assert.equal(readStyled(write(text)).isBeyond, true, text);
    }
    for (const text of ['Plain', '{\\frz0}a', '{\\pos(1,2)\\blur2}a', '{\\fscx110}a']) assert.equal(readStyled(write(text)).isBeyond, false, text);
    assert.equal(readStyled(write('Plain', '15')).isBeyond, true);
  });
});

suite('server', () => {
  const TOKEN = 'not-for-others';
  const place = { address: 'http://server:8096/jellyfin/', user: 'abc', token: TOKEN };
  const connect = () => reach(place, { name: 'Living room TV "é"', id: 'one', version: '1' });

  test('has the token in a header and in no address', async (ctx) => {
    const asked = [];
    ctx.mock.method(globalThis, 'fetch', async (url, options) => asked.push({ url, options }) && new Response('{}'));
    const sut = connect();
    await sut.ask(`/Videos/1/stream?a=1&ApiKey=${TOKEN}&b=2`);
    await sut.draw('/Items/1/Images/Primary?tag=x').catch(() => {});
    assert.equal(asked[0].url, 'http://server:8096/jellyfin/Videos/1/stream?a=1&b=2');
    assert.match(asked[0].options.headers.Authorization, /^MediaBrowser Client="Everyfin%20Chromecast", Device="Living%20room%20TV%20%22%C3%A9%22", .*Token="not-for-others"$/);
    assert.equal(asked[0].options.cache, 'no-store');
    // Pictures of titles are for everybody.
    assert.deepEqual(asked[1].options.headers, {});
    assert.equal(asked.some(({ url }) => url.includes(TOKEN)), false);
    assert.equal(JSON.stringify(sut).includes(TOKEN), false);
  });

  test('takes the token out of everything that the player gets', () => {
    const list = `#EXT-X-IMAGE-STREAM-INF:URI="tiles.m3u8?MediaSourceId=1&ApiKey=${TOKEN}"\nmain.m3u8?api_key=${TOKEN}&a=1`;
    assert.equal(hideToken(list), '#EXT-X-IMAGE-STREAM-INF:URI="tiles.m3u8?MediaSourceId=1&"\nmain.m3u8?a=1');
  });

  test('lets the player in at this server and for pieces of films only', () => {
    const sut = connect();
    const sign = (url) => {
      const request = { url };
      sut.sign(request);
      return request;
    };
    const { url, headers } = sign(`http://server:8096/jellyfin/videos/1/hls1/main/0.mp4?ApiKey=${TOKEN}`);
    assert.equal(url, 'http://server:8096/jellyfin/videos/1/hls1/main/0.mp4?');
    assert.match(headers.Authorization, /Token=/);
    for (const other of ['http://server:8096.example.org/a.mp4', 'http://other/a.m3u8', 'http://server:8096/jellyfin/Users/Me', 'blob:http://server/1']) {
      assert.equal(sign(other).headers, undefined, other);
    }
  });

  test('tells a no from no answer', async (ctx) => {
    const { mock } = ctx.mock.method(globalThis, 'fetch', async () => new Response('', { status: 403 }));
    await assert.rejects(connect().ask('/a'), (problem) => problem instanceof Refused && problem.status === 403);
    mock.mockImplementation(async () => Promise.reject(new TypeError('Failed to fetch')));
    await assert.rejects(connect().ask('/a'), (problem) => problem instanceof Refused && problem.status === 0);
  });

  test('takes nothing for a server that is none', () => {
    assert.equal(isServer(place), true);
    for (const wrong of [undefined, {}, { ...place, address: 'javascript:alert(1)' }, { ...place, address: 'http://a@b' }, { ...place, token: '' }, { ...place, user: '../x' }]) {
      assert.equal(isServer(wrong), false, JSON.stringify(wrong));
    }
  });
});

suite('reports', () => {
  const STOPPED = '/Sessions/Playing/Stopped';
  const newTitle = (key, source = key) => ({ key, id: key, source: { Id: source }, play: 'p', audio: 1, subtitle: -1, isConverted: false });
  /** [answers] has what the server says to each address, one after the other. It says yes to everything else. */
  const connect = (ctx, answers = {}) => {
    ctx.mock.timers.enable({ apis: ['setTimeout', 'Date'] });
    const [asked, refused] = [[], []];
    const answer = async (path, body, method = 'POST') => {
      asked.push({ path, body, method });
      const said = (answers[path] || []).shift();
      return typeof said === 'number' ? Promise.reject(new Refused(said)) : said;
    };
    const server = { id: 'device', user: 'me', ask: (path) => answer(path, undefined, 'GET'), tell: answer };
    const sut = reportTo(server, ({ status }) => refused.push(status));
    const settle = async (seconds = 0) => {
      for (let passed = 0; passed <= seconds; passed++) {
        if (passed) ctx.mock.timers.tick(1000);
        await new Promise((done) => setImmediate(done));
      }
    };
    return { sut, refused, settle, asked, paths: () => asked.map(({ path }) => path) };
  };
  const playing = { at: 5, isPaused: false };

  test('tells the server again where a title stopped, before anything of the next one', async (ctx) => {
    const { sut, asked, paths, refused, settle } = connect(ctx, { [STOPPED]: [503, 0] });
    let isKnown = false;
    sut.tell(newTitle('a'), playing);
    sut.stop(newTitle('a'), { at: 60 }).then(() => (isKnown = true));
    sut.tell(newTitle('b'), playing);
    await settle(5);
    assert.deepEqual([paths(), isKnown], [['/Sessions/Playing', STOPPED, STOPPED], false]);
    await settle(1);
    assert.deepEqual([paths().slice(3), isKnown, refused], [[STOPPED, '/Sessions/Playing'], true, []]);
    assert.deepEqual(asked.filter(({ path }) => path === STOPPED).map(({ body }) => body.PositionTicks), [6e8, 6e8, 6e8]);
  });

  test('goes on with the next one when the server does not listen, or says no', async (ctx) => {
    for (const [answers, tries] of [[[500, 500, 500, 500], 3], [[401], 1]]) {
      const { sut, paths, refused, settle } = connect(ctx, { [STOPPED]: answers });
      sut.tell(newTitle('a'), playing);
      sut.stop(newTitle('a'), { at: 60 });
      sut.tell(newTitle('b'), playing);
      await settle(6);
      assert.deepEqual([paths().filter((path) => path === STOPPED).length, paths().pop(), refused.length], [tries, '/Sessions/Playing', 1]);
      ctx.mock.timers.reset();
    }
  });

  const MARKS = '/Items/short?userId=me';
  const isMarked = async (ctx, title, { isOver = true, marks = { Played: false, PlaybackPositionTicks: 3e9 } } = {}) => {
    const { sut, asked, settle } = connect(ctx, { [MARKS]: [{ UserData: marks }] });
    sut.tell(title, playing);
    sut.stop(title, { at: 60, isOver });
    await settle();
    ctx.mock.timers.reset();
    return asked.some(({ path, method }) => path === '/UserPlayedItems/short?userId=me' && method === 'POST');
  };

  test('leaves no place in the version that is over', async (ctx) => {
    assert.equal(await isMarked(ctx, newTitle('film', 'short')), true);
    assert.equal(await isMarked(ctx, newTitle('film', 'short'), { marks: { Played: true, PlaybackPositionTicks: 3e9 } }), true);
  });

  test('marks no version that was left halfway, that is the title itself, or that the server has marked', async (ctx) => {
    assert.equal(await isMarked(ctx, newTitle('film', 'short'), { isOver: false }), false);
    assert.equal(await isMarked(ctx, newTitle('short')), false);
    assert.equal(await isMarked(ctx, newTitle('film', 'short'), { marks: { Played: true, PlaybackPositionTicks: 0 } }), false);
  });
});

suite('title', () => {
  const stream = (Type, Index, Language, more) => ({ Type, Index, Language, DisplayTitle: Language, Codec: 'aac', ...more });
  const streams = [stream('Video', 0), stream('Audio', 1, 'eng'), stream('Audio', 2, 'ger'), stream('Subtitle', 3, 'eng'), stream('Subtitle', 4, 'ger')];
  const item = { Id: 'b', Name: 'Two', Type: 'Episode', MediaType: 'Video', MediaSources: [{ Id: 'b1', MediaStreams: streams }] };
  const newServer = (source = {}) => {
    const asked = [];
    return {
      asked,
      user: 'me',
      link: (path) => `http://server${path}`,
      async ask(path, { body } = {}) {
        asked.push({ path, body });
        if (path.startsWith('/Items/b?')) return item;
        if (path.startsWith('/MediaSegments')) throw new Refused(404);
        return { PlaySessionId: 'p', MediaSources: [{ ...item.MediaSources[0], TranscodingUrl: '/videos/b/master.m3u8', RunTimeTicks: 6e8, ...source }] };
      },
    };
  };
  const device = { can: first };

  test('names the version along with the tracks, and says how it plays', async () => {
    const server = newServer();
    const opened = await openTitle(server, 'b', { from: 12.5, tracks: { subtitle: 3 }, limit: 5e6, device });
    const { body } = server.asked.find(({ path }) => /PlaybackInfo/.test(path));
    assert.deepEqual([body.MediaSourceId, body.SubtitleStreamIndex, body.StartTimeTicks, body.MaxStreamingBitrate], ['b1', 3, 125000000, 5e6]);
    assert.deepEqual([opened.isConverted, opened.type, opened.end, opened.url], [true, 'application/x-mpegurl', 60, 'http://server/videos/b/master.m3u8']);
  });

  test('knows the parts of the version that is on, and not those of another', async () => {
    const server = newServer();
    const { ask } = server;
    const credits = (start) => [{ Type: 'Outro', StartTicks: start * TICKS, EndTicks: (start + 60) * TICKS }];
    const parts = { b1: credits(100), b2: credits(200) };
    server.ask = async (path, more) => (path.startsWith('/MediaSegments/') ? { Items: parts[path.split('/').pop()] } : ask(path, more));
    const own = await openTitle(server, 'b', { limit: 1, device });
    const other = await openTitle(server, 'b', { tracks: { source: 'b2' }, limit: 1, device });
    assert.deepEqual([own.segments, other.segments], [parts.b1, parts.b2]);
  });

  test('has the server draw the words that failed here, and draws them itself where it may not', async () => {
    const without = [markWords(3)];
    const isDrawn = ({ body }) => !body.DeviceProfile.SubtitleProfiles.length;
    const wishesOf = ({ asked }) => asked.filter(({ path }) => /PlaybackInfo/.test(path));
    const [server, other, strict] = [newServer(), newServer(), newServer()];
    const { ask } = strict;
    strict.ask = (path, more) => (more && isDrawn(more) ? Promise.reject(new Refused(403)) : ask(path, more));
    await openTitle(server, 'b', { tracks: { subtitle: 3 }, without, limit: 1, device });
    assert.deepEqual(wishesOf(server).map(isDrawn), [true]);
    await openTitle(other, 'b', { tracks: { subtitle: 4 }, without, limit: 1, device });
    assert.deepEqual(wishesOf(other).map(isDrawn), [false]);
    const opened = await openTitle(strict, 'b', { tracks: { subtitle: 3 }, without, limit: 1, device });
    assert.equal(opened.subtitle, 3);
  });

  test('takes the languages of the title before', async () => {
    const server = newServer();
    const like = rememberTracks({ source: item.MediaSources[0], audio: 2, subtitle: 4 });
    await openTitle(server, 'b', { like, limit: 1, device });
    const { body } = server.asked.find(({ path }) => /PlaybackInfo/.test(path));
    assert.deepEqual([body.AudioStreamIndex, body.SubtitleStreamIndex], [2, 4]);
    assert.equal(rememberTracks({ source: item.MediaSources[0], audio: 1, subtitle: -1 }).subtitle, 'off');
  });

  test('tries a file, then without high contrast, then all made anew, and then gives up', () => {
    const bright = { MediaStreams: [{ Type: 'Video', VideoRange: 'HDR' }] };
    assert.deepEqual(findNextTry({ isConverted: false, without: [], source: bright }), ['file']);
    assert.deepEqual(findNextTry({ isConverted: true, without: ['file'], source: bright }), ['file', 'hdr']);
    assert.deepEqual(findNextTry({ isConverted: true, without: ['file', 'hdr'], source: bright }), ['file', 'hdr', 'copy']);
    assert.equal(findNextTry({ isConverted: true, without: ['file', 'hdr', 'copy'], source: bright }), null);
    assert.equal(findNextTry({ isConverted: true, without: ['file'], source: { MediaStreams: [] }, isSong: true }), null);
  });
});

suite('words', () => {
  const known = [...read('words.js').matchAll(/^ {4}(\w+): /gm)].map(([, key]) => key);

  test('has every sentence that is shown, and none that is not', () => {
    const rest = scripts.filter((name) => name !== 'words.js').map(read).join('\n');
    const used = known.filter((key) => new RegExp(`'${key.replace(/_how$/, '')}'`).test(rest) || /^skip_/.test(key));
    assert.deepEqual(known.filter((key) => !used.includes(key)), []);
    for (const [, key] of rest.matchAll(/\bt\('(\w+)'/g)) assert.ok(known.includes(key), key);
    for (const kind of ['intro', 'recap', 'commercial', 'preview', 'outro']) assert.ok(known.includes(`skip_${kind}`));
  });

  test('fills in the facts, and stays with English for a language that is not there', () => {
    speak('xx-YY');
    assert.equal(t('ready', { device: 'Kitchen' }), 'Kitchen is ready');
  });
});

test('answers to every word of the app and to no other', () => {
  const { app } = JSON.parse(readFileSync(new URL('cast_page_words.json', import.meta.url), 'utf8'));
  const [, answers] = /const answers = \{\n(.*?)\n\};/s.exec(read('main.js'));
  // Those of Google are in capitals.
  const ours = Object.keys(app).filter((name) => name !== name.toUpperCase());
  assert.deepEqual([...answers.matchAll(/^ {2}(\w+)\(/gm)].map(([, name]) => name).sort(), ours.sort());
});

suite('what comes along with the page', () => {
  const policy = (path) => findHeaders(path).get('Content-Security-Policy');

  test('lets in only the folder, the script of Google and the servers', () => {
    const rules = new Map(policy('/cast/').split(';').map((rule) => rule.trim().split(' ')).map(([name, ...values]) => [name, values]));
    assert.deepEqual(rules.get('default-src'), ["'none'"]);
    assert.deepEqual(rules.get('script-src'), ["'self'", 'https://www.gstatic.com/cast/sdk/libs/', 'https://ajax.googleapis.com/ajax/libs/shaka-player/']);
    assert.deepEqual(rules.get('connect-src'), ['http:', 'https:', 'ws://localhost:8008']);
    assert.equal(/unsafe|\*/.test(policy('/cast/')), false);
    ['base-uri', 'form-action', 'frame-ancestors'].forEach((name) => assert.deepEqual(rules.get(name), ["'none'"]));
    assert.equal(findHeaders('/cast/').get('Referrer-Policy'), 'no-referrer');
  });

  test('changes nothing for the other pages', () => {
    assert.match(policy('/'), /^default-src 'none'/);
    assert.equal(/gstatic|googleapis|connect-src (?!'self';)/.test(policy('/') + policy('/privacy') + policy('/in')), false);
  });

  test('keeps nothing and writes nothing down', () => {
    for (const name of scripts) assert.equal(/localStorage|sessionStorage|indexedDB|cookie|console\.|sendBeacon/.test(read(name)), false, name);
  });

  test('has everything in its folder that it names', () => {
    const page = read('index.html');
    const styles = [...read('page.css').matchAll(/url\(([^)]+)\)/g)].map(([, name]) => name.replace(/['"]/g, ''));
    const named = [...page.matchAll(/(?:href|src)="(?!https:)([^"]+)"/g)].map(([, name]) => name);
    assert.ok(named.length > scripts.length);
    styles.concat(named).forEach((name) => read(name));
    scripts.forEach((name) => assert.ok(named.includes(name), `${name} is not fetched ahead`));
    assert.deepEqual([...page.matchAll(/https:\/\/[^"]+/g)].map(String), ['https://www.gstatic.com/cast/sdk/libs/caf_receiver/v3/cast_receiver_framework.js']);
  });
});
