// What waits on this TV while somebody watches it on another one.
import assert from 'node:assert/strict';
import { clock } from './hands.mjs';
import { walk } from './titles_walk.mjs';

const NAME = 'Gran Dillama';
const LENGTH = 10 * 60 * 10000000;

/** An episode that is on since four minutes, from the page of its season. The TV goes off then, or it is only paused. */
const waits = (what, { isOff }, steps) => walk(what, 'Series 1', async (app, it) => {
  const { press, reads, rest, run, see, wait } = app;
  await reads('.season .entry.selected', NAME);
  await press('Enter');
  await see('.detail .play.selected');
  await press('Enter');
  await wait("tv.state === 'playing'");
  await run('tv.move(240000)');
  // The app looks twice a second where the player is.
  await rest(700);
  if (isOff) {
    await run('visible(false)');
    await wait("tv.state === 'none'");
  } else {
    await press('MediaPause');
    await wait("tv.state === 'paused'");
    // It asks the server once what that makes of the place.
    await rest(1700);
  }
  await wait(() => it.noteOf(NAME).minute === 4);
  const starts = it.starts.length;
  const back = async () => {
    if (!isOff) return;
    // Whoever is back within a moment waits for nothing.
    await run('sleep(3600000)');
    await run('visible(true)');
  };
  await steps({ ...app, back }, it);
  assert.ok(it.starts.length <= starts + 1);
}, {
  onTv: true,
  early: clock,
  adapt: recorded => recorded.items.filter(item => item.Type === 'Episode').forEach(item => { item.RunTimeTicks = item.Source.RunTimeTicks = LENGTH; }),
});

await Promise.all([true, false].flatMap(isOff => {
  const when = isOff ? 'on a TV that was off' : 'on a TV that was only paused';
  return [
    waits(`What was finished elsewhere is over ${when}, and stays watched`, { isOff }, async ({ back, gone, press, reads, rest, run, see }, it) => {
      const starts = it.starts.length;
      await it.stopElsewhere(NAME, 9.9);
      await back();
      await gone('.watch');
      await see('.detail .selected');
      assert.equal(await run('tv.state'), 'none');
      await rest(1000);
      assert.deepEqual(it.noteOf(NAME), { isPlayed: true, minute: 0 });
      assert.equal(it.starts.length, starts, 'The server hears of no new start');
      await press('Escape');
      await reads('.season .entry.selected', 'Llamigos');
    }),
    waits(`What was watched further elsewhere waits there ${when}, and says so`, { isOff }, async ({ all, back, press, run, see, wait }, it) => {
      await it.stopElsewhere(NAME, 7);
      await back();
      const says = async () => (await all('.toast-words')).includes('Picks up where you stopped on another device');
      // Nobody has to be there yet where it was only paused.
      if (isOff) await wait(says);
      await wait(async () => Math.round(await run('tv.time') / 60000) === 7);
      await see('.has-bar .paused');
      if (!isOff) assert.equal(await says(), false);
      await press('MediaPlay');
      await wait("tv.state === 'playing'");
      await wait(says);
      assert.equal(it.noteOf(NAME).minute, 7);
    }),
  ];
}));
