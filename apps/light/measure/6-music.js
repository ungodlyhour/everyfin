lightTrial('music', async ({ press, until, memory }) => {
  const has = query => !!document.querySelector(query);
  await lightBar(until, '[data-library="music"]');
  const albums = await until('Enter', () => has('.library.shelves .card.selected'));
  const album = await until('Enter', () => has('.song-line') && has('.button.selected'));
  for (let i = 0; i < 9 && !has('.song-line.selected'); i++) await press('Right');
  const [song, songPage] = await Promise.all([
    until('Enter', () => has('.music-strip .playing')),
    until(null, () => has('.listening .selected')),
  ]);
  const listening = memory();
  await until('Back', () => has('.song-line.selected'));
  await until('Back', () => has('.library.shelves .card.selected'));
  await lightHome(until);
  const pattern = ['Right', 'Right', 'Left', 'Left', 'Down', 'Right', 'Left', 'Down', 'Up', 'Up'];
  const moves = await press(...pattern, ...pattern, ...pattern, ...pattern);
  const playing = has('.music-strip .playing');
  for (let i = 0; i < 30 && !has('.home .bar .selected'); i++) await press('Up');
  await until('Up', () => has('.music-strip.selected'));
  await until('Enter', () => has('.listening'));
  const isOn = words => document.querySelector('.listening .selected').textContent.includes(words);
  for (let i = 0; i < 9 && !has('.controls .more.selected'); i++) await press('Right');
  await until('Enter', () => has('.item-menu .selected'));
  for (let i = 0; i < 20 && !isOn('Stop the music'); i++) await press('Down');
  await until('Enter', () => !has('.music-strip'));
  await until('Down', () => has('.home .card.selected'));
  return { albums, album, songPage, song, listening, playing, ...moves };
});
