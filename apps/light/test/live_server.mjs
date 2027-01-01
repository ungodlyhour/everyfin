import { readFileSync } from 'node:fs';
import { Guide } from '../../../site/try/server/guide.js';

// Two colour bars trading places. The study browser has VP8 but no H.264.
const video = readFileSync(new URL('./channel.webm', import.meta.url));

export function liveServer(library, server) {
  const sample = library.channels;
  const numbers = Array.from({ length: 298 }, (_, i) => String(i + 1));
  numbers.splice(76, 1);
  numbers.push('300');
  numbers.splice(10, 0, '10.1', '10.2');
  library.channels = numbers.map((number, i) => {
    const match = sample.find(c => c.ChannelNumber === number);
    if (match) return match;
    const channel = sample[i % sample.length];
    return { ...channel, Id: (0xc000 + i).toString(16).padEnd(32, '0'), Name: channel.Name + ' ' + number,
      ChannelNumber: number, Number: number };
  });
  server.guide = new Guide(library);
  // The site's guide can only look up the first 256 channels by programme ID.
  const programmes = new Map();
  const describe = show => {
    const item = server.guide.describe(show);
    const current = show.start <= Date.now() && Date.now() < show.end;
    return { ...item, ...(current && state.recorded !== show.id ? state.running : server.recordings.noteOf(show.id)) };
  };
  const state = { held: [], opens: [], returned: [], batches: [], reject: false, hold: false, channels: library.channels, film: '/live/colour.webm?VideoCodec=vp8' };
  state.readOnly = () => {
    library.policy.IsAdministrator = false;
    library.policy.EnableLiveTvManagement = false;
  };
  state.denyAccess = () => library.policy.EnableLiveTvAccess = false;
  state.answer = (path, search, body, json, send) => {
    if (path.startsWith('/DisplayPreferences/') && body.CustomPrefs) state.preferences = body.CustomPrefs;
    if (state.nothingRecorded && ['/LiveTv/Timers', '/LiveTv/SeriesTimers', '/LiveTv/Recordings'].includes(path)) {
      json({ Items: [], TotalRecordCount: 0 });
      return true;
    }
    if (state.empty && path === '/LiveTv/Channels') {
      state.emptyAsked = true;
      json({ Items: [], TotalRecordCount: 0 });
      return true;
    }
    if (state.holdOffer && path === '/LiveTv/Channels' && new URLSearchParams(search).get('limit') === '1') {
      state.held.push(() => json({ Items: state.channels.slice(0, 1), TotalRecordCount: state.channels.length }));
      return true;
    }
    if (path === '/LiveTv/Timers' && body.ProgramId) state.recorded = body.ProgramId;
    if (path === '/LiveTv/GuideInfo') {
      json({ EndDate: new Date(Date.now() + 48 * 3600000).toISOString() });
      return true;
    }
    if (path === '/LiveTv/Programs' && body.ChannelIds) {
      state.batches.push(body);
      const until = Math.min(Date.parse(body.MaxStartDate), Date.now() + 48 * 3600000);
      const shows = server.guide.list(body.ChannelIds, Date.parse(body.MinEndDate), until);
      for (const show of shows) programmes.set(show.id, show);
      const reply = () => json({ Items: shows.map(describe) });
      if (state.holdGuide) state.held.push(reply);
      else reply();
      return true;
    }
    if (path.startsWith('/LiveTv/Programs/') && programmes.has(path.split('/')[3])) {
      json(describe(programmes.get(path.split('/')[3])));
      return true;
    }
    if (path === '/LiveStreams/Close') state.returned.push(new URLSearchParams(search).get('liveStreamId'));
    if (path === '/Sessions/Playing/Stopped' && body.LiveStreamId) state.returned.push(body.LiveStreamId);
    if (path === '/live/colour.webm') {
      send(200, video, 'video/webm');
      return true;
    }
    if (!path.endsWith('/PlaybackInfo')) return false;
    const channel = state.channels.find(c => c.Id === path.split('/')[2]);
    if (!channel) return false;
    state.opens.push(channel.ChannelNumber);
    if (state.reject) {
      json({ ErrorCode: state.reject, MediaSources: [] });
      return true;
    }
    const id = 'stream-' + state.opens.length;
    const reply = () => json({ PlaySessionId: id, MediaSources: [{
      Id: channel.Id, Name: channel.Name, Protocol: 'Http', Container: 'webm',
      IsInfiniteStream: true, RequiresClosing: true, LiveStreamId: id,
      SupportsTranscoding: true, TranscodingUrl: state.film + '&PlaySessionId=' + id,
      MediaStreams: [{ Type: 'Video', Index: 0, Codec: 'vp8', Width: 64, Height: 36 }],
    }] });
    if (state.hold) state.reply = reply;
    else reply();
    return true;
  };
  return state;
}
