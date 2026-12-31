const keys = { PageUp: 33, PageDown: 34, Enter: 13, Escape: 27, Left: 37, Up: 38, Right: 39, Down: 40, MediaPlayPause: 179, MediaStop: 178, MediaTrackNext: 176, MediaTrackPrevious: 177 };
for (let i = 0; i <= 9; i++) keys[i] = 48 + i;

/** A remote for the [page] of a browser, and eyes for what is on it. */
export function handsOn(page) {
  const run = code => page.run(code);
  const send = (type, name, more = {}) => {
    const key = keys[name] >= 37 && keys[name] <= 40 ? 'Arrow' + name : String(name);
    const code = /^\d$/.test(name) ? 'Digit' + name : key;
    return page.send('Input.dispatchKeyEvent', { type, key, code, windowsVirtualKeyCode: keys[name] ?? 0, ...more });
  };
  async function press(...names) {
    for (const name of names) {
      await send('keyDown', name);
      await send('keyUp', name);
    }
  }
  async function wait(condition, limit = 10000) {
    const end = Date.now() + limit;
    do {
      if (page.problems.length) throw new Error(page.problems.join('\n'));
      if (typeof condition === 'function' ? await condition() : await run(condition)) return;
      await run('new Promise(requestAnimationFrame)');
    } while (Date.now() < end);
    throw new Error('Not seen: ' + condition + '\n' + (await run('document.body.innerText')).slice(0, 600));
  }
  return {
    run,
    press,
    wait,
    down: name => send('keyDown', name),
    repeat: name => send('keyDown', name, { autoRepeat: true }),
    up: name => send('keyUp', name),
    async type(text) {
      for (const key of text) {
        await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key, text: key });
        await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key });
      }
    },
    see: selector => wait(`document.querySelector(${JSON.stringify(selector)}) !== null`),
    gone: selector => wait(`document.querySelector(${JSON.stringify(selector)}) === null`),
    text: selector => run(`(one => one && one.innerText.trim())(document.querySelector(${JSON.stringify(selector)}))`),
    all: selector => run(`Array.from(document.querySelectorAll(${JSON.stringify(selector)}), one => one.innerText.trim())`),
    says: text => wait(`document.body.innerText.includes(${JSON.stringify(text)})`),
    rest: time => run(`new Promise(done => setTimeout(done, ${time}))`),
  };
}
