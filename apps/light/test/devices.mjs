// What plays on another TV, and how that is controlled from here.
import assert from 'node:assert/strict';
import { ordinary, walk } from './menus_walk.mjs';
import { enter } from './typing.mjs';

const COMMANDS = ['MoveUp', 'MoveDown', 'MoveLeft', 'MoveRight', 'Select', 'Back', 'SendString', 'DisplayMessage', 'GoHome', 'SetVolume',
  'Mute', 'Unmute', 'SetRepeatMode', 'SetShuffleQueue', 'SetAudioStreamIndex', 'SetSubtitleStreamIndex'];

/** A TV in the bedroom that does what it is told, and notes it. */
function answerAsBedroom({ path, method, search, body, json, send, server, state }) {
  state.told ??= [];
  const bed = state.bed ??= {
    Id: 'bed', DeviceId: 'bed', DeviceName: 'Bedroom', Client: 'Jellyfin Web', UserId: server.people[0].Id, UserName: server.people[0].Name,
    SupportsRemoteControl: true, SupportedCommands: COMMANDS, PlayState: { CanSeek: true, VolumeLevel: 50, IsMuted: false },
  };
  state.find ??= id => [...server.library.all, ...server.recorded.channels, ...server.recordings.made.map(one => server.recordings.describe(one))].find(one => one.Id === id);
  state.report ??= () => { for (const line of state.lines) line.say({ MessageType: 'Sessions', Data: state.isGone ? [] : [bed] }); };
  const query = new URLSearchParams(search);
  const change = (fields = {}) => {
    Object.assign(bed.PlayState, fields);
    send(204);
    setTimeout(state.report, 50);
  };
  if (path === '/Sessions' && method === 'GET') return json(state.isGone ? [] : [bed]), true;
  if (!path.startsWith('/Sessions/bed/')) return false;
  const order = path.slice('/Sessions/bed/'.length);
  if (order === 'Playing') {
    const ids = query.get('itemIds').split(',');
    const item = state.find(ids[Number(query.get('startIndex') ?? 0)]);
    state.told.push(`${query.get('playCommand')} ${item.Name} of ${ids.length}`);
    const { Source: source, ...facts } = item;
    bed.NowPlayingItem = { ...facts, MediaStreams: source?.MediaStreams ?? [] };
    change({ PositionTicks: Number(query.get('startPositionTicks') ?? 0), IsPaused: false });
  } else if (order === 'Command') {
    const { Name, Arguments: words = {} } = body;
    state.told.push([Name, ...Object.values(words)].join(' '));
    change(Name === 'SetVolume' ? { VolumeLevel: Number(words.Volume) } : Name === 'SetRepeatMode' ? { RepeatMode: words.RepeatMode } : {});
  } else {
    state.told.push(order.replace('Playing/', ''));
    if (order === 'Playing/Stop') delete bed.NowPlayingItem;
    change(order === 'Playing/Pause' ? { IsPaused: true } : order === 'Playing/Unpause' ? { IsPaused: false } : {});
  }
  return true;
}

await walk('A film goes to another TV, which is controlled from here, and comes back', async app => {
  const { all, choices, choose, down, find, gone, goTo, it, openMenu, press, run, see, shot, text, type, up, wait } = app;
  const told = words => wait(() => it.told.at(-1)?.startsWith(words));
  await goTo('Continue watching');
  await find('Right', 'Spring');
  await openMenu();
  assert.equal((await choices())[5], 'Play on another device');
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).length === 2);
  assert.deepEqual(await all('.drawer .option-words'), ['This TV', 'Bedroom\nJellyfin Web']);
  await shot('devices');
  await choose('Bedroom');
  await see('.remote-controls .other-time.selected');
  await told('PlayNow Spring of 1');
  assert.ok(await run('!document.querySelector(".watch")'), 'Nothing plays here');
  await wait(async () => (await text('.other-at')).startsWith('6:0'));
  await shot('control');
  await press('Up');
  await see('.remote-controls .corner.selected');
  await press('Down');
  await see('.remote-controls .other-time.selected');
  await press('Enter');
  await told('Pause');
  await press('Right');
  assert.ok((await text('.other-time .aim')).startsWith('6:'));
  await told('Seek');
  await press('Down');
  assert.equal(await run('document.querySelector(".selected").title'), 'Play');
  await press(...Array(7).fill('Right'), 'Enter');
  await told('SetVolume 55');
  await wait(async () => (await text('.other-level')) === 'Volume 55%');
  await press('Down');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await choices(), ['Repeat', 'Shuffle', 'Use this remote there', 'Type text there', 'Send a message', 'Go to home']);
  await press('Enter');
  await told('SetRepeatMode RepeatAll');
  await wait(async () => (await text('.drawer .selected')).includes('Everything in the queue'));
  await shot('control-more');
  await choose('Use this remote there');
  await see('.pad');
  await press('Left');
  await told('MoveLeft');
  await shot('control-pad');
  await press('Enter');
  await told('Select');
  await down('Enter');
  await told('Back');
  await up('Enter');
  await press('Escape');
  await choose('Send a message');
  await see('.typing .selected');
  assert.ok(await run("document.querySelector('.typing').offsetWidth === document.querySelector('#screen').offsetWidth"), 'The form covers the page');
  await shot('control-message');
  await enter({ press, type, see }, 'Supper');
  await told('DisplayMessage Message from Alex Supper');
  await press('Escape', 'Escape');
  await gone('.remote-controls');
  await see('.home .card.selected');
  await press('Enter');
  await see('.detail .actions .selected');
  await press('Enter');
  await see('.remote-controls');
  assert.ok(await run('!document.querySelector(".watch")'), 'It still goes there');
  await find('Down', 'Continue on this TV');
  await press('Enter');
  await told('Stop');
  await see('.watch');
  await press('Escape');
  await see('.detail .actions .selected');
}, { reply: answerAsBedroom });

await walk('Whoever lets go of another TV plays here again', async app => {
  const { all, choose, find, gone, goToPlace, it, press, see, shot, text, wait } = app;
  await goToPlace('Playlists');
  await see('.grid .card.selected');
  await press('Enter');
  await see('.playlist .entry.selected');
  await press('Enter');
  await see('.listening .controls .selected');
  await wait(async () => (await text('.listening .heading')) !== '');
  const song = await text('.listening .heading');
  await press(...Array(4).fill('Right'), 'Enter');
  await see('.drawer .selected');
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).length === 2);
  await choose('Bedroom');
  await see('.remote-controls .other-main .square');
  await gone('.listening');
  assert.match(it.told[0], new RegExp(`^PlayNow ${song} of \\d+$`), 'What plays here moves there with all that follows');
  await find('Down', 'Queue');
  await press('Enter');
  await see('.drawer .selected');
  await shot('control-queue');
  await press('Escape');
  await find('Down', 'Continue on this TV');
  await find('Right', 'Disconnect');
  await press('Enter');
  await gone('.remote-controls');
  await see('.playlist .entry.selected');
  await press('Enter');
  await see('.listening .controls .selected');
}, { reply: answerAsBedroom });

/** Sends what is lit to the bedroom, and comes back to the page it was on. */
async function send({ all, choose, gone, openMenu, press, see, wait }) {
  await openMenu();
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await choose('Bedroom');
  await see('.remote-controls .selected');
  await press('Escape');
  await gone('.remote-controls');
}

await walk('The keys for playing are for the other TV on every page here', async app => {
  const { find, gone, goTo, goToPlace, it, press, rest, see, wait } = app;
  const told = (...words) => wait(() => it.told.slice(-words.length).join() === words.join());
  await goTo('Continue watching');
  await find('Right', 'Spring');
  await send(app);
  await see('.home .card.selected');
  await find('Left', 'Sintel').catch(() => find('Right', 'Sintel'));
  await press('MediaPlayPause');
  await told('PlayNow Spring of 1', 'Pause');
  await press('Enter');
  await see('.detail .actions .selected');
  await rest(1200);
  await press('MediaPlayPause');
  await told('PlayNow Spring of 1', 'Pause', 'Unpause');
  await press('MediaTrackNext', 'MediaStop');
  await told('Unpause', 'Stop');
  await rest(1200);
  await press('MediaPlayPause');
  await told('Stop', 'PlayNow Sintel of 1');
  await see('.remote-controls');
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('MediaPlayPause');
  await told('PlayNow Sintel of 1', 'Pause');
  await press('Enter');
  await see('.remote-controls');
  await told('Pause', `PlayNow ${show.channel} of 1`);
  await press('Escape');
  await gone('.remote-controls');
  await rest(1200);
  await press('MediaPlayPause');
  await told(`PlayNow ${show.channel} of 1`, 'Pause');
  await press('Down');
  await rest(1200);
  await press('MediaPlayPause');
  await wait(() => /^PlayNow/.test(it.told.at(-1)) && !it.told.at(-1).includes(show.channel));
}, { reply: answerAsBedroom });

await walk('The list of devices stays when what is below it changes', async app => {
  const { all, choose, goTo, it, leaveVideo, openMenu, press, rest, run, see, text, wait } = app;
  await goTo('Continue watching');
  await press('MediaPlayPause');
  await see('.watch');
  await rest(1000);
  let answer;
  it.held = new Promise(done => { answer = done; });
  await leaveVideo();
  await see('.home .card.selected');
  await openMenu();
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await press('Down');
  answer();
  await rest(1500);
  assert.equal(await text('.drawer .selected .option-label'), 'Bedroom');
  await press('Enter');
  await see('.remote-controls .selected');
  assert.match(it.told[0], /^PlayNow .* of 1$/);
  await press('Escape');
  await see('.home .card.selected');
  assert.ok(await run('!document.querySelector(".drawer")'));
}, {
  reply(data) {
    const { path, state, method, search, headers, body, server, json } = data;
    if (answerAsBedroom(data)) return true;
    if (!state.held || path !== '/UserItems/Resume') return false;
    state.held.then(() => server.answer({ method, path, search, body, headers: new Headers(headers) })).then(({ json: found }) => json(found));
    return true;
  },
});

await walk('A channel of the six places goes to the other TV as well', async app => {
  const { leaveVideo, all, choose, down, find, gone, it, press, run, see, up, wait } = app;
  const told = words => wait(() => it.told.at(-1)?.startsWith(words));
  await press(0);
  await find('Down', 'Films');
  await press('Down', 'Right');
  await see('.large-list .large-card.selected, .large-list .card.selected');
  await down('Enter');
  await see('.drawer .selected');
  await up('Enter');
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await choose('Bedroom');
  await see('.remote-controls .selected');
  for (let i = 0; i < 5 && !await run('!!document.querySelector(".six-name")'); i++) {
    await press('Escape');
    await app.rest(600);
  }
  await press(2);
  await told('PlayNow Northlight of 1');
  await see('.remote-controls .selected');
  assert.ok(await run('!document.querySelector(".watch")'), 'There is nothing to see of it here');
  await press('Escape');
  await see('.six-name');
  await press(2);
  await see('.remote-controls .selected');
  await find('Down', 'Continue on this TV');
  await press('Enter');
  await told('Stop');
  await see('.simple-watch');
  await wait('tv.state === "playing"');
  await leaveVideo();
  await see('.six-name');
  await gone('.watch');
}, { on: true, onTv: true, start: '.six-name', reply: answerAsBedroom });

await walk('A TV that is switched off is let go of', async app => {
  const { all, choose, gone, goTo, it, openMenu, see, wait } = app;
  await goTo('Continue watching');
  await openMenu();
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).length === 2);
  await choose('Bedroom');
  await see('.remote-controls');
  delete it.bed.NowPlayingItem;
  it.report();
  await app.says('Nothing is playing there');
  await app.shot('control-idle');
  it.isGone = true;
  it.report();
  // The server can miss it for a moment.
  await wait(async () => (await all('.recording-notice .toast-words')).includes('Bedroom is no longer connected'), 20000);
  await gone('.remote-controls');
  await see('.home .card.selected');
}, { reply: answerAsBedroom });

await walk('A TV that is switched off while somebody is with the people is let go of once they come back', async app => {
  const { all, choose, find, gone, goTo, it, openMenu, press, rest, run, see, text, wait } = app;
  await goTo('Continue watching');
  await openMenu();
  await choose('Play on another device');
  await wait(async () => (await all('.drawer .option-label')).length === 2);
  await choose('Bedroom');
  await see('.remote-controls .selected');
  for (let i = 0; i < 9 && !await run("!!document.querySelector('.corner.selected')"); i++) await press('Up'), await rest(60);
  await press('Enter');
  await see('.who .selected');
  await find('Down', 'Manage people');
  await press('Enter');
  await see('.people .selected');
  it.isGone = true;
  it.report();
  await wait(async () => (await all('.recording-notice .toast-words')).includes('Bedroom is no longer connected'), 20000);
  await see('.people .selected');
  assert.equal((await all('.selected')).length, 1);
  await press('Escape');
  await gone('.people');
  await gone('.remote-controls');
  await wait("!!document.querySelector('.home .card.selected')");
  assert.equal((await all('.selected')).length, 1);
}, { reply: answerAsBedroom });

await walk('What is on here goes to another TV from the menu over it, and a channel as well', async app => {
  const { all, choose, find, gone, goTo, goToPlace, it, press, run, see, shot, text, wait } = app;
  const sendToBedroom = async () => {
    await choose('Play on another device');
    await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
    await shot('devices-' + (it.told?.length ?? 0));
    await choose('Bedroom');
    await see('.remote-controls .selected');
  };
  await goTo('Continue watching');
  await press('Enter');
  await see('.detail .actions .selected');
  await press('Enter');
  await see('.watch');
  await wait('tv.state === "playing"');
  await press('Down');
  await see('.options .button.selected');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await sendToBedroom();
  assert.equal(it.told[0], 'PlayNow Spring of 1');
  assert.ok(await run('!document.querySelector(".watch")'), 'It has gone from here');
  await press('Escape');
  await see('.detail .actions .selected');
  await press('Escape');
  await see('.home .card.selected');
  await press('Up', 'Left', 'Left', 'Enter');
  await see('.who .selected');
  await find('Down', 'Play on another device');
  assert.equal(await text('.who .selected .option-detail'), 'Bedroom');
  await shot('person-panel');
  await press('Enter');
  await wait(async () => (await all('.drawer .option-label')).includes('Bedroom'));
  await choose('Bedroom');
  await see('.remote-controls .selected');
  await find('Down', 'Continue on this TV');
  await find('Right', 'Disconnect');
  await press('Enter');
  await gone('.remote-controls');
  const show = ordinary(it);
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await press('Enter');
  await see('.live-tv.tuned');
  await wait('tv.state === "playing"');
  await press('Enter', 'Down');
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await sendToBedroom();
  assert.match(it.told.at(-1), /^PlayNow .* of 1$/);
  await shot('control-channel');
  await press('Escape');
  await see('.guide .live-cell.selected');
  await press('Enter');
  await see('.remote-controls .selected');
  assert.ok(await run('!document.querySelector(".live-tv.tuned")'), 'The next one goes there as well');
  await find('Down', 'Continue on this TV');
  await press('Enter');
  await see('.live-tv.tuned');
  await wait(() => it.told.at(-1) === 'Stop');
}, { reply: answerAsBedroom, onTv: true });

await walk('What is being recorded can go to another TV from its beginning as well', async app => {
  const { choose, find, goToPlace, it, openMenu, press, see, shot, text, toast, wait } = app;
  const show = ordinary(it);
  const told = (...words) => wait(() => words.every(word => it.told.at(-1)?.includes(word)));
  await press('Up', 'Left', 'Left', 'Enter');
  await see('.who .selected');
  await choose('Play on another device');
  await wait(async () => (await app.all('.drawer .option-label')).includes('Bedroom'));
  await choose('Bedroom');
  await toast('What you play now goes to Bedroom');
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
  await find('Down', show.now);
  await openMenu();
  await choose('Record');
  await toast('Recording has started');
  await press('Enter');
  await see('.asking .selected');
  assert.match(await text('.question'), /This is being recorded/);
  await shot('device-live-or-start');
  await press('Enter');
  await see('.remote-controls .selected');
  await told('PlayNow', show.channel);
  await press('Escape');
  await see('.guide .live-cell.selected');
  await press('Enter');
  await see('.asking .selected');
  await press('Right', 'Enter');
  await wait(() => it.told.length === 2);
  await told('PlayNow', show.now);

  // Where it began on a card, nothing of Live TV stays here.
  await press('Escape', 'Escape', 'Escape');
  await see('.home .card.selected');
  await app.goTo('On now');
  await find('Right', show.now);
  await press('Enter');
  await see('.asking .selected');
  await press('Right', 'Enter');
  await wait(() => it.told.length === 3);
  await see('.remote-controls .selected');
  await press('Escape');
  await see('.home .card.selected');
}, { reply: answerAsBedroom, onTv: true });
