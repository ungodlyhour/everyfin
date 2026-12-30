import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { Server } from '../../../site/try/server/answers.js';

const types = { js: 'text/javascript', css: 'text/css', html: 'text/html', png: 'image/png', woff2: 'font/woff2' };

/** The site's sample library, with two ways in and a server that never answers. */
export async function serve(folder, port = 0) {
  const recorded = JSON.parse(readFileSync('site/try/library.json'));
  // Leave four moves down and one across the second row after removing music and live TV.
  const films = recorded.views.find(view => view.CollectionType === 'movies');
  const shorts = { ...films, Name: 'Shorts', Id: 'f'.repeat(32) };
  recorded.views.push(shorts);
  for (const film of recorded.items.filter(item => item.Type === 'Movie').slice(-3)) film.ParentId = shorts.Id;
  Object.assign(recorded.display.CustomPrefs, { homesection5: 'latestmedia', homesection6: 'nextup' });
  const server = new Server(recorded, { readFile: async () => null, placeOf: file => file });
  server.people[0].password = 'films';
  const state = { approved: false, requests: [], reports: [] };
  const http = createServer(async (request, response) => {
    const { pathname: path, search } = new URL(request.url, 'http://localhost');
    const send = (status, content, type = 'application/json') => {
      response.writeHead(status, { 'Content-Type': type, 'Cache-Control': 'no-store', 'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers': 'Content-Type,Authorization,Range', 'Access-Control-Allow-Methods': 'GET,POST,OPTIONS' });
      response.end(content);
    };
    const json = data => send(200, JSON.stringify(data));
    if (request.method === 'OPTIONS') return send(204);
    if (path === '/' || /^\/[\w.-]+\.(html|css|woff2|js|png)$/.test(path)) {
      const file = path === '/' ? 'index.html' : path.slice(1);
      return send(200, readFileSync(join(folder, file)), types[file.split('.').pop()]);
    }
    state.requests.push(path);
    if (path === '/silent/System/Info/Public') return;
    let raw = '';
    for await (const part of request) raw += part;
    const body = raw && JSON.parse(raw);
    if (path === '/report') {
      state.reports.push(body);
      console.log(JSON.stringify(body));
      return send(204);
    }
    if (path === '/QuickConnect/Enabled') return json(true);
    if (path === '/QuickConnect/Initiate') return json({ Code: '123456', Secret: 'example' });
    if (path === '/QuickConnect/Connect') return json({ Authenticated: state.approved && search.includes('example') });
    if (path === '/Users/AuthenticateWithQuickConnect' && body.Secret === 'example' && state.approved) {
      const person = server.people[1];
      return json({ User: server.describePerson(person), AccessToken: person.token, ServerId: recorded.server.Id });
    }
    if (path.endsWith('/PlaybackInfo')) {
      const item = server.library.items.get(path.split('/')[2]);
      return json({ MediaSources: [{ ...item.Source, SupportsDirectPlay: true }], PlaySessionId: 'watch' });
    }
    if (path.startsWith('/Videos/') && path.endsWith('/stream.mp4')) {
      const film = readFileSync('site/public/films/download.mp4');
      const from = Number(/bytes=(\d+)/.exec(request.headers.range)?.[1] || 0);
      response.setHeader('Accept-Ranges', 'bytes');
      response.setHeader('Content-Length', film.length - from);
      if (request.headers.range) response.setHeader('Content-Range', `bytes ${from}-${film.length - 1}/${film.length}`);
      return send(request.headers.range ? 206 : 200, film.subarray(from), 'video/mp4');
    }
    if (path === '/Sessions/Playing') state.start = body.PositionTicks;
    if (path === '/Sessions/Playing/Stopped') state.stop = body.PositionTicks;
    const answer = await server.answer({ method: request.method, path, search, body, headers: new Headers(request.headers) });
    if (answer.bytes) return send(200, Buffer.from(answer.bytes), answer.type);
    if (answer.file) return send(200, readFileSync(join('site/try', answer.file)), 'image/webp');
    send(answer.status, JSON.stringify(answer.json));
  });
  await new Promise(resolve => http.listen(port, '127.0.0.1', resolve));
  state.origin = 'http://127.0.0.1:' + http.address().port;
  state.close = () => { http.close(); http.closeAllConnections(); };
  return state;
}
