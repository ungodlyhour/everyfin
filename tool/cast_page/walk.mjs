// What the page for Chromecasts has to do, with a real server and in real browsers: tool/test_cast_page.sh.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, suite, test } from 'node:test';
import { basename, dirname } from 'node:path';
import { openRig, words as contract } from './rig.mjs';

const { CAST_SERVERS, CAST_BROWSERS, CAST_KEY, CAST_CERTIFICATE } = process.env;
const safety = CAST_KEY && { key: readFileSync(CAST_KEY), cert: readFileSync(CAST_CERTIFICATE) };
const TICKS = 1e7;

for (const file of CAST_SERVERS.split(':')) {
  const account = JSON.parse(readFileSync(file, 'utf8'));
  for (const browser of CAST_BROWSERS.split(':')) {
    suite(`Jellyfin ${account.version}, ${basename(dirname(dirname(browser)))}/${basename(browser)}`, () => {
      let ctx;
      const open = async (more) => {
        if (ctx) await ctx.close();
        ctx = null;
        ctx = await openRig({ browser, account, safety, ...more });
      };
      beforeEach(() => open());
      afterEach(async () => {
        const { page, door, device } = ctx;
        const addresses = device.heard.filter((it) => JSON.stringify(it).includes(door.address));
        const [leaks, unsigned] = [await ctx.findLeaks(), door.asked.filter(({ url }) => /api_?key/i.test(url))];
        // Google's script lets go of what comes of a title that it could not fetch ahead.
        const own = page.problems.filter((problem) => !safety || !/^Uncaught \(in promise\) (\[object Object\]|#<\w+>)$/.test(problem));
        const wrong = page.logged.filter((line) => /Content Security Policy/i.test(line)).concat(own);
        const strangers = page.asked.filter((url) => /^(https?|wss?):/.test(url) && !/^https?:\/\/127\.0\.0\.1:1897[78]\//.test(url));
        await ctx.close();
        ctx = null;
        assert.deepEqual({ leaks, unsigned, addresses, wrong }, { leaks: [], unsigned: [], addresses: [], wrong: [] });
        const allowed = safety ? /^https:\/\/(www\.gstatic\.com\/cast\/sdk|ajax\.googleapis\.com\/ajax\/libs\/shaka-player)\// : /^$/;
        assert.deepEqual(strangers.filter((url) => !allowed.test(url)), []);
      });

      test('plays a film from a place, stops and jumps, and the server knows', async () => {
        const { device } = ctx;
        const film = ctx.find('The Glass Harbour');
        ctx.play([film], { at: 30, tracks: { subtitle: 3 } });
        const { item, index, subtitle, end } = await ctx.state(({ phase }) => phase === 'playing');
        assert.deepEqual({ item, index, subtitle, end: Math.round(end) }, { item: film.Id, index: 0, subtitle: 3, end: 180 });
        // A phone may ask for all that the player was given, to hand it to another device.
        const asked = device.order('STORE_SESSION');
        await ctx.wait('what was given to the player', () => device.answersTo(asked).includes('SESSION_STATE'));
        assert.deepEqual(await ctx.list(1), [{ contentId: film.Id, customData: undefined }]);
        const STREAM_TRANSFER = 262144;
        assert.equal(device.status.supportedMediaCommands & STREAM_TRANSFER, 0);
        const whole = device.states.filter(({ streams }) => streams && streams.length).pop();
        const tracks = film.MediaSources[0].MediaStreams.filter(({ Type }) => Type !== 'Video');
        assert.deepEqual(whole.items, [film.Id]);
        assert.deepEqual(Object.keys(whole).sort(), Object.keys(contract.page).sort());
        assert.deepEqual(Object.keys(whole.streams[0]).sort(), Object.keys(contract.page.streams[0]).sort());
        assert.deepEqual(whole.streams.map(({ Index }) => Index), tracks.map(({ Index }) => Index));
        await ctx.moves(30);
        const session = await ctx.wait('the server knowing', async () => (await ctx.session())?.NowPlayingItem && ctx.session());
        assert.equal(session.NowPlayingItem.Id, film.Id);
        assert.equal(session.DeviceName, contract.app.LOAD.customData.device.name);
        assert.equal(session.PlayState.SubtitleStreamIndex, 3);

        device.order('PAUSE');
        await ctx.state(({ phase }) => phase === 'paused');
        await ctx.wait('the server knowing of the pause', async () => (await ctx.session()).PlayState.IsPaused);
        device.order('PLAY');
        await ctx.state(({ phase }) => phase === 'playing');
        // The token is that of another device here, as where a server makes no other.
        await ctx.wait('the server knowing that it goes on', async () => !(await ctx.session()).PlayState.IsPaused);
        device.order('PAUSE');
        await ctx.wait('another word to the server', () => /"IsPaused":true/.test(ctx.door.asked.filter(({ url }) => /Progress/.test(url)).pop()?.body));
        assert.ok(await ctx.isNamed());
        device.order('PLAY');
        await ctx.state(({ phase }) => phase === 'playing');

        device.say({ type: 'aim', at: 120 });
        await ctx.wait('the place on the TV', async () => (await ctx.text('aimTime')) === '2:00');
        device.order('SEEK', { currentTime: 120 });
        await ctx.moves(120);
        await ctx.wait('its picture', async () => ctx.door.asked.some(({ url, isSigned }) => /Trickplay/.test(url) && isSigned));

        device.order('STOP');
        await ctx.state(({ phase, isTold }) => phase === 'ready' && isTold);
        const { body } = ctx.door.asked.filter(({ url }) => url.startsWith('/Sessions/Playing/Stopped')).pop();
        assert.ok(Math.abs(JSON.parse(body).PositionTicks / TICKS - 121) < 10, body);
        assert.equal((await ctx.session())?.NowPlayingItem, undefined);
      });

      test('changes the sound and the subtitles where it is', async () => {
        const film = ctx.find('The Glass Harbour');
        ctx.play([film], { at: 20 });
        await ctx.state(({ phase }) => phase === 'playing');
        const { MediaStreams } = film.MediaSources[0];
        const [first, other] = MediaStreams.filter(({ Type }) => Type === 'Audio');
        const words = MediaStreams.find(({ Type }) => Type === 'Subtitle');
        ctx.choose({ audio: other.Index, subtitle: words.Index });
        const chosen = await ctx.state(({ phase, audio, subtitle }) => phase === 'playing' && audio === other.Index && subtitle === words.Index);
        assert.equal(chosen.index, 0);
        const between = ctx.device.states.filter(({ phase }) => phase === 'opening').pop();
        assert.ok(between.at >= 20 && between.at < 30, 'a phone shows where it goes on');
        await ctx.moves(20, 30);
        await ctx.wait('words on the TV', () => ctx.text('words'));
        ctx.choose({ audio: other.Index });
        await ctx.state(({ phase, subtitle }) => phase === 'playing' && subtitle === -1);
        assert.equal(await ctx.text('words'), '');

        // What is asked while it opens is done once it is there. The player keeps it, for the film that comes and not for the last.
        const { mediaSessionId: last } = ctx.device.status;
        ctx.choose({ audio: first.Index, subtitle: words.Index });
        await ctx.wait('the film that comes', () => ctx.device.status.mediaSessionId !== last);
        ctx.device.order('SEEK', { currentTime: 90 });
        ctx.device.order('PAUSE');
        const { audio, subtitle } = await ctx.state(({ phase, at }) => phase === 'paused' && Math.abs(at - 90) < 3);
        assert.deepEqual({ audio, subtitle }, { audio: first.Index, subtitle: words.Index });
        ctx.choose({ audio: other.Index, subtitle: words.Index });
        await ctx.state(({ phase, audio: now }) => phase === 'paused' && now === other.Index);
        ctx.device.order('PLAY');
        await ctx.moves(90, 100);
      });

      test('goes back to the very beginning while it stands', async () => {
        ctx.play([ctx.find('The Glass Harbour')]);
        await ctx.moves(0);
        ctx.device.order('SEEK', { currentTime: 40 });
        await ctx.moves(40);
        ctx.device.order('PAUSE');
        await ctx.state(({ phase }) => phase === 'paused');
        // That piece is there already, so it lands at once.
        ctx.device.order('SEEK', { currentTime: 0 });
        ctx.device.order('STOP');
        await ctx.state(({ phase, isTold }) => phase === 'ready' && isTold);
        const { body } = ctx.door.asked.findLast(({ url }) => url.startsWith('/Sessions/Playing/Stopped'));
        assert.equal(JSON.parse(body).PositionTicks, 0);
      });

      test('goes on with the next one, which was ready before', async () => {
        const titles = ctx.findAll('Harbour Lights').slice(0, 2);
        ctx.door.answers.set(`/MediaSegments/${titles[0].Id}`, { Items: [{ Type: 'Outro', StartTicks: 155 * TICKS, EndTicks: 180 * TICKS }] });
        ctx.play(titles, { at: 130 });
        await ctx.state(({ phase }) => phase === 'playing');
        // Google's player fetches ahead half a minute before the end, and only for those who come past that moment.
        ctx.device.order('SEEK', { currentTime: 145 });
        await ctx.state(({ offer }) => offer === 'Next');
        await ctx.wait('the next title on the TV', async () => (await ctx.text('offerTitle')).includes(titles[1].Name));
        const second = titles[1].Id.replace(/^(.{8})(.{4})(.{4})(.{4})/, '$1-$2-$3-$4-');
        await ctx.wait('pieces of the next one', () => ctx.door.asked.some(({ url }) => url.includes(second) && /\/hls1\//.test(url)));
        assert.equal((await ctx.list(1, 2)).length, 2);
        assert.equal(ctx.device.states.pop().index, 0);
        const { item } = await ctx.state(({ index, phase }) => index === 1 && phase === 'playing');
        assert.equal(item, titles[1].Id);
        await ctx.moves(0);
        assert.equal(ctx.device.states.some(({ trouble }) => trouble), false);
        await ctx.wait('the first one marked as watched', async () => (await ctx.ask(`/Items/${titles[0].Id}?userId=${ctx.user}`)).UserData.Played);
      });

      test('goes on with the next one also when that could not be fetched ahead', async () => {
        const titles = ctx.findAll('Harbour Lights').slice(0, 2);
        const list = `/videos/${titles[1].Id.replace(/^(.{8})(.{4})(.{4})(.{4})/, '$1-$2-$3-$4-')}/main.m3u8`;
        ctx.door.answers.set(list, 500);
        ctx.play(titles, { at: 140 });
        await ctx.state(({ phase }) => phase === 'playing');
        await ctx.wait('asking for it', () => ctx.door.asked.some(({ url }) => url.startsWith(list)));
        await ctx.moves(155, 25);
        ctx.door.answers.delete(list);
        // The first one stays on until its end, and is not begun anew.
        const opened = ctx.door.asked.filter(({ url }) => url.startsWith(`/Items/${titles[0].Id}/PlaybackInfo`));
        assert.equal(opened.length, 1);
        await ctx.state(({ index, phase }) => index === 1 && phase === 'playing');
        await ctx.moves(0);
      });

      test('puts another title in line for the person whose film is on', async () => {
        const [first, last, other] = ['The Glass Harbour', 'Copper Valley', 'Harbour Lights'].map(ctx.find);
        const id = ctx.play([first, last], { autoplay: false, at: 30 });
        const { owner } = await ctx.state(({ phase }) => phase === 'paused');
        assert.deepEqual([owner, ctx.device.answersTo(id).includes('LOAD_FAILED')], [ctx.user, false]);
        const { app } = contract;
        const [item] = app.QUEUE_INSERT.items;
        const add = ({ Id }, isNext) => ctx.device.order('QUEUE_INSERT', { items: [{ media: { ...item.media, contentId: Id } }], customData: { owner, isNext } });
        const added = [add(other, true), add(first, false)];
        const { items } = await ctx.state(({ items: all }) => all && all.length === 4);
        assert.deepEqual(items, [first, other, last, first].map(({ Id }) => Id));
        assert.ok(added.every((asked) => ctx.device.answersTo(asked).includes('MEDIA_STATUS')));
        ctx.device.order('PLAY');
        await ctx.moves(30);
        for (const [jump, index] of [[1, 1], [1, 2], [-1, 1], [2, 3], [-3, 0]]) {
          ctx.device.order('QUEUE_UPDATE', { jump, customData: { owner } });
          await ctx.state((state) => state.index === index && state.phase !== 'opening');
        }
      });

      test('plays what is put next while it gets another one ready', async () => {
        const [first, last, other] = ['The Glass Harbour', 'Copper Valley', 'Harbour Lights'].map(ctx.find);
        const isAsked = ({ Id }) => ctx.door.asked.some(({ url }) => url.startsWith(`/Items/${Id}/PlaybackInfo`));
        ctx.door.delay = (path) => (path === `/Items/${last.Id}/PlaybackInfo` ? 3000 : 0);
        ctx.play([first, last], { at: 150 });
        await ctx.wait('getting the last one ready', () => isAsked(last));
        const item = { media: { ...contract.app.QUEUE_INSERT.items[0].media, contentId: other.Id } };
        ctx.device.order('QUEUE_INSERT', { items: [item], customData: { owner: ctx.user, isNext: true } });
        const { item: played } = await ctx.state(({ index, phase }) => index === 1 && phase === 'playing');
        assert.equal(played, other.Id);
      });

      test('says that the server knows of the end only when it knows of all', async () => {
        let answer;
        const stops = '/Sessions/Playing/Stopped';
        ctx.door.answers.set(stops, new Promise((done) => (answer = done)));
        ctx.play([ctx.find('The Glass Harbour'), ctx.find('Copper Valley')]);
        await ctx.moves(0);
        ctx.device.order('QUEUE_UPDATE', { jump: 1 });
        await ctx.state(({ index, phase }) => index === 1 && phase === 'playing');
        ctx.device.order('STOP');
        await ctx.state(({ phase }) => phase === 'ready');
        ctx.door.answers.delete(stops);
        ctx.door.delay = (path) => (path === stops ? 2000 : 0);
        answer(204);
        await ctx.wait('the second end at the server', () => ctx.door.asked.filter(({ url }) => url === stops).length === 2);
        const said = ctx.device.states.length;
        ctx.device.say({ type: 'hello' });
        await ctx.wait('an answer', () => ctx.device.states.length > said);
        assert.equal(ctx.device.states.pop().isTold, false);
        await ctx.state(({ phase, isTold }) => phase === 'ready' && isTold);
      });

      test('passes over an intro when asked, and others by itself', async () => {
        const film = ctx.find('The Glass Harbour');
        const part = (Type, start, end) => ({ Type, StartTicks: start * TICKS, EndTicks: end * TICKS });
        ctx.door.answers.set(`/MediaSegments/${film.Id}`, { Items: [part('Intro', 5, 60), part('Recap', 70, 100)] });
        ctx.play([film], { at: 10 });
        await ctx.state(({ offer }) => offer === 'Intro');
        ctx.device.say({ type: 'skip' });
        await ctx.moves(60);
        ctx.device.order('SEEK', { currentTime: 68 });
        await ctx.moves(100);
      });

      test('ends a film with its credits, also when black follows them', async () => {
        const film = ctx.find('The Glass Harbour');
        const length = film.RunTimeTicks;
        ctx.door.answers.set(`/MediaSegments/${film.Id}`, { Items: [{ Type: 'Outro', StartTicks: 100 * TICKS, EndTicks: length - 8 * TICKS }] });
        ctx.play([film], { at: 110 });
        await ctx.state(({ offer }) => offer === 'Outro');
        ctx.device.say({ type: 'skip' });
        await ctx.state(({ phase, isTold }) => phase === 'ready' && isTold);
        const { body } = ctx.door.asked.findLast(({ url }) => url.startsWith('/Sessions/Playing/Stopped'));
        assert.equal(JSON.parse(body).PositionTicks, length);
      });

      test('plays songs with their words', async () => {
        const songs = ['Clocking In', 'Kindling'].map(ctx.find);
        ctx.play(songs);
        await ctx.state(({ phase }) => phase === 'playing');
        await ctx.moves(0);
        assert.equal(await ctx.text('songTitle'), 'Clocking In');
        await ctx.wait('the words of the song', async () => (await ctx.page.run(`document.querySelectorAll('#verses > *').length`)) > 3);
        const [last] = (await ctx.ask(`/Items/${songs[0].Id}?userId=${ctx.user}`)).MediaSources;
        ctx.device.order('SEEK', { currentTime: last.RunTimeTicks / TICKS - 2 });
        await ctx.state(({ index, phase }) => index === 1 && phase === 'playing');
        await ctx.moves(0);
      });

      test('draws signs with their place and colour itself', async () => {
        const film = ctx.find('Painted Voices');
        const words = film.MediaSources[0].MediaStreams.find(({ Type }) => Type === 'Subtitle');
        ctx.door.answers.set('/Stream.ass', readFileSync(new URL('signs.ass', import.meta.url), 'utf8'));
        ctx.play([film], { tracks: { subtitle: words.Index } });
        await ctx.state(({ phase }) => phase === 'playing');
        assert.equal(await ctx.wait('the sign', () => ctx.text('signs')), 'HARBOUR');
        const { x, y, color } = await ctx.page.run(`(() => {
          const sign = document.querySelector('#signs span');
          const { left, top, width, height } = sign.getBoundingClientRect();
          return { x: left + width / 2, y: top + height / 2, color: sign.firstChild.style.color };
        })()`);
        // The middle of it is at a quarter of the width and a third of the height.
        assert.deepEqual([Math.round(x), Math.round(y), color], [480, 360, 'rgb(255, 224, 160)']);
        const { url } = ctx.door.asked.filter(({ url }) => /master\.m3u8/.test(url)).pop();
        assert.notEqual(new URL(url, 'http://it').searchParams.get('SubtitleMethod'), 'Encode');
      });

      test('begins without subtitles that the server still has to get out of the film', async () => {
        const film = ctx.find('Painted Voices');
        const words = film.MediaSources[0].MediaStreams.find(({ Type }) => Type === 'Subtitle');
        const signs = readFileSync(new URL('signs.ass', import.meta.url), 'utf8');
        let answer;
        ctx.door.answers.set('/Stream.ass', new Promise((done) => (answer = done)));
        ctx.play([film], { tracks: { subtitle: words.Index } });
        const { subtitle } = await ctx.state(({ phase }) => phase === 'playing');
        assert.equal(subtitle, words.Index);
        assert.equal(await ctx.text('signs'), '');
        answer(signs);
        await ctx.wait('the sign', () => ctx.text('signs'));

        // The same when it turns out that the server has to draw them.
        ctx.door.answers.set('/Stream.ass', new Promise((done) => (answer = done)));
        ctx.play([film], { run: 'second', tracks: { subtitle: words.Index } });
        await ctx.state(({ run, phase }) => run === 'second' && phase === 'playing');
        const { place } = await ctx.moves(0);
        ctx.door.answers.delete('/Stream.ass');
        answer(signs.replace('HARBOUR', '{\\k50}HAR{\\k50}BOUR'));
        await ctx.wait('the server drawing them', () => ctx.door.asked.some(({ url }) => /SubtitleMethod=Encode/.test(url)));
        await ctx.state(({ phase }) => phase === 'playing');
        await ctx.moves(place);
      });

      test('has the server draw them for good, however long they take', async () => {
        const film = ctx.find('Painted Voices');
        const words = film.MediaSources[0].MediaStreams.find(({ Type }) => Type === 'Subtitle');
        ctx.door.delay = (path) => (path.endsWith('/Stream.ass') ? 2500 : 0);
        ctx.play([film], { tracks: { subtitle: words.Index } });
        await ctx.wait('the server drawing them', () => ctx.door.asked.some(({ url }) => /SubtitleMethod=Encode/.test(url)));
        await ctx.state(({ phase }) => phase === 'playing');
        assert.equal(ctx.door.asked.filter(({ url }) => /PlaybackInfo/.test(url)).length, 2);
      });

      test('has the server draw what it cannot draw itself', async () => {
        for (const name of ['Painted Voices', 'Printed Captions']) {
          const film = ctx.find(name);
          const words = film.MediaSources[0].MediaStreams.find(({ Type }) => Type === 'Subtitle');
          ctx.play([film], { run: name, tracks: { subtitle: words.Index } });
          const { subtitle } = await ctx.state(({ run, phase }) => run === name && phase === 'playing');
          assert.equal(subtitle, words.Index);
          const { url } = ctx.door.asked.filter(({ url }) => /master\.m3u8/.test(url)).pop();
          assert.equal(new URL(url, 'http://it').searchParams.get('SubtitleMethod'), 'Encode');
        }
      });

      test('says that the server does not answer, and goes on when it does', async () => {
        ctx.play([ctx.find('The Glass Harbour')], { at: 40 });
        await ctx.moves(40);
        ctx.door.isClosed = true;
        ctx.device.order('SEEK', { currentTime: 100 });
        const { at } = await ctx.state(({ trouble }) => trouble === 'serverAway', 120000);
        assert.ok(at >= 100 && at < 110, `a phone can go on from there, and not at ${at}`);
        assert.match(await ctx.text('troubleText'), /by itself once the server is back/);
        const [tries, said] = [ctx.door.turnedAway, ctx.device.states.length];
        await ctx.wait('another try', () => ctx.door.turnedAway > tries);
        assert.ok(ctx.device.states.slice(said).every(({ trouble }) => trouble === 'serverAway'), 'a try that comes to nothing is no news');
        ctx.door.isClosed = false;
        await ctx.state(({ phase }) => phase === 'playing');
        await ctx.moves(100, 30);
      });

      test('has the server begin a film only once, however long that takes', async () => {
        const part = /\/hls1\/[^/]+\/(-?\d+)\.mp4$/;
        // Google's player gives up on what is not there after ten seconds by itself.
        ctx.door.delay = (path) => (part.test(path) && !path.endsWith('/-1.mp4') ? 11000 : 0);
        ctx.play([ctx.find('The Glass Harbour')], { at: 120 });
        await ctx.wait('its first piece', () => ctx.door.asked.some(({ url }) => part.test(url.split('?')[0])));
        await ctx.state(({ phase }) => phase === 'playing');
        ctx.door.delay = () => 0;
        await ctx.moves(120);
        const parts = ctx.door.asked.map(({ url }) => part.exec(url.split('?')[0])).filter(Boolean).map(([, number]) => Number(number));
        const [first, header] = parts;
        assert.ok(first > 0, `${parts}`);
        // For the header alone it would begin where the film does.
        assert.deepEqual([header, parts.filter((number) => number === first).length], [-1, 1], `${parts}`);
      });

      test('asks for less of a film when the server cannot make so much', async () => {
        const wishes = () => ctx.door.asked.filter(({ url }) => /PlaybackInfo/.test(url)).map(({ body }) => JSON.parse(body));
        const made = { Width: 3840, IsVideoDirect: false, HardwareAccelerationType: 'none', Framerate: 0 };
        ctx.door.answers.set('/Sessions', [{ Id: 'other' }, { Id: 'this', TranscodingInfo: made }]);
        ctx.door.delay = (path) => (/\/hls1\//.test(path) && wishes().length < 2 ? 60000 : 0);
        ctx.play([ctx.find('The Glass Harbour')], { at: 120, tracks: { subtitle: 3 } });
        await ctx.state(({ phase }) => phase === 'playing');
        await ctx.moves(120);
        const LESS = 1e7;
        assert.deepEqual(wishes().map(({ MaxStreamingBitrate: most }) => most), [contract.app.LOAD.customData.limit, LESS]);
        assert.deepEqual(wishes().map(({ SubtitleStreamIndex: words }) => words), [3, 3]);
      });

      test('says that the server takes its time', async () => {
        let answer;
        ctx.door.answers.set('/PlaybackInfo', new Promise((done) => (answer = done)));
        ctx.play([ctx.find('The Glass Harbour')]);
        await ctx.wait('saying so', async () => /still getting it ready/.test(await ctx.text('openingWait')));
        assert.equal(ctx.device.states.pop().phase, 'opening');
        answer({ MediaSources: [], ErrorCode: 'NoCompatibleStream' });
        await ctx.state(({ trouble }) => trouble === 'cannotPlay');
      });

      test('says that somebody has to sign in again', async () => {
        ['/Users/Me', '/PlaybackInfo'].forEach((path) => ctx.door.answers.set(path, 401));
        ctx.play([ctx.find('The Glass Harbour')]);
        await ctx.state(({ trouble }) => trouble === 'signedOut');
        assert.match(await ctx.text('troubleText'), /Choose it again/);
      });

      test('keeps what somebody has just sent when a sign-in from before has ended', async () => {
        let answer;
        const stops = '/Sessions/Playing/Stopped';
        ctx.door.answers.set(stops, new Promise((done) => (answer = done)));
        ctx.play([ctx.find('The Glass Harbour')]);
        await ctx.moves(0);
        ctx.play([ctx.find('Copper Valley')], { run: 'second' });
        await ctx.state(({ run, phase }) => run === 'second' && phase === 'playing');
        ctx.door.answers.delete(stops);
        answer(401);
        const { place } = await ctx.moves(0);
        await ctx.moves(place + 1);
        assert.equal(ctx.device.states.some(({ trouble }) => trouble), false);
      });

      test('takes the picture in high contrast where the TV can show it', async () => {
        await open({ isBright: true });
        assert.equal(await ctx.page.run(`matchMedia('(dynamic-range: high)').matches`), false);
        ctx.play([ctx.find('Bright Meridian')]);
        const lists = () => ctx.door.asked.filter(({ url }) => /\.m3u8/.test(url) && !/tiles/.test(url)).map(({ url }) => url);
        await ctx.wait('the list of the film', () => lists()[1]);
        const [all, chosen] = lists();
        assert.match(new URL(all, 'http://it').searchParams.get('hevc-rangetype'), /HDR10/);
        const answer = await fetch(account.url + all, { headers: { Authorization: `MediaBrowser Token="${account.token}"` } });
        const lines = (await answer.text()).split('\n');
        // The server leaves the film as it is in one of them, and says of the other that it may not.
        const isCopied = (url) => !/AllowVideoStreamCopy=false/.test(url);
        const [about] = lines.filter((line, at) => isCopied(lines[at + 1] || '') && line.startsWith('#EXT-X-STREAM-INF'));
        assert.match(about, /VIDEO-RANGE=PQ/);
        assert.ok(isCopied(chosen), chosen);
      });

      test('goes on when the last phone says goodbye, and makes way when nothing is on', async () => {
        ctx.play([ctx.find('The Glass Harbour')]);
        const { place } = await ctx.moves(0);
        ctx.device.leave('closed_by_peer');
        await ctx.state(({ phones }) => phones === 0);
        await ctx.moves(place + 2);
        assert.equal(await ctx.isEnded(), false);
        ctx.device.join();
        ctx.device.order('STOP');
        await ctx.state(({ phase }) => phase === 'ready');
        ctx.device.leave('closed_by_peer');
        await ctx.wait('the end of the page', ctx.isEnded);
      });

      test('goes on without the phone, and does what others in the network say', async () => {
        ctx.play([ctx.find('The Glass Harbour'), ctx.find('Copper Valley')]);
        await ctx.moves(0);
        const isAimed = () => ctx.page.run(`!!document.querySelector('[data-aim]')`);
        ctx.device.say({ type: 'aim', at: 120 });
        await ctx.wait('the place that somebody looks for', isAimed);
        ctx.device.join();
        ctx.device.join('second');
        await ctx.state(({ phones }) => phones === 2);
        ctx.device.leave();
        await ctx.wait('nobody looking for it any more', async () => !(await isAimed()));
        await ctx.state(({ phones }) => phones === 1);
        const { place } = await ctx.moves(0);
        await ctx.moves(place + 2);
        ctx.device.press('PAUSE');
        await ctx.state(({ phase }) => phase === 'paused');
        ctx.device.press('PLAY');
        await ctx.state(({ phase }) => phase === 'playing');
        ctx.device.press('QUEUE_UPDATE', { jump: 1 });
        await ctx.state(({ index, phase }) => index === 1 && phase === 'playing');
        // Something else under a name that everybody has heard.
        const told = () => ctx.device.heard.findLast(({ data }) => data.type === 'MEDIA_STATUS' && data.status[0]?.items?.length).data.status[0];
        const other = { ...told().media, contentUrl: `${ctx.door.address}/other.mp4` };
        const added = [
          ctx.device.press('QUEUE_INSERT', { items: [{ media: told().media, autoplay: true, preloadTime: 0 }] }),
          ctx.device.press('QUEUE_INSERT', { items: [{ media: other, autoplay: true, preloadTime: 0 }] }),
          ctx.device.press('QUEUE_INSERT', { items: [{ media: { contentId: 'x1' } }], customData: { owner: 'somebody', isNext: true } }),
          ctx.device.press('QUEUE_UPDATE', { jump: 5 }),
          ctx.device.press('QUEUE_UPDATE', { jump: -1, customData: { owner: 'somebody' } }),
        ];
        await ctx.wait('a no to each of them', () => added.every((id) => ctx.device.answersTo(id).includes('INVALID_REQUEST')));
        ctx.device.press('PAUSE');
        await ctx.state(({ phase }) => phase === 'paused');
        assert.equal(told().items.length, 1);
        assert.equal(ctx.device.states.findLast(({ items }) => items).items.length, 2);
        ctx.device.press('LOAD', { media: other });
        await ctx.state(({ phase }) => phase === 'opening');
        await ctx.state(({ index, phase }) => index === 1 && phase === 'paused');
        ctx.device.press('PLAY');
        await ctx.moves(0);
        assert.equal(ctx.door.asked.some(({ url }) => /other/.test(url)), false);
        ctx.device.press('STOP');
        await ctx.state(({ phase, isTold }) => phase === 'ready' && isTold);
      });
    });
  }
}
