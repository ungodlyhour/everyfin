// A channel that is on, and everything that lies over it or over the pages of Live TV.
import assert from 'node:assert/strict';
import { clock } from './hands.mjs';
import { ordinary, walk } from './menus_walk.mjs';
import { enter } from './typing.mjs';

let release;
const late = new Promise(resolve => { release = resolve; });
await walk('Live TV finds its place in the bar also while a menu is over Home', async app => {
  const { all, goToPlace, openMenu, press, rest, see } = app;
  assert.ok(!(await all('.navigation .button')).includes('Live TV'));
  await openMenu();
  release();
  await rest(500);
  await press('Escape');
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
}, {
  reply({ path, search, headers, json, server }) {
    if (path !== '/LiveTv/Channels') return false;
    late.then(() => server.answer({ method: 'GET', path, search, headers: new Headers(headers) })).then(answer => json(answer.json));
    return true;
  },
});

const sound = (Index, Language, LocalizedLanguage, Codec) =>
  ({ Type: 'Audio', Index, Language, LocalizedLanguage, Codec, Channels: 2, ChannelLayout: 'stereo' });
const words = (Index, Language, LocalizedLanguage, Codec) =>
  ({ Type: 'Subtitle', Index, Language, LocalizedLanguage, Codec, IsTextSubtitleStream: true, IsExternal: true, SupportsExternalStream: true });

/** What plays has the tracks of the test as well. */
const withTracks = {
  onTv: true,
  reply({ method, path, search, headers, body, json, server, state }) {
    if (!state.tracks || !path.endsWith('/PlaybackInfo')) return false;
    server.answer({ method, path, search, body, headers: new Headers(headers) }).then(({ json: answer }) => {
      answer.MediaSources[0].MediaStreams.push(...state.tracks);
      json(answer);
    });
    return true;
  },
};

await walk('The tracks of what plays begin with the languages of this person, and two of one name say how they differ', async app => {
  const { all, find, goTo, it, press, see, wait } = app;
  const source = Object.assign(it.titles('Spring').Source, { DefaultAudioStreamIndex: 2 });
  source.MediaStreams = [
    ...source.MediaStreams.filter(({ Type }) => Type === 'Video'),
    sound(1, 'fre', 'French', 'aac'), sound(2, 'eng', 'English', 'aac'), sound(3, 'fre', 'French', 'ac3'),
    words(4, 'fre', 'French', 'srt'), words(5, 'eng', 'English', 'srt'), words(6, 'eng', 'English', 'ass'),
  ];
  // It begins with what has the number 1.
  await app.run(`tv.getTotalTrackInfo = () => [{ type: 'VIDEO', index: 0, extra_info: '{}' }, ...[['fr', 2], ['en', 1], ['fr', 3]].map(([language, index]) =>
    ({ type: 'AUDIO', index, extra_info: JSON.stringify({ language, fourCC: 'AACL', channels: '2' }) }))]`);
  const lines = async () => (await all('.drawer .button')).map(line => line.split('\n'));
  await goTo('Continue watching');
  await find('Right', 'Spring');
  await press('Enter');
  await see('.detail .play.selected');
  await press('Enter');
  await wait('tv.state === "playing"');
  await press('Down');
  await see('.options .audio.selected');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await lines(), [['English, stereo'], ['French, stereo', 'AAC'], ['French, stereo (2)', 'AC3']]);
  await press('Escape', 'Right', 'Enter');
  await see('.drawer .selected');
  assert.deepEqual(await lines(), [['Off'], ['English', 'SRT · In a file of its own'], ['English (2)', 'ASS · In a file of its own'], ['French']]);
}, { onTv: true });

/** Turns on what is on now, and goes to the list beside the picture. */
async function tuneIn({ find, goToPlace, it, press, see, wait }) {
  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('Enter');
  await see('.live-tv.tuned');
  await wait('tv.state === "playing"');
  return show;
}

await walk('A channel goes on below the options of a series, a description and the page for somebody else', async app => {
  const { all, choose, find, gone, isLit, it, lit, openMenu, press, rest, run, see, shot, text, toast, type, wait } = app;
  const sam = it.server.people.find(person => person.Name === 'Sam');
  const isOn = async () => assert.equal(await run('tv.state'), 'playing');
  const show = await tuneIn(app);
  await press('Up');
  await see('.channel-list .selected');
  await openMenu();
  await choose("What's coming up");
  await see('.channel-page .planned');
  await press('Right');
  for (let i = 0; i < 30 && !(await lit()).includes(show.later); i++) await press('Down'), await rest(100);
  await openMenu();
  await choose('Record the series');
  await see('.planned.selected .plan');

  await openMenu();
  await choose('Series recording options');
  await see('.rule .rule-option.selected');
  await shot('rule-over');
  await isOn();
  for (let i = 0; i < 9 && !(await lit()).startsWith('Keep'); i++) await press('Down');
  const kept = await lit();
  await press('Enter');
  await see('.drawer .selected');
  await press('Down', 'Enter');
  await wait(async () => (await lit())?.startsWith('Keep') && await lit() !== kept);
  assert.equal((await all('.rule')).length, 1);
  await press('Right');
  await see('.rule .planned.selected');
  await press('Enter');
  await see('.programme .hero .button.selected');
  await press('Up', 'Enter');
  await see('.story');
  await shot('story-over');
  await press('Escape');
  await see('.programme .story-stop.selected');
  await press('Escape');
  await see('.rule .planned.selected');
  await press('Left');
  await find('Down', "Don't record the series");
  await press('Enter');
  await see('.asking .selected');
  await press('Right', 'Enter');
  await toast("The series won't be recorded");
  await gone('.rule');
  await wait(async () => (await lit())?.includes(show.later));
  await isOn();

  await press('Left');
  await find('Down', 'More');
  await press('Enter');
  await choose("Put on somebody's home page");
  await see('.care .care-place.selected');
  await shot('care-over');
  await isOn();
  await press('Enter');
  await find('Down', 'A few words with it');
  await press('Enter');
  await enter({ press, type, see }, 'Tonight');
  await isLit('Tonight');
  await press('Down', 'Enter');
  await gone('.care');
  await wait(() => it.asked.some(({ who, body }) => who === sam.Id && body?.words === 'Tonight'));
  await see('.channel-page .selected');
  await press('Escape');
  await see('.live-tv.tuned .channel-list .selected');
  await isOn();
}, {
  onTv: true,
  reply({ path, state, server }) {
    if (path === '/UserViews') {
      state.care.looksAfter = true;
      state.helpers[server.people.find(({ Name }) => Name === 'Sam').Id] = [server.people.find(({ Name }) => Name === 'Alex').Id];
    }
    return false;
  },
});

const SILENT = 'Nothing is coming from this channel yet. Trying again';

/** Channels whose streams the server refuses with an error of its own, for as long as the test says so. */
const withSilence = {
  onTv: true,
  reply({ path, state, send }) {
    if (!state.silent || !path.endsWith('.m3u8')) return false;
    send(state.silent);
    return true;
  },
};

await walk('A channel that nothing comes from says so while it is asked again, and what to expect in the end', async app => {
  const { all, find, goToPlace, it, press, run, see, shot, text, toast, wait } = app;
  const show = ordinary(it);
  it.silent = 500;
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('Enter');
  await toast(SILENT);
  await shot('silent-asked-again');
  await wait(async () => (await text('.live-tv'))?.includes('Nothing is coming from this channel right now. It may be back later.'));
  assert.ok(!(await all('.recording-notice .toast-words')).some(words => words === SILENT || words.includes('convert')));
  assert.notEqual(await run('tv.state'), 'playing');
  const edge = (where, side) => run(`document.querySelector('.live-strip ${where}').getBoundingClientRect().${side}`);
  assert.ok(await edge('.live-message', 'bottom') < await edge('.live-info', 'top'));
  await shot('silent-in-the-end');

  it.silent = null;
  await press('Enter');
  await wait('tv.state === "playing"');
  assert.ok(!(await text('.live-tv')).includes('Nothing is coming'));
}, withSilence);

await walk('What is said of a channel that nothing comes from is not over the next one', async app => {
  const { all, find, goToPlace, it, press, see, text, toast, wait } = app;
  it.silent = 500;
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', ordinary(it).now);
  await press('Enter');
  await toast(SILENT);
  const before = await text('.live-strip .eyebrow');
  it.silent = null;
  await press('PageUp');
  await wait('tv.state === "playing"');
  assert.notEqual(await text('.live-strip .eyebrow'), before);
  assert.ok(!(await all('.recording-notice .toast-words')).includes(SILENT));
}, withSilence);

const setHidden = isHidden => `Object.defineProperty(document, 'hidden', { configurable: true, value: ${isHidden} });
  document.dispatchEvent(new Event('visibilitychange'));`;

await walk('A channel goes on below the titles and the people that somebody looks at from a programme', async app => {
  const { choose, find, openMenu, press, run, see, shot, wait } = app;
  const isOn = async () => assert.equal(await run('tv.state'), 'playing');
  const openDetails = async () => {
    await openMenu();
    await choose('Details');
  };
  await tuneIn(app);
  await press('Up');
  await see('.channel-list .selected');
  await openMenu();
  await choose("What's coming up");
  await see('.channel-page .planned');
  await press('Right', 'Down');
  await openDetails();
  await see('.programme .hero .button.selected');
  await wait(async () => (await app.all('.programme .row-title')).includes('More like this'));
  await find('Down', 'Spring');
  await press('Enter');
  await see('.detail:not(.programme) .play.selected');
  await shot('title-over');
  await isOn();
  // The people lie over that again.
  await press('Up');
  for (let i = 0; i < 3 && !await run('!!document.querySelector(".detail:not(.programme) .corner.selected")'); i++) await press('Up');
  await press('Enter');
  await choose('Manage people');
  await see('.people .selected');
  await isOn();
  await press('Escape');
  await see('.detail:not(.programme) .corner.selected');
  await press('Down', 'Escape');
  await see('.programme .card.selected');
  assert.equal(await run(`document.querySelectorAll('.programme').length`), 1);
  await openMenu();
  await choose('Mark as watched');
  await see('.programme .card.selected .badge.watched');
  await isOn();
  await press('Escape');
  await see('.channel-page .planned.selected');
  await isOn();

  // What plays itself takes the place of the channel, and the way back leads to the programme.
  await openDetails();
  await see('.programme .hero .button.selected');
  await find('Down', 'Spring');
  await openMenu();
  await choose('Play');
  await see('.watch');
  await wait('tv.state === "playing"');
  assert.equal(await run(`document.querySelectorAll('.live-tv, .programme').length`), 0);
  await app.leaveVideo();
  await see('.programme .card.selected');
  await press('Escape');
  await see('.channel-page .planned.selected');
}, {
  onTv: true,
  reply({ path, search, headers, body, json, server, state }) {
    if (!path.endsWith('/Similar')) return false;
    server.answer({ method: 'GET', path: '/Items/' + state.titles('Spring').Id, search: '', body, headers: new Headers(headers) })
      .then(({ json: film }) => json({ Items: [film], TotalRecordCount: 1, StartIndex: 0 }));
    return true;
  },
});

await walk('A channel below the people hears the keys for playing, and is given back when the TV shows something else', async app => {
  const { choose, find, openMenu, press, run, see, wait } = app;
  const isOn = state => wait(`tv.state === '${state}'`);
  await tuneIn(app);
  await press('Up');
  await see('.channel-list .selected');
  await openMenu();
  await choose("What's coming up");
  await see('.channel-page .selected');
  for (let i = 0; i < 6 && !await run("!!document.querySelector('.corner.selected')"); i++) await press('Up');
  await press('Enter');
  await see('.who .selected');
  await find('Down', 'Manage people');
  await press('Enter');
  await see('.people .selected');
  await press('MediaPlayPause');
  await isOn('paused');
  await press('MediaPlayPause');
  await isOn('playing');
  await run(setHidden(true));
  await isOn('none');
  await wait("!document.querySelector('.live-tv.tuned')");
  await run(setHidden(false));
  await see('.people .selected');
  await press('Escape');
  await see('.channel-page .corner.selected');
}, { onTv: true });

await walk('The keys for playing are for the channel, whatever lies over it', async app => {
  const { choose, find, gone, openMenu, press, run, see, wait } = app;
  const isOn = state => wait(`tv.state === '${state}'`);
  const show = await tuneIn(app);
  await press('Up');
  await see('.channel-list .selected');
  await openMenu();
  await press('MediaPlayPause');
  await isOn('paused');
  await press('MediaPlayPause');
  await isOn('playing');
  await choose("What's coming up");
  await see('.channel-page .planned');
  await press('MediaPlayPause');
  await isOn('paused');
  await press('MediaPlayPause');
  await isOn('playing');
  await press('Right');
  await see('.planned.selected');
  await press('Down', 'Enter');
  await see('.programme .hero .selected');
  await press('MediaPlayPause');
  await isOn('paused');
  await press('MediaStop');
  await isOn('none');
  await see('.programme .hero .selected');
  await press('Escape', 'Escape');
  await gone('.channel-page');
  await see('.live-list .selected');
  assert.ok(await run('!document.querySelector(".live-tv.tuned")'));

  // Where it began on a card, that is what comes after the page.
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  await app.goTo('On now');
  await find('Right', show.now);
  await press('Enter');
  await isOn('playing');
  await press('Up');
  await see('.channel-list .selected');
  await openMenu();
  await choose("What's coming up");
  await see('.channel-page .planned');
  await press('MediaStop');
  await isOn('none');
  await see('.channel-page .selected');
  await press('Escape');
  await see('.home .card.selected');
}, { onTv: true });

await walk('A channel has the buttons of the other apps, and only those that lead somewhere', async app => {
  const { find, isLit, it, press, run, see, wait } = app;
  const names = () => run(`Array.from(document.querySelectorAll('.live-buttons .button'), button => button.title)`);
  const plain = ['Channels', 'Channel number', 'Record', 'Guide', 'Add to favourites', 'More'];
  const show = await tuneIn(app);
  await press('Enter');
  assert.deepEqual(await names(), plain);

  it.tracks = [sound(2, 'fre', 'French', 'aac'), words(3, 'eng', 'English', 'srt')];
  await press('PageUp');
  await wait(async () => (await names()).includes('Audio'));
  assert.deepEqual(await names(), ['Channels', 'Channel number', show.channel, 'Record', 'Guide', 'Audio', 'Subtitles', 'Add to favourites', 'More']);
  await press('Enter', 'Down');
  await isLit('Channels');
  await find('Right', 'Subtitles');
  await press('Enter');
  await see('.drawer .selected');
  await isLit('Off');
  await press('Escape');
  await isLit('Subtitles');

  // So little behind that nobody would notice, there is nothing to go to.
  await press('Up', 'Enter');
  await wait('tv.state === "paused"');
  assert.ok(!(await names()).includes('Go to live'));
  await run('sleep(25000)');
  await wait(async () => (await names())[0] === 'Go to live');
  await press('Down');
  await isLit('Subtitles');
  await press(...Array(9).fill('Left'));
  await isLit('Go to live');
}, { ...withTracks, early: clock });

/** Everything as large as it can be. */
const large = `{ const read = Storage.prototype.getItem;
Storage.prototype.getItem = function (key) { return key.endsWith('/display_size') ? 'largest' : read.call(this, key); }; }`;

await walk('The buttons of a channel keep their names, and move along where there is no room for all', async app => {
  const { it, lit, press, rest, run, shot, wait } = app;
  const look = () => run(`Array.from(document.querySelectorAll('.live-buttons .button'), button => {
    const { left, right } = button.getBoundingClientRect();
    return { left, right, isLit: button.matches('.selected'), isCut: button.scrollWidth > button.clientWidth };
  })`);
  const width = await run('innerWidth');
  it.tracks = [sound(2, 'fre', 'French', 'aac'), words(3, 'eng', 'English', 'srt')];
  await tuneIn(app);
  await press('PageUp');
  await wait(`!!document.querySelector('.live-buttons .live-audio') && tv.state === 'playing'`);
  await press('Enter', 'Down', 'Right');
  await wait(`!!document.querySelector('.live-number.selected')`);
  const [sign, button] = await run(`['.live-number .glyph', '.live-number'].map(one => getComputedStyle(document.querySelector(one)).color)`);
  assert.equal(sign, button, 'The sign of the keypad is as dark as that of the others');
  for (; await lit() !== 'More'; await press('Right'), await rest(300)) {
    const all = await look();
    assert.ok(!all.some(({ isCut }) => isCut), 'A name is cut off');
    assert.ok(all.some(({ isLit, left, right }) => isLit && left > 0 && right < width), 'The remote is out of sight');
  }
  const all = await look();
  assert.ok(all[0].left < 0 && all.at(-1).right < width, 'There is no room for all');
  await shot('channel-buttons-large');
  await press('Up', 'Down');
  await app.isLit('More');
  assert.deepEqual(await look(), all);
}, { ...withTracks, early: large });

await walk('Back puts away what is over a channel, and then ends it', async app => {
  const { gone, isLit, press, run, see, wait } = app;
  await tuneIn(app);
  await see('.live-tv.has-bar');
  await press('Escape');
  await gone('.live-tv.has-bar');
  assert.equal(await run('tv.state'), 'playing');
  await press('Enter', 'Escape');
  await gone('.live-tv.has-bar');
  assert.equal(await run('tv.state'), 'playing');
  await press('Escape');
  await wait('tv.state === "none"');
  await see('.guide .live-cell.selected');

  // While it stands still its controls stay, so they are not in the way.
  await press('Enter');
  await see('.live-tv.tuned');
  await wait('tv.state === "playing"');
  await press('MediaPause');
  await wait('tv.state === "paused"');
  await press('Escape');
  await wait('tv.state === "none"');

  // The last minute before it goes to sleep has the remote as soon as they are gone.
  await press('Enter');
  await see('.live-tv.tuned');
  await wait('tv.state === "playing"');
  await press('Enter', 'Down');
  await app.find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await app.choose('Sleep timer');
  await app.choose('30 minutes');
  await press('Escape');
  await run('sleep(29.5 * 60000)');
  await isLit('10 more minutes');
  await press('PageUp');
  await see('.live-tv.has-bar');
  await wait('tv.state === "playing"');
  await press('Escape');
  await isLit('10 more minutes');
  assert.equal(await run('tv.state'), 'playing');
}, { onTv: true, early: clock });

await walk('A channel has the same menu as a film, and goes to sleep in time', async app => {
  const { choices, choose, find, gone, press, run, see, shot, text, wait } = app;
  const openMore = async () => {
    if (!await run('!!document.querySelector(".live-buttons .live-more.selected")')) {
      await press('Enter', 'Down');
      await find('Right', 'More');
    }
    await press('Enter');
    await see('.drawer .selected');
  };
  const detail = async name => {
    await openMore();
    await find('Down', name);
    const words = await text('.drawer .selected .option-detail');
    await press('Escape');
    await see('.live-buttons .live-more.selected');
    return words;
  };
  const hasNoOffer = '!document.querySelector(".offer:not([hidden])")';
  await tuneIn(app);
  await openMore();
  const all = await choices();
  assert.deepEqual(all.slice(all.indexOf('Quality')), ['Quality', 'Picture size', 'Subtitle timing and style', 'Sleep timer',
    'Play on another device', 'Switch person', "Don't note what I watch", 'How it is played', 'Playback information']);
  await shot('more-channel');
  await choose("Don't note what I watch");
  assert.equal(await detail("Don't note what I watch"), 'On');

  await openMore();
  await choose('Sleep timer');
  await choose('30 minutes');
  assert.match(await detail('Sleep timer'), /^Stops in 30m/);
  await press('Escape');
  await run('sleep(29.5 * 60000)');
  await see('.offer:not([hidden]) .selected');
  assert.match(await text('.offer-title'), /^Stops in 0:\d\d$/);
  await shot('sleep-channel');
  await press('Enter');
  await wait(hasNoOffer);
  await run('sleep(10 * 60000)');
  await see('.offer:not([hidden]) .selected');
  await press('Escape');
  await wait(hasNoOffer);
  assert.equal(await run('tv.state'), 'playing', 'Back is for the question and not for the channel');
  await run('sleep(40000)');
  await wait('tv.state === "none"');
  await gone('.live-tv.tuned');
  await see('.guide .live-cell.selected');
}, { onTv: true, early: clock });
