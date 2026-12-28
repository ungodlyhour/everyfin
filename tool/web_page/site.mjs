// Hands out the built app as the plugin does, with the plugin's own rules, and the server behind it at all other addresses.
import { createReadStream, existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { createServer, request as ask } from 'node:http';
import { extname, join } from 'node:path';

const types = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
};
const plugin = readFileSync(new URL('../../plugin/Everyfin/WebController.cs', import.meta.url), 'utf8');
/** `Policy` in the plugin, which stands there in pieces. */
const policy = [...plugin.match(/string Policy =([^]*?);\n/)[1].matchAll(/"([^"]*)"/g)].map(([, piece]) => piece).join('');

/**
 * [files] is the built folder, [server] the address behind it, and [folders] where a proxy has put all of it: "" or "/some". The
 * page opens in the first one. Without any, it comes from a place of its own that has nothing to do with the server.
 */
export async function openSite({ files, server, folders = [''] }) {
  const { hostname, port } = new URL(server);
  const isElsewhere = !folders.length;
  const starts = isElsewhere ? ['/'] : folders.map((folder) => `${folder}/everyfin/`);
  const folderOf = (path) => folders.find((folder) => path.startsWith(`${folder}/`));
  const pass = ({ method, url, headers }) =>
    ask({ hostname, port, method, path: url.slice(folderOf(url).length), headers });
  // An update changes the name of the start, and the old files are gone.
  const [oldStart, newStart] = [readdirSync(files).find((name) => /^start\..*\.js$/.test(name)), 'start.0123456789abcdef.js'];
  const lines = new Set();
  const site = {
    /** What the server was asked for. */
    asked: [],
    /** The same, with the ID of the device that each said to be. */
    askers: [],
    /** What an answer of the server waits for that is about this path. */
    holdBack: async () => {},
    /** Files that do not come. */
    missing: /^$/,
    /** Whether the server has another page by now than the one it was opened with. */
    isUpdated: false,
    /** Whether only a proxy answers whoever asks for the page. */
    isBehind: false,
    /** Ends the lines to the server, as it does when it starts again. */
    cut: () => lines.forEach((line) => line.destroy()),
    /** Whether there is no way to the server, nor to this. */
    isAway: false,
    goAway() {
      site.isAway = true;
      door.closeAllConnections();
      site.cut();
    },
    comeBack() {
      site.isAway = false;
    },
    close: () => door.closeAllConnections() || door.close(),
  };
  const door = createServer((request, response) => {
    if (site.isAway) return request.socket.destroy();
    const { pathname } = new URL(request.url, server);
    const start = starts.find((start) => pathname.startsWith(start));
    if (!start) {
      const asked = `${request.method} ${pathname}`;
      site.asked.push(asked);
      site.askers.push({ asked, device: request.headers.authorization?.match(/DeviceId="([^"]+)"/)?.[1] });
      if (folderOf(pathname) === undefined) return response.writeHead(404).end();
      const passed = pass(request);
      passed.on('error', () => response.destroy());
      passed.on('response', async (answer) => {
        await site.holdBack(pathname);
        answer.pipe(response.writeHead(answer.statusCode, answer.headers));
      });
      response.on('close', () => passed.destroy());
      return request.pipe(passed);
    }
    let name = decodeURIComponent(pathname.slice(start.length)) || 'index.html';
    if (site.isBehind && name === 'index.html') return response.writeHead(502, { 'Content-Type': types['.html'] }).end('<h1>Bad Gateway</h1>');
    if (site.isUpdated && name === 'index.html') {
      return response.writeHead(200, { 'Content-Type': types['.html'], 'Cache-Control': 'no-cache' }).end(readFileSync(join(files, name), 'utf8').replaceAll(oldStart, newStart));
    }
    if (site.isUpdated && name === oldStart) return response.writeHead(404).end();
    if (site.isUpdated && name === newStart) name = oldStart;
    const file = join(files, name);
    if (site.missing.test(name) || !existsSync(file) || !statSync(file).isFile()) return response.writeHead(404).end();
    // A browser takes brotli only from https and from this very PC, which it is here.
    const isPacked = existsSync(`${file}.br`);
    response.writeHead(200, {
      'Content-Type': types[extname(file)] || 'application/octet-stream',
      ...(!isElsewhere && { 'Content-Security-Policy': policy }),
      'X-Content-Type-Options': 'nosniff',
      'Cache-Control': 'no-cache',
      ...(isPacked && { 'Content-Encoding': 'br' }),
    });
    return createReadStream(isPacked ? `${file}.br` : file).pipe(response);
  });
  door.on('upgrade', (request, socket) => {
    if (site.isAway) return socket.destroy();
    lines.add(socket);
    socket.on('close', () => lines.delete(socket));
    const passed = pass(request);
    // A browser may go before the server has answered, and nothing would end the line to that then.
    socket.on('error', () => {}).on('close', () => passed.destroy());
    passed.on('error', () => socket.destroy());
    passed.on('response', () => socket.destroy());
    passed.on('upgrade', ({ rawHeaders }, line) => {
      const headers = rawHeaders.map((it, at) => (at % 2 ? `${it}\r\n` : `${it}: `)).join('');
      socket.write(`HTTP/1.1 101 Switching Protocols\r\n${headers}\r\n`);
      socket.on('close', () => line.destroy());
      line.on('error', () => socket.destroy()).pipe(socket).pipe(line);
    });
    passed.end();
  });
  await new Promise((done, fail) => door.once('error', fail).listen(0, '127.0.0.1', done));
  const origin = `http://127.0.0.1:${door.address().port}`;
  site.addresses = starts.map((start) => origin + start);
  /** Whom the page may ask for something. */
  site.known = isElsewhere ? [origin, server] : [origin];
  return site;
}
