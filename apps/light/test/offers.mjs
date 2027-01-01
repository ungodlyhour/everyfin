// What the player offers over a video and over a channel, and what it says between two episodes, on a pretended TV.
import assert from 'node:assert/strict';
import { clock } from './hands.mjs';
import { ordinary, walk } from './menus_walk.mjs';

const minutes = count => count * 60 * 10000000;
const SPOT = '.between:not([hidden])';
const OFFER = '.offer:not([hidden])';

/** Episodes of [length] minutes with an intro of one. All but the last have another one after them. */
const episodes = (length = 30) => ({ onTv: true, early: clock, reply({ path, json, server }) {
  for (const item of server.library.items.values()) if (item.Type === 'Episode') {
    item.RunTimeTicks = item.Source.RunTimeTicks = minutes(length);
    item.Source.HasSegments = true;
    item.Chapters = ['Opening', 'The harbour'].map((Name, i) => ({ Name, StartPositionTicks: minutes(i * length / 3) }));
  }
  if (!path.startsWith('/MediaSegments/')) return false;
  json({ Items: [{ Type: 'Intro', StartTicks: 0, EndTicks: minutes(1) }] });
  return true;
} });
/** Nobody is asked before the end of one that is so short. */
const SHORT = 8;

const isOn = (app, state = 'playing') => app.wait(`tv.state === '${state}'`);
const offered = ({ all }) => all(OFFER + ' .button');
const isBare = ({ gone }) => gone('.watch.has-bar');

/** Puts the picture of the TV at this second. */
async function goTo(app, second) {
  await app.run(`tv.move(${second * 1000})`);
  await app.rest(700);
}

async function end(app) {
  await goTo(app, SHORT * 60 - 5);
  await app.run('tv.end()');
  await app.see(SPOT);
}

async function playEpisode(app) {
  const { goTo, press, see } = app;
  await goTo('Next up');
  await press('Enter');
  await see('.detail .play.selected');
  await press('Enter');
  await isOn(app);
  // Where the TV has its picture.
  await app.run("document.head.appendChild(document.createElement('style')).textContent = 'html { background: black !important; }'");
}

await walk('The intro and the next episode are offered as in the model', async app => {
  const { find, gone, isLit, press, rest, run, see, shot, text, wait } = app;
  await playEpisode(app);
  await goTo(app, 10);
  await see(OFFER + ' .next');
  await isLit('Skip intro');
  await press('Up');
  await see('.watch.on-line');
  assert.deepEqual([await text('.watch-name'), await text('.watch-title .type-body')], ['Caminandes', 'S1 E2 · Gran Dillama']);
  assert.match(await run("getComputedStyle(document.querySelector('.ground')).webkitMaskImage"), /33\.33/, 'A chapter begins there');
  await shot('skip-with-bar');
  assert.equal(await text('.selected'), null, 'The remote is on the line');
  await press('Up');
  await isLit('Skip intro');
  await shot('skip-with-bar-chosen');
  await press('Down');
  await see('.watch.on-line');
  await press('Escape');
  await isBare(app);
  await rest(8300);
  await gone(OFFER);
  await press('Up');
  await see(OFFER);
  await press('Up', 'Enter');
  await wait('tv.times.slice(-1)[0] === 60000 && tv.time > 62000');
  await gone(OFFER);
  await press('Escape');
  await isBare(app);

  await goTo(app, 1775);
  await see('.offer .art');
  await shot('next');
  assert.match(await text('.offer .type-small'), /^Up next in 0:2\d$/);
  assert.equal(await text('.offer-title'), 'Llamigos');
  await isLit('Play now');
  await press('Right', 'Right');
  await isLit('Hide');
  await shot('next-hide');
  await isBare(app);
  await press('Left', 'Left', 'Up');
  await see('.watch.on-line');
  await shot('next-with-bar');
  await press('Up');
  await isLit('Play now');
  await shot('next-with-bar-chosen');
  await press('Down', 'Down');
  await see('.options .selected');
  await shot('next-with-buttons');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await shot('next-in-menu');
  await press('Escape');
  await isLit('More');
  await press('Escape');
  await isBare(app);
  await isLit('Play now');
  await press('Enter');
  await wait("tv.closes === 1 && tv.state === 'playing'");
  await gone(OFFER);
}, episodes());

/** Chooses this time in More, and lets it go by but for the last of it. */
async function sleepSoon(app) {
  const { choose, find, press, rest, run, see } = app;
  await see('.drawer .selected');
  await find('Down', 'Sleep timer');
  await press('Enter');
  await choose('30 minutes');
  await run(`skip(${29 * 60000 + 10000})`);
  await rest(700);
}

await walk('What comes next is announced, and waits for whoever asks it to', async app => {
  const { gone, isLit, press, rest, run, see, shot, text, wait } = app;
  await playEpisode(app);
  await end(app);
  await see(SPOT + ' .art');
  await shot('upnext');
  assert.match(await text('.between .type-heading'), /^Up next in 0:0\d$/);
  assert.equal(await text('.between-name'), 'Llamigos');
  assert.match(await text('.between .facts'), /^S1 E3 +2016 +8m/);
  await isLit('Play');
  await press('MediaPause', 'Up', 'Down', 'Right', 'Right');
  await isLit('Back');
  await shot('upnext-back');
  await run('skip(60000)');
  await rest(700);
  assert.equal(await run('tv.opens.length'), 1, 'Somebody has asked it to wait');
  assert.equal(await text('.between .type-heading'), 'Next episode');
  await press('Left', 'Enter');
  await wait("tv.opens.length === 2 && tv.state === 'playing'");
  await gone(SPOT);
  await press('Escape', 'Escape');
  await see('.detail .next.selected');
}, episodes(SHORT));

await walk('After hours without a press the next episode asks whether anyone is there', async app => {
  const { isLit, press, rest, run, see, shot, text } = app;
  await playEpisode(app);
  await run('skip(3 * 3600000)');
  await rest(700);
  await end(app);
  await shot('still-watching');
  assert.equal(await text('.between .type-heading'), 'Are you still watching?');
  await isLit('Keep watching');
  await press('Right', 'Enter');
  await see('.detail .next.selected');
}, episodes(SHORT));

await walk('The last minute of the sleep timer is a card over a film and over a channel', async app => {
  const { find, gone, goToPlace, isLit, it, press, rest, run, see, shot, text, wait } = app;
  await playEpisode(app);
  await goTo(app, 90);
  await press('Down');
  await find('Right', 'More');
  await press('Enter');
  await sleepSoon(app);
  await press('Escape');
  await isBare(app);
  await see('.offer .glyph.sleep');
  await shot('sleep');
  await isLit('10 more minutes');
  assert.match(await text('.offer-title'), /^Stops in 0:\d\d$/);
  await press('Enter');
  await gone(OFFER);
  await isOn(app);
  await press('Escape');
  await see('.detail .play.selected');
  await press('Escape');

  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('Enter');
  await see('.live-tv.tuned');
  await isOn(app);
  await rest(5000);
  await press('Enter', 'Down');
  await find('Right', 'More');
  await press('Enter');
  await sleepSoon(app);
  await shot('live-sleep-with-bar');
  await press('Escape');
  await gone('.live-tv.has-bar');
  await shot('live-sleep');
  await isLit('10 more minutes');
  await press('Right', 'Right');
  await isLit('Hide');
  await shot('live-sleep-hide');
  await press('Enter');
  await gone(OFFER);
  await isOn(app);
  await run('skip(60000)');
  await wait("tv.state === 'none'");
  await gone('.live-strip');
}, episodes());

await walk('The sleep timer asks on the page of a song, and only says so anywhere else', async app => {
  const { gone, goToPlace, isLit, press, run, see, shot, text, wait } = app;
  const openMore = async () => {
    for (let i = 0; i < 9 && !await run("!!document.querySelector('.listening .more.selected')"); i++) await press('Right');
    await press('Enter');
    await see('.drawer .selected');
  };
  await goToPlace('Music');
  await see('.library .card.selected');
  await press('Enter');
  await see('.detail .play.selected');
  await press('Enter');
  await see('.listening .playPause.selected');
  await wait('!!document.querySelector("audio, video") || tv.state === "playing"');
  await openMore();
  await sleepSoon(app);
  await press('Escape');
  await see('.listening .offer .glyph.sleep');
  await isLit('10 more minutes');
  await shot('song-sleep');
  await press('Down');
  await see('.song-timeline.selected');
  await press('Up');
  await isLit('10 more minutes');
  await press('Right', 'Enter');
  await gone(OFFER);
  await see('.listening .controls .selected');

  await openMore();
  await sleepSoon(app);
  await press('Escape');
  await isLit('10 more minutes');
  // What stands at the right is behind it.
  const inFront = () => run(`(({ left, right, top, bottom }) => [0.1, 0.5, 0.9].every(part =>
    document.elementFromPoint(left + (right - left) * part, top + (bottom - top) / 2).closest('.offer')))(document.querySelector('${OFFER}').getBoundingClientRect())`);
  await press('Down', 'Down');
  for (let i = 0; i < 9 && !await run("!!document.querySelector('.listening .queue.selected')"); i++) await press('Left');
  await press('Enter');
  await see('.song-side .queue-lines');
  assert.ok(await inFront());
  await shot('song-sleep-queue');
  await press('Enter');
  await gone('.song-side .queue-lines');
  await press('Up', 'Up');
  await isLit('10 more minutes');
  await press('Enter');
  await gone(OFFER);
  await press('Escape');
  await gone('.listening');
  await run('skip(600000)');
  await see('.recording-notice .glyph.sleep');
  assert.match(await text('.recording-notice'), /^Sleep timer\s+Stops in/);
  await shot('song-sleep-elsewhere');
  await see('.detail .play.selected');
}, { early: clock, onTv: true });

await walk('What the TV cannot play is said with what may help', async app => {
  const { all, isLit, press, see, shot } = app;
  await playEpisode(app);
  await press('MediaStop');
  await see('.detail .play.selected');
  await app.run('tv.prepareAsync = (done, failed) => failed({ name: "No" })');
  await press('Enter');
  await see(SPOT + ' .error');
  await shot('failed');
  assert.deepEqual(await all(SPOT + ' .button'), ['Try again', 'Play it another way', 'Send a report']);
  await press('Right', 'Enter');
  await see('.drawer .selected');
  await press('Escape');
  await isLit('Play it another way');
  await press('Escape');
  await see('.detail .play.selected');
}, episodes());
