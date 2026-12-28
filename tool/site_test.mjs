// Where the pages in "site" lead. Run by tool/test_site.sh.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { runInNewContext } from 'node:vm';
import { openSite } from './try_page/site.mjs';

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const page = read('site/public/in.html');
const script = /<script>(.*)<\/script>/s.exec(page)[1];

/** Opens the page with something behind its #. Says where that leads, or whether the help is shown. */
function open(behind) {
  const help = { hidden: true };
  let there = null;
  // Throws for what is no address, as a browser does.
  const location = { hash: behind && `#${behind}`, replace: (address) => (there = new URL(address) && address) };
  runInNewContext(script, { location, document: { getElementById: () => help } });
  return help.hidden ? there : 'help';
}

const facts = 'code=482913&more=490832498751&at=1a2b3c4d&on=Living+room+TV';

test('leads on to the server, with the number and nothing else', () => {
  assert.equal(open(`http://192.168.178.20:8096?${facts}`), 'http://192.168.178.20:8096/web/#/quickconnect?code=482913');
  assert.equal(open('https://films.example.org?code=482913'), 'https://films.example.org/web/#/quickconnect?code=482913');
});

// packages/core/test/device_request_test.dart has the app write the same ones.
test('reads what the app writes', () => {
  for (const { code, leadsTo } of JSON.parse(read('tool/doorstep_codes.json'))) {
    const behind = new URL(code).hash.slice(1);
    assert.equal(open(behind), leadsTo);
    assert.equal(open(encodeURIComponent(behind)), leadsTo);
  }
});

test('keeps the folder of a server that shares its address with others', () => {
  assert.equal(open(`https://example.org/films?${facts}`), 'https://example.org/films/web/#/quickconnect?code=482913');
  assert.equal(open(`https://example.org/films/?${facts}`), 'https://example.org/films/web/#/quickconnect?code=482913');
});

test('finds a server by its number, old or new', () => {
  assert.equal(open(`http://[fd00::12]:8096?${facts}`), 'http://[fd00::12]:8096/web/#/quickconnect?code=482913');
});

test('understands a camera that writes signs as numbers', () => {
  assert.equal(open(encodeURIComponent(`http://10.0.0.2:8096?${facts}`)), 'http://10.0.0.2:8096/web/#/quickconnect?code=482913');
});

test('leads nowhere else, and never shows an error', () => {
  for (const other of [
    '',
    '?',
    '%',
    'code=482913',
    'http://10.0.0.2:8096',
    'http://10.0.0.2:8096?code=48291',
    'http://10.0.0.2:8096?code=4829134',
    'http://10.0.0.2:8096?code=48291x',
    'javascript:alert(1)//?code=482913',
    'data:text/html,hello?code=482913',
    '//example.org?code=482913',
    'https://films.example.org@evil.example?code=482913',
    'https://films.example.org\\@evil.example?code=482913',
    'https://?code=482913',
    'http://%zz?code=482913',
    'http://[10.0.0.2?code=482913',
    'http://10.0.0.2:80960?code=482913',
  ]) {
    assert.equal(open(other), 'help', other);
  }
});

test('has nothing from anybody else, and lets nothing in', () => {
  assert.doesNotMatch(page, /\s(src|href|action)=/);
  assert.doesNotMatch(script, /fetch|cookie|Storage|sendBeacon|XMLHttp|import/);
  assert.match(page, /http-equiv="Content-Security-Policy" content="default-src 'none';/);
});

test('is the page that the app writes into its codes, and that Android opens in the app', () => {
  const [, address] = /doorstepAddress = '([^']+)'/.exec(read('packages/core/lib/src/constants.dart'));
  const manifest = read('apps/client/android/app/src/main/AndroidManifest.xml');
  const [, scheme, host, path] = /<data android:scheme="(.+)" android:host="(.+)" android:path="(.+)"\/>/.exec(manifest);
  const [{ target }] = JSON.parse(read('site/public/.well-known/assetlinks.json'));

  assert.equal(`${scheme}://${host}${path}`, address);
  assert.match(page, new RegExp(`${address}#`));
  assert.equal(target.package_name, /namespace = "([^"]+)"/.exec(read('apps/client/android/app/build.gradle.kts'))[1]);
  assert.match(target.sha256_cert_fingerprints[0], /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/);
});

test('Apple gets JSON without a redirect and opens only a code behind /in in the app', async (t) => {
  const site = await openSite({ folder: fileURLToPath(new URL('../site/public', import.meta.url)) });
  t.after(site.close);
  const response = await fetch(`${site.origin}/.well-known/apple-app-site-association`, { redirect: 'error' });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('content-type'), 'application/json');
  const [, name] = /PRODUCT_BUNDLE_IDENTIFIER = (\S+)/.exec(read('apps/client/ios/App.xcconfig'));
  assert.deepEqual(await response.json(), {
    applinks: { details: [{ appIDs: [`82V59FJ77X.${name}`], components: [{ '/': '/in', '#': '?*' }] }] },
  });
});
