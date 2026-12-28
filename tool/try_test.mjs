// The Jellyfin that is only pretended, which answers whoever tries the app on the site. Run by tool/test_site.sh; the app itself
// goes through it in a browser with tool/test_try.sh.
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { afterEach, suite, test } from 'node:test';
import { readQuestion, Server } from '../site/try/server/answers.js';
import { Guide } from '../site/try/server/guide.js';
import { mix, shareFrame } from '../site/try/server/frame.js';
import { rank } from '../site/try/server/library.js';
import { pretend } from '../site/try/server/page.js';
import { moveTimes, PIECE, readClocks } from '../site/try/server/stream.js';
import { headersFor, readRules } from './try_page/site.mjs';

const root = new URL('../', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');
const recorded = JSON.parse(read('site/try/library.json'));
const [SECOND, HOUR, DAY] = [1000, 3_600_000, 86_400_000];
const TICKS = 10_000;
const NOON = new Date(2026, 5, 10, 12).getTime();
const buffer = (path) => new Uint8Array(readFileSync(new URL(`site/try/${path}`, root))).buffer;
/** With the clock of the test, which can go on. */
function start(now = NOON, options = {}) {
  const clock = { now };
  const readFile = async (path) => new Response(buffer(path));
  const server = new Server(structuredClone(recorded), { readFile, placeOf: (path) => `/try/${path}`, now: () => clock.now, ...options });
  const ask = async (route, { person = 'Alex', body } = {}) => {
    const [method, address] = route.split(' ');
    const { pathname, search } = new URL(address, 'http://server');
    return server.answer({ method, path: decodeURI(pathname), search, headers: new Headers({ Authorization: `MediaBrowser Token="try-${person.toLowerCase()}"` }), body });
  };
  const list = async (address, options) => {
    const { status, json } = await ask(`GET ${address}`, options);
    assert.equal(status, 200, address);
    return Array.isArray(json) ? json : json.Items;
  };
  const names = async (address, options) => (await list(address, options)).map(({ Name }) => Name);
  const find = (name) => recorded.items.find(({ Name }) => Name === name) ?? recorded.channels.find(({ Name }) => Name === name);
  const dataOf = async (name, options) => (await ask(`GET /Items/${find(name).Id}`, options)).json.UserData;
  return { clock, server, ask, list, names, find, dataOf };
}
const viewOf = (name) => recorded.views.find(({ Name }) => Name === name).Id;

suite('What was recorded', () => {
  test('says nothing of the PC it was made on, or of anybody else', () => {
    const text = JSON.stringify(recorded);
    for (const trace of [/https?:/i, /\/home\//, /\/media\//, /\b\d+\.\d+\.\d+\.\d+\b/, /"Path"/, /localhost/i, /@/]) assert.doesNotMatch(text, trace);
  });

  test('names only pictures and films that are there', () => {
    const pictures = new Set(readdirSync(new URL('site/try/pictures', root)));
    const named = new Set();
    JSON.stringify(recorded, (key, value) => {
      if (key === 'Picture') value = { it: value };
      if (key === 'Picture' || key === 'Pictures') for (const [name, ...widths] of Object.values(value)) for (const width of widths) named.add(`${name}-${width}.webp`);
      return value;
    });
    assert.deepEqual([...named].filter((name) => !pictures.has(name)), []);
    assert.deepEqual([...pictures].filter((name) => !named.has(name)), []);
    const films = recorded.items.filter(({ Plays }) => Plays);
    assert.deepEqual(films.filter(({ Plays }) => !existsSync(new URL(`site/try/play/${Plays}/main.m3u8`, root))), []);
    assert.deepEqual(readdirSync(new URL('site/try/play', root)).sort(), films.map(({ Plays }) => Plays).sort());
  });

  test('is as long as it says', () => {
    for (const { Name, Plays, RunTimeTicks } of recorded.items.filter(({ Plays }) => Plays)) {
      const length = [...read(`site/try/play/${Plays}/main.m3u8`).matchAll(/#EXTINF:([\d.]+)/g)].reduce((sum, [, seconds]) => sum + Number(seconds), 0);
      assert.ok(Math.abs(length - RunTimeTicks / TICKS / SECOND) < 1, `${Name}: ${length} s, and it says ${RunTimeTicks / TICKS / SECOND} s`);
    }
  });

  test('has pieces of one length wherever a channel puts them one after the other', () => {
    for (const { Name, Plays } of recorded.items.filter(({ Plays, MediaType }) => Plays && MediaType === 'Video')) {
      const lengths = [...read(`site/try/play/${Plays}/main.m3u8`).matchAll(/#EXTINF:([\d.]+)/g)].map(([, seconds]) => Number(seconds) * SECOND);
      assert.ok(lengths.slice(0, -1).every((length) => Math.abs(length - PIECE) < 100), `${Name}: ${lengths}`);
    }
  });
});

suite('The guide', () => {
  const zone = process.env.TZ;
  afterEach(() => (zone === undefined ? delete process.env.TZ : (process.env.TZ = zone)));

  for (const [place, ...days] of [
    ['Europe/Berlin', '2026-03-29', '2026-10-25'],
    ['America/New_York', '2026-03-08', '2026-11-01'],
    ['Asia/Kathmandu', '2026-12-31'],
    ['Pacific/Auckland', '2027-01-01', '2026-04-05'],
  ]) {
    test(`has one programme after the other around the clock in ${place}`, () => {
      process.env.TZ = place;
      const guide = new Guide(recorded);
      for (const day of days) {
        const from = new Date(`${day}T00:00`).getTime() - DAY;
        for (const { Id, Name } of recorded.channels) {
          const listed = guide.list([Id], from, from + 3 * DAY);
          assert.ok(listed[0].start <= from && listed.at(-1).end >= from + 3 * DAY, `${Name} has all of ${day}`);
          for (const [at, { start }] of listed.entries()) assert.ok(at === 0 || start === listed[at - 1].end, `${Name} on ${new Date(start)}`);
          for (const programme of listed) assert.deepEqual(guide.find(programme.id), programme);
        }
        const evening = new Date(`${day}T18:00`).getTime();
        for (const { Id, Line, Name } of recorded.channels) assert.equal(guide.onNow(Id, evening).name, Line[0], `${Name} begins its day at six`);
      }
    });
  }

  test('knows nothing of what is no programme', () => {
    const guide = new Guide(recorded);
    for (const id of ['', recorded.items[0].Id, 'ec0dff0050b10000000000000000000', `ec0dff0050b100`.padEnd(32, '0')]) assert.equal(guide.find(id), null);
  });

  test('says of each channel what is on there now, and what is on later', async () => {
    const { list, find, clock } = start();
    const channels = await list('/LiveTv/Channels?addCurrentProgram=true');
    assert.equal(channels.length, recorded.channels.length);
    for (const { CurrentProgram: on } of channels) assert.ok(Date.parse(on.StartDate) <= clock.now && Date.parse(on.EndDate) > clock.now);
    const { Id } = find('Harbour One');
    const later = await list(`/LiveTv/Programs?channelIds=${Id}&minStartDate=${new Date(clock.now).toISOString()}&maxStartDate=${new Date(clock.now + DAY).toISOString()}&sortBy=StartDate`);
    assert.ok(later.length > 5);
    assert.ok(later.every(({ ChannelId, StartDate }) => ChannelId === Id && Date.parse(StartDate) >= clock.now && Date.parse(StartDate) <= clock.now + DAY));
  });

  test('answers for all channels and a whole day before anybody waits', async () => {
    const { list, clock } = start();
    const address = `/LiveTv/Programs?minEndDate=${new Date(clock.now).toISOString()}&maxStartDate=${new Date(clock.now + DAY).toISOString()}`;
    await list(address);
    const begun = performance.now();
    const all = await list(address);
    const took = performance.now() - begun;
    assert.ok(all.length > 300 && took < SECOND, `${all.length} programmes in ${took} ms`);
  });
});

suite('Lists', () => {
  test('are in the order that somebody wants, and come in pages', async () => {
    const { names, ask } = start();
    const films = `/Items?parentId=${viewOf('Films')}&recursive=true&includeItemTypes=Movie`;
    const all = await names(`${films}&sortBy=SortName`);
    assert.equal(all.length, 14);
    // Without "The", as on a real server.
    assert.deepEqual(all.slice(3, 6), ['Cosmos Laundromat', 'The Daily Dweebs', 'Elephants Dream']);
    assert.deepEqual(await names(`${films}&sortBy=SortName&sortOrder=Descending`), all.toReversed());
    assert.deepEqual(await names(`${films}&sortBy=SortName&startIndex=4&limit=3`), all.slice(4, 7));
    assert.equal((await ask(`GET ${films}&startIndex=4&limit=3`)).json.TotalRecordCount, 14);
    assert.equal((await names(`${films}&sortBy=ProductionYear`))[0], 'Elephants Dream');
  });

  test('can be made smaller by what somebody has seen, loves, or by a genre', async () => {
    const { names } = start();
    const films = `/Items?recursive=true&includeItemTypes=Movie&sortBy=SortName`;
    assert.deepEqual(await names(`${films}&isPlayed=true`), ['Big Buck Bunny', 'Charge']);
    assert.deepEqual(await names(`${films}&filters=IsFavorite`), ['Big Buck Bunny', 'Spring']);
    assert.deepEqual(await names(`${films}&filters=IsFavorite`, { person: 'Kim' }), ['Coffee Run', 'Spring']);
    assert.deepEqual(await names(`${films}&genres=Horror`), ['Sprite Fright']);
    assert.deepEqual(await names(`${films}&genres=Horror%7CWestern&years=1999`), []);
    assert.deepEqual(await names(`${films}&hasSubtitles=true`), []);
  });

  test('finds what is meant, the likely thing first', async () => {
    const { names } = start();
    assert.deepEqual(['Llama Drama', 'Gran Dillama', 'Drama'].map((name) => rank(name, 'lla')), [0, 2, 3]);
    assert.equal(rank('Frédéric Chopin', 'frederic'), 0);
    assert.deepEqual(await names('/Items?recursive=true&searchTerm=chopin&includeItemTypes=MusicArtist'), ['Frédéric Chopin']);
    assert.deepEqual(await names('/Items?recursive=true&searchTerm=zzzz'), []);
    assert.ok((await names('/Items?recursive=true&searchTerm=harbour&includeItemTypes=LiveTvChannel')).includes('Harbour One'));
    assert.ok((await names('/Items?recursive=true&searchTerm=harbour%20l&includeItemTypes=LiveTvProgram')).every((name) => name === 'Harbour Lights'));
  });

  test('finds words that a browser would write for yes and no', async () => {
    const { ask, names } = start();
    for (const word of ['true', 'false']) {
      assert.deepEqual(await names(`/Items?recursive=true&searchTerm=${word}`), []);
      await ask(`POST /Collections?name=${word}`);
      assert.deepEqual(await names(`/Items?recursive=true&searchTerm=${word}`), [word]);
      assert.deepEqual(await names(`/Items?recursive=true&includeItemTypes=BoxSet&nameStartsWith=${word}`), [word]);
    }
  });

  test('that people make grow, change their order and go again', async () => {
    const { ask, names, list, find } = start();
    const { Id } = (await ask('POST /Playlists', { body: { Name: 'Mine', Ids: [find('Sintel').Id, find('Caminandes').Id], MediaType: 'Video' } })).json;
    // A series goes in as its episodes.
    assert.deepEqual(await names(`/Playlists/${Id}/Items`), ['Sintel', 'Llama Drama', 'Gran Dillama', 'Llamigos']);
    await ask(`POST /Playlists/${Id}/Items/${find('Llamigos').Id}/Move/0`);
    assert.deepEqual(await names(`/Playlists/${Id}/Items`), ['Llamigos', 'Sintel', 'Llama Drama', 'Gran Dillama']);
    const [{ PlaylistItemId }] = await list(`/Playlists/${Id}/Items`);
    await ask(`DELETE /Playlists/${Id}/Items?entryIds=${PlaylistItemId}`);
    assert.equal((await names(`/Playlists/${Id}/Items`)).length, 3);
    assert.equal((await ask(`DELETE /Items/${Id}`)).status, 204);
    assert.equal((await ask(`GET /Items/${Id}`)).status, 404);
    assert.equal((await ask(`DELETE /Items/${find('Sintel').Id}`)).status, 403, 'nobody takes a film away');
  });
});

suite('What somebody watches', () => {
  test('is there to go on with, for them alone', async () => {
    const { ask, names, find, dataOf } = start();
    const { Id, RunTimeTicks } = find('Hero');
    await ask('POST /Sessions/Playing/Progress', { body: { ItemId: Id, PositionTicks: RunTimeTicks * 0.75 } });
    assert.equal((await names('/UserItems/Resume?mediaTypes=Video'))[0], 'Hero');
    assert.equal((await dataOf('Hero')).PlayedPercentage, 75);
    assert.equal((await dataOf('Hero', { person: 'Sam' })).PlaybackPositionTicks, 0);
  });

  test('has begun where the app would go on with it', async () => {
    const { list } = start();
    const least = Number(/minimumResumePosition = Duration\(seconds: (\d+)\)/.exec(read('packages/core/lib/src/constants.dart'))[1]);
    for (const person of ['Alex', 'Sam', 'Robin', 'Kim']) {
      const begun = await list('/UserItems/Resume?mediaTypes=Video', { person });
      assert.ok(begun.length > 1 && begun.every(({ UserData }) => UserData.PlaybackPositionTicks / TICKS / SECOND >= least), person);
    }
  });

  test('is watched near its end, and begun only after a while', async () => {
    const { ask, find, dataOf } = start();
    const { Id, RunTimeTicks } = find('Hero');
    const stopAt = (share) => ask('POST /Sessions/Playing/Stopped', { body: { ItemId: Id, PositionTicks: RunTimeTicks * share } });
    await stopAt(0.5);
    assert.deepEqual(((data) => [data.PlaybackPositionTicks, data.Played])(await dataOf('Hero')), [0, false]);
    await stopAt(0.95);
    assert.deepEqual(((data) => [data.PlaybackPositionTicks, data.Played])(await dataOf('Hero')), [0, true]);
  });

  test('leads from one episode to the next', async () => {
    const { ask, names, find, dataOf } = start();
    assert.deepEqual(await names('/Shows/NextUp'), ['Gran Dillama']);
    await ask(`POST /UserPlayedItems/${find('Gran Dillama').Id}`);
    assert.deepEqual(await names('/Shows/NextUp'), ['Llamigos']);
    await ask(`POST /UserPlayedItems/${find('Caminandes').Id}`);
    assert.deepEqual(await names('/Shows/NextUp'), []);
    assert.deepEqual(((data) => [data.Played, data.UnplayedItemCount])(await dataOf('Caminandes')), [true, 0]);
    await ask(`DELETE /UserPlayedItems/${find('Llama Drama').Id}`);
    assert.equal((await dataOf('Caminandes')).Played, false);
  });

  test('is told to all pages of the same person', async () => {
    const { server, ask, find } = start();
    const [heard, other] = [[], []];
    const hangUp = server.connect(server.people[0], (news) => heard.push(news));
    server.connect(server.people[1], (news) => other.push(news));
    await ask(`POST /UserFavoriteItems/${find('Hero').Id}`);
    assert.deepEqual([heard.length, heard[0].MessageType, heard[0].Data.UserDataList[0].IsFavorite, other.length], [1, 'UserDataChanged', true, 0]);
    hangUp();
    await ask(`DELETE /UserFavoriteItems/${find('Hero').Id}`);
    assert.equal(heard.length, 1);
  });
});

suite('Recordings', () => {
  test('begin with some that are there, one that is planned, and a rule', async () => {
    const { names, list } = start();
    assert.deepEqual((await names('/LiveTv/Recordings')).sort(), ['Great Bridges', 'Summer Concert', 'The Quiet Forest']);
    const timers = await names('/LiveTv/Timers');
    assert.equal(timers.filter((name) => name === 'Harbour Lights').length, 1);
    assert.ok(timers.filter((name) => name === 'Night Ferry').length > 3);
    assert.equal((await list('/LiveTv/SeriesTimers')).length, 1);
  });

  test('come of a programme that somebody wants, and grow while it is on', async () => {
    const { ask, list, clock } = start();
    const [next] = (await list(`/LiveTv/Programs?minStartDate=${new Date(clock.now + SECOND).toISOString()}&sortBy=StartDate`)).filter(({ TimerId }) => !TimerId);
    await ask('POST /LiveTv/Timers', { body: (await ask(`GET /LiveTv/Timers/Defaults?programId=${next.Id}`)).json });
    const timer = async () => (await ask(`GET /LiveTv/Programs/${next.Id}`)).json;
    assert.equal((await timer()).Status, 'New');
    clock.now = Date.parse(next.StartDate) + 60 * SECOND;
    assert.equal((await timer()).Status, 'InProgress');
    const [running] = await list('/LiveTv/Recordings?isInProgress=true');
    assert.equal(running.Name, next.Name);

    const { MediaSources: [source] } = (await ask(`POST /Items/${running.Id}/PlaybackInfo`, { body: {} })).json;
    assert.equal(source.RunTimeTicks, undefined);
    const count = async () => (await ask(`GET ${source.TranscodingUrl}`)).text.match(/#EXTINF/g).length;
    const before = await count();
    clock.now += 30 * SECOND;
    assert.equal((await count()) - before, 10);
    assert.doesNotMatch((await ask(`GET ${source.TranscodingUrl}`)).text, /ENDLIST/);
    clock.now = Date.parse(next.EndDate) + SECOND;
    assert.match((await ask(`GET ${source.TranscodingUrl}`)).text, /ENDLIST/);
    assert.equal((await ask(`GET /Items/${running.Id}`)).json.Status, 'Completed');

    await ask(`DELETE /Items/${running.Id}`);
    assert.equal((await ask(`GET /Items/${running.Id}`)).status, 404);
  });

  test('of a series can be left out one by one, or ended', async () => {
    const { ask, list } = start();
    const ofRule = async () => (await list('/LiveTv/Timers')).filter(({ SeriesTimerId }) => SeriesTimerId);
    const all = await ofRule();
    await ask(`DELETE /LiveTv/Timers/${all[0].Id}`);
    assert.deepEqual((await ofRule()).map(({ Id }) => Id), all.slice(1).map(({ Id }) => Id));
    const [rule] = await list('/LiveTv/SeriesTimers');
    await ask(`POST /LiveTv/SeriesTimers/${rule.Id}`, { body: { ...rule, RecordNewOnly: true } });
    assert.ok((await ofRule()).length < all.length - 1);
    await ask(`DELETE /LiveTv/SeriesTimers/${rule.Id}`);
    assert.deepEqual(await ofRule(), []);
  });

  test('of a series can be only those at its usual time', async () => {
    const { ask, list } = start();
    const timers = async () => (await list('/LiveTv/Timers')).filter(({ SeriesTimerId }) => SeriesTimerId);
    const [all, [rule]] = [await timers(), await list('/LiveTv/SeriesTimers')];
    await ask(`POST /LiveTv/SeriesTimers/${rule.Id}`, { body: { ...rule, RecordAnyTime: false } });
    const usual = all.filter(({ StartDate }) => StartDate.slice(11) === rule.StartDate.slice(11));
    assert.ok(usual.length > 5 && usual.length < all.length, `${usual.length} of ${all.length}`);
    assert.deepEqual((await timers()).map(({ Id }) => Id), usual.map(({ Id }) => Id));
  });

  /** Has what is on now recorded for five minutes. */
  async function record() {
    const it = start();
    const [programme] = (await it.list('/LiveTv/Programs?isAiring=true')).filter(({ EndDate }) => Date.parse(EndDate) > it.clock.now + HOUR / 4);
    await it.ask('POST /LiveTv/Timers', { body: { ProgramId: programme.Id } });
    it.clock.now += 300 * SECOND;
    const [running] = await it.list('/LiveTv/Recordings?isInProgress=true');
    return { ...it, programme, running };
  }

  test('stay as far as they came when somebody stops them', async () => {
    const { ask, list, clock, programme, running } = await record();
    const { MediaSources: [source] } = (await ask(`POST /Items/${running.Id}/PlaybackInfo`, { body: {} })).json;
    await ask(`DELETE /LiveTv/Timers/${running.TimerId}`);
    assert.deepEqual(await list('/LiveTv/Recordings?isInProgress=true'), []);
    assert.equal((await ask(`GET /LiveTv/Programs/${programme.Id}`)).json.TimerId, undefined);
    clock.now += HOUR;
    const [kept] = (await list('/LiveTv/Recordings')).filter(({ Id }) => Id === running.Id);
    assert.deepEqual([kept.Status, kept.RunTimeTicks, kept.CanDelete], ['Completed', 300 * SECOND * TICKS, true]);
    // Also for whoever is watching it.
    const { text } = await ask(`GET ${source.TranscodingUrl}`);
    assert.deepEqual([text.match(/#EXTINF/g).length, /ENDLIST/.test(text)], [100, true]);
    await ask(`DELETE /Items/${running.Id}`);
    assert.equal((await ask(`GET /Items/${running.Id}`)).status, 404);
  });

  test('go on in the same one when somebody wants them again', async () => {
    const { ask, list, clock, programme, running } = await record();
    await ask(`DELETE /LiveTv/Timers/${running.TimerId}`);
    await ask('POST /LiveTv/Timers', { body: { ProgramId: programme.Id } });
    clock.now += 60 * SECOND;
    const found = (await list('/LiveTv/Recordings')).filter(({ Name }) => Name === programme.Name);
    assert.deepEqual(found.map(({ Id, Status }) => [Id, Status]), [[running.Id, 'InProgress']]);
  });

  test('of a series stay when nothing more of it is wanted, or less', async () => {
    for (const change of [(rule) => ({ ...rule, RecordNewOnly: true }), () => null]) {
      const { ask, list, names, clock } = start();
      const [rule] = await list('/LiveTv/SeriesTimers');
      clock.now += 4 * DAY;
      const made = async () => (await list('/LiveTv/Recordings')).filter(({ Name }) => Name === rule.Name).map(({ Id }) => Id);
      const before = await made();
      assert.ok(before.length > 2, `${before.length} recordings`);
      const body = change(rule);
      await ask(`${body ? 'POST' : 'DELETE'} /LiveTv/SeriesTimers/${rule.Id}`, { body });
      assert.deepEqual(await made(), before);
      await ask(`DELETE /Items/${before[0]}`);
      assert.deepEqual(await made(), before.slice(1));
      if (!body) assert.ok(!(await names('/LiveTv/Timers')).includes(rule.Name));
    }
  });

  test('begin earlier and end later when somebody says so', async () => {
    const { ask, list, clock } = start();
    const [planned] = (await list('/LiveTv/Timers')).filter(({ Name }) => Name === 'Harbour Lights');
    await ask(`POST /LiveTv/Timers/${planned.Id}`, { body: { ...planned, PrePaddingSeconds: 300, PostPaddingSeconds: 600 } });
    const read = async () => (await ask(`GET /LiveTv/Timers/${planned.Id}`)).json;
    const { PrePaddingSeconds, PostPaddingSeconds, StartDate } = await read();
    assert.deepEqual([PrePaddingSeconds, PostPaddingSeconds, StartDate], [300, 600, planned.StartDate]);
    clock.now = Date.parse(planned.StartDate) - 200 * SECOND;
    assert.equal((await read()).Status, 'InProgress');
    clock.now = Date.parse(planned.EndDate) + 500 * SECOND;
    const running = (await list('/LiveTv/Recordings?isInProgress=true')).find(({ Name }) => Name === 'Harbour Lights');
    clock.now += 200 * SECOND;
    const { RunTimeTicks, Status } = (await ask(`GET /Items/${running.Id}`)).json;
    assert.deepEqual([RunTimeTicks, Status], [(Date.parse(planned.EndDate) - Date.parse(planned.StartDate) + 900 * SECOND) * TICKS, 'Completed']);
    assert.equal((await ask('POST /LiveTv/Timers/ec1dffffffffff000000000000000000', { body: {} })).status, 404);
  });

  test('of a series do so by its rule, but what is there stays as long as it is', async () => {
    const { ask, list, clock } = start();
    const [rule] = await list('/LiveTv/SeriesTimers');
    const ofRule = async (address) => (await list(address)).filter(({ Name }) => Name === rule.Name);
    clock.now += 3 * DAY;
    const [made] = (await ofRule('/LiveTv/Recordings')).filter(({ Status }) => Status === 'Completed');
    await ask(`POST /LiveTv/SeriesTimers/${rule.Id}`, { body: { ...rule, PostPaddingSeconds: 120 } });
    const [next, after] = await ofRule('/LiveTv/Timers?isScheduled=true');
    assert.equal(next.PostPaddingSeconds, 120);
    assert.equal((await ask(`GET /Items/${made.Id}`)).json.RunTimeTicks, made.RunTimeTicks);
    await ask(`POST /LiveTv/Timers/${next.Id}`, { body: { ...next, PostPaddingSeconds: 0 } });
    const now = Object.fromEntries((await ofRule('/LiveTv/Timers')).map((one) => [one.Id, one.PostPaddingSeconds]));
    assert.deepEqual([now[next.Id], now[after.Id]], [0, 120]);
  });
});

suite('What plays', () => {
  test('is a list of files beside the page for a film', async () => {
    const { ask, find } = start();
    const { MediaSources: [source] } = (await ask(`POST /Items/${find('Spring').Id}/PlaybackInfo`, { body: {} })).json;
    assert.match(source.TranscodingUrl, /^\/try\/play\/spring\/main\.m3u8\?/);
    assert.deepEqual([source.SupportsDirectPlay, source.SupportsDirectStream, source.SupportsTranscoding], [false, false, true]);
  });

  test('goes on for a channel when its film begins again', async () => {
    const { ask, find, clock } = start();
    const { MediaSources: [source] } = (await ask(`POST /Items/${find('Harbour One').Id}/PlaybackInfo`, { body: {} })).json;
    clock.now += 10 * 60 * SECOND;
    const { text } = await ask(`GET ${source.TranscodingUrl}`);
    const pieces = text.match(/^hls\/.*\.mp4$/gm);
    assert.ok(pieces.length > 200);
    const base = source.TranscodingUrl.replace(/\/[^/]*$/, '');
    const clocks = readClocks((await ask(`GET ${base}/${pieces[0].replace(/\d+\.mp4$/, 'begin.mp4')}`)).bytes);
    assert.equal(clocks.size, 2, 'a picture and a sound');
    // Where a piece begins, by the clock of its first track.
    const beginOf = (bytes) => {
      const text = Buffer.from(bytes);
      const at = text.indexOf('tfdt') + 4;
      return Number(text[at] ? text.readBigUInt64BE(at + 4) : text.readUInt32BE(at + 4)) / [...clocks.values()][0];
    };
    const begins = [];
    for (const piece of pieces.slice(0, 40)) begins.push(beginOf((await ask(`GET ${base}/${piece}`)).bytes));
    begins.forEach((begin, at) => assert.ok(Math.abs(begin - (at * PIECE) / SECOND) < 0.2, `piece ${at} begins at ${begin} s`));
  });

  test('is only what lies beside the page where a browser plays a list by itself', async () => {
    const { ask, find, server, list } = start(NOON, { takesPieces: false });
    const heard = [];
    server.connect(server.people[0], (news) => heard.push(news));
    const [recording] = await list('/LiveTv/Recordings');
    for (const { Id } of [find('Harbour One'), recording]) {
      const { MediaSources, ErrorCode } = (await ask(`POST /Items/${Id}/PlaybackInfo`, { body: {} })).json;
      assert.deepEqual([MediaSources, ErrorCode], [[], 'NoCompatibleStream']);
      assert.match(heard.pop().Data.Arguments.Text, /films and music/);
    }
    for (const name of ['Spring', 'Aria']) {
      const { MediaSources: [{ TranscodingUrl }] } = (await ask(`POST /Items/${find(name).Id}/PlaybackInfo`, { body: {} })).json;
      assert.match(TranscodingUrl, /^\/try\/play\//);
    }
    assert.deepEqual(heard, []);
  });

  test('never begins before its beginning', () => {
    const clocks = readClocks(buffer('play/spring/begin.mp4'));
    const piece = buffer('play/spring/1.m4s');
    moveTimes(piece, clocks, -100 * PIECE);
    const text = Buffer.from(piece);
    const at = text.indexOf('tfdt') + 4;
    assert.equal(Number(text[at] ? text.readBigUInt64BE(at + 4) : text.readUInt32BE(at + 4)), 0);
  });

  test('is nothing for whoever asks for what is not there', async () => {
    const { ask } = start();
    for (const route of ['GET /videos/x/main.m3u8?PlaySessionId=x', 'GET /videos/x/hls/x/0.mp4', 'POST /Items/x/PlaybackInfo', `GET /Items/x/Images/Primary`]) assert.equal((await ask(route)).status, 404, route);
  });
});

suite('People', () => {
  test('come in without a password, and with the one that they choose', async () => {
    const { ask } = start();
    const signIn = async (Username, Pw) => (await ask('POST /Users/AuthenticateByName', { body: { Username, Pw } })).status;
    assert.deepEqual([await signIn('alex', ''), await signIn('Alex', 'x'), await signIn('Somebody', '')], [200, 401, 401]);
    await ask('POST /Users/Password', { body: { CurrentPw: '', NewPw: 'secret' } });
    assert.deepEqual([await signIn('Alex', ''), await signIn('Alex', 'secret')], [401, 200]);
    assert.equal((await ask('POST /Users/Password', { body: { CurrentPw: 'wrong', NewPw: 'x' } })).status, 403);
  });

  test('can do nothing that the try-out has no answer for', async () => {
    const { ask } = start();
    const { Policy } = (await ask('GET /Users/Me')).json;
    assert.deepEqual(
      [Policy.IsAdministrator, Policy.EnableContentDownloading, Policy.EnableSharedDeviceControl, Policy.SyncPlayAccess, Policy.EnableSubtitleManagement],
      [false, false, false, 'None', false],
    );
    assert.equal((await ask('GET /QuickConnect/Enabled')).json, false);
  });
});

/** What the app can ask of a server and never asks here, and why. */
const WITHOUT = {
  'Quick Connect is turned off': ['authorizeQuickConnect', 'getQuickConnectState', 'authenticateWithQuickConnect'],
  'nobody has forgotten a password here': ['forgotPasswordPin'],
  'a page in a browser has no picture to give': ['postUserImage'],
  'nobody is an administrator': ['refreshItem', 'deleteAlternateSources', 'mergeVersions'],
  'nothing is downloaded, and there are no books': ['getDownloadUri', 'getFileUri'],
  'there is no other device': ['sendFullGeneralCommand', 'play', 'sendPlaystateCommand', 'displayContent'],
  'nobody looks for subtitles elsewhere': ['searchRemoteSubtitles', 'downloadRemoteSubtitles', 'deleteSubtitle'],
  'the app only uses a word that is the name of this as well': ['getTrailers'],
};

suite('Questions', () => {
  test('of the app all have an answer, or a reason not to be asked', async () => {
    const operations = [
      ...read('packages/jellyfin_api/lib/src/operations.g.dart').matchAll(/\n  [\w<>?, ]+ (\w+)\((?:.|\n)*?_client\.(?:send|resolve)\(\s*(?:'([A-Z]+)',\s*)?'((?:[^'$]|\$\{Uri\.encodeComponent\('[^']*'\)\})*)'/g),
    ].map(([, name, method = 'GET', path]) => ({ name, method, path: path.replace(/\$\{.*?\}/g, 'x') }));
    const list = (folder) => readdirSync(new URL(folder, root), { recursive: true }).filter((name) => name.endsWith('.dart')).map((name) => `${folder}/${name}`);
    const code = ['packages/core/lib', 'apps/client/lib'].flatMap(list).map(read).join('\n');
    const words = new Set(code.match(/\b\w+\b/g));
    const used = operations.filter(({ name }) => words.has(name));
    assert.ok(used.length > 100, `${used.length} of ${operations.length} operations were found in the app`);
    const { server } = start();
    const missing = [];
    for (const { name, method, path } of used) {
      const before = server.unanswered.length;
      // Whether it fits is what other tests are for.
      await server.answer({ method, path }).catch(() => {});
      if (server.unanswered.length > before && !path.startsWith('/SyncPlay/')) missing.push(name);
    }
    assert.deepEqual(missing.sort(), Object.values(WITHOUT).flat().sort(), 'site/try/server/answers.js answers all that the app asks for, but what WITHOUT says here');
  });

  test('have yes and no where the app means that, and words everywhere else', () => {
    const operations = read('packages/jellyfin_api/lib/src/operations.g.dart');
    const server = ['answers', 'library'].map((name) => read(`site/try/server/${name}.js`)).join('\n');
    const words = new Set(server.match(/\b\w+\b/g));
    const named = (kind) => new Set([...operations.matchAll(new RegExp(`${kind}\\?? (\\w+)`, 'g'))].map(([, name]) => name).filter((name) => words.has(name)));
    const [flags, texts] = [named('bool'), named('String')];
    assert.ok(flags.size > 30 && texts.size > 10, `${flags.size} flags and ${texts.size} texts`);
    for (const name of flags) assert.strictEqual(readQuestion(`?${name}=true`)[name], true, name);
    // Some names stand for a list in one question and for one word in another.
    for (const name of texts) assert.deepEqual([readQuestion(`?${name}=true`)[name]].flat(), ['true'], name);
  });

  test('without an answer are counted, and end calmly', async () => {
    const { server, ask } = start();
    assert.equal((await ask('GET /Something/New')).status, 404);
    await ask('GET /Items?recursive=true&somethingNew=1');
    assert.deepEqual(server.unanswered, ['GET /Something/New', 'GET /Items: somethingNew']);
  });
});

suite('The page', () => {
  /** A window with only what the pretended server takes the place of. */
  function openPage(address = 'https://site.example/try/', { isInside = false, takesPieces = true } = {}) {
    const asked = [];
    class Asker extends EventTarget {
      open(method, address) {
        this.address = address;
      }
      send() {
        asked.push(this.address);
        this.dispatchEvent(new Event('loadend'));
      }
    }
    const page = Object.assign(new EventTarget(), {
      ...{ location: new URL(address), URL, Request, Response, Headers, TypeError, Event, EventTarget, MessageEvent, CloseEvent: globalThis.CloseEvent ?? Event, XMLHttpRequest: Asker, setTimeout, asked },
      ...{ HTMLAnchorElement: class { click() { asked.push(this.pathname); } }, PopStateEvent: class extends Event { constructor(kind, { state }) { super(kind); this.state = state; } } },
      fetch: async (address) => asked.push(`${address}`) && new Response('a file'),
    });
    page.parent = isInside ? {} : page;
    if (takesPieces) page.ManagedMediaSource = class {};
    page.history = { replaceState: (state, _, address) => (page.location = new URL(address, page.location)), get length() { return 1; } };
    return Object.assign(page, { try: pretend(page, structuredClone(recorded), { pictures: 'pictures.1234' }) });
  }

  test('asks the network only for what lies beside it', async () => {
    const page = openPage();
    assert.equal((await (await page.fetch('/System/Info/Public')).json()).ServerName, 'Home');
    await page.fetch('/try/content.1/en.json');
    await page.fetch(`/Items/${recorded.items[0].Id}/Images/Primary?fillWidth=100`);
    await assert.rejects(page.fetch('https://demo.example.org/System/Info/Public'), TypeError);
    assert.deepEqual(page.asked, ['/try/content.1/en.json', `https://site.example/try/pictures.1234/${recorded.items[0].Pictures.Primary[0]}-160.webp`]);
    assert.deepEqual(page.try.strangers, ['https://demo.example.org/System/Info/Public']);
  });

  test('hands out a part of a list to whoever knows the beginning', async () => {
    const page = openPage();
    const channel = recorded.channels[0].Id;
    const { MediaSources: [{ TranscodingUrl }] } = await (await page.fetch(`/Items/${channel}/PlaybackInfo`, { method: 'POST', body: '{}', headers: { 'Content-Type': 'application/json' } })).json();
    const all = await (await page.fetch(TranscodingUrl)).text();
    const rest = await page.fetch(TranscodingUrl, { headers: { Range: 'bytes=20-' } });
    assert.deepEqual([rest.status, rest.headers.get('Content-Range'), await rest.text()], [206, `bytes 20-${all.length - 1}/${all.length}`, all.slice(20)]);
  });

  test('opens no channel in a browser that no script can hand anything', async () => {
    for (const takesPieces of [true, false]) {
      const page = openPage(undefined, { takesPieces });
      pretend(page, structuredClone(recorded), {});
      const { MediaSources } = await (await page.fetch(`/Items/${recorded.channels[0].Id}/PlaybackInfo`, { method: 'POST' })).json();
      assert.equal(MediaSources.length, takesPieces ? 1 : 0);
    }
  });

  test('says where an answer came from to whoever reads lists', async () => {
    const page = openPage();
    const request = new page.XMLHttpRequest();
    request.open('GET', '/System/Info/Public');
    assert.equal(request.responseURL, 'https://site.example/System/Info/Public');
    await request.send();
    assert.match(request.address, /^blob:/);
    const lost = new page.XMLHttpRequest();
    lost.open('GET', '/Something/New');
    await lost.send();
    assert.match(lost.address, /^data:/, 'which leads to nothing');
  });

  test('has everybody signed in, and only in its memory', () => {
    const page = openPage();
    const kept = (name) => page.localStorage.getItem(`everyfin:/try/:${name}`);
    assert.deepEqual(JSON.parse(kept('accounts')).map(({ userName, baseUrl }) => [userName, baseUrl]), ['Alex', 'Sam', 'Robin', 'Kim'].map((name) => [name, 'https://site.example']));
    assert.match(kept('active_account'), /\/39d07040be5e0df7480abeebd40373bf$/);
    assert.equal(page.indexedDB, undefined);
  });

  test("says that it is a try-out in the place of the server's own page", async () => {
    const page = openPage();
    const heard = [];
    const line = new page.WebSocket('wss://site.example/socket?ApiKey=try-alex');
    line.onmessage = ({ data }) => heard.push(JSON.parse(data));
    await new Promise((done) => (line.onopen = done));
    const link = Object.assign(new page.HTMLAnchorElement(), { origin: 'https://site.example', pathname: '/web/' });
    // Once, as soon as the app can show it.
    for (let time = 0; time < 2; time++) await page.fetch('/Sessions/Capabilities/Full', { method: 'POST' });
    assert.match(heard.shift().Data.Arguments.Text, /real app.*invented server/);
    link.click();
    assert.equal(heard[0].Data.Arguments.Header, 'Only a try-out');
    Object.assign(link, { pathname: '/try/somewhere' }).click();
    assert.deepEqual(page.asked, ['/try/somewhere']);
  });

  test('inside of another one leaves the words and the way back to that', async () => {
    const page = openPage('https://site.example/try/', { isInside: true });
    const heard = [];
    const line = new page.WebSocket('wss://site.example/socket?ApiKey=try-alex');
    line.onmessage = ({ data }) => heard.push(data);
    await new Promise((done) => (line.onopen = done));
    await page.fetch('/Sessions/Capabilities/Full', { method: 'POST' });
    assert.deepEqual(heard, []);
    const went = new Promise((done) => page.addEventListener('popstate', done));
    page.history.pushState({ at: 1 }, '', '#one');
    page.history.pushState({ at: 2 }, '', '#two');
    assert.equal(page.location.hash, '#two');
    page.history.back();
    assert.deepEqual([(await went).state, page.location.hash], [{ at: 1 }, '#one']);
    page.history.go(-5);
    assert.equal(page.location.hash, '#one', 'nothing is that far back');
  });
});

suite('The page around the app', () => {
  /** As a window hears of things. Events of Node.js cannot say that they are from a person. */
  function openEar() {
    const listeners = [];
    return {
      addEventListener: (type, listener) => listeners.push([type, listener]),
      dispatchEvent(event) {
        let isStopped = false;
        Object.assign(event, { preventDefault: () => (event.isPrevented = true), stopImmediatePropagation: () => (isStopped = true) });
        for (const [type, listener] of listeners) if (type === event.type && !isStopped) listener(event);
      },
    };
  }

  /** A window in a frame, in which the app hears of [heard]. [ran] is what the page around is asked for. */
  function openFrame({ host = {}, scale = 1, films = [], paper = null } = {}) {
    const [heard, ran, draws] = [[], [], []];
    const document = { documentElement: {}, body: { dispatchEvent: (event) => page.dispatchEvent(event) }, activeElement: null, querySelectorAll: () => films, querySelector: () => null, createElement: () => ({ getContext: () => paper }) };
    const page = {
      ...openEar(),
      visualViewport: openEar(),
      frameElement: { getBoundingClientRect: () => ({ width: 1280 * scale }), offsetWidth: 1280 },
      KeyboardEvent: class { constructor(type, { key, code }) { Object.assign(this, { type, key, code, isTrusted: false }); } },
      HTMLElement: class { focus() { ran.push('focus'); } },
      document: Object.assign(openEar(), document),
      get devicePixelRatio() { return 2; },
      requestAnimationFrame: (draw) => draws.push(draw),
    };
    const around = { canFill: true, isFull: false, isMeant: true, isSeen: true, fill: (isFull) => ran.push(['fill', isFull]), leave: (step) => ran.push(['leave', step]), ...host };
    const shared = shareFrame(page, around);
    page.addEventListener('keydown', ({ key }) => heard.push(key));
    page.addEventListener('wheel', () => heard.push('wheel'));
    /** A key as from a keyboard, and whether the browser may still do something with it. */
    const type = (key, facts = {}) => {
      const event = { type: 'keydown', key, code: key, isTrusted: true, ...facts };
      page.dispatchEvent(event);
      return !event.isPrevented;
    };
    return { page, around, shared, heard, ran, type, draws };
  }

  test('gets its keys back, and goes back in the app as a remote does', () => {
    const { type, heard, ran, around, page } = openFrame();
    for (const key of ['ArrowLeft', 'Enter', 'Escape', 'Tab', 'Backspace']) type(key);
    type('Tab', { shiftKey: true });
    assert.deepEqual(heard, ['ArrowLeft', 'Enter', 'BrowserBack']);
    assert.deepEqual(ran, [['leave', 0], ['leave', 1], ['leave', -1]]);
    around.isFull = true;
    type('Escape');
    assert.deepEqual(ran.at(-1), ['fill', false]);
    page.document.activeElement = { localName: 'input' };
    assert.equal(type('Backspace'), true, 'somebody is writing');
    assert.equal(heard.at(-1), 'Backspace');
  });

  test('never scrolls because of a key in the app', () => {
    const { type, page } = openFrame();
    assert.deepEqual(['ArrowDown', ' ', 'PageDown', 'a'].map((key) => type(key)), [false, false, false, true]);
    page.document.activeElement = { localName: 'input' };
    assert.equal(type(' '), true);
  });

  test('leaves the browser its own keys, such as those that go back', () => {
    const { type } = openFrame();
    const all = [['ArrowLeft', { altKey: true }], ['ArrowRight', { altKey: true }], ['ArrowLeft', { metaKey: true }], ['Home', { ctrlKey: true }]];
    assert.deepEqual(all.map(([key, facts]) => type(key, facts)), [true, true, true, true]);
  });

  test('keeps the wheel and the focus until somebody means the app', () => {
    const { page, around, heard, ran } = openFrame({ host: { isMeant: false } });
    page.dispatchEvent({ type: 'wheel' });
    new page.HTMLElement().focus();
    assert.deepEqual([heard, ran], [[], []]);
    around.isMeant = true;
    page.dispatchEvent({ type: 'wheel' });
    new page.HTMLElement().focus();
    assert.deepEqual([heard, ran], [['wheel'], ['focus']]);
  });

  test('has the app draw as many points as the TV has', () => {
    const { page } = openFrame({ scale: 0.75 });
    assert.equal(page.devicePixelRatio, 1.5);
    page.frameElement.getBoundingClientRect = () => ({ width: 1280 });
    page.visualViewport.dispatchEvent({ type: 'resize' });
    assert.equal(page.devicePixelRatio, 2);
  });

  test('has one whole screen with the app', async () => {
    const { page: { document }, around, ran } = openFrame();
    assert.deepEqual([document.fullscreenEnabled, document.fullscreenElement], [true, null]);
    await document.documentElement.requestFullscreen();
    around.isFull = true;
    assert.equal(document.fullscreenElement, document.documentElement);
    await document.exitFullscreen();
    assert.deepEqual(ran, [['fill', true], ['fill', false]]);
  });

  test('has the light of the colour that there is most of, and as much as there is in all', () => {
    const points = (...colours) => new Uint8ClampedArray(colours.flatMap((colour) => [...colour, 255]));
    const [red, green, blue] = mix(points([200, 60, 20], [180, 50, 20], [20, 40, 120], [60, 60, 60]));
    assert.ok(red > 2 * green && red > 2 * blue, `${[red, green, blue]}`);
    assert.equal(red, (200 + 180 + 120 + 60) / 4);
    assert.deepEqual(mix(points([80, 80, 80], [40, 40, 40])), [60, 60, 60]);
    assert.deepEqual(mix(points([0, 0, 0])), [0, 0, 0]);
  });

  test('says so when the browser does not hand out what is on the screen', () => {
    assert.equal(openFrame().shared.look(), null, 'nothing to draw on');
    const paper = { fillRect() {}, getImageData() { throw new Error('The operation is insecure.'); } };
    assert.equal(openFrame({ paper }).shared.look(), null);
  });

  test('says when there may be something new on the screen, and only then', () => {
    const film = () => ({ shown: [], requestVideoFrameCallback(next) { this.shown.push(next); } });
    const films = [film()];
    const { page, shared, draws } = openFrame({ films });
    let count = 0;
    shared.watch(() => count++);
    assert.equal(count, 1);

    films[0].shown.shift()();
    films[0].shown.shift()();
    assert.equal(count, 3, 'a picture of the film');
    assert.equal(films[0].shown.length, 1);

    let drawn;
    page.requestAnimationFrame((time) => (drawn = time));
    assert.equal(count, 3, 'nothing is drawn yet');
    films.push(film());
    draws.shift()(20);
    assert.deepEqual([drawn, count, films.map(({ shown }) => shown.length)], [20, 4, [1, 1]], 'the app has drawn, and there is another film');
  });

  const film = (paused) => ({ paused, ended: false, pause() { this.paused = true; }, async play() { this.paused = false; } });

  test('has a film wait that begins while nobody sees it', () => {
    const films = [film(false), film(false)];
    const { page: { document }, around, shared } = openFrame({ films });
    const begin = (target) => document.dispatchEvent({ type: 'play', target });
    begin(films[0]);
    assert.equal(films[0].paused, false);
    around.isSeen = false;
    shared.hold();
    films[1].paused = false;
    begin(films[1]);
    assert.deepEqual(films.map(({ paused }) => paused), [true, true]);
    around.isSeen = true;
    shared.goOn();
    assert.deepEqual(films.map(({ paused }) => paused), [false, false]);
  });

  test('leaves a film alone that somebody has taken to the small window', () => {
    const films = [film(false)];
    const { page: { document }, around, shared } = openFrame({ films });
    document.pictureInPictureElement = films[0];
    around.isSeen = false;
    shared.hold();
    document.dispatchEvent({ type: 'play', target: films[0] });
    assert.equal(films[0].paused, false);
  });

  test('has only those films go on that were playing', () => {
    const films = [film(false), film(true)];
    const { shared } = openFrame({ films });
    shared.hold();
    assert.deepEqual(films.map(({ paused }) => paused), [true, true]);
    shared.goOn();
    assert.deepEqual(films.map(({ paused }) => paused), [false, true]);
  });
});

suite('The rules of the site', () => {
  const rules = readRules(read('site/_headers'));
  const from = (path) => headersFor(rules, path);

  test('let the try-out talk to nobody else, and only our pages show it', () => {
    const [policy, ...others] = from('/try/').get('content-security-policy').split(', ');
    assert.deepEqual(others, [], 'two policies would both count');
    const parts = new Map(policy.split('; ').map((part) => part.split(' ')).map(([name, ...values]) => [name, values]));
    for (const [name, values] of parts) for (const value of values) assert.match(value, /^('self'|'none'|'wasm-unsafe-eval'|'unsafe-inline'|blob:|data:)$/, `${name} ${value}`);
    assert.deepEqual([parts.get('connect-src'), parts.get('frame-ancestors'), parts.get('script-src')], [["'self'", 'blob:', 'data:'], ["'self'"], ["'self'", "'wasm-unsafe-eval'"]]);
    assert.match(from('/').get('content-security-policy'), /default-src 'none'/);
  });

  test('are few and short enough for Cloudflare', () => {
    assert.ok(rules.length <= 100);
    assert.ok(read('site/_headers').split('\n').every((line) => line.length <= 2000));
  });
});
