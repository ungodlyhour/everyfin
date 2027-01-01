import assert from 'node:assert/strict';

// The recorder already has two minutes available. The programme runs for another eight.
export function recordingFixture(sample) {
  const folder = sample.views.find(v => v.Name === 'Recordings');
  const id = 'c'.repeat(32);
  const source = { Id: id, Container: 'ts', Protocol: 'File', IsInfiniteStream: true, SupportsTranscoding: true,
    TranscodingUrl: '/Videos/recording/live.m3u8?VideoCodec=h264&PlaySessionId=recording',
    MediaStreams: [{ Type: 'Video', Index: 0, Codec: 'h264', Width: 1280, Height: 720 }] };
  const start = new Date(Date.now() - 120000).toISOString();
  const item = { Id: id, Type: 'Recording', Name: 'This morning', ChannelName: 'Harbour One', TimerId: 'timer', Status: 'InProgress', MediaType: 'Video',
    DateCreated: start, StartDate: start, EndDate: new Date(Date.now() + 480000).toISOString(),
    UserData: { PlaybackPositionTicks: 450000000 }, MediaSources: [source] };
  return ({path, search, json, send}) => {
    if (path === '/Items' && new URLSearchParams(search).get('parentId') === folder.Id) {
      json({ Items: [item], TotalRecordCount: 1 });
    } else if (path === '/LiveTv/Recordings' && new URLSearchParams(search).get('isInProgress') === 'true') {
      json({ Items: [item], TotalRecordCount: 1 });
    } else if (path === '/Items/' + id) {
      json(item);
    } else if (path === '/Items/' + id + '/PlaybackInfo') {
      json({ MediaSources: [source], PlaySessionId: 'recording' });
    } else if (path === '/Videos/recording/live.m3u8') {
      const pieces = Array.from({length: 30}, (_, i) => '#EXTINF:4,\n' + i + '.ts\n');
      send(200, '#EXTM3U\n#EXT-X-TARGETDURATION:4\n#EXT-X-MEDIA-SEQUENCE:0\n' + pieces.join(''), 'application/vnd.apple.mpegurl');
    } else return false;
    return true;
  };
}

export async function checkRecording({run, press, wait, see, advance, text, server, keyEvent, shot}) {
  const { live } = server;
  await see('.navigation [data-library=livetv]');
  for (let i = 0; i < 12 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
  const index = await run('Array.from(document.querySelectorAll(".navigation .button")).findIndex(b => b.textContent === "Recordings")');
  assert.ok(index > 2);
  await press(...Array(index - 2).fill('Right'), 'Enter');
  await see('.grid .card.selected');
  assert.match(await text('.selected'), /This morning/);
  await see('.grid .card.selected .frame[data-plan=single]');
  assert.match(await text('.grid .card.selected .note'), /Harbour One/);
  const progress = await run("parseFloat(document.querySelector('.grid .card.selected .done').style.width)");
  assert.ok(progress > 15 && progress < 25, 'The card shows the part recorded so far');
  await press('Enter');
  await wait("tv.state === 'playing'");
  assert.equal(await run('tv.time'), 0);
  await run('tv.move(1500)');
  await advance(500);
  await press('Up');
  await see('.has-bar .recorded:not([hidden])');
  const share = await run('Number(document.querySelector(".recorded").style.transform.slice(7,-1))');
  assert.ok(share > 0.15 && share < 0.25, String(share));
  await press('Right', 'Enter');
  await wait('tv.time > 1500');
  await press('Down');
  assert.equal(await run("document.querySelector('.options .selected').title"), 'Go to live');
  await shot?.('go-to-live');
  await press('Enter');
  await advance(500);
  await wait('tv.time > 95000');
  await press('Escape', 'Escape');
  await see('.grid .card.selected');
  live.holdOffer = true;
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  live.running = { TimerId: 'timer', Status: 'InProgress' };
  const channel = await run('Array.from(document.querySelectorAll(".navigation .button")).findIndex(b => b.textContent === "Live TV")');
  assert.ok(channel > 2, 'Live TV keeps its place while Home is loaded again');
  live.holdOffer = false;
  live.held.splice(0).forEach(reply => reply());
  await press('Up', ...Array(channel - 2).fill('Right'), 'Enter');
  await see('.guide .live-cell.selected .record-mark');
  await keyEvent('Enter', 'keyDown');
  await advance(500);
  await keyEvent('Enter', 'keyUp');
  await see('.item-menu .selected');
  await press('Down', 'Down', 'Down', 'Down');
  assert.equal(await text('.item-menu .selected'), 'Details');
  await press('Enter');
  await see('.programme .actions .selected');
  await press('Right', 'Right', 'Enter');
  await see('.asking .selected');
  assert.equal(await text('.asking .selected'), 'Cancel');
  await press('Escape', 'Escape');
  await see('.guide .live-cell.selected .record-mark');
  await press('Enter');
  await see('.asking .selected');
  assert.equal(await text('.asking .selected'), 'Live');
  let release;
  server.holdRecording = new Promise(resolve => release = resolve);
  await run('performance.clearResourceTimings()');
  await press('Right', 'Enter');
  await wait(() => server.waitingForRecording);
  await run('visible(false)');
  release();
  await wait("performance.getEntriesByType('resource').some(r => r.name.includes('/LiveTv/Recordings?'))");
  await run('new Promise(requestAnimationFrame)');
  assert.ok(await run("!!document.querySelector('.guide')"), 'A late recording started while hidden');
  await run('visible(true)');
  await see('.guide .live-cell.selected');
  await press('Enter');
  await see('.asking .selected');
  await press('Right', 'Enter');
  await wait("tv.state === 'playing'");
  assert.equal(await run('tv.time'), 0);
  await press('Escape', 'Escape');
  await see('.guide .live-cell.selected');
  console.log('Passed start, winding, returning to live, stop confirmation and watching from the guide');
}
