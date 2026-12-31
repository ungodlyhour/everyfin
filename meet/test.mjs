// Runs the worker as Cloudflare does:  MINIFLARE=<folder with node_modules/miniflare> node meet/test.mjs
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const { Miniflare } = createRequire(resolve(process.env.MINIFLARE ?? '.', 'package.json'))('miniflare');
const letter = new Uint8Array([0, 1, 2, 250, 255]);
let server;
let address;
let count = 0;

before(async () => {
  server = new Miniflare({
    modules: true,
    scriptPath: fileURLToPath(new URL('worker.js', import.meta.url)),
    compatibilityDate: '2026-07-01',
    durableObjects: { MEETINGS: { className: 'Meeting', useSQLite: true } },
    // Or it would ask Cloudflare about the network that this computer is in, and write that down.
    cf: false,
    ratelimits: { LIMIT: { namespace_id: '1', simple: { limit: 60, period: 60 } } },
  });
  address = await server.ready;
});
after(() => server.dispose());

const newName = () => (++count).toString(16).padStart(32, '0');
// Each test comes from somewhere else, or they would use up one limit.
const post = (path, body, from = `192.0.2.${count}`) =>
  fetch(new URL(path, address), { method: 'POST', body, headers: { 'CF-Connecting-IP': from } });

async function wait(name, { answer = true, reply } = {}) {
  const line = new WebSocket(new URL(name, address).href.replace('http', 'ws'));
  const heard = [];
  line.onmessage = ({ data }) => {
    const { id, letter } = JSON.parse(data);
    heard.push(Buffer.from(letter, 'base64'));
    const isRead = typeof answer === 'function' ? answer(heard.length) : answer;
    if (isRead !== null) {
      line.send(JSON.stringify({ id, isRead, letter: reply }));
    }
  };
  await new Promise((done, fail) => Object.assign(line, { onopen: done, onerror: fail }));
  return { line, heard };
}

test('hands a letter to whoever waits for it, and says that it was read', async () => {
  const name = newName();
  const { line, heard } = await wait(name);

  const answer = await post(name, letter);

  assert.equal(answer.status, 204);
  assert.equal(answer.headers.get('Access-Control-Allow-Origin'), '*');
  assert.deepEqual(heard.map((one) => [...one]), [[...letter]]);
  line.close();
});

test('brings back what was written there', async () => {
  const name = newName();
  const { line } = await wait(name, { reply: Buffer.from([9, 0, 255]).toString('base64') });

  const answer = await post(name, letter);

  assert.equal(answer.status, 200);
  assert.deepEqual([...new Uint8Array(await answer.arrayBuffer())], [9, 0, 255]);
  line.close();
});

test('is never a page, whatever somebody has written into an answer', async () => {
  const name = newName();
  const { line } = await wait(name, { reply: Buffer.from('<script>alert(1)</script>').toString('base64') });

  const { headers } = await post(name, letter);

  assert.equal(headers.get('Content-Type'), 'application/octet-stream');
  assert.equal(headers.get('X-Content-Type-Options'), 'nosniff');
  assert.match(headers.get('Content-Security-Policy'), /sandbox/);
  line.close();
});

test('hands on nothing long, and nothing of what could not be read', async () => {
  for (const [answer, bytes] of [[true, 17000], [false, 3]]) {
    const name = newName();
    const { line } = await wait(name, { answer, reply: Buffer.alloc(bytes).toString('base64') });

    assert.equal((await post(name, letter)).status, 404);
    line.close();
  }
});

test('answers a device that makes sure of its line', async () => {
  const line = new WebSocket(new URL(newName(), address).href.replace('http', 'ws'));
  const answer = new Promise((done) => { line.onmessage = ({ data }) => done(data); });
  line.onopen = () => line.send('{}');

  assert.equal(await answer, '{}');
  line.close();
});

test('says when the letter could not be read, and hands on the next one', async () => {
  const name = newName();
  const { line, heard } = await wait(name, { answer: false });

  assert.equal((await post(name, letter)).status, 404);
  assert.equal((await post(name, letter)).status, 404);
  assert.equal(heard.length, 2);
  line.close();
});

test('does not wait for ever for a device that says nothing', async () => {
  const name = newName();
  const { line } = await wait(name, { answer: null });

  assert.equal((await post(name, letter)).status, 404);
  line.close();
});

test('knows which letter an answer is about, after one that nobody answered', async () => {
  const name = newName();
  const { line, heard } = await wait(name, { answer: (count) => (count === 1 ? null : true) });
  assert.equal((await post(name, letter)).status, 404);

  assert.equal((await post(name, letter)).status, 204);
  assert.equal(heard.length, 2);
  line.close();
});

test('hears nothing in words that are none of ours', async () => {
  const name = newName();
  const { line } = await wait(name);
  line.send('?');

  assert.equal((await post(name, letter)).status, 204);
  line.close();
});

test('keeps nothing for a device that comes later, nor for one that has left', async () => {
  const name = newName();
  assert.equal((await post(name, letter)).status, 404);

  const { line, heard } = await wait(name);
  line.close();
  await new Promise((done) => { line.onclose = done; });

  assert.equal((await post(name, letter)).status, 404);
  assert.equal(heard.length, 0);
});

test('has nobody take the place of a device that is still there', async () => {
  const name = newName();
  const { line, heard } = await wait(name, { answer: (count) => count > 1 });

  await assert.rejects(wait(name));

  assert.equal((await post(name, letter)).status, 204);
  assert.deepEqual([...heard.at(-1)], [...letter]);
  line.close();
});

test('gives its place to the first that comes when it does not answer any more', async () => {
  const name = newName();
  const before = await wait(name, { answer: null });

  const [now, other] = await Promise.allSettled([wait(name), wait(name)]);

  assert.deepEqual([now.status, other.status].sort(), ['fulfilled', 'rejected']);
  assert.equal((await post(name, letter)).status, 204);
  assert.equal(before.heard.length, 2);
  (now.value ?? other.value).line.close();
});

test('takes nothing else', async () => {
  const name = newName();
  const { line, heard } = await wait(name);

  assert.equal((await post('/', letter)).status, 404);
  assert.equal((await post(`/${name}0`, letter)).status, 404);
  assert.equal((await fetch(new URL(name, address))).status, 404);
  assert.equal((await post(name, new Uint8Array(0))).status, 404);
  assert.equal((await post(name, new Uint8Array(17000))).status, 413);
  assert.equal(heard.length, 0);
  line.close();
});

test('stops who tries one name after the other', async () => {
  const answers = [];
  for (let i = 0; i < 70; i++) {
    answers.push((await post(newName(), letter, '198.51.100.1')).status);
  }

  assert.equal(answers[0], 404);
  assert.equal(answers.at(-1), 429);
});
