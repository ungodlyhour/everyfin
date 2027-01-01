lightTrial('search', async ({ until, memory }) => {
  const one = selector => document.querySelector(selector);
  const selected = () => one('.keyboard .selected');
  await lightBar(until, '.bar [data-search]');
  const open = await until('Enter', selected);
  const placeOf = key => {
    const line = key.parentNode;
    return { row: Array.from(line.parentNode.children).indexOf(line), column: Array.from(line.children).indexOf(key) };
  };
  const move = async direction => {
    const last = selected();
    await until(direction, () => selected() !== last);
  };
  const goTo = async letter => {
    const target = placeOf(one('.keyboard .button[title="' + letter + '"]'));
    while (placeOf(selected()).row !== target.row) await move(placeOf(selected()).row < target.row ? 'Down' : 'Up');
    while (placeOf(selected()).column !== target.column) await move(placeOf(selected()).column < target.column ? 'Right' : 'Left');
  };
  const start = performance.now();
  const word = 'maps';
  for (const letter of word.slice(0, -1)) {
    await goTo(letter);
    const last = one('.field').textContent;
    await until('Enter', () => one('.field').textContent !== last);
  }
  await goTo(word.slice(-1));
  const results = await until('Enter', () => one('.search.ready'));
  const typing = Math.round(performance.now() - start);
  const found = memory();
  await lightHome(until);
  return { open, typing, results, found };
});
