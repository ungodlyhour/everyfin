// Hands out the files of the site as Cloudflare does: with the rules of site/_headers, packed, and never only a part of a file.
//   node tool/try_page/site.mjs <folder> [port] [address]      The folder is site/public, or one that has "try" in it.
import { createReadStream, existsSync, readFileSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { extname, join, normalize } from 'node:path';
import { fileURLToPath } from 'node:url';
import { brotliCompressSync, constants, gzipSync } from 'node:zlib';

const types = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json', '.wasm': 'application/wasm', '.svg': 'image/svg+xml', '.png': 'image/png', '.webp': 'image/webp', '.avif': 'image/avif',
  '.woff2': 'font/woff2', '.ttf': 'font/ttf', '.otf': 'font/otf', '.txt': 'text/plain; charset=utf-8', '.m3u8': 'application/vnd.apple.mpegurl', '.mp4': 'video/mp4', '.m4s': 'video/iso.segment',
};
/** What Cloudflare packs: https://developers.cloudflare.com/speed/optimization/content/compression/ */
const PACKED = /^(text\/|application\/(json|wasm)|image\/svg|font\/[ot]tf)/;
/** Fast rather than small, as for a file that somebody waits for. */
const EFFORT = 4;

/** The rules, as pairs of what an address has to look like and what to do then. */
export function readRules(text) {
  const rules = [];
  for (const line of text.split('\n')) {
    if (!line.trim() || line.startsWith('#')) continue;
    if (!/^\s/.test(line)) rules.push({ fits: new RegExp(`^${line.trim().split('*').map((part) => part.replace(/[.+?^${}()|[\]\\]/g, '\\$&')).join('.*')}$`), lines: [] });
    else rules.at(-1).lines.push(line.trim());
  }
  return rules;
}

export function headersFor(rules, path) {
  const headers = new Map([['cache-control', 'public, max-age=0, must-revalidate']]);
  for (const { fits, lines } of rules.filter(({ fits }) => fits.test(path))) {
    for (const line of lines) {
      const [, name, value] = /^!?\s*([\w-]+):?\s*(.*)$/.exec(line);
      if (line.startsWith('!')) headers.delete(name.toLowerCase());
      // Two rules that say something of the same header are put together, but for this one, where the last one counts.
      else headers.set(name.toLowerCase(), headers.has(name.toLowerCase()) && name.toLowerCase() !== 'cache-control' ? `${headers.get(name.toLowerCase())}, ${value}` : value);
    }
  }
  return headers;
}

/** Hands out [folder]. `asked` has every address that somebody wanted, with the number of bytes that it took. */
export async function openSite({ folder, port = 0, address = '127.0.0.1' }) {
  const rules = readRules(readFileSync(new URL('../../site/_headers', import.meta.url), 'utf8'));
  const [site, packed] = [{ asked: [] }, new Map()];
  const pack = (file, way) => {
    const key = `${way} ${file} ${statSync(file).mtimeMs}`;
    const make = () => (way === 'br' ? brotliCompressSync(readFileSync(file), { params: { [constants.BROTLI_PARAM_QUALITY]: EFFORT } }) : gzipSync(readFileSync(file)));
    if (!packed.has(key)) packed.set(key, make());
    return packed.get(key);
  };
  const door = createServer((request, response) => {
    const { pathname } = new URL(request.url, 'http://site');
    const name = normalize(decodeURIComponent(pathname)).replace(/^(\.\.[/\\])+/, '');
    const found = [join(folder, name), join(folder, `${name}.html`), join(folder, name, 'index.html')].find((file) => existsSync(file) && statSync(file).isFile());
    if (found?.endsWith('index.html') && !pathname.endsWith('/')) return response.writeHead(307, { Location: `${pathname}/` }).end();
    const headers = headersFor(rules, pathname);
    const type = headers.get('content-type') ?? types[extname(found ?? '')] ?? 'application/octet-stream';
    response.setHeaders(headers);
    if (!found) {
      site.asked.push({ path: pathname, status: 404, size: 0 });
      return response.writeHead(404, { 'Content-Type': types['.html'] }).end('<h1>Not found</h1>');
    }
    const tag = `"${statSync(found).size.toString(16)}-${Math.round(statSync(found).mtimeMs).toString(16)}"`;
    response.setHeader('ETag', tag);
    if (request.headers['if-none-match'] === tag) {
      site.asked.push({ path: pathname, status: 304, size: 0 });
      return response.writeHead(304).end();
    }
    const way = PACKED.test(type) ? ['br', 'gzip'].find((one) => request.headers['accept-encoding']?.includes(one)) : null;
    const size = way ? pack(found, way).length : statSync(found).size;
    site.asked.push({ path: pathname, status: 200, size });
    response.writeHead(200, { 'Content-Type': type, 'Content-Length': size, ...(way && { 'Content-Encoding': way, Vary: 'Accept-Encoding' }) });
    if (request.method === 'HEAD') return response.end();
    return way ? response.end(pack(found, way)) : createReadStream(found).pipe(response);
  });
  await new Promise((done, fail) => door.once('error', fail).listen(port, address, done));
  return Object.assign(site, { origin: `http://${address === '0.0.0.0' ? '127.0.0.1' : address}:${door.address().port}`, close: () => door.closeAllConnections() || door.close() });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [folder, port = '8080', address = '127.0.0.1'] = process.argv.slice(2);
  if (!folder) throw new Error('node tool/try_page/site.mjs <folder> [port] [address]');
  const site = await openSite({ folder, port: Number(port), address });
  console.log(`${folder} is at ${site.origin}/`);
}
