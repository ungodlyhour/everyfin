// In apps/light with a fresh scratch directory in $OUT, run
// dart compile js -O2 test/player/browser.dart -o "$OUT/browser.js"
// dart compile js -O2 -DTRIAL_MP4=https://test.invalid/a.mp4 -DTRIAL_HLS=https://test.invalid/a.m3u8 -DTRIAL_POST=https://test.invalid/result lib/src/player/trial.dart -o "$OUT/trial.js"
// node test/player/chromium.mjs "$CHROME" "$OUT"
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {EventEmitter, once} from 'node:events';

const [, , binary, out] = process.argv;
const chrome = spawn(binary, [
  '--headless', '--disable-gpu', '--disable-background-networking', '--disable-dev-shm-usage',
  '--no-sandbox', '--remote-debugging-pipe', '--user-data-dir=' + out + '/data', 'about:blank'
], {stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe']});

// The old DevTools protocol wraps messages to a page in a second message to the browser.
const events = new EventEmitter();
let buffer = '', serial = 0;
function receive(message) {
  if (message.method === 'Target.receivedMessageFromTarget') return receive(JSON.parse(message.params.message));
  if (message.method === 'Runtime.exceptionThrown') console.error(message.params.exceptionDetails);
  events.emit(message.id || message.method, message);
}
chrome.stdio[4].setEncoding('utf8').on('data', data => {
  buffer += data;
  const messages = buffer.split('\0');
  buffer = messages.pop();
  for (const line of messages) receive(JSON.parse(line));
});
let sessionId;
async function send(method, params = {}) {
  const id = ++serial;
  const message = JSON.stringify({id, method, params});
  const answer = once(events, String(id));
  chrome.stdio[3].write((sessionId ? JSON.stringify({
    id: ++serial, method: 'Target.sendMessageToTarget', params: {sessionId, message}
  }) : message) + '\0');
  const [response] = await answer;
  assert.ifError(response.error);
  return response.result;
}
async function evaluate(expression) {
  const {result, exceptionDetails} = await send('Runtime.evaluate', {expression, returnByValue: true, awaitPromise: true});
  assert.ifError(exceptionDetails);
  return result.value;
}
async function advance(until) {
  for (let i = 0; i < 1000; i++) {
    if (!await evaluate(`advance(${until})`)) return;
  }
  throw Error('The clock did not stop');
}

// Sample what the browser actually composited. The measuring canvas never enters the page.
async function centre() {
  const {data} = await send('Page.captureScreenshot');
  return evaluate(`new Promise(resolve => {
    const image = new Image();
    image.onload = () => {
      const context = document.createElement('canvas').getContext('2d');
      context.drawImage(image, -640, -360);
      resolve(Array.from(context.getImageData(0, 0, 1, 1).data));
    };
    image.src = "data:image/png;base64,${data}";
  })`);
}
async function run(name, failures = false) {
  sessionId = null;
  const {targetId} = await send('Target.createTarget', {url: 'about:blank'});
  ({sessionId} = await send('Target.attachToTarget', {targetId}));
  await send('Runtime.enable');
  await send('Emulation.setDeviceMetricsOverride', {width: 1280, height: 720, deviceScaleFactor: 1, mobile: false});
  await send('Emulation.setDefaultBackgroundColorOverride', {color: {r: 21, g: 190, b: 85, a: 1}});
  await evaluate(`document.body.innerHTML='<div id="frame" style="position:fixed;top:12px;left:30px;width:640px;height:360px"></div>';
    document.body.style.background = 'rgb(180,30,45)';
    window.failures = window.single = ${failures};`);
  assert.deepEqual(await centre(), [180, 30, 45, 255]);
  await evaluate(readFileSync(new URL('fake_av_play.js', import.meta.url), 'utf8'));
  await evaluate(readFileSync(out + '/' + name + '.js', 'utf8') + '\nvoid 0');
  await advance(1000);
  if (name === 'trial') {
    assert.equal(await evaluate('document.querySelectorAll("object").length'), 1);
    assert.deepEqual(await centre(), [21, 190, 85, 255]);
    await advance(52000);
  } else {
    // Reading a Response body can finish on a later browser turn. Only then
    // does the player schedule preparation on the test clock.
    while (!await evaluate('result.status || result.errors.length')) await advance(1000);
  }
  const result = await evaluate('result');
  console.log(name, failures ? 'with failures' : 'normal', JSON.stringify(result.report || result.status));
  assert.deepEqual(result.errors, []);
  assert.equal(await evaluate('document.querySelectorAll("object").length'), 0);
  assert.deepEqual(await centre(), [180, 30, 45, 255]);
  if (name === 'trial') {
    assert.equal(result.exited, true);
    assert.deepEqual(result.files, ['file:///motion.mp4', 'https://test.invalid/a.mp4', 'https://test.invalid/a.m3u8']);
    assert.equal(result.report.capabilities.uhdPanel, true);
    assert.equal(result.report.capabilities.platform, '5.5');
    assert.deepEqual(result.frames, Array(3).fill([0, 0, 1920, 1080]));
    const films = result.report.films;
    assert.deepEqual(films.map(f => f.source), ['local', 'mp4', 'hls']);
    for (const film of films) {
      if (failures && film.source === 'mp4') {
        assert.equal(film.error, 'NetworkError');
      } else if (failures && film.source === 'hls') {
        assert.equal(film.error, 'AVPlayNoProgress');
        assert.equal(film.firstMovementMs, null);
        assert.equal(film.positionsMs.beforeSeek, 0);
        assert.equal(film.positionsMs.finish, film.positionsMs.seek);
      } else {
        assert.equal(film.error, undefined);
        assert.ok(film.firstMovementMs > 0 && film.firstMovementMs < 1000);
        const p = film.positionsMs;
        assert.equal(p.pause, p.resume);
        assert.equal(p.seek, 2000);
        assert.ok(p.beforeSeek >= 3875 && p.pause >= 6875 && p.finish >= 11750);
      }
    }
    assert.equal(JSON.stringify(result.report).includes('test.invalid'), false);
  } else {
    assert.equal(result.status, 'ok');
    assert.deepEqual(result.frames[0], [45, 18, 960, 540]);
    assert.deepEqual(result.registrations, failures ? [['MediaPlayPause'], ['2']] : [['MediaPlayPause', '2']]);
    assert.deepEqual(result.steps.slice(0, 5), ['play', 1000, 2000, 'AUDIO5', 'TEXT8']);
  }
}

const timeout = setTimeout(() => {
  chrome.kill();
  throw Error('Chromium stopped responding');
}, 30000);
try {
  console.log((await send('Browser.getVersion')).product);
  for (const name of ['trial', 'browser']) {
    await run(name);
    await run(name, true);
  }
} finally {
  clearTimeout(timeout);
  chrome.kill();
}
