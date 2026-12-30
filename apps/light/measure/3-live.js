lightTrial('live', async ({ press, hold, until, sleep, memory }) => {
  const one = selector => document.querySelector(selector);
  const live = Array.from(document.querySelectorAll('.home .bar .button')).find(b => b.textContent === 'Live TV');
  if (!live) return { available: false };
  let up = 0;
  while (!one('.bar .selected') && ++up <= 50) await press('Up');
  const places = Array.from(live.parentNode.children);
  const across = places.indexOf(live) - places.indexOf(one('.bar .selected'));
  const moves = n => Array(Math.abs(n)).fill(n > 0 ? 'Right' : 'Left');
  await press(...moves(across));
  await until('Enter', () => one('.guide .selected'));
  const channels = await until('Back', () => one('.channels .selected .live-current').textContent !== '…');
  const guide = await until('Right', () => one('.guide .live-cell.selected') &&
    Array.from(document.querySelectorAll('.live-cell')).every(cell => cell.textContent !== '…'));
  const rounds = [];
  const keys = [];
  for (const key of ['Down', 'Right', 'Left', 'Up']) keys.push(...Array(15).fill(key));
  for (let i = 0; i < 3; i++) {
    const response = await hold(...keys);
    await sleep(700);
    rounds.push({ response, memory: memory(), cells: document.querySelectorAll('.live-cell').length });
  }
  for (let i = 0; i < 2 && one('.guide'); i++) await until('Back', () => true);
  const moving = () => {
    const video = one('video');
    return video ? video.currentTime > 0 : webapis.avplay.getCurrentTime() > 0;
  };
  let firstMovement = null;
  try {
    firstMovement = await until('Enter', () => one('.live-strip') && (one('.live-buttons .selected') || moving()), 180000);
    if (one('.live-buttons .selected')) firstMovement = null;
  } finally {
    await until('Back', () => one('.channels'));
    await until('Back', () => one('.home .card.selected'));
  }
  return { channels, guide, rounds, firstMovement };
});
