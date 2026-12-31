// Where the pages in "site" lead. Run by tool/test_site.sh.
import assert from 'node:assert/strict';
import { createHmac, randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { runInNewContext } from 'node:vm';
import { openSite } from './try_page/site.mjs';

const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const page = read('site/public/in.html');
const script = /<script>(.*)<\/script>/s.exec(page)[1];

/** How much the pages are working out just now. */
let working = 0;
const subtle = new Proxy(crypto.subtle, {
  get: (own, name) => async (...asked) => {
    working++;
    try {
      return await own[name](...asked);
    } finally {
      working--;
    }
  },
});
const pageCrypto = { subtle, getRandomValues: (bytes) => crypto.getRandomValues(bytes) };

/** Opens the page with something behind its #, on a phone where `fetch` does what it is told. Without a `line` it gets none. */
function openPage(behind, fetch, line = { fail: true }) {
  const names = [{}, {}];
  const parts = Object.fromEntries(
    ['help', 'look', 'state', 'why', 'again', 'same', 'number', 'yes', 'no', 'new', 'there', 'said', 'address', 'door', 'server', 'form', 'way']
      .map((id) => [id, { hidden: true, value: '', focus() {}, setAttribute(name, value) { this[name] = value; } }]),
  );
  // Where a screen reader was led, to the headings that can take that.
  const headings = [];
  for (const id of ['look', 'same', 'new', 'there']) {
    const isPlace = new RegExp(`id="${id}"[^>]*>\\s*<h1[^>]* tabindex="-1"`).test(page);
    parts[id].querySelector = () => (isPlace ? { focus: () => headings.push(id) } : null);
  }
  const button = {};
  const { form } = parts;
  form.querySelector = () => button;
  const place = { there: null, loaded: 1 };
  const heard = {};
  // Throws for what is no address, as a browser does.
  const location = {
    hash: behind && `#${behind}`,
    replace: (address) => (place.there = new URL(address) && address),
    assign: (address) => (place.there = address),
    reload: () => place.loaded++,
  };
  const addEventListener = (kind, act) => { heard[kind] = act; };
  const document = { getElementById: (id) => parts[id], querySelectorAll: () => names };
  function WebSocket(address) {
    Object.assign(line, { address, said: [], isOpen: true, opened: (line.opened ?? 0) + 1 });
    line.close = () => {
      line.isOpen = false;
      setTimeout(() => this.onclose());
    };
    line.send = (text) => line.said.push(JSON.parse(text));
    setTimeout(() => (line.fail ? line.close() : this.onopen()));
    line.hear = (data) => this.onmessage({ data: JSON.stringify(data) });
    return Object.assign(this, { close: line.close, send: line.send });
  }
  // A minute of the page is over in 60 thousandths of a second.
  const [Date, setTimer] = [{ now: () => globalThis.Date.now() * 1000 }, (act, time = 0) => setTimeout(act, time / 1000)];
  const web = { URL, URLSearchParams, WebSocket, TextDecoder, TextEncoder, Date, AbortController, atob, btoa, crypto: pageCrypto, fetch, setTimeout: setTimer, clearTimeout };
  runInNewContext(script, { ...web, location, document, addEventListener });
  const submit = () => form.onsubmit({ preventDefault() {} });
  const shown = () => ['help', 'look', 'same', 'new', 'there'].filter((id) => !parts[id].hidden).join();
  return { ...parts, button, names, headings, place, heard, submit, shown };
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
  const { host } = new URL(meeting);
  assert.deepEqual(script.match(/(fetch|WebSocket)\([^)]*/g), ["fetch('https:' + place, { method: 'POST', body: letter, signal: stop.signal }", "WebSocket('wss:' + place"]);
  assert.deepEqual(script.match(/ place = .*/g), [' place = await meet(key);', ' place = await meet(key);', ' place = await meet(read64url(key));', ' place = placeOf(next);']);
  assert.deepEqual(script.match(/'\/\/[^']*'/g), [`'//${host}/'`]);
  assert.match(page, new RegExp(`http-equiv="Content-Security-Policy" content="default-src 'none';[^"]* connect-src https://${host} wss://${host};`));
});

const { key, name: meetingName, pair: example } = JSON.parse(read('conformance/letter.json'));
const newcomer = `new?key=${key}&id=a1b2&v=2&by=192.168.1.5:41234&on=Living+room`;
const prove = (secret, ...texts) => createHmac('sha256', secret).update(Buffer.concat(texts.map((text) => Buffer.from(text)))).digest();
const nameOf = (secret) => prove(secret, 'name').toString('hex', 0, 16);
const backOf = (secret) => prove(secret, 'back').subarray(0, 16);

/** As the TV reads and writes them, see packages/core/lib/src/accounts/letter_key.dart. */
function hide(secret, nonce, text) {
  const count = Buffer.alloc(4);
  return Buffer.from(text).map((byte, i) => {
    count.writeUInt32BE(i >> 5);
    return byte ^ prove(prove(secret, 'hide'), nonce, count)[i & 31];
  });
}

function readLetter(letter, secret) {
  const [body, seal] = [letter.subarray(0, -32), letter.subarray(-32)];
  const isMeant = prove(prove(secret, 'seal'), body).equals(Buffer.from(seal));
  return isMeant ? JSON.parse(hide(secret, body.subarray(0, 16), body.subarray(16)).toString()) : null;
}

function writeLetter(said, secret) {
  const plain = Buffer.alloc(1024, ' ');
  plain.write(JSON.stringify(said));
  const nonce = Buffer.alloc(16, 7);
  const body = Buffer.concat([nonce, hide(secret, nonce, plain)]);
  return Buffer.concat([body, prove(prove(secret, 'seal'), body)]);
}

/** A TV at the meeting point: EntryWait in packages/core. It hears what `said` has, and has no server at an address in `wrong`. */
class Tv {
  constructor(code = key) {
    this.show(code);
    this.said = [];
    this.fetch = this.fetch.bind(this);
  }

  show(code) {
    this.code = Buffer.from(code, 'base64url');
  }

  answer(place, letter) {
    if (place !== nameOf(this.code)) {
      return null;
    }

    const word = this.pair && readLetter(letter, this.pair);
    if (word) {
      this.said.push(word);
      return Buffer.alloc(0);
    }

    const { promise, half } = readLetter(letter, this.code) ?? {};
    if (promise) {
      this.promise = promise;
      this.half = randomBytes(16);
      return writeLetter({ half: this.half.toString('base64url') }, backOf(this.code));
    }

    const ofPhone = Buffer.from(half ?? '', 'base64url');
    if (!this.promise || prove(this.code, 'promise', ofPhone).toString('hex') !== this.promise) {
      return null;
    }

    const [high, middle, low] = prove(this.code, 'number', ofPhone, this.half);
    this.number = `${((high << 16) + (middle << 8) + low) % 10000}`.padStart(4, '0');
    this.pair = prove(this.code, 'pair', ofPhone, this.half).subarray(0, 16);
    return Buffer.alloc(0);
  }

  async fetch(address, { method, body }) {
    const { origin, pathname } = new URL(address);
    assert.deepEqual([origin, method], ['https://meet.everyfin.org', 'POST']);
    const answer = this.isAway ? null : this.answer(pathname.slice(1), Buffer.from(body));
    const status = answer ? (answer.length ? 200 : 204) : 404;
    return { status, arrayBuffer: async () => Uint8Array.from(answer).buffer };
  }

  /** What it says to the page, see `EntryPage`. */
  write(word) {
    return writeLetter(word, backOf(this.pair)).toString('base64');
  }
}

/** Until the page has been quiet for 50 ms, however busy this computer is. */
async function settle() {
  for (let quiet = 0; quiet < 10; quiet++) {
    await new Promise((done) => { setTimeout(done, 5); });
    if (working) {
      quiet = 0;
    }
  }
}

/** The page after somebody has scanned the code of the `tv`, and has seen the same number on both. */
async function openForm({ tv = new Tv(), line = {} } = {}) {
  const phone = openPage(newcomer, (...asked) => tv.fetch(...asked), line);
  await settle();
  phone.yes.onclick();
  await settle();
  return { phone, line, tv };
}

test('makes the same of both halves as the app', () => {
  const code = Buffer.from(key, 'base64url');
  const halves = [example.ofPhone, example.ofDevice].map((half) => Buffer.from(half, 'base64url'));
  const [high, middle, low] = prove(code, 'number', ...halves);

  assert.equal(prove(code, 'promise', halves[0]).toString('hex'), example.promise);
  assert.equal(`${((high << 16) + (middle << 8) + low) % 10000}`.padStart(4, '0'), example.number);
  assert.equal(prove(code, 'pair', ...halves).subarray(0, 16).toString('base64url'), example.key);
});

test('shows the same number as the TV, and says only that it is the same', async () => {
  for (const behind of [newcomer, encodeURIComponent(newcomer)]) {
    const tv = new Tv();
    const phone = openPage(behind, tv.fetch);
    assert.equal(phone.shown(), 'look');
    assert.deepEqual(phone.names.map((one) => one.textContent), ['Living room', 'Living room']);
    await settle();

    assert.deepEqual([phone.shown(), phone.number.textContent, tv.said.length], ['same', tv.number, 0]);
    phone.yes.onclick();
    await settle();

    assert.deepEqual([phone.shown(), phone.place.there], ['new', null]);
    assert.deepEqual(tv.said, [{ isSame: true }]);
  }
});

test('keeps the number in sight whatever name somebody has written into a link', async () => {
  const phone = openPage(newcomer.replace('Living+room', encodeURIComponent('The TV in the kitchen 📺📺📺 '.repeat(9))), new Tv().fetch);
  await settle();

  assert.equal(phone.names[0].textContent, 'The TV in the kitchen 📺📺');
});

test('asks without the name in the code, which can be part of a trick', () => {
  const [, question] = /id="same"[^>]*>\s*<h1[^>]*>(.*?)<\/h1>/s.exec(page);
  assert.equal(question, 'Is this number on the screen you scanned?');
});

test('leads a screen reader to what comes next, and has it say the number digit by digit', async () => {
  const tv = new Tv();
  const phone = openPage(newcomer, tv.fetch);
  assert.deepEqual(phone.headings, ['look']);
  await settle();
  assert.deepEqual([phone.headings, phone.number['aria-label']], [['look', 'same'], [...tv.number].join(' ')]);

  phone.no.onclick();
  assert.deepEqual(phone.headings, ['look', 'same', 'look']);
  assert.match(page, /<main id="look" role="status"/);
});

test('sends nothing to a TV that shows another number', async () => {
  const tv = new Tv();
  const phone = openPage(newcomer, tv.fetch);
  await settle();

  phone.no.onclick();
  await settle();

  assert.deepEqual([phone.shown(), phone.state.textContent, phone.again.hidden], ['look', 'Nothing was sent', true]);
  assert.deepEqual(tv.said, [{ isSame: false }]);
});

test('says so when the TV does not answer or the phone is offline, and can try again', async () => {
  for (const [isOnline, title] of [[true, 'Living room does not answer'], [false, 'That did not work']]) {
    const tv = new Tv();
    tv.isAway = true;
    const phone = openPage(newcomer, async (...asked) => {
      if (!isOnline && tv.isAway) {
        throw new TypeError();
      }
      return tv.fetch(...asked);
    });
    await settle();
    assert.deepEqual([phone.shown(), phone.state.textContent, phone.again.hidden], ['look', title, false]);

    tv.isAway = false;
    await phone.again.onclick();

    assert.deepEqual([phone.shown(), phone.number.textContent], ['same', tv.number]);
  }
});

test('takes a second tap on Try again for no answer about the number', async () => {
  const tv = new Tv();
  tv.isAway = true;
  const phone = openPage(newcomer, tv.fetch);
  await settle();
  tv.isAway = false;
  await phone.again.onclick();

  phone.yes.onclick();
  phone.no.onclick();
  await settle();
  assert.deepEqual([phone.shown(), tv.said], ['same', []]);

  phone.yes.onclick();
  await settle();
  assert.deepEqual([phone.shown(), tv.said], ['new', [{ isSame: true }]]);
});

test('gives up on a network that lets nothing through, and can try again', async () => {
  const tv = new Tv();
  let isStuck = true;
  const phone = openPage(newcomer, (address, asked) => isStuck
    ? new Promise((_, fail) => { asked.signal?.addEventListener('abort', () => fail(asked.signal.reason)); })
    : tv.fetch(address, asked));
  await settle();
  assert.deepEqual([phone.shown(), phone.state.textContent, phone.again.hidden], ['look', 'That did not work', false]);

  isStuck = false;
  await phone.again.onclick();

  assert.equal(phone.shown(), 'same');
});

test('believes nobody who answers without the code', async () => {
  const phone = openPage(newcomer, async () => ({
    status: 200,
    arrayBuffer: async () => Uint8Array.from(writeLetter({ half: example.ofDevice }, Buffer.alloc(16))).buffer,
  }));
  await settle();

  assert.equal(phone.state.textContent, 'Living room does not answer');
});

test('says nothing to a TV with a version that shows no number', async () => {
  const phone = openPage(newcomer.replace('&v=2', ''), async () => assert.fail());
  await settle();

  assert.deepEqual([phone.shown(), phone.state.textContent], ['look', 'Living room needs a newer version of Everyfin']);
});

test('takes the address of a server to a TV that knows none, where only that can read it', async () => {
  const { phone, tv } = await openForm();
  phone.address.value = ' films.example.org ';

  await phone.submit();

  assert.deepEqual(tv.said.at(-1), { address: 'films.example.org' });
  assert.equal(phone.shown(), 'there');
});

async function sendAddress(address) {
  const opened = await openForm();
  opened.phone.address.value = address;
  await opened.phone.submit();
  return opened;
}
const link = `https://everyfin.org/in#http://192.168.1.20:8096?${facts}`;

test('goes on to the server by itself once the TV has a number there', async () => {
  for (const typed of ['192.168.1.20:8096', ' http://192.168.1.20 ', 'HTTP://192.168.1.20:8096/web/']) {
    const { phone, line, tv } = await sendAddress(typed);
    assert.equal(line.address, `wss://meet.everyfin.org/${nameOf(backOf(tv.pair))}`);
    assert.equal(phone.place.there, null);

    line.hear({ id: 'a', letter: tv.write({ link }) });
    await settle();

    assert.equal(phone.place.there, 'http://192.168.1.20:8096/web/#/quickconnect?code=482913', typed);
    assert.deepEqual([line.said, line.isOpen], [[{ id: 'a', isRead: true }], false]);
  }
});

test('leaves it to people whether they go to another server than the one they typed', async () => {
  for (const [typed, found] of [
    ['films.example.org', 'http://192.168.1.20:8096'],
    ['192.168.1.20:8097', 'http://192.168.1.20:8096'],
    ['192.168.1.20', 'http://192.168.1.20:8099'],
    ['192.168.1.20:8096/films', 'http://192.168.1.20:8096'],
    ['192.168.1.20:8096', 'http://192.168.1.20:8096/other'],
    ['https://films.example.org', 'http://films.example.org'],
  ]) {
    const { phone, line, tv } = await sendAddress(typed);

    line.hear({ id: 'a', letter: tv.write({ link: `https://everyfin.org/in#${found}?${facts}` }) });
    await settle();

    assert.equal(phone.place.there, null, typed);
    assert.deepEqual([phone.door.hidden, phone.server.textContent], [false, found]);
    assert.equal(phone.door.href, `${found}/web/#/quickconnect?code=482913`);
    assert.match(phone.way.textContent, /at another address/);
  }
});

test('goes on by itself where the TV found out what was left out of the address', async () => {
  for (const [typed, found] of [
    ['films.example.org', 'https://films.example.org'],
    ['http://films.example.org', 'https://films.example.org:8920'],
    ['films.example.org:443', 'https://films.example.org'],
    ['Films.example.org/media/', 'https://films.example.org/media'],
    ['[fd00::12]:8096', 'http://[fd00::12]:8096'],
  ]) {
    const { phone, line, tv } = await sendAddress(typed);

    line.hear({ id: 'a', letter: tv.write({ link: `https://everyfin.org/in#${found}?${facts}` }) });
    await settle();

    assert.equal(phone.place.there, `${found}/web/#/quickconnect?code=482913`, typed);
  }
});

test('has people look at the address again when no server is there, and finds the TV under its new code', async () => {
  const next = 'AQECAwQFBgcICQoLDA0ODw';
  const { phone, line, tv } = await sendAddress('192.168.1.2');

  tv.show(next);
  line.hear({ id: 'a', letter: tv.write({ place: nameOf(Buffer.from(next, 'base64url')) }) });
  await settle();
  assert.equal(phone.shown(), 'new');
  assert.equal(phone.said.textContent, 'Living room found no Jellyfin server there. Is the address right?');

  phone.address.value = '192.168.1.3';
  await phone.submit();
  assert.deepEqual(tv.said, [{ isSame: true }, { address: '192.168.1.2' }, { address: '192.168.1.3' }]);
  assert.equal(phone.shown(), 'there');
});

test('comes back to the TV when its line breaks, but not for ever', async () => {
  const { phone, line, tv } = await sendAddress('192.168.1.20:8096');

  line.close();
  await new Promise((done) => { setTimeout(done, 10); });
  assert.deepEqual([line.opened, line.isOpen], [2, true]);
  line.hear({ id: 'a', letter: tv.write({ link }) });
  await settle();
  assert.equal(phone.place.there, 'http://192.168.1.20:8096/web/#/quickconnect?code=482913');

  const late = await sendAddress('192.168.1.20:8096');
  await new Promise((done) => { setTimeout(done, 70); });
  late.line.close();
  await settle();
  assert.deepEqual([late.line.opened, late.line.isOpen], [1, false]);
});

test('goes nowhere because of a letter that is not from the TV, or leads to no server', async () => {
  const { phone, line, tv } = await sendAddress('192.168.1.20:8096');

  line.hear({ id: 'a', letter: writeLetter({ link }, backOf(tv.code)).toString('base64') });
  await settle();
  assert.deepEqual([line.said, line.isOpen], [[{ id: 'a', isRead: false }], true]);
  line.hear({ id: 'b', letter: tv.write({ link: 'https://everyfin.org/in#javascript:alert(1)//?code=482913' }) });
  await settle();

  assert.deepEqual([phone.place.there, phone.door.hidden], [null, true]);
});

test('says so when the TV did not hear the address, and can send it again', async () => {
  const { phone, line, tv } = await openForm();
  phone.address.value = '192.168.1.20:8096';
  tv.isAway = true;

  await phone.submit();

  assert.equal(phone.said.textContent, 'Living room does not answer. It may show another code by now: scan that one.');
  assert.deepEqual([phone.shown(), phone.button.disabled, line.isOpen], ['new', false, false]);
  tv.isAway = false;
  await phone.submit();
  assert.equal(phone.shown(), 'there');
});

test('goes by the new code when another one opens in the same tab', () => {
  const phone = openPage(newcomer, new Tv().fetch);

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
