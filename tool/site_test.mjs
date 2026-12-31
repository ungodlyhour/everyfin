// Where the pages in "site" lead. Run by tool/test_site.sh.
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { runInNewContext } from 'node:vm';
import { openSite } from './try_page/site.mjs';

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const page = read('site/public/in.html');
const script = /<script>(.*)<\/script>/s.exec(page)[1];

/** Opens the page with something behind its #, on a phone where `fetch` does what it is told. */
function openPage(behind, fetch) {
  const parts = Object.fromEntries(['help', 'new', 'there', 'said', 'address'].map((id) => [id, { hidden: true, value: '' }]));
  const button = {};
  const form = { querySelector: () => button };
  const names = [{}, {}];
  const place = { there: null, loaded: 1 };
  const heard = {};
  // Throws for what is no address, as a browser does.
  const location = {
    hash: behind && `#${behind}`,
    replace: (address) => (place.there = new URL(address) && address),
    reload: () => place.loaded++,
  };
  const addEventListener = (kind, act) => { heard[kind] = act; };
  const document = { getElementById: (id) => parts[id], querySelector: () => form, querySelectorAll: () => names };
  runInNewContext(script, { location, document, addEventListener, fetch, crypto, atob, TextEncoder, URLSearchParams });
  return { ...parts, button, form, names, place, heard };
}

/** Says where that leads, or whether the help is shown. */
function open(behind) {
  const { help, place } = openPage(behind);
  return help.hidden ? place.there : 'help';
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
  assert.deepEqual(page.match(/\s(src|href|action)="[^"]*"/g), [' href="https://everyfin.org/"']);
  assert.doesNotMatch(script, /cookie|Storage|sendBeacon|XMLHttp|import\(|import /);
  const [, meeting] = /meetingAddress = '([^']+)'/.exec(read('packages/core/lib/src/constants.dart'));
  assert.deepEqual(script.match(/fetch\('[^']*'/g), [`fetch('${meeting}/'`]);
  assert.match(page, new RegExp(`http-equiv="Content-Security-Policy" content="default-src 'none';[^"]* connect-src ${meeting};`));
});

const { key, name: meetingName } = JSON.parse(read('conformance/letter.json'));
const newcomer = `new?key=${key}&id=a1b2&by=192.168.1.5:41234&on=Living+room`;
const prove = (secret, text) => createHmac('sha256', secret).update(text).digest();

/** As the TV reads it, see packages/core/lib/src/accounts/letter_key.dart. */
function readLetter(letter) {
  const [body, seal] = [letter.subarray(0, -32), letter.subarray(-32)];
  const shared = Buffer.from(key, 'base64url');
  assert.deepEqual(prove(prove(shared, 'seal'), body), Buffer.from(seal));
  const count = Buffer.alloc(4);
  return JSON.parse(Buffer.from(body.subarray(16)).map((byte, i) => {
    count.writeUInt32BE(i >> 5);
    return byte ^ prove(prove(shared, 'hide'), Buffer.concat([body.subarray(0, 16), count]))[i & 31];
  }).toString());
}

test('takes the address of a server to a TV that knows none, where only that can read it', async () => {
  for (const behind of [newcomer, encodeURIComponent(newcomer)]) {
    const sent = [];
    const phone = openPage(behind, async (address, { method, body }) => {
      sent.push({ address, method, body });
      return { status: 204 };
    });
    assert.deepEqual([phone.new.hidden, phone.help.hidden, phone.place.there], [false, true, null]);
    assert.deepEqual(phone.names.map((one) => one.textContent), ['Living room', 'Living room']);
    phone.address.value = ' films.example.org ';

    await phone.form.onsubmit({ preventDefault() {} });

    const [{ address, method, body }] = sent;
    assert.deepEqual([address, method], [`https://meet.everyfin.org/${meetingName}`, 'POST']);
    assert.deepEqual(readLetter(body), { address: 'films.example.org' });
    assert.deepEqual([phone.new.hidden, phone.there.hidden], [true, false]);
  }
});

test('says so when the TV does not answer or the phone is offline, and can be asked again', async () => {
  for (const [fetch, said] of [
    [async () => ({ status: 404 }), 'Living room does not answer. It may show another code by now: scan that one.'],
    [async () => { throw new TypeError(); }, 'That did not work. Is this phone online?'],
  ]) {
    const phone = openPage(newcomer, fetch);
    await phone.form.onsubmit({ preventDefault() {} });

    assert.equal(phone.said.textContent, said);
    assert.equal(phone.button.disabled, false);
    assert.deepEqual([phone.new.hidden, phone.there.hidden], [false, true]);
  }
});

test('goes by the new code when another one opens in the same tab', () => {
  const phone = openPage(newcomer);

  phone.heard.hashchange();

  assert.equal(phone.place.loaded, 2);
});

test('shows the help for a code of a TV that is not whole', () => {
  for (const other of ['new', 'new?', 'new?key=abc', `new?key=${key}A`, 'new?id=a1b2']) {
    assert.equal(open(other), 'help', other);
  }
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
