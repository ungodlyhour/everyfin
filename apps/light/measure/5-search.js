lightTrial('search', async ({ until, memory }) => {
  const selected = () => document.querySelector('.keyboard .selected');
  await lightBar(until, '.bar [data-search]');
  const open = await until('Enter', selected);
  const move = async direction => {
    const last = selected();
    await until(direction, () => selected() !== last);
  };
  if (selected().textContent !== 'A') {
    for (let i = 0; i < 3; i++) await move('Down');
    await until('Enter', () => selected().textContent === 'A');
  }
  const start = performance.now();
  for (const steps of ['DDD', 'URRR', 'RR', 'ULLL']) {
    for (const step of steps) await move(({ D: 'Down', U: 'Up', R: 'Right', L: 'Left' })[step]);
    if (steps !== 'ULLL') {
      const last = document.querySelector('.field').textContent;
      await until('Enter', () => document.querySelector('.field').textContent !== last);
    }
  }
  const results = await until('Enter', () => document.querySelector('.search.ready'));
  const typing = Math.round(performance.now() - start);
  const found = memory();
  await until('Back', () => document.querySelector('.home .bar .selected'));
  return { open, typing, results, found };
});
