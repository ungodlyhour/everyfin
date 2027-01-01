lightTrial('live', async ({ press, hold, until, sleep, memory }) => {
  const one = selector => document.querySelector(selector);
  const all = selector => Array.from(document.querySelectorAll(selector));
  const live = all('.home .bar .button').find(place => place.textContent === 'Live TV');
  if (!live) return { available: false };
  live.setAttribute('data-live', '');
  await lightBar(until, '[data-live]');
  await until('Enter', () => one('.guide .live-track .selected'));
  while (!one('.sub-bar .selected')) await press('Up');
  const tab = () => one('.sub-bar .selected').textContent;
  while (tab() !== 'Channels') {
    const last = tab();
    await until('Right', () => tab() !== last);
  }
  const channels = await until('Down', () => one('.channels .live-current') && all('.channels .live-current').every(now => now.textContent !== '…'));
  await until('Down', () => one('.channels .live-row.selected'));
  const guide = await until('Right', () => one('.guide .live-cell.selected') && all('.live-cell').every(cell => cell.textContent !== '…'));
  const rounds = [];
  const keys = [];
  for (const key of ['Down', 'Right', 'Left', 'Up']) keys.push(...Array(15).fill(key));
  for (let i = 0; i < 3; i++) {
    const response = await hold(...keys);
    await sleep(700);
    rounds.push({ response, memory: memory(), cells: all('.live-cell').length });
  }
  for (let i = 0; i < 30 && !one('.station.selected'); i++) await press('Left');
  const moving = () => {
    const video = one('video');
    return video ? video.currentTime > 0 : webapis.avplay.getCurrentTime() > 0;
  };
  let firstMovement = null;
  try {
    firstMovement = await until('Enter', () => one('.live-strip') && (one('.live-buttons .selected') || moving()), 180000);
    if (one('.live-buttons .selected')) firstMovement = null;
  } finally {
    for (let i = 0; i < 3 && one('.live-strip'); i++) await until('Back', () => true);
    await lightHome(until);
  }
  return { channels, guide, rounds, firstMovement };
});
