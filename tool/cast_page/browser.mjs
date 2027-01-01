// Drives a browser over its own line for that, from Chromium 70 on.
import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { constants, tmpdir } from 'node:os';
import { join } from 'node:path';

export const sleep = (time) => new Promise((done) => setTimeout(done, time));
// Their profiles are thrown away, so none of them needs the store for passwords of whoever runs them. They wait for it if it is locked.
const flags = ['--headless', '--no-sandbox', '--mute-audio', '--disable-gpu', '--no-first-run', '--hide-scrollbars', '--password-store=basic'];
/** So much of what it has said last is worth reading. */
const SAID = 600;
/** In milliseconds. Nothing here takes so long, so the browser hangs. */
const ANSWERS = 90000;
const free = ['--autoplay-policy=no-user-gesture-required', '--ignore-certificate-errors', '--remote-debugging-port=0',
  // No test meets anybody on the web.
  '--host-resolver-rules=MAP meet.everyfin.org ~NOTFOUND'];

/** What ends each browser that is open. One that outlived its test would ask for the server of that again and again, and come
 * to whichever test has the same port later. */
const ends = new Set();
process.once('exit', () => { for (const end of ends) end(); });
for (const signal of ['SIGHUP', 'SIGINT', 'SIGTERM']) process.once(signal, () => process.exit(128 + constants.signals[signal]));

/** Opens [url] in the browser at [path]. [early] runs before anything of the page does. [more] are switches of the browser. */
export async function openBrowser(path, url, { width = 1920, height = 1080, early, more = [] } = {}) {
  const home = mkdtempSync(join(tmpdir(), 'cast-page-'));
  const child = spawn(path, [...flags, ...free, ...more, `--window-size=${width},${height}`, `--user-data-dir=${home}`, 'about:blank'], {
    stdio: ['ignore', 'ignore', 'pipe'],
    // They form a group, which can be ended as one.
    detached: true,
    // It puts a socket there, and the path of one may not be long.
    cwd: home,
    env: { ...process.env, TMPDIR: '.' },
  });
  const kill = () => {
    try {
      process.kill(-child.pid, 'SIGKILL');
    } catch {
      // It has ended by itself.
    }
  };
  // Its helpers write into the folder for a moment longer than it does itself.
  const clear = () => rmSync(home, { recursive: true, force: true, maxRetries: 10, retryDelay: 100 });
  const end = () => {
    kill();
    clear();
  };
  ends.add(end);
  let said = '';
  const gone = new Promise((done, fail) => {
    child.once('error', fail).once('exit', (code, signal) => fail(new Error(`${path} has ended (${signal || code}): ${said.slice(-SAID)}`)));
  });
  // Whoever waits for something of it hears that.
  gone.catch(() => {});
  const place = await new Promise((done, fail) => {
    gone.catch(fail);
    child.stderr.on('data', (data) => {
      said += data;
      const [, found] = said.match(/listening on ws:\/\/([^/]+)/) || [];
      if (found) done(found);
    });
  });
  let tab;
  while (!tab) {
    await sleep(50);
    tab = (await (await fetch(`http://${place}/json`)).json()).find(({ type }) => type === 'page');
  }
  const page = await openTab(tab.webSocketDebuggerUrl, { path, url, width, height, early, gone });

  return {
    ...page,
    pid: child.pid,
    /** Another tab of the same browser, which comes to the front. The first one stays in sight when this is in a window [isBeside] it. */
    async openTab(url, { isBeside = false } = {}) {
      const { targetId } = await page.send('Target.createTarget', { url: 'about:blank', newWindow: isBeside });
      const tab = await openTab(`ws://${place}/devtools/page/${targetId}`, { path, url, width, height, early, gone });
      return { ...tab, close: () => tab.send('Page.close') };
    },
    async close() {
      kill();
      await gone.catch(() => {});
      clear();
      ends.delete(end);
    },
  };
}

/** Has the tab at [address] show [url]. [gone] fails once the browser at [path] is not there any more. */
async function openTab(address, { path, url, width, height, early, gone }) {
  const line = new WebSocket(address);
  await new Promise((done) => line.addEventListener('open', done));

  /** What the page has asked for, what it has written into its log, and what went wrong in it. */
  const [asked, logged, problems] = [[], [], []];
  const answers = new Map();
  const events = {
    'Network.requestWillBeSent': ({ request }) => asked.push(request.url),
    'Log.entryAdded': ({ entry }) => logged.push(`${entry.text} ${entry.url || ''}`),
    'Runtime.consoleAPICalled': ({ args }) => logged.push(args.map(({ value, description }) => value || description).join(' ')),
    'Runtime.exceptionThrown': ({ exceptionDetails: { exception, text } }) => problems.push((exception && exception.description) || text),
  };
  line.addEventListener('message', ({ data }) => {
    const { id, method, params, result, error } = JSON.parse(data);
    if (events[method]) events[method](params);
    if (id) answers.get(id)(result || error);
    answers.delete(id);
  });
  let count = 0;
  const send = (method, params = {}) => {
    const answer = new Promise((done, fail) => {
      answers.set(++count, done);
      setTimeout(fail, ANSWERS, new Error(`${path} says nothing to ${method}`)).unref();
      line.send(JSON.stringify({ id: count, method, params }));
    });
    return Promise.race([answer, gone]);
  };
  for (const part of ['Page', 'Runtime', 'Network', 'Log']) await send(`${part}.enable`);
  await send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
  if (early) await send('Page.addScriptToEvaluateOnNewDocument', { source: early });
  await send('Page.navigate', { url });

  return {
    asked,
    logged,
    problems,
    send,
    async run(code) {
      const { result, exceptionDetails } = await send('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true });
      if (exceptionDetails) throw new Error(`${code}: ${JSON.stringify(exceptionDetails).slice(0, 300)}`);
      // Between two pages there is nobody to ask.
      return result?.value;
    },
    async shoot(file) {
      writeFileSync(file, Buffer.from((await send('Page.captureScreenshot', { format: 'png' })).data, 'base64'));
    },
  };
}
