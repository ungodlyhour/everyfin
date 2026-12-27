// Which of the two builds a browser is given by the page of the web app. Run by tool/test_site.sh, without a browser:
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
    addEventListener: () => {},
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
  return { fetched, offered };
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
