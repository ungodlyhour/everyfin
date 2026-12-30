// Start each trial at the same place even when earlier trials took a different route.
async function lightBar(until, selector) {
  const get = query => document.querySelector(query);
  const at = () => get('.navigation .selected');
  for (let i = 0; !at() && i < 30; i++) {
    const last = get('.home .selected');
    await until('Up', () => get('.home .selected') !== last);
  }
  const target = () => get(selector);
  if (!target()) throw Error('Missing library');
  while (target() !== at()) {
    const last = at();
    await until(last.compareDocumentPosition(target()) & 4 ? 'Right' : 'Left', () => last !== at());
  }
}

lightTrial('library', async ({ until, sleep, memory }) => {
  const selected = () => document.querySelector('.grid .card.selected');
  await lightBar(until, '[data-library="movies"]');
  const open = await until('Enter', selected);
  const size = Number(document.querySelector('.count').textContent.replace(/[^0-9]/g, ''));
  const times = [];
  // Repeat while held, without the long rest for pictures between separate presses.
  for (const direction of ['Down', 'Right', 'Down', 'Left', 'Down', 'Right', 'Down', 'Left', 'Down', 'Right']) {
    const key = 'Arrow' + direction;
    const keyCode = { Left: 37, Right: 39, Down: 40 }[direction];
    const send = (type, repeat) => {
      const event = new KeyboardEvent(type, { key, code: key, keyCode, which: keyCode, repeat, bubbles: true, cancelable: true });
      if (!event.keyCode) Object.defineProperty(event, 'keyCode', { value: keyCode });
      document.body.dispatchEvent(event);
    };
    for (let i = 0; i < 6; i++) {
      const last = selected();
      const start = performance.now();
      send('keydown', i > 0);
      await until(null, () => selected() && selected() !== last);
      const ms = Math.round(performance.now() - start);
      times.push(ms);
      await sleep(Math.max(0, 90 - ms));
    }
    send('keyup', false);
  }
  times.sort((a, b) => a - b);
  const moving = memory();
  await until('Right', () => document.querySelector('.letter.selected'));
  for (const letter of 'ABCDEFGHIJKLM') {
    await until('Down', () => document.querySelector('.letter.selected').textContent === letter);
  }
  const jump = await until('Enter', () => Array.from(document.querySelectorAll('.grid .card')).some(card => /^M/.test(card.textContent)));
  await until('Left', selected);
  const cards = document.querySelectorAll('.grid .card').length;
  await until('Back', () => document.querySelector('.home .card.selected'));
  return { size, open, presses: times.length, p95: times[56], worst: times[59], moving, jump, cards };
});
