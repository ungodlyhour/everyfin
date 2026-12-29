// What the app has to do as a page, with a real server and in a real browser: tool/test_web.sh.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { afterEach, suite, test } from 'node:test';
import { sleep } from '../cast_page/browser.mjs';
import { find, openRig } from './rig.mjs';

const isThere = (name) => `!!${find(name)}`;
const { WEB_SERVERS, WEB_BROWSER, WEB_FILES } = process.env;
/** So many seconds behind live count as there: `liveLag` in packages/core/lib/src/constants.dart. */
const LIVE_LAG = 20;

for (const file of WEB_SERVERS.split(':')) {
  const account = JSON.parse(readFileSync(file, 'utf8'));
  suite(`Jellyfin ${account.version}`, () => {
    let ctx;
    const open = async (more) => (ctx = await openRig({ browser: WEB_BROWSER, account, files: WEB_FILES, ...more }));
    afterEach(async () => {
      const { page, site } = ctx;
      const strangers = page.asked.filter((url) => /^(https?|wss?):/.test(url) && !site.known.some((it) => url.startsWith(it)));
      const wrong = page.problems.concat(page.logged.filter((line) => /Content Security Policy/i.test(line)));
      await ctx.close();
      assert.deepEqual({ strangers, wrong }, { strangers: [], wrong: [] });
    });

    test('has the letters of all languages beside it', async () => {
      const { page, press, isTyping, type, signIn, wait } = await open();
      await signIn();
      await press('Search');
      await isTyping('text');
      const before = page.asked.length;
      await type('\u6771\u4eac \u0e01\u0e23\u0e38\u0e07 \u05e9\u05dc\u05d5\u05dd');
      const find = () => page.asked.slice(before).filter((url) => /\/letters[./]/.test(url));
      await wait('Letters', () => find().length >= 3);
    });

    for (const [name, more] of Object.entries({
      'WebAssembly': {},
      'JavaScript, for browsers without it': { start: '?js' },
      'JavaScript when the other one does not come': { missing: /^main\..*wasm$/ },
      'a folder of a proxy': { folders: ['/some/where'] },
      'an address that nobody can read': { start: '#title/%ff/1' },
    })) {
      test(`starts and signs in: ${name}`, async () => {
        const { page, signIn } = await open(more);
        await signIn();
        const isScript = page.asked.some((url) => /main\.[^/]*\.js$/.test(url));
        assert.equal(isScript, !!(more.start === '?js' || more.missing));
      });
    }

    test('puts out what the mouse pointed at once that has left the page', async () => {
      const { page, see, signIn } = await open();
      await signIn();
      await see('Films');
      const [x, y, width] = await page.run(`(() => {
        const { x, y, width, height } = ${find('Films')}.getBoundingClientRect();
        return [x + width / 2, y + height / 2, width];
      })()`);
      const point = async () => {
        for (const step of [0, 1]) await page.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x + step, y });
      };
      /** One dot of its ground, beside the name. */
      const look = async () => {
        await sleep(500);
        const clip = { x: x - width / 2 + 8, y, width: 1, height: 1, scale: 1 };
        return (await page.send('Page.captureScreenshot', { format: 'png', clip })).data;
      };
      await point();
      const lit = await look();
      // Many a browser says that it left from there.
      await page.run(`document.documentElement.dispatchEvent(new PointerEvent('pointerleave', { pointerType: 'mouse', clientX: ${x}, clientY: ${y} }))`);
      assert.notEqual(await look(), lit);
      await point();
      assert.equal(await look(), lit);
    });

    test('loads itself anew once the server has another page, and stays where it was', async () => {
      const { page, site, signIn, findTitle, see, wait, leave, getAddress } = await open();
      await signIn();
      const address = await findTitle('Curtain Wall');
      await page.run(`location.hash = '${address}'`);
      await see('Favourite');
      const isAskedFor = () => page.asked.filter((url) => url === site.addresses[0]).length;
      const [before] = [isAskedFor(), await page.run('self.isSame = true')];
      site.cut();
      await wait('A look at the page', () => isAskedFor() > before);
      assert.equal(await page.run('self.isSame'), true, 'nothing is new');
      // Once the plugin is gone there is no page to wait for.
      site.missing = /^index\.html$/;
      const last = isAskedFor();
      site.cut();
      await wait('A look for the page', () => isAskedFor() > last);
      await sleep(3000);
      assert.equal(isAskedFor(), last + 1);
      site.missing = /^$/;
      // It asks again by itself when nobody could say so at first. The line is cut only once.
      Object.assign(site, { isUpdated: true, isBehind: true });
      const then = isAskedFor();
      site.cut();
      await wait('Another look at the page', () => isAskedFor() > then + 1);
      assert.equal(await page.run('self.isSame'), true, 'there is only a proxy');
      await leave(() => (site.isBehind = false));
      await see('Favourite');
      assert.equal(await getAddress(), address);
    });

    test("leads to Jellyfin's own pages in the folder of the server", async () => {
      const { page, site, signIn, press } = await open({ folders: ['/some/where'] });
      await signIn();
      // Not opened, because nobody looks at another tab here.
      await page.run('self.opened = []; HTMLAnchorElement.prototype.click = function () { self.opened.push([this.href, this.target, this.rel]); }');
      await press('Settings');
      await press('Server');
      await press('Look after this server');
      await press("Jellyfin's own page");
      const own = site.addresses[0].replace('everyfin/', 'web/');
      assert.deepEqual(await page.run('self.opened'), [`${own}#/dashboard`, own].map((address) => [address, '_blank', 'noopener noreferrer']));
    });

    test('says so when it cannot start', async () => {
      const { page, wait } = await open({ missing: /^main\./ });
      await wait('A word about it', () => page.run(`document.querySelector('#start.failed button')?.textContent === 'Try again'`));
    });

    test('says so when not even what would say so comes', async () => {
      const { page, site, wait, see, leave } = await open({ missing: /^start\./ });
      await wait('The page', () => page.run(`!!document.querySelector('#late a')`));
      const findAgain = () => page.run(`(() => {
        const again = document.querySelector('#late a');
        return again.checkVisibility({ visibilityProperty: true }) && again.textContent;
      })()`);
      assert.equal(await findAgain(), false, 'it may still come');
      assert.equal(await wait('A word about it', findAgain), 'Try again');
      site.missing = /^$/;
      await leave(() => page.run(`document.querySelector('#late a').click()`));
      await see(account.username);
    });

    test('lets nobody past a PIN by loading the page anew', async () => {
      const { page, reload, press, see, signIn, wait } = await open();
      const findPage = () => wait('A page', async () => (await page.run(isThere('Home'))) ? 'in' : (await page.run(isThere("Who's watching?"))) && 'asked');
      await signIn();
      await page.run(`(() => {
        const key = Object.keys(localStorage).find((key) => key.endsWith('accounts'));
        localStorage[key] = JSON.stringify(JSON.parse(localStorage[key]).map((account) => ({ ...account, pin: '1234' })));
      })()`);
      await reload();
      assert.equal(await findPage(), 'in', 'it goes on with whoever was there a moment ago');
      // So does a tab begin that somebody opens.
      await page.run(`addEventListener('pagehide', () => sessionStorage.clear())`);
      await reload();
      assert.equal(await findPage(), 'asked');
      await reload();
      assert.equal(await findPage(), 'asked');
      await press(account.username);
      await see(`PIN for ${account.username}`);
    });

    test('says so when the browser has no room for a PIN', async () => {
      const { page, press, see, isTyping, type, signIn } = await open();
      await signIn();
      await press('Switch person');
      await press('Add someone');
      await signIn('junior');
      await press('Switch person');
      await press('Manage');
      await press('More');
      await page.run(`(() => {
        for (let size = 1 << 22; size >= 1; size /= 2) {
          for (;;) {
            try {
              localStorage.setItem('filling', (localStorage.getItem('filling') ?? '') + 'x'.repeat(size));
            } catch {
              break;
            }
          }
        }
      })()`);
      await press('Set a PIN');
      for (const title of ['Choose a PIN for junior', 'Enter it once more']) {
        await see(title);
        await isTyping('password');
        await type('1234');
      }
      await see("This browser couldn't keep that. It may be full.");
      await press('More');
      await see('Set a PIN');
    });

    test('lets go of everybody when the browser has forgotten them', async () => {
      const { page, see, signIn } = await open();
      await signIn();
      // Another page of the same address, as in a second tab.
      await page.run(`document.body.append(Object.assign(document.createElement('iframe'), { id: 'other' }))`);
      await page.run(`document.getElementById('other').contentWindow.localStorage.clear()`);
      await see(account.username);
      assert.deepEqual(await page.run(`Object.keys(localStorage).filter((key) => key.endsWith('accounts'))`), []);
    });

    test('knows two servers at one address apart', async () => {
      const { site, goTo, see, signIn, wait, page } = await open({ folders: ['/one', '/two'] });
      await signIn();
      await goTo(site.addresses[1]);
      await wait('A page', () => page.run(`${isThere('Home')} || ${isThere(account.username)}`));
      await see(account.username);
      assert.equal(await page.run(isThere('Home')), false);
      await signIn();
      await goTo(site.addresses[0]);
      await see('Home');
    });

    for (const [name, isKnown] of [
      ['whose length the server says', true],
      ['whose length nobody says', false],
    ]) {
      test(`from elsewhere it asks for a server, and opens a book ${name}`, async () => {
        const { page, key, press, isTyping, type, signIn, findTitle, wait } = await open({ folders: [] });
        await press('Enter an address');
        await isTyping('text');
        await type(account.url);
        await key('Enter');
        await signIn();
        if (!isKnown) {
          await page.run(`{
            const ask = self.fetch;
            self.fetch = async (...asked) => {
              const { body, status, headers } = await ask(...asked);
              return new Response(body, { status, headers: [...headers].filter(([name]) => name !== 'content-length') });
            };
          }`);
        }
        // An older server does not look into a comic for its name.
        const comic = account.version.startsWith('10.') ? 'Captain Barnacle' : 'The Sunken Library';
        await page.run(`location.hash = '${await findTitle(comic, 'Book')}'`);
        await press('Read');
        // The first press may come before there is a page to show them on.
        await wait('The buttons over a page', async () => {
          await key('Enter');
          await sleep(500);
          return page.run(isThere('View'));
        });
      });
    }

    test('has an address for every page, for back, forward and once more', async () => {
      const { page, press, see, signIn, wait, getAddress } = await open();
      const goTo = (to, address) => page.run(to).then(() => wait(`${address} after ${to}`, async () => (await getAddress()) === address));
      await signIn();
      const home = await getAddress();
      await press('Films');
      const films = await wait('Another address', async () => (await getAddress()) !== home && getAddress());
      await press('Curtain Wall');
      const title = await wait('Another address', async () => (await getAddress()) !== films && getAddress());
      await see('Play');
      await goTo('history.back()', films);
      await goTo('history.back()', home);
      await see('New in Books');
      await goTo('history.go(2)', title);
      await see('Play');
      await page.send('Page.reload');
      await see('Play');
      assert.equal(await getAddress(), title);
      await goTo('history.back()', films);
      await see('Nine Small Doors');
    });

    test('leaves the browser its keys', async () => {
      const { page, key, signIn, wait } = await open();
      await signIn();
      const isTaken = async (code, more) => {
        await page.run('self.keys = {}');
        await key(code, more);
        const [said] = await wait(code, () => page.run(`self.keys.${code}`).then((it) => it !== undefined && [it]));
        return said;
      };
      for (const [code, more] of [['Equal', { withControl: true, key: '=' }], ['KeyC', { withControl: true, key: 'c' }], ['F11'], ['F12']]) {
        assert.equal(await isTaken(code, more), false, code);
      }
      assert.equal(await isTaken('KeyF', { withControl: true, key: 'f' }), true);
    });

    test('with a screen reader, Right goes along the four buttons of the simple player', async () => {
      const { page, key, see, signIn, findItem, watch, wait } = await open();
      const { Id } = await findItem('The Glass Harbour');
      await see(account.username);
      await page.run(`{
        const ask = self.fetch;
        const film = { title: '${Id}', start: '${Id}', stamp: 1, at: new Date().toISOString(), words: null, opened: true };
        self.fetch = async (url, ...args) => {
          const path = new URL(url, location.href).pathname;
          if (path === '/everyfin/api/about') return Response.json({ plugin: '1', features: { simple: { v: [1], on: true, enabled: true } } });
          if (path.startsWith('/everyfin/api/simple/1/')) return Response.json({ rev: 1, on: true, subtitles: 'off', places: [film, null, null, null, null, null] });
          return ask(url, ...args);
        };
      }`);
      await signIn(account.username, '0, Everything else');
      await wait('Focus on place one', () => page.run("document.activeElement.textContent.startsWith('1, ')"));
      await key('Enter');
      await watch('The film in place one');
      await key('Enter');
      for (const name of ['Carry on', 'Subtitles', 'Start again', 'Home']) {
        if (name !== 'Carry on') await key('ArrowRight');
        await wait('Focus on ' + name, () => page.run(`document.activeElement.contains(${find(name)})`));
      }
      await key('Enter');
      await see('0, Everything else');
    });

    test('plays what the server has to convert, and goes where somebody wants', async () => {
      const { page, site, look, play, signIn, wait } = await open();
      await signIn();
      const { isInPieces } = await play('Paper Satellites');
      assert.equal(isInPieces, true);
      for (const to of [150, 90, 150, 60, 150, 30]) {
        await page.run(`self.offered.seekto({ action: 'seekto', seekTime: ${to} })`);
        // What is put right later counts as well.
        await sleep(1500);
        const { at, isJumping } = await look();
        assert.ok(!isJumping && at > to && at < to + 2, `${at} is not ${to}`);
      }
      await page.run('history.back()');
      await wait('The end of the conversion', () => site.asked.includes('DELETE /Videos/ActiveEncodings'));
    });

    for (const [kind, name, place] of [
      ['words', 'The Glass Harbour', { left: 0.4, top: 0.86, right: 0.6, bottom: 0.95 }],
      ['styled ones', 'Painted Voices', { left: 0.1, top: 0.08, right: 0.6, bottom: 0.3 }],
      ['pictures', 'Printed Captions', { left: 0.4, top: 0.86, right: 0.6, bottom: 0.95 }],
    ]) {
      test(`draws subtitles over the picture: ${kind}`, async () => {
        const { key, isDrawn, play, press, signIn, wait } = await open();
        await signIn();
        await play(name);
        await key('ArrowUp');
        await press('Subtitles');
        await press('English');
        if (kind !== 'styled ones') await wait('The controls gone, and nothing said', async () => !(await isDrawn(place)));
        await wait('A subtitle', () => isDrawn(place));
      });
    }

    /** The channels by their numbers. Skips the test [t] where there are none. */
    const findChannels = async (t, { ask }) => {
      const { Items } = await ask('/LiveTv/Channels?limit=100&addCurrentProgram=true');
      if (!Items.length) t.skip('no channels, see tool/test_server/live_tv.py');
      return Items.length && ((number) => Items.find((it) => it.ChannelNumber === number));
    };
    /**
     * Presses "Go to live" from far behind it. By playing on nobody comes any nearer to that, so what is right there soon after
     * has jumped.
     */
    const goToLive = async ({ look, page, point, press, wait }) => {
      const words = `[...document.querySelectorAll('flt-semantics-host *')].map((it) => it.getAttribute('aria-label') ?? '').join().match(/-([0-9]+):([0-9]+)/)`;
      // Of a recording the server first hands over what there is, and until then live seems nearer.
      const behind = await wait('A place far behind live', async () => {
        await point();
        const [, minutes, seconds] = (await page.run(words)) ?? [];
        const behind = minutes * 60 + +seconds;
        return behind > LIVE_LAG + 5 && behind;
      });
      const [{ at }, since] = [await look(), Date.now()];
      await press('Go to live');
      const isLive = (film) => !film.isJumping && at + behind + (Date.now() - since) / 1000 - film.at < LIVE_LAG;
      return wait('A jump to live', () => look().then((film) => isLive(film) && film), 10000);
    };
    /** Has the channel [Id] play in one tab until there are so many [seconds] of it. */
    const watchChannel = async ({ page, ask, look, press, wait }, { Id }, seconds) => {
      const server = await ask('/System/Info/Public');
      await page.run(`location.hash = '#title/${server.Id}/${Id}'`);
      await press('Watch');
      return wait('A channel', async () => {
        const film = await look();
        return film?.at > seconds && film;
      });
    };

    test('goes from channel to channel by number, and gives each back', async (t) => {
      const { page, key, ask, look, press, signIn, wait, watch } = await open();
      const find = await findChannels(t, ctx);
      if (!find) return;
      // Others may watch something as well.
      const isHere = ({ DeviceId }) => page.asked.some((url) => url.includes(DeviceId));
      const getPlaying = async () => (await ask('/Sessions')).find((it) => it.NowPlayingItem && isHere(it))?.NowPlayingItem.Name;
      const isOn = (name) => wait(name || 'Nothing', async () => (await getPlaying()) === name);
      const { Id } = await ask('/System/Info/Public');
      await signIn();
      await page.run(`location.hash = '#title/${Id}/${find('1').Id}'`);
      await press('Watch');
      await watch('A channel');
      await isOn(find('1').Name);
      const { src } = await look();
      await key('Digit2', { key: '2' });
      await key('Enter');
      await watch('Another channel', src);
      await isOn(find('2').Name);
      await page.send('Page.navigate', { url: 'about:blank' });
      await isOn(undefined);
    });

    test('goes back in a channel, and to live again', async (t) => {
      const { jumpTo, look, page, signIn, wait } = await open();
      const find = await findChannels(t, ctx);
      if (!find) return;
      await signIn();
      const { src } = await watchChannel(ctx, find('10.2'), 40);

      await jumpTo(3);
      await wait('A jump back', async () => (({ at, isJumping }) => !isJumping && at > 3 && at < 10)(await look()));
      const film = await goToLive(ctx);

      assert.equal(film.src, src);
      const lists = page.asked.filter((url) => url.includes('.m3u8'));
      const whole = lists.filter((url) => url.includes('/live.m3u8')).length;
      assert.ok(whole < 5 && lists.length > whole + 5, `${whole} of ${lists.length} lists were whole`);
    });

    test('says so when there is no way to the server during a channel, and comes back by itself', async (t) => {
      const { see, signIn, site, watch } = await open();
      const find = await findChannels(t, ctx);
      if (!find) return;
      await signIn();
      const { src } = await watchChannel(ctx, find('10.2'), 5);

      site.goAway();
      await see("Can't reach your server");
      site.comeBack();

      await watch('The channel once more', src);
    });

    /**
     * Records from a channel until [end], and leaves nothing of it. That goes by the clock and not by a programme, for there is not
     * always one: the guide has gaps, and a programme can end meanwhile. Somebody else may record at the same time, so what comes
     * of this is known by its timer.
     */
    const record = async (t, { ask, wait }, { Id: ChannelId }) => {
      const listTimers = async () => (await ask('/LiveTv/Timers')).Items;
      const others = (await listTimers()).map((it) => it.Id);
      // The server would take the times of a programme that began within three minutes of this, and the guide knows none from yesterday.
      const [StartDate, EndDate] = [-24, 1].map((hours) => new Date(Date.now() + hours * 3600000).toISOString());
      const wish = { Name: 'What is on now', ChannelId, StartDate, EndDate, PrePaddingSeconds: 0, PostPaddingSeconds: 0 };
      await ask('/LiveTv/Timers', { method: 'POST', body: { ...(await ask('/LiveTv/Timers/Defaults')), ...wish } });
      const timer = (await listTimers()).find((it) => !others.includes(it.Id));
      const end = async () => (await listTimers()).some((it) => it.Id === timer.Id) && ask(`/LiveTv/Timers/${timer.Id}`, { method: 'DELETE' });
      const findRecording = async () => (await ask('/LiveTv/Recordings?isInProgress=true')).Items.find((it) => it.TimerId === timer.Id);
      let recording;
      t.after(async () => {
        recording ??= await findRecording();
        await end();
        if (recording) await ask(`/Items/${recording.Id}`, { method: 'DELETE' });
      });
      recording = await wait('A recording', findRecording);
      return { ...recording, end };
    };

    test('plays from its beginning what is still being recorded, up to its end', async (t) => {
      const { ask, jumpTo, look, page, press, see, signIn, wait, watch } = await open();
      const find = await findChannels(t, ctx);
      if (!find) return;
      const { Id, end } = await record(t, ctx, find('25'));
      await signIn();
      await sleep(40000);
      await page.run(`location.hash = '#title/${(await ask('/System/Info/Public')).Id}/${Id}'`);
      await press('Play');
      const { at } = await watch('The recording');
      assert.ok(at < 5, `It begins at ${at}`);

      await jumpTo(12);
      await wait('A jump ahead', async () => (({ at, isJumping }) => !isJumping && at > 12 && at < 20)(await look()));
      await jumpTo(1);
      await wait('A jump back', async () => (({ at, isJumping }) => !isJumping && at > 1 && at < 9)(await look()));
      await goToLive(ctx);
      await end();

      await wait('The end of the recording', async () => !(await look())?.src);
      await see('Favourite');
    });

    test('gives a channel back for each of two tabs that have it', async (t) => {
      const { ask, openTab, page, signIn, wait } = await open();
      const find = await findChannels(t, ctx);
      if (!find) return;
      const { TunerHosts } = await ask('/System/Configuration/livetv');
      const tuner = new URL('open.json', TunerHosts[0].Url);
      const countOpen = async () => (await (await fetch(tuner)).json()).filter((name) => name === find('82').Name).length;
      const before = await countOpen();
      await signIn();
      await watchChannel(ctx, find('82'), 2);
      // From then on the first is out of sight, and draws nothing.
      const other = await openTab();
      await watchChannel(other, find('82'), 2);

      for (const tab of [page, other.page]) {
        await tab.send('Page.navigate', { url: 'about:blank' });
        await sleep(3000);
      }

      await wait('A tuner that is free', async () => (await countOpen()) === before);
    });

    test('has the server take two windows for two that open a channel at the same moment', async (t) => {
      const { openTab, page, signIn, site } = await open();
      const find = await findChannels(t, ctx);
      if (!find) return;
      await signIn();
      const other = await openTab('', { isBeside: true });
      await other.see('Home');
      // The server opens it for one while the other waits, and has answers for both at almost the same time.
      const waiting = [];
      const haveBoth = (go) => waiting.push(go) >= 2 && waiting.forEach((go) => go());
      site.holdBack = async (path) => path.endsWith('/PlaybackInfo') && new Promise(haveBoth);

      await Promise.all([ctx, other].map((tab) => watchChannel(tab, find('82'), 2)));

      const names = site.askers.filter(({ asked }) => asked === 'POST /Sessions/Playing/Progress').map(({ device }) => device);
      assert.equal(new Set(names).size, 2, names.join());
      for (const tab of [other.page, page]) await tab.send('Page.navigate', { url: 'about:blank' });
    });

    test('goes along with the buttons of the browser, and with media keys', async () => {
      const { page, key, look, play, signIn, wait } = await open();
      const ask = (action, more) => page.run(`self.offered.${action}(${JSON.stringify({ action, ...more })})`);
      const isPaused = (isSo) => wait(isSo ? 'A pause' : 'The end of it', async () => (await look()).isPaused === isSo && 'so');
      const say = () => page.run(`[navigator.mediaSession.metadata?.title, navigator.mediaSession.playbackState]`);
      await signIn();
      await play('Curtain Wall');
      assert.deepEqual(await say(), ['Curtain Wall', 'playing']);
      assert.equal(await page.run(`navigator.mediaSession.metadata.artwork[0].src.startsWith('blob:')`), true, 'no address of the server');
      await ask('pause');
      await isPaused(true);
      await wait('A word about it', async () => (await say())[1] === 'paused');
      await ask('play');
      await isPaused(false);
      await ask('seekto', { seekTime: 100 });
      await wait('The place', async () => (await look()).at >= 100);
      await ask('seekbackward', { seekOffset: 40 });
      await wait('The place', async () => (await look()).at < 90);
      await sleep(600);
      await key('MediaPlayPause');
      await isPaused(true);
      // Some browsers hand on the same press in both ways, and of some keys only one of them hears.
      await ask('play');
      await ask('seekto', { seekTime: 20 });
      await wait('What was pressed right after it', async () => (await look()).at < 30);
      assert.equal((await look()).isPaused, true);
      await page.run('history.back()');
      await wait('Nothing of it any more', async () => (await say()).join() === ',none');
    });

    test('tells the server where somebody was who closes the page', async () => {
      const { page, findItem, look, play, signIn, wait } = await open();
      // It keeps no place in a short film.
      const name = 'A Very Long Afternoon';
      const getPlace = async () => (await findItem(name)).UserData.PlaybackPositionTicks / 1e7;
      const isNear = (place, to) => Math.abs(place - to) < 10;
      await signIn();
      const to = isNear(await getPlace(), 3000) ? 2000 : 3000;
      await play(name);
      await page.run(`self.offered.seekto({ action: 'seekto', seekTime: ${to} })`);
      await wait('The place', async () => isNear((await look()).at, to));
      await page.send('Page.navigate', { url: 'about:blank' });
      await wait('The place on the server', async () => isNear(await getPlace(), to));
    });

    test('takes a film to the small window of the browser and back', async () => {
      const { page, key, look, play, see, signIn, wait } = await open();
      const isSmall = (isSo) => wait(`Small: ${isSo}`, async () => (await page.run('!!document.pictureInPictureElement')) === isSo && 'so');
      // A browser asks for a real press.
      const press = async (name) => {
        await see(name);
        const [x, y] = await page.run(`(() => {
          const { x, y, width, height } = ${find(name)}.getBoundingClientRect();
          return [x + width / 2, y + height / 2];
        })()`);
        for (const type of ['mousePressed', 'mouseReleased']) {
          await page.send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
        }
      };
      await signIn();
      await play('Curtain Wall');
      await key('ArrowUp');
      await press('Small window');
      await isSmall(true);
      await see('This video is in the small window');
      await press('Watch it here');
      await isSmall(false);
      assert.equal((await look()).isPaused, false);
      await key('ArrowUp');
      await press('Small window');
      await isSmall(true);
      await page.run('history.back()');
      await isSmall(false);
    });

    for (const [name, { width, height }, isAll] of [
      ['all of a window', { width: 1600, height: 900 }, true],
      ['the upper part of a phone', { width: 390, height: 844 }, false],
    ]) {
      test(`plays a film in ${name}`, async () => {
        const { page, site, play, signIn, wait } = await open({ width, height });
        await signIn();
        await play('Curtain Wall');
        const place = await page.run(`(() => {
          const { x, y, width, height } = document.querySelector('video').getBoundingClientRect();
          return { x, y, width, height };
        })()`);
        assert.deepEqual({ ...place, height: 0 }, { x: 0, y: 0, width, height: 0 });
        assert.equal(place.height === height, isAll);
        await page.run('history.back()');
        await wait('The end of it', () => site.asked.includes('POST /Sessions/Playing/Stopped'));
        await wait('Nothing behind the page', () => page.run(`!document.querySelector('video')`));
      });
    }
  });
}
