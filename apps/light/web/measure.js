// Included only in a measurement widget. All times are milliseconds since navigation.
(function () {
  'use strict';
  const now = () => Math.round(performance.now());
  const marks = window.marks = {};
  const presses = window.results = [];
  const frames = window.frameTimes = [];
  const errors = [];
  // Whoever only wants to know whether the walks still find their way has no need to wait as long.
  const hurry = window.lightHurry || 1;
  const sleep = ms => new Promise(done => setTimeout(done, ms / hurry));
  const frame = () => new Promise(requestAnimationFrame);
  const painted = async () => { await frame(); await frame(); };
  const first = name => { if (!(name in marks)) marks[name] = now(); };
  const read = ask => { try { return ask(); } catch (_) { return null; } };
  const memory = () => ({
    heapBytes: read(() => performance.memory.usedJSHeapSize),
    freeBytes: read(() => tizen.systeminfo.getAvailableMemory()),
  });
  // No titles, addresses, server replies or details of who signed in.
  const error = kind => { if (errors.length < 20) errors.push({ at: now(), kind }); };
  window.addEventListener('error', event => error(event.target.tagName || 'script'), true);
  window.addEventListener('unhandledrejection', () => error('rejection'));
  const log = console.error;
  console.error = function () { error('app'); log.apply(console, arguments); };

  let pending, started = false, counting = false;
  // Each part of the app adds a trial in measure/<part>.js. They run one after the other once Home is measured.
  const trials = [];
  window.lightTrial = (step, run) => trials.push({ step, run });
  painted().then(() => first('splash'));
  window.lightMark = event => {
    if (event === 'page' && !marks.page) painted().then(() => first('page'));
    if (event === 'focus' && pending && pending.focus === undefined) {
      const press = pending;
      press.focus = now() - press.start;
      painted().then(() => { press.ms = now() - press.start; });
    }
    if (event === 'home' && !started) {
      first('rows');
      // Some servers have no covers at all.
      setTimeout(() => {
        if (!started) { error('no picture'); begin(); }
      }, 10000);
    }
  };
  document.addEventListener('load', async event => {
    const image = event.target;
    if (started || !image.matches || !image.matches('.home .card .art') || !image.naturalWidth) return;
    if (image.decode) {
      try { await image.decode(); } catch (_) { return; }
    }
    await painted();
    if (!started && document.body.contains(image)) {
      first('picture');
      begin();
    }
  }, true);

  function count() {
    if (counting) {
      frames.push(now());
      requestAnimationFrame(count);
    }
  }
  const codes = { Left: 37, Up: 38, Right: 39, Down: 40, Enter: 13, Back: 10009 };
  for (let digit = 0; digit < 10; digit++) codes[digit] = 48 + digit;
  const pattern = ['Right','Right','Right','Left','Left','Left','Down','Down','Down','Down',
    'Up','Up','Up','Up','Right','Left','Down','Right','Left','Up'];
  function tap(key, repeat = false, release = true) {
    for (const type of release ? ['keydown', 'keyup'] : ['keydown']) {
      const code = codes[key] >= 37 && codes[key] <= 40 ? 'Arrow' + key : key;
      const event = new KeyboardEvent(type, { key: code, code, bubbles: true, cancelable: true,
        repeat: repeat && type === 'keydown', which: codes[key], keyCode: codes[key] });
      if (!event.keyCode) {
        for (const name of ['keyCode', 'which']) Object.defineProperty(event, name, { value: codes[key] });
      }
      (document.activeElement || document.body).dispatchEvent(event);
    }
  }
  async function move(key) {
    const press = pending = { key, start: now() };
    presses.push(press);
    tap(key);
    while (!press.ms && now() - press.start < 1900) await frame();
    pending = null;
    await sleep(Math.max(150, 360 - (now() - press.start)));
    press.end = now();
  }

  function speed(hits, direction) {
    let intervals = 0, duration = 0;
    for (const press of hits) {
      if (!direction.test(press.key)) continue;
      const times = frames.filter(t => t >= press.start && t < press.end);
      for (let i = 1; i < times.length; i++) {
        intervals++;
        duration += times[i] - times[i - 1];
      }
    }
    return duration ? Math.round(1000 * intervals / duration) : null;
  }

  async function begin() {
    started = true;
    await sleep(5000);
    const before = memory();
    counting = true;
    requestAnimationFrame(count);
    for (let i = 0; i < 100 / hurry; i++) await move(pattern[i % pattern.length]);
    counting = false;
    await sleep(600);
    const report = window.summary = {
      step: 'home',
      model: read(() => webapis.productinfo.getModelCode()) || read(() => webapis.productinfo.getModel()),
      firmware: read(() => webapis.productinfo.getFirmware()),
      software: navigator.userAgent,
      marks, ...score(presses), before, after: memory(), errors: errors.splice(0),
    };
    send(report);
    for (const { step, run } of trials) {
      const facts = { step, before: memory() };
      try { Object.assign(facts, await run(hands)); } catch (problem) { facts.stopped = String(problem.message || problem).slice(0, 200); }
      send(Object.assign(facts, { after: memory(), errors: errors.splice(0) }));
    }
    send({ step: 'end' });
  }

  function score(some) {
    const hits = some.filter(p => p.ms);
    const times = hits.map(p => p.ms).sort((a, b) => a - b);
    const n = times.length;
    return {
      presses: some.length, hits: n,
      mean: n ? Math.round(times.reduce((a, b) => a + b, 0) / n) : null,
      p50: n ? Math.round((times[(n - 1) >> 1] + times[n >> 1]) / 2) : null,
      p95: times[Math.ceil(n * .95) - 1] || null, worst: times[n - 1] || null,
      frames: frames.length, rows: speed(hits, /Right|Left/), page: speed(hits, /Down|Up/),
    };
  }

  function send(report) {
    const xhr = new XMLHttpRequest();
    xhr.open('POST', REPORT_URL);
    // A simple cross-origin request can reach a recorder that only understands POST.
    xhr.setRequestHeader('Content-Type', 'text/plain;charset=UTF-8');
    xhr.send(JSON.stringify(report));
  }

  // What a trial has for hands and eyes.
  const hands = {
    sleep, memory,
    /** Ten repeats a second. The next press doesn't wait for a paint. */
    async hold(...keys) {
      const hits = [];
      frames.length = 0;
      counting = true;
      requestAnimationFrame(count);
      for (const [i, key] of keys.entries()) {
        const press = pending = { key, start: now() };
        hits.push(press);
        tap(key, key === keys[i - 1], key !== keys[i + 1]);
        pending = null;
        await sleep(Math.max(0, 100 - (now() - press.start)));
        press.end = now();
      }
      await painted();
      counting = false;
      return score(hits);
    },
    /** The keys one after the other, and how quickly the highlight answered. */
    async press(...keys) {
      const from = presses.length;
      frames.length = 0;
      counting = true;
      requestAnimationFrame(count);
      for (const key of keys) await move(key);
      counting = false;
      return score(presses.slice(from));
    },
    /** One key whose answer is another page or a film, and the milliseconds until [ask] is true. */
    async until(key, ask, limit = 30000) {
      const start = now();
      if (key) await tap(key);
      while (!read(ask)) {
        if (now() - start > limit) throw new Error('never: ' + String(ask).slice(0, 120));
        await frame();
      }
      await painted();
      return now() - start;
    },
  };
})();
