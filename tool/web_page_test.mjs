// Which of the two builds a browser is given by the page of the web app, and which presses the app hears of. Run by tool/test_site.sh, without a browser:
// tool/test_web.sh has the app itself in one.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createContext, runInContext } from 'node:vm';

const script = readFileSync(new URL('../apps/client/web/start.js', import.meta.url), 'utf8');
const files = { engine: 'engine/', content: 'app/', letters: 'letters/', wasm: 'main.wasm', support: 'main.mjs', script: 'main.js', revision: '1' };

const CHROME = { vendor: 'Google Inc.', userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/159.0.0.0 Safari/537.36' };
const FIREFOX = { vendor: '', userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:162.0) Gecko/20100101 Firefox/162.0' };
const SAFARI = { vendor: 'Apple Computer, Inc.', userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/27.0 Safari/605.1.15' };

/** What the page fetches ahead, and the builds that it offers to Flutter in turn. */
async function open(browser, { search = '', isBroken = false } = {}) {
  const fetched = [];
  const offered = [];
  const listeners = {};
  const page = {
    everyfinFiles: files,
    navigator: { platform: 'MacIntel', ...browser },
    location: { search },
    document: {
      documentElement: {},
      getElementById: () => null,
      createElement: () => ({}),
      head: { append: ({ href }) => fetched.push(href) },
    },
    addEventListener: (type, listener) => (listeners[type] ??= []).push(listener),
    performance: { now: () => page.time },
    time: 0,
    URLSearchParams,
    _flutter: {
      loader: {
        async load({ onEntrypointLoaded }) {
          const [{ compileTarget }] = page._flutter.buildConfig.builds;
          offered.push(compileTarget);
          if (isBroken && compileTarget === 'dart2wasm') throw new Error('did not come');
          await onEntrypointLoaded({ initializeEngine: async () => ({ runApp() {} }) });
        },
      },
    },
  };
  page.self = page;
  runInContext(script, createContext(page));
  await new Promise(setImmediate);
  /** Whether the app hears of a [key]. */
  const press = (key, { isTrusted = true } = {}) => {
    let isHeard = true;
    const event = { key, code: key, isTrusted, stopImmediatePropagation: () => (isHeard = false) };
    for (const listener of listeners.keydown) listener(event);
    return isHeard;
  };
  return { fetched, offered, page, press };
}

test('gives WebAssembly to Chromium', async () => {
  const { fetched, offered } = await open(CHROME);

  assert.deepEqual(offered, ['dart2wasm']);
  assert.ok(fetched.includes(files.wasm));
});

// Flutter copies each picture there before it is seen, which takes Firefox longer than a picture may take.
for (const [name, browser] of Object.entries({ Firefox: FIREFOX, Safari: SAFARI })) {
  test(`gives JavaScript to ${name}, and fetches nothing of the other`, async () => {
    const { fetched, offered } = await open(browser);

    assert.deepEqual(offered, ['dart2js']);
    assert.deepEqual(fetched, ['engine/canvaskit.js', 'engine/canvaskit.wasm']);
  });
}

test('gives JavaScript to anybody who asks for it', async () => {
  const { offered } = await open(CHROME, { search: '?js' });

  assert.deepEqual(offered, ['dart2js']);
});

test('goes on with JavaScript when WebAssembly does not come', async () => {
  const { offered } = await open(CHROME, { isBroken: true });

  assert.deepEqual(offered, ['dart2wasm', 'dart2js']);
});

// By way of the page, and of the controls that a browser has of its own.
const ways = [
  ['MediaPlayPause', 'play'],
  ['MediaPlayPause', 'pause'],
  ['MediaStop', 'stop'],
  ['MediaTrackNext', 'nexttrack'],
  ['MediaTrackPrevious', 'previoustrack'],
  ['MediaFastForward', 'seekforward'],
  ['MediaRewind', 'seekbackward'],
];
for (const [key, action] of ways) {
  test(`hears ${key} once when it also comes as ${action}, whichever is first`, async () => {
    const { page, press } = await open(CHROME);
    const pressControl = () => page.everyfinIsFirst(action, 'control');

    assert.deepEqual([press(key), pressControl()], [true, false]);
    page.time += 600;
    assert.deepEqual([pressControl(), press(key)], [true, false]);
  });
}

test('hears each of two presses that follow at once, also when they come in different ways', async () => {
  const { page, press } = await open(CHROME);

  assert.deepEqual([press('MediaPlayPause'), page.everyfinIsFirst('nexttrack', 'control'), press('MediaRewind')], [true, true, true]);
  assert.deepEqual([page.everyfinIsFirst('pause', 'control'), press('MediaTrackNext')], [false, false], 'the same ones once more');
});

test('hears a key again that is pressed again at once', async () => {
  const { page, press } = await open(CHROME);

  assert.deepEqual([press('MediaPlayPause'), press('MediaPlayPause')], [true, true]);
  assert.equal(page.everyfinIsFirst('play', 'control'), false);
});

test('leaves the keys of the browser to it, but for one that a script presses', async () => {
  const { press } = await open(CHROME);

  assert.deepEqual([press('BrowserBack'), press('BrowserBack', { isTrusted: false })], [false, true]);
});
