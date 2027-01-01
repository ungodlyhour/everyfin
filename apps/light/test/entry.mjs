// A phone brings the address of a server to a TV that knows none, and lets people in there. The page for phones without the
// app writes the letters here, and reads what the TV says to it.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createContext, runInContext } from 'node:vm';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';
import { enter } from './typing.mjs';

const door = readFileSync(new URL('../../../site/public/in.html', import.meta.url), 'utf8');
const nothing = { hidden: true };
/** That page on a phone of its own, whose letters go where [fetch] takes them. */
function openDoor(fetch) {
  const phone = createContext({
    URL, URLSearchParams, TextDecoder, TextEncoder, AbortController, atob, btoa, crypto, fetch, setTimeout, clearTimeout,
    addEventListener() {}, location: { hash: '' },
    document: { getElementById: () => nothing, querySelector: () => nothing, querySelectorAll: () => [] },
  });
  runInContext(/<script>(.*)<\/script>/s.exec(door)[1], phone);
  return phone;
}

/** The meeting point, for this page alone. As from the real one, a page of the TV cannot read what becomes of a letter. */
function meetHere() {
  const point = 'meet.everyfin.org/';
  const Line = window.WebSocket;
  const every = window.setInterval;
  window.meet = { lines: [], letters: [], beats: [] };
  window.setInterval = (act, time, ...rest) => {
    if (time === 30000) window.meet.beats.push(act);
    return every(act, time, ...rest);
  };
  window.WebSocket = function (address) {
    if (!address.startsWith('wss://' + point)) return new Line(address);
    const line = { address, said: [], isOpen: false, send: text => line.said.push(JSON.parse(text)) };
    line.close = () => { line.isOpen = false; setTimeout(() => line.onclose({})); };
    window.meet.lines.push(line);
    setTimeout(() => { line.isOpen = true; line.onopen({}); });
    return line;
  };
  const { open, send } = XMLHttpRequest.prototype;
  XMLHttpRequest.prototype.open = function (method, address, ...rest) {
    this.meets = address.startsWith('https://' + point) && address;
    return open.call(this, method, address, ...rest);
  };
  XMLHttpRequest.prototype.send = function (body) {
    if (this.meets) window.meet.letters.push({ to: this.meets, letter: Array.from(body) });
    send.call(this, body);
  };
}

/** The answers that the server holds back until they are let go: whose sign-in, and that of an address that is slow. */
const held = {};
const names = { kim: 'a', lee: 'b' };
const server = await serve(process.env.LIGHT_BUILD, 0, {
  reply({ path, search, body, json, send }) {
    for (const name of ['broken', 'later']) {
      if (path !== '/QuickConnect/Connect' || !search.includes(name)) continue;
      held[name] = () => send(500);
      return true;
    }
    if (path === '/QuickConnect/Connect' && search.includes('unknown')) {
      send(404);
      return true;
    }
    if (path === '/QuickConnect/Connect' && Object.keys(names).some(name => search.includes(name))) {
      json({ Authenticated: true });
      return true;
    }
    if (path === '/Users/AuthenticateWithQuickConnect' && names[body.Secret]) {
      const User = { Id: names[body.Secret].repeat(32), Name: body.Secret, Policy: {}, Configuration: {} };
      held[body.Secret] = () => json({ User, AccessToken: body.Secret, ServerId: 'x' });
      return true;
    }
    if (path !== '/slow/System/Info/Public') return false;
    (held.slow ||= []).push(() => json(info));
    return true;
  },
});
/** Keeps one sign-in of a person for each device. */
const strict = await serve(process.env.LIGHT_BUILD, 0, {
  reply({ path, search, body, json, server }) {
    if (path === '/QuickConnect/Connect' && search.includes('again')) {
      json({ Authenticated: true });
      return true;
    }
    if (path !== '/Users/AuthenticateWithQuickConnect' || body.Secret !== 'again') return false;
    held.again = () => {
      const sam = server.people.find(person => person.Name === 'Sam');
      sam.token = 'newer';
      json({ User: server.describePerson(sam), AccessToken: sam.token, ServerId: 'x' });
    };
    return true;
  },
});
const info = await (await fetch(server.origin + '/System/Info/Public')).json();
const answer = (...secrets) => ({ serverId: info.Id, addresses: [server.origin], secrets });
const keys = { Enter: 13, Escape: 27, Left: 37, Up: 38, Right: 39, Down: 40 };

async function atTV(test, { origin } = server) {
  const page = await openBrowser(process.env.BROWSER, origin, { early: `(${meetHere})()` });
  const { run } = page;
  const wait = async (expression) => {
    const end = Date.now() + 14000;
    do {
      const value = await (typeof expression === 'function' ? expression() : run(expression));
      if (value) return value;
      if (page.problems.length) throw new Error(page.problems.join('\n'));
      await run('new Promise(requestAnimationFrame)');
    } while (Date.now() < end);
    throw new Error('Not seen: ' + expression);
  };
  const see = selector => wait(`document.querySelector('${selector}') !== null`);
  /** What the code says that is on the screen, once it is another one than [before]. */
  const code = async (before = '') => {
    const text = await wait(`(() => {
      const code = document.querySelector('.address:not(.without-code) .qr');
      return !!code && !code.hidden && code.dataset.text !== ${JSON.stringify(before)} && code.dataset.text;
    })()`);
    const { key, name } = phone.findNew(new URL(text).hash.slice(1));
    return { text, name, key: Uint8Array.from(Buffer.from(key, 'base64url')) };
  };
  /** Hands a letter on as the meeting point does. */
  const phone = openDoor(async (address, { body }) => {
    const line = `meet.lines.find(line => line.isOpen && line.address === 'wss:${address.slice('https:'.length)}')`;
    await wait(`!!${line}`);
    const message = JSON.stringify({ id: 7, letter: Buffer.from(body).toString('base64') });
    await run(`window.line = ${line}; line.said.length = 0; line.onmessage({ data: ${JSON.stringify(message)} })`);
    const { id, isRead, letter = '' } = await run('line.said[0]');
    assert.equal(id, 7);
    const written = Uint8Array.from(Buffer.from(letter, 'base64'));
    return { status: isRead ? (letter ? 200 : 204) : 404, arrayBuffer: async () => written.buffer };
  });
  /** Somebody writes to whoever waits with the [key], sealed with their [own]. Returns whether the TV could read that. */
  const write = async (key, word, own) => await phone.say(await phone.meet(key), own, word) !== null;
  /** All that a page hears of the next code. */
  const next = async (key) => ({ place: (await phone.meet(key)).split('/').pop() });
  /** Somebody scans the code on the screen, and sees the same number on both. Returns it with what the two share now. */
  const meet = async (before) => {
    const shown = await code(before);
    const pair = await phone.visit(shown.key);
    await wait(says(pair.number));
    assert.ok(await run("!document.querySelector('.address:not(.without-code) .qr').hidden"), 'The code stays for another phone');
    await write(shown.key, { isSame: true }, pair.key);
    await wait(says('Go on with your phone'));
    return { ...shown, pair: pair.key, number: pair.number };
  };
  /** What the TV says to the page that shares the [key] with it. */
  const hear = async (key) => {
    const back = (await phone.prove(key, new TextEncoder().encode('back'))).slice(0, 16);
    const letter = await wait(`meet.letters.find(({ to }) => to === 'https:${await phone.meet(back)}')`);
    return { ...await phone.open(back, Uint8Array.from(letter.letter)) };
  };
  const press = async (...names) => {
    for (const name of names) {
      for (const type of ['keyDown', 'keyUp']) {
        await page.send('Input.dispatchKeyEvent', { type, key: keys[name] > 36 ? 'Arrow' + name : name, windowsVirtualKeyCode: keys[name] });
      }
    }
  };
  const type = async (value) => {
    for (const key of value) {
      await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key, text: key });
      await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key });
    }
  };
  /** The TV goes to its own Home, or comes back from there. */
  const leave = isHidden => run(`Object.defineProperty(document, 'hidden', { configurable: true, get: () => ${isHidden} });
    document.dispatchEvent(new Event('visibilitychange'))`);
  const waiting = () => run('meet.lines.filter(line => line.isOpen).length');
  /** From Home to the page where somebody new comes in. */
  const add = async () => {
    await press('Up');
    await wait("!!document.querySelector('.bar .selected')");
    await press('Left', 'Left', 'Left', 'Enter');
    await see('.who .selected');
    for (let i = 0; i < 6 && !(await run("document.querySelector('.selected').textContent")).includes('Manage'); i++) await press('Down');
    await press('Enter');
    await see('.people');
    await press('Right', 'Enter');
  };
  try {
    await test({ page, phone, run, wait, see, code, write, meet, hear, next, press, type, leave, waiting, add });
    assert.deepEqual(page.problems, []);
  } finally {
    await page.close();
  }
}

const viewer = "document.querySelector('.bar .button').textContent";
const says = words => `document.body.innerText.includes(${JSON.stringify(words)})`;

try {
  await Promise.all([
    atTV(async ({ page, phone, run, see, code, write, meet, press, wait, waiting, add }) => {
      const { key, name } = await code();
      assert.equal(name, 'TV');
      assert.ok(await run("document.querySelector('.address .selected').textContent.includes('Enter an address')"), 'The address can be typed all the same');
      if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/entry.png');
      await run('meet.beats.forEach(beat => beat())');
      assert.deepEqual(await run('meet.lines[0].said'), [{}], 'The line is not left without a word');
      assert.equal(await write(key, answer('example'), crypto.getRandomValues(new Uint8Array(16))), false, 'Only the code opens it');
      assert.equal(await write(key, answer('example'), key), false, 'Nobody is let in before both show the number');
      await wait(says('Update Everyfin on your phone'));
      const other = await phone.visit(key);
      await wait(says(other.number));
      if (process.env.LIGHT_SHOTS) await page.shoot(process.env.LIGHT_SHOTS + '/entry-number.png');
      const { text } = await code();
      await write(key, { isSame: false }, other.key);
      await code(text);
      assert.equal(await run(says(other.number)), false, 'Another number begins anew');
      const { key: place, pair } = await meet();
      server.approved = true;
      assert.equal(await write(place, answer('example'), pair), true);
      await see('.home .card.selected');
      assert.equal(await run(viewer), 'Sam');
      assert.equal(await waiting(), 0, 'Nobody waits any longer');
      console.log('A phone with the app brings the server, and whoever it lets in is there');

      await add();
      const kim = await meet();
      assert.equal(await write(kim.key, answer('kim'), kim.pair), true);
      await wait(() => !!held.kim);
      await press('Escape');
      await see('.people:not(.side)');
      held.kim();
      await new Promise(done => setTimeout(done, 500));
      await run('location.reload()');
      await see('.home .card.selected');
      assert.equal(await run(viewer), 'Sam', 'Whoever went back is not signed in behind their back');
      console.log('Back gives up the sign-in that a phone has brought');

      await add();
      const late = await meet();
      assert.equal(await write(late.key, answer('broken'), late.pair), true);
      await wait(() => !!held.broken);
      await press('Escape');
      await see('.people:not(.side)');
      const lit = () => run("document.querySelector('.people .selected')?.textContent");
      const first = await lit();
      held.broken();
      await new Promise(done => setTimeout(done, 500));
      for (const key of ['Right', 'Left']) {
        const before = await lit();
        await press(key);
        assert.notEqual(await lit(), before, 'The keys are for the page that is there');
      }
      assert.equal(await lit(), first);
      console.log('Nor does anybody hear of it once they have gone back');
    }),

    atTV(async ({ see, write, meet, press, wait, add }) => {
      const answer = (...secrets) => ({ serverId: info.Id, addresses: [strict.origin], secrets });
      const { key, pair } = await meet();
      strict.approved = true;
      assert.equal(await write(key, answer('example'), pair), true);
      await see('.home .card.selected');
      await add();
      const sam = await meet();
      assert.equal(await write(sam.key, answer('again'), sam.pair), true);
      await wait(() => !!held.again);
      await press('Escape');
      await see('.people:not(.side)');
      held.again();
      await see('.home .card.selected');
      await press('Enter');
      await see('.detail');
      console.log('Whoever is watching stays signed in, also when the phone has brought them once more');
    }, strict),

    atTV(async ({ run, meet, write, wait }) => {
      const { key, pair } = await meet();
      assert.equal(await write(key, answer('unknown'), pair), true);
      await wait(says('Nobody was signed in'));
      assert.match(await run("document.querySelector('.question').innerText"), /^Nobody was signed in\n+Something went wrong/);
      console.log('Numbers that the server no longer knows let nobody in, and the TV says so');
    }),

    atTV(async ({ run, meet, write, wait, press, see }) => {
      const { key, pair } = await meet();
      assert.equal(await write(key, answer('later'), pair), true);
      await wait(() => !!held.later);
      await press('Enter');
      await see('.typing .selected');
      held.later();
      await new Promise(done => setTimeout(done, 500));
      assert.equal(await run("document.querySelector('.question')"), null);
      await press('Escape');
      await wait(says('Nobody was signed in'));
      await press('Enter');
      await see('.address .selected');
      console.log('Whoever types an address meanwhile hears of it after that');
    }),

    atTV(async ({ run, wait, see, code, meet, write, hear, next }) => {
      const first = await meet();
      assert.equal(await write(first.key, { address: server.origin + '/silent' }, first.pair), true);
      await wait(says('Nothing answered'));
      const second = await code(first.text);
      assert.deepEqual(await hear(first.pair), await next(second.key));
      await run('meet.letters.length = 0');
      assert.equal(await write(second.key, { address: server.origin }, first.pair), true, 'It needs no other number');
      await see('.sign-in .qr:not([hidden])');
      const { link } = await hear(first.pair);
      assert.equal(new URL(link).hash.slice(1).split('?')[0], server.origin);
      assert.match(link, /code=123456/);
      assert.equal(await run("document.querySelector('.sign-in .qr').dataset.text"), link, 'The page goes where the code leads');
      await wait(() => server.approved);
      await see('.home .card.selected');
      const said = await run('meet.letters.length');
      await new Promise(done => setTimeout(done, 2500));
      assert.equal(await run('meet.letters.length'), said, 'Nobody writes to the page any longer');
      console.log('A phone without the app hears of a wrong address, and goes on to the sign-in by itself');
    }),

    atTV(async ({ run, wait, code, meet, write, hear, next, leave, waiting }) => {
      const first = await code();
      await leave(true);
      await wait('meet.lines.every(line => !line.isOpen)');
      await leave(false);
      const second = await meet(first.text);
      assert.equal(await write(second.key, { address: server.origin + '/silent' }, second.pair), true);
      await leave(true);
      await wait(says('Nothing answered'));
      await new Promise(done => setTimeout(done, 500));
      assert.equal(await waiting(), 0, 'Nobody can read a code out of sight');
      assert.equal(await run('meet.letters.length'), 0);
      await leave(false);
      const third = await code(second.text);
      assert.deepEqual(await hear(second.pair), await next(third.key));
      console.log('Nothing waits for a phone while the app is out of sight');
    }),

    atTV(async ({ run, see, meet, write, press, type, wait }) => {
      const { key, pair } = await meet();
      await press('Enter');
      await enter({ press, type, see }, server.origin + '/slow');
      await wait(() => !!held.slow);
      await press('Enter');
      await see('.typing');
      assert.equal(await write(key, answer('lee'), pair), true);
      await wait("!document.querySelector('.typing')");
      await wait(() => !!held.lee);
      held.slow.forEach(send => send());
      await new Promise(done => setTimeout(done, 500));
      assert.ok(await run("!!document.querySelector('.address')"), 'What was typed before no longer counts');
      held.lee();
      await see('.home');
      assert.equal(await run(viewer), 'lee');
      console.log('A phone takes over from an address that was typed before');
    }),
  ]);
} finally {
  server.close();
  strict.close();
}
