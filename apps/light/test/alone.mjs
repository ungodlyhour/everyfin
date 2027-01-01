// No test meets what another one left behind. A page whose test has gone asks for its server again and again, and comes to
// whichever test has that port by then.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { connect } from 'node:net';
import { openBrowser, sleep } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';

if (process.argv[2]) {
  console.log((await openBrowser(process.env.BROWSER, 'about:blank')).pid);
  if (process.argv[2] === 'fails') throw Error('This is what the test is about');
  await sleep(60000);
}

const isThere = pid => { try { return process.kill(pid, 0); } catch { return false; } };
for (const how of ['fails', 'takes too long']) {
  const child = spawn(process.execPath, [...process.execArgv, process.argv[1], how], { stdio: ['ignore', 'pipe', 'ignore'] });
  const [pid] = (await once(child.stdout, 'data')).map(Number);
  if (how !== 'fails') child.kill();
  await once(child, 'exit');
  for (let i = 0; i < 50 && isThere(pid); i++) await sleep(100);
  assert.ok(!isThere(pid), `The browser of a test that ${how} ends with it`);
}

const server = await serve(process.env.LIGHT_BUILD, 0, { sample: true });
server.http.on('upgrade', (_, socket) => socket.write('HTTP/1.1 101 Switching Protocols\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n\r\n'));
const line = connect(new URL(server.origin).port, '127.0.0.1', () => line.write('GET /socket HTTP/1.1\r\nHost: here\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n\r\n'));
await once(line, 'data');
server.close();
await Promise.race([once(line, 'close'), sleep(3000)]);
assert.ok(line.destroyed, 'The server lets go of every line');
console.log('A test that has ended leaves no browser and no line behind');
