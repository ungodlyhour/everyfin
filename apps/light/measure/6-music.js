lightTrial('music', async ({ press, until, memory }) => {
  const has = query => !!document.querySelector(query);
  await lightBar(until, '[data-library="music"]');
  const albums = await until('Enter', () => has('.library.shelves .card.selected'));
  const album = await until('Enter', () => has('.song.selected'));
  const [song, songPage] = await Promise.all([
    until('Enter', () => has('.music-strip.playing')),
    until(null, () => has('.listening .selected')),
  ]);
  const listening = memory();
  await until('Back', () => has('.song.selected'));
  await until('Back', () => has('.library.shelves .card.selected'));
  await until('Back', () => has('.home .card.selected'));
  const pattern = ['Right', 'Right', 'Left', 'Left', 'Down', 'Right', 'Left', 'Down', 'Up', 'Up'];
  const moves = await press(...pattern, ...pattern, ...pattern, ...pattern);
  const playing = has('.music-strip.playing');
  for (let i = 0; i < 30 && !has('.home .bar .selected'); i++) await press('Up');
  await until('Up', () => has('.music-strip.selected'));
  await until('Enter', () => has('.listening'));
  await press('Right', 'Right', 'Right', 'Right', 'Enter');
  for (let i = 0; i < 6; i++) await press('Down');
  await until('Enter', () => !has('.music-strip'));
  await until('Down', () => has('.home .card.selected'));
  return { albums, album, songPage, song, listening, playing, ...moves };
});
