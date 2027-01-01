import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { Server } from '../../../site/try/server/answers.js';
import { liveServer } from './live_server.mjs';

// It is always eight in the evening here. Nothing on television begins or ends for the next quarter of an hour, and midnight is far.
const now = Date.now.bind(Date);
const wait = new Date().setHours(20, 0, 30, 0) - now();
Date.now = () => now() + wait;

const types = { js: 'text/javascript', css: 'text/css', html: 'text/html', png: 'image/png', ttf: 'font/ttf', otf: 'font/otf' };

/** The site's sample library, with two ways in and a server that never answers. */
export async function serve(folder, port = 0, { prepare, reply, sample = false, film } = {}) {
  const recorded = JSON.parse(readFileSync('site/try/library.json'));
  const films = recorded.views.find(view => view.CollectionType === 'movies');
  if (!sample) {
    // Leave four moves down and one across the second row after removing music and live TV.
    const shorts = { ...films, Name: 'Shorts', Id: 'f'.repeat(32) };
    recorded.views.push(shorts);
    for (const film of recorded.items.filter(item => item.Type === 'Movie').slice(-3)) film.ParentId = shorts.Id;
    const samples = recorded.items.filter(item => item.Type === 'Movie' && item.ParentId === films.Id);
    for (let i = samples.length; i < 5000; i++) {
      const sample = samples[i % samples.length];
      const Id = i.toString(16).padStart(32, '0');
      const Name = String.fromCharCode(65 + i % 26) + ' ' + String(i).padStart(4, '0');
      recorded.items.push({ Id, Name, SortName: Name, ParentId: films.Id, Type: 'Movie', MediaType: 'Video',
        DateCreated: new Date(i * 86400000).toISOString(), ProductionYear: 1980 + i % 40,
        ImageTags: sample.ImageTags, Pictures: sample.Pictures, RunTimeTicks: sample.RunTimeTicks });
    }
    for (const song of recorded.items.filter(item => item.Type === 'Audio')) song.HasLyrics = true;
    Object.assign(recorded.display.CustomPrefs, { homesection5: 'latestmedia', homesection6: 'nextup' });
  }
  const samples = recorded.items.filter(item => item.Type === 'Movie' && item.ParentId === films.Id);
  prepare?.(recorded);
  const server = new Server(recorded, { readFile: async () => null, placeOf: file => file });
  const live = sample ? null : liveServer(recorded, server);
  server.people[0].password = 'films';
  const state = { live, people: server.people, approved: false, requests: [], queries: [], reports: [] };
  const http = createServer(async (request, response) => {
    const { pathname: path, search } = new URL(request.url, 'http://localhost');
    const send = (status, content, type = 'application/json') => {
      response.writeHead(status, { Date: new Date(Date.now()).toUTCString(), 'Content-Type': type, 'Cache-Control': 'no-store', 'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers': 'Content-Type,Authorization,Range', 'Access-Control-Allow-Methods': 'GET,POST,OPTIONS' });
      response.end(content);
    };
    const json = data => send(200, JSON.stringify(data));
    if (request.method === 'OPTIONS') return send(204);
    if (path === '/' || /^\/[\w.-]+\.(html|css|ttf|otf|js|png)$/.test(path)) {
      const file = path === '/' ? 'index.html' : path.slice(1);
      return send(200, readFileSync(join(folder, file)), types[file.split('.').pop()]);
    }
    state.requests.push(path);
    if (path === '/Items') state.queries.push(new URLSearchParams(search));
    if (state.offline && (path.startsWith('/LiveTv/') || ['/UserItems/Resume', '/Items/Latest', '/Shows/NextUp'].includes(path))) return send(500);
    if (path === '/LiveTv/Programs/Recommended') await state.holdOnNow;
    if (path === '/LiveTv/Recordings' && state.holdRecording) {
      state.waitingForRecording = true;
      await state.holdRecording;
    }
    if (request.method === 'DELETE' && path.startsWith('/Playlists/')) {
      state.removing = true;
      await state.holdRemoval;
    }
    if (path === '/Users/Configuration' && state.holdOrder) {
      state.ordering = true;
      await state.holdOrder;
    }
    if (path === '/UserViews') await state.holdViews;
    if (path === '/UserItems/Resume') await state.holdResume;
    if (state.holdItem && /^\/Items\/[^/]+$/.test(path)) {
      state.waitingForItem = true;
      await state.holdItem;
    }
    if (path === '/Sessions/Playing/Progress' && state.holdProgress) {
      const reply = state.holdProgress;
      state.holdProgress = null;
      await reply;
    }
    if (state.expired && ['/Users/Me', '/UserViews'].includes(path)) return send(401);
    if (path.endsWith('/Lyrics')) return json({ Lyrics: [
      { Text: 'First line', Start: 0, Cues: [{ Start: 0, EndPosition: 5 }, { Start: 20000000, EndPosition: 10 }] },
      { Text: 'Second line', Start: 100000000 },
      { Text: 'No time' },
    ] });
    if (path === '/silent/System/Info/Public') return;
    let raw = '';
    for await (const part of request) raw += part;
    const body = raw && (request.headers['content-type']?.startsWith('text/plain') ? raw : JSON.parse(raw));
    if (path === '/DisplayPreferences/settings' && state.followed) {
      if (body) {
        state.saved = JSON.parse(body.CustomPrefs.settings);
        return send(204);
      }
      const hold = state.holdSettings;
      state.holdSettings = null;
      if (hold) state.readingSettings = true;
      await hold;
      return json({ Id: 'settings', CustomPrefs: { settings: JSON.stringify(state.followed) } });
    }
    if (live?.answer(path, search, body, json, send)) return;
    if (reply?.({ method: request.method, headers: request.headers, path, search, body, send, json, server, response })) return;
    if (path === '/report') {
      state.reports.push(body);
      console.log(JSON.stringify(body));
      return send(204);
    }
    if (path === '/QuickConnect/Enabled') return json(!sample);
    if (path === '/QuickConnect/Initiate') return json({ Code: '123456', Secret: 'example' });
    if (path === '/QuickConnect/Connect') return json({ Authenticated: state.approved && search.includes('example') });
    if (path === '/Users/AuthenticateWithQuickConnect' && body.Secret === 'example' && state.approved) {
      const person = server.people[1];
      return json({ User: server.describePerson(person), AccessToken: person.token, ServerId: recorded.server.Id });
    }
    // Give an extra film a playable source only when opened. Lists do not need its streams.
    const item = path.startsWith('/Items/') ? server.library.items.get(path.split('/')[2]) : null;
    if (item?.Type === 'Movie' && !item.Source && !path.includes('/Images/')) {
      item.Source = { ...samples[0].Source, Id: item.Id, RunTimeTicks: item.RunTimeTicks };
    }
    if (item && path.endsWith('/PlaybackInfo')) {
      await state.holdPlayback;
      const sound = item.Type === 'Audio' ? { TranscodingUrl: '/Audio/' + item.Id + '/stream.aac' } : {};
      return json({ MediaSources: [{ ...item.Source, ...sound, SupportsDirectPlay: true }], PlaySessionId: 'watch' });
    }
    /** An old browser finds no place in what it cannot have in parts. */
    const sendFrom = (file, type) => {
      const from = Number(/bytes=(\d+)/.exec(request.headers.range)?.[1] || 0);
      response.setHeader('Accept-Ranges', 'bytes');
      response.setHeader('Content-Length', file.length - from);
      if (request.headers.range) response.setHeader('Content-Range', `bytes ${from}-${file.length - 1}/${file.length}`);
      return send(request.headers.range ? 206 : 200, file.subarray(from), type);
    };
    if (/^\/Audio\/[^/]+\/stream/.test(path)) {
      // One minute of silence at 8 kHz, mono, 16-bit PCM.
      const wav = Buffer.alloc(44 + 60 * 16000);
      wav.write('RIFF');
      wav.writeUInt32LE(wav.length - 8, 4);
      wav.write('WAVEfmt ', 8);
      wav.writeUInt32LE(16, 16);
      wav.writeUInt16LE(1, 20);
      wav.writeUInt16LE(1, 22);
      wav.writeUInt32LE(8000, 24);
      wav.writeUInt32LE(16000, 28);
      wav.writeUInt16LE(2, 32);
      wav.writeUInt16LE(16, 34);
      wav.write('data', 36);
      wav.writeUInt32LE(wav.length - 44, 40);
      return sendFrom(wav, 'audio/wav');
    }
    if (path.startsWith('/Videos/') && path.endsWith('/stream.mp4')) {
      const video = film ?? readFileSync('site/public/films/download.mp4');
      return sendFrom(video, 'video/mp4');
    }
    if (path === '/Sessions/Playing') state.start = body.PositionTicks;
    if (path === '/Sessions/Playing/Stopped') {
      state.stop = body.PositionTicks;
      await state.holdStop;
    }
    const answer = await server.answer({ method: request.method, path, search, body, headers: new Headers(request.headers) });
    if (answer.bytes) return send(200, Buffer.from(answer.bytes), answer.type);
    if (answer.file) return send(200, readFileSync(join('site/try', answer.file)), 'image/webp');
    send(answer.status, JSON.stringify(answer.json));
  });
  state.http = http;
  await new Promise(resolve => http.listen(port, '127.0.0.1', resolve));
  state.origin = 'http://127.0.0.1:' + http.address().port;
  // Those that are no longer about requests count as well.
  const sockets = new Set();
  http.on('connection', socket => sockets.add(socket.once('close', () => sockets.delete(socket))));
  state.close = () => { http.close(); for (const socket of sockets) socket.destroy(); };
  return state;
}
