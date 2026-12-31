import { createHash } from 'node:crypto';
import { serve } from './server.mjs';

const API = '/everyfin/api/simple/1/';
const minutes = count => count * 60 * 10000000;
const RUN_TIMES = [10, 4, 3, 12, 4, 11, 4, 5, 3, 15, 30, 10, 8, 5];

/** The sample library on a server with our plugin, which keeps the six places of whoever is asked for. */
export async function serveSimple(folder, { port = 0, on = true, reply } = {}) {
  const lines = new Set();
  const asked = [];
  const pages = new Map();
  const state = { on, isOffered: true, care: { on: true, administrator: false, looksAfter: false, hasHelpers: false }, asked, pages };
  let titles, serverId;

  const place = (title, { start = title, by = null, words = null, programme = null, stamp = 1 } = {}) =>
    ({ title, start, words, stamp, at: '2026-12-27T12:00:00Z', opened: !by, from: by, programme, version: null });
  const pageOf = id => {
    if (!pages.has(id)) pages.set(id, { rev: 1, subtitles: 'off', places: state.fill(titles, place) });
    return pages.get(id);
  };
  state.pageOf = pageOf;
  state.fill = (of, at) => [
    at('carry', { start: of('Spring').Id }), at(of('Northlight').Id, { programme: of.onNow('Northlight') }),
    at(of('Harbour One').Id, { programme: of.onNow('Harbour One') }), at(of('Wing It!').Id, { by: 'Anna', words: 'For Sunday' }),
    at(of('Caminandes').Id, { start: of('Gran Dillama').Id }), at('album'),
  ];

  const server = await serve(folder, port, {
    sample: true,
    prepare(recorded) {
      serverId = recorded.server.Id;
      const films = recorded.items.filter(item => item.Type === 'Movie');
      films.forEach((film, i) => { film.RunTimeTicks = film.Source.RunTimeTicks = minutes(RUN_TIMES[i]); });
      const pictured = recorded.items.find(item => item.Name === 'Llamigos');
      recorded.items.push({ Id: 'album', Name: 'Family photos', SortName: 'family photos', Type: 'PhotoAlbum', ChildCount: 18, IsFolder: true,
        ParentId: films[0].ParentId, ImageTags: pictured.ImageTags, Pictures: pictured.Pictures });
      const all = [...recorded.items, ...recorded.channels];
      titles = name => all.find(item => item.Name === name);
    },
    reply(data) {
      const { path, search, body, json, send, server } = data;
      if (!titles.onNow) {
        for (const person of server.people) server.library.change(titles('Spring'), person, { PlaybackPositionTicks: minutes(6) });
      }
      titles.onNow = name => server.guide.onNow(titles(name).Id, Date.now()).id;
      if (path === '/everyfin/api/about') {
        if (!state.isOffered) return send(404), true;
        json({ plugin: '0.8.0', features: { care: { ...state.care, v: [1] }, simple: { on: true, enabled: state.on, v: [1] } } });
        return true;
      }
      if (reply?.({ ...data, state })) return true;
      if (path === '/Items') {
        const ids = new URLSearchParams(search).getAll('ids').flatMap(one => one.split(','));
        const programmes = ids.map(id => server.guide.find(id)).filter(Boolean);
        if (!programmes.length) return false;
        server.answer({ method: 'GET', path, search, body, headers: new Headers(data.headers) })
          .then(({ json: found }) => json({ ...found, Items: [...found.Items, ...programmes.map(show => server.guide.describe(show))] }));
        return true;
      }
      if (!path.startsWith(API)) return false;
      const [who, what, more] = path.slice(API.length).split('/');
      asked.push({ who, what, more, body, method: data.method });
      if (state.isAway) return send(503), true;
      if (who === 'ready') {
        state.taken = what;
        json(state.wish ? { state: 'ready', title: state.wish } : { state: 'gone' });
        return true;
      }
      if (who === 'start') {
        json({ title: what, start: state.start ?? what, version: null });
        return true;
      }
      const page = pageOf(who);
      if (what === 'picture') return send(404), true;
      if (what === 'play') return json({ state: state.answer ?? 'sent' }), true;
      if (what === 'opened') page.places[body.number - 1].opened = true;
      let conflict = false;
      if (data.method === 'PUT') {
        conflict = body.rev !== page.rev;
        if (!conflict) {
          page.rev++;
          if ('on' in body) state.on = body.on;
          if (body.subtitles) page.subtitles = body.subtitles;
          if (body.number) page.places[body.number - 1] = body.title === 'empty' ? null : place(body.title, { stamp: page.rev, words: body.words ?? null });
        }
      }
      const answer = JSON.stringify({ ...page, on: state.on });
      Promise.resolve(state.hold).then(() => send(conflict ? 409 : 200, answer));
      return true;
    },
  });

  server.http.on('upgrade', (request, socket) => {
    const accept = createHash('sha1').update(request.headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
    socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + accept + '\r\n\r\n');
    const line = { say(message) {
      const text = Buffer.from(JSON.stringify(message));
      const head = text.length < 126 ? Buffer.from([0x81, text.length]) : Buffer.from([0x81, 126, text.length >> 8, text.length & 255]);
      socket.write(Buffer.concat([head, text]));
    } };
    lines.add(line);
    // Whatever the app says, it is only that it is still there.
    socket.on('data', () => line.say({ MessageType: 'KeepAlive' }));
    socket.on('error', () => {});
    socket.on('close', () => lines.delete(line));
  });
  const { people } = server;
  const accountOf = person => serverId + '/' + person.Id;
  return Object.assign(state, {
    server, lines, titles, place,
    /** Runs in the page before the app does. These [names] are signed in, the first of them is here, and [more] is what they chose. */
    signIn(names, more = {}) {
      const chosen = names.map(name => people.find(person => person.Name === name));
      const accounts = chosen.map(person => ({ serverId, serverName: 'Home', userId: person.Id, userName: person.Name, token: person.token, imageTag: 'try', baseUrl: server.origin }));
      const stored = { accounts: JSON.stringify(accounts), active_account: accountOf(chosen[0]), ask_who: 'off', ...Object.fromEntries(Object.entries(more).map(([key, value]) => [accountOf(chosen[0]) + '/' + key, value])) };
      return `if (!localStorage.length) for (const [key, value] of Object.entries(${JSON.stringify(stored)})) localStorage.setItem('everyfin-light:' + key, value);`;
    },
    /** What the plugin says over the line. */
    tell(what, request) {
      for (const line of lines) line.say({ MessageType: 'GeneralCommand', Data: { Name: 'DisplayMessage', Arguments: { Everyfin: what, Request: request } } });
    },
  });
}
