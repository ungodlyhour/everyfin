// The title trial leaves Home on the film. Use one with a text track and enough room to wind.
lightTrial('watch', async ({ press, until, memory }) => {
  const find = selector => document.querySelector('.watch ' + selector);
  const has = selector => !!document.querySelector(selector);
  const list = () => find('.drawer:not([hidden]) .selected');
  const first = () => has('.watch.moving') || (has('video') && document.querySelector('video').played.length > 0);
  const read = () => {
    const value = memory();
    value.at = Math.round(performance.now());
    return value;
  };
  const choose = async () => {
    await press('Down');
    if (!find('.subtitles.selected')) await press('Right');
    return until('Enter', list);
  };
  const result = {};
  try {
    await until('Enter', () => has('.detail .play.selected'));
    result.firstMovement = await until('Enter', first);
    result.film = read();
    await choose();
    if (!find('.choices .button:nth-child(2)')) throw Error('No subtitles on this film');
    if (find('.choices .button:first-child.selected')) {
      await press('Down');
      await until('Enter', () => !list());
    } else {
      await press('Back');
      await until('Back', () => !find('.options .selected'));
    }
    await until(null, () => !has('.has-bar') && has('.watch'));
    result.bar = await until('Up', () => has('.has-bar'));
    const startOfPresses = window.results.length;
    const jumps = [];
    for (let i = 0; i < 10; i++) {
      const start = performance.now();
      const right = parseFloat(find('.elapsed').style.width) < 50;
      const answer = await press(right ? 'Right' : 'Left');
      await until(null, () => !find('.bubble:not([hidden])') && !has('.watch.seeking'));
      jumps.push({ ms: answer.p95, landed: Math.round(performance.now() - start) });
    }
    result.jumps = jumps;
    result.list = await choose();
    const lines = Array.from(document.querySelectorAll('.watch .choices .button'));
    let at = lines.indexOf(list()), step = 1;
    const keys = Array.from({ length: 10 }, () => {
      if (!lines[at + step]) step = -step;
      at += step;
      return step > 0 ? 'Down' : 'Up';
    });
    result.arrows = await press(...keys);
    const timings = window.results.slice(startOfPresses).map(hit => hit.ms).filter(Boolean).sort((a, b) => a - b);
    result.p95 = timings[Math.ceil(timings.length * .95) - 1];
    result.withControls = read();
    result.words = !!find('.captions span');
    await press('Back');
    await until('Back', () => !find('.options .selected'));
    return result;
  } finally {
    for (let i = 0; i < 5 && has('.watch'); i++) await until('Back', () => true);
    if (has('.watch') || has('.loading')) await until(null, () => has('.detail'));
    if (has('.detail')) await until('Back', () => has('.home .card.selected'));
  }
});
