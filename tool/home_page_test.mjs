// The start page of everyfin.org, the pages of words, and what goes along with all of its files. Run by tool/test_site.sh.
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const HOME = 'https://everyfin.org';
const REPOSITORY = 'https://github.com/ungodlyhour/everyfin';
const root = new URL('../', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');
const findAll = (text, pattern) => [...text.matchAll(pattern)].map(([, found]) => found);

const page = read('site/public/index.html');
const pages = { '/': page, '/privacy': read('site/public/privacy.html'), '/support': read('site/public/support.html'), '/film/': read('site/public/film/index.html') };
const lost = read('site/public/404.html');
const style = read('site/public/style.css');
const files = readdirSync(new URL('site/public', root), { recursive: true, withFileTypes: true })
  .filter((entry) => entry.isFile())
  .map(({ parentPath, name }) => `${parentPath}/${name}`.split('/site/public')[1]);

const findIds = (text) => findAll(text, /\sid="([^"]+)"/g);
const links = Object.entries(pages).flatMap(([address, text]) =>
  findAll(text, /<a [^>]*href="([^"]+)"/g).map((link) => new URL(link, HOME + address)),
);
const inside = links.filter(({ origin }) => origin === HOME);
const phones = ['/.well-known/assetlinks.json', '/.well-known/apple-app-site-association'];

/** The file that Cloudflare answers with. */
const findFile = (path) => [path, `${path}index.html`, `${path}.html`].find((file) => files.includes(file));

/** Everything a page loads by itself or shows to others, as addresses. */
function getLoaded(text, address) {
  const named = [
    ...findAll(text, /<(?:img|script|link|iframe)\s[^>]*?(?:src|href)="([^"]+)"/g),
    ...findAll(text, /srcset="([^"]+)"/g).flatMap((set) => set.split(', ').map((one) => one.split(' ')[0])),
    ...findAll(text, /<meta property="og:(?:image|url)" content="([^"]+)"/g),
  ];
  return named.map((name) => new URL(name, address));
}

const loaded = [
  ...Object.entries(pages).flatMap(([address, text]) => getLoaded(text, HOME + address)),
  ...getLoaded(lost, `${HOME}/an/address/that/nobody/has`),
  ...findAll(style, /url\(([^)]+)\)/g).map((name) => new URL(name, `${HOME}/style.css`)),
];

test('answers where people and phones look', () => {
  assert.equal(findFile('/'), '/index.html');
  assert.equal(findFile('/in'), '/in.html');
  // Shops and the app lead to these two.
  assert.equal(findFile('/privacy'), '/privacy.html');
  assert.equal(findFile('/support'), '/support.html');
  for (const path of phones) assert.equal(findFile(path), path);
});

test('loads what is there, and nothing from anybody else', () => {
  for (const { origin, pathname } of loaded) {
    assert.equal(origin, HOME);
    assert.ok(findFile(pathname), pathname);
  }

  assert.doesNotMatch(style, /@import/);
});

/** What the scripts of the start page fetch once somebody wants it. */
const scripts = Object.fromEntries(['page', 'live', 'light'].map((name) => [name, read(`site/public/${name}.js`)]));
const later = findAll(Object.values(scripts).join('\n'), /(?:import\('\.\/|from '\.\/|href: ')([\w.]+)'/g);

const filmScripts = findAll(read('site/public/film/film.js'), /from '\.\/([\w.]+)'/g).map((name) => `/film/${name}`);

test('has no file that nobody asks for', () => {
  const asked = [...later.map((name) => `/${name}`), ...filmScripts, ...[...loaded, ...inside].map(({ pathname }) => pathname), '/in', '/404', '/robots.txt', ...phones];
  const needed = new Set(asked.map(findFile));
  // What Chromecasts show is a page of its own, see tool/cast_page_test.mjs. The films are for the reviewers of the shops. The app
  // to try out is only there when somebody has built it, see tool/try_test.mjs. For the pieces of the film there is tool/film_test.mjs.
  const elsewhere = ['/cast/', '/films/', '/film/play/', '/try/'];
  assert.deepEqual(files.filter((file) => !needed.has(file) && !elsewhere.some((folder) => file.startsWith(folder))), []);
});

// tool/test_try.sh sees to the same in a browser, and tries all of the rest there.
test('loads nothing of the app before somebody wants it', () => {
  const now = [...page.replace(/<p[ >][^]*?<\/p>/g, '').matchAll(/(?:src|href|srcset)="(?:try\/|live\.|light\.)/g)];
  assert.deepEqual(now, []);
  assert.deepEqual([...new Set(later)].sort(), ['light.js', 'live.css', 'live.js']);
  assert.doesNotMatch(scripts.page, /^import /m);
  assert.match(page, /<div class="invite" hidden>/, 'without JavaScript nobody is invited');
});

test('loads nothing of the film before somebody wants it', () => {
  assert.doesNotMatch(page, /<(?:video|source|img|link)[^>]*film\//);
  assert.match(pages['/film/'], /<video controls playsinline preload="none"/);
  // Without JavaScript the link leads to the page of the film.
  assert.match(page, /<p class="watch"><a href="film\/">/);
  // The band waits until somebody comes near, and the frame over the page for its script.
  assert.deepEqual(findAll(page, /<iframe ([^>]+)>/g).map((it) => [it.includes('src='), it.includes('loading="lazy"')]), [[true, true], [false, false]]);
  assert.doesNotMatch(read('site/public/film.js'), /fetch\(|\.m3u8|\/play\//);
});

test('says of LG TVs in the film what it says at their download', () => {
  const [, version] = /<h3>LG TV<\/h3>\s*<p class="need">webOS 26, (version [\d.]+ or later)/.exec(page);

  assert.ok(pages['/film/'].includes(`LG TVs with webOS 26 (${version})`));
});

test('has no two animations of the same name, of which only the last one would count', () => {
  const names = findAll(style + read('site/public/live.css'), /@keyframes ([\w-]+)/g);
  assert.deepEqual(names.toSorted(), [...new Set(names)].toSorted());
});

test('has an invitation that breathes with what costs nothing, and not for whoever wants less motion', () => {
  const [breath] = findAll(style, /@keyframes beckon \{ (.+) \}\n/g);
  assert.deepEqual([...breath.matchAll(/([\w-]+):/g)].map(([, name]) => name), ['opacity', 'transform']);
  assert.match(style, /@media \(prefers-reduced-motion: reduce\) \{\s*\*, ::before, ::after \{ animation: none !important/);
});

test('says of the app in the TV that its films are free and its server is invented', () => {
  const [words] = findAll(page, /<div class="invite" hidden>[^]*?<p role="status">(.+?)<\/p>/g);
  assert.match(words.replace(/<[^>]+>/g, ''), /real app.*free films.*invented server/);
  assert.match(scripts.live, /real app, with parts of free films and an invented server/);
});

test('begins the app with what is on the picture', () => {
  const library = JSON.parse(read('site/try/library.json'));
  const named = [...library.views, ...library.items, ...library.channels];
  const [server] = findAll(scripts.live, /const SERVER = '(\w+)'/g);
  assert.equal(server, library.server.Id);
  const starts = [...scripts.live.matchAll(/\{ shows: '([^']+)'(?:, address: ['`](?:place|title\/\$\{SERVER\})\/(\w+)['`])?/g)];
  assert.equal(starts.length, findAll(page, /<li id="(tv-\d)"/g).length);
  for (const [, name, id] of starts.filter(([, , id]) => id)) {
    assert.equal(named.find(({ Id }) => Id === id)?.Name, name);
  }
});

test('has links that lead somewhere', () => {
  for (const text of Object.values(pages)) {
    const ids = findIds(text);
    assert.equal(new Set(ids).size, ids.length);
  }

  for (const { pathname, hash } of inside) {
    assert.ok(findFile(pathname), pathname);
    assert.ok(!hash || findIds(pages[pathname]).includes(hash.slice(1)) || (pathname === '/' && scripts.page.includes(`location.hash === '${hash}'`)), `${pathname}${hash}`);
  }

  for (const kind of findAll(read('site/public/page.js'), /\['(\w+)', \//g)) {
    assert.ok(findIds(page).includes(kind), kind);
  }
});

// How the page about privacy calls each place that the app has an address of.
const places = {
  'everyfin.org': 'This site',
  'github.com': 'GitHub',
  'image.tmdb.org': 'TMDB',
  'meet.everyfin.org': 'Our meeting point',
  'www.youtube.com': 'YouTube',
  // Only to know them when a server names them.
  'youtube-nocookie.com': 'YouTube',
  'youtube.com': 'YouTube',
};

test('names every place that the app has an address of on the page about privacy', () => {
  const code = ['apps/client', 'packages/core', 'packages/cast', 'packages/jellyfin_api'].flatMap((folder) =>
    readdirSync(new URL(`${folder}/`, root), { recursive: true, withFileTypes: true })
      .filter(({ name, parentPath }) => /\.(dart|kt|java|swift|cs|cc|cpp|h|mm)$/.test(name) && !/\/(test|build|dev|ephemeral|\.\w+)(\/|$)/.test(parentPath.slice(fileURLToPath(root).length - 1)))
      .map(({ name, parentPath }) => readFileSync(`${parentPath}/${name}`, 'utf8')),
  );
  const lines = code.flatMap((text) => text.split('\n')).filter((line) => !/^\s*(\/\/|\*|\/\*)/.test(line));
  // At the beginning of a text or of an address in it. Apps have names the other way round, and http://tizen.org is only how
  // Samsung names things.
  const pattern = /(?:https?:\/\/|["'])((?!(?:com|org)\.|tizen\.org)(?:[\w-]+\.)+(?:app|com|dev|io|net|org|tv))(?=[/"'])/g;
  const hosts = lines.flatMap((line) => findAll(line, pattern));

  assert.deepEqual([...new Set(hosts)].sort(), Object.keys(places).sort());
  const titles = findAll(pages['/privacy'], /<h3>(.+)<\/h3>/g);
  for (const name of Object.values(places)) {
    assert.ok(titles.some((title) => title.startsWith(name)), name);
  }
});

test('says on the page about privacy what shops want to read there', () => {
  const [title] = findAll(pages['/privacy'], /<title>(.+)<\/title>/g);
  assert.equal(title, 'Privacy policy of Everyfin');
  assert.match(pages['/privacy'], /Last changed on \d+ \w+ \d{4}\./);
  for (const address of ['/privacy', '/support']) {
    assert.match(pages[address], /mailto:hello@everyfin\.org/);
  }
});

// The server may make no sign-in for a Chromecast, and hears nothing of signing out while the app cannot reach it.
test('promises no more about signing out than the app can keep', () => {
  const words = JSON.parse(read('apps/client/assets/i18n/en.json'));
  const [chromecasts] = findAll(pages['/privacy'], /<h3>Chromecasts.*<\/h3>\s*<p>(.+)<\/p>/g);
  const [removing] = findAll(pages['/support'], /<section id="remove">([^]+?)<\/section>/g);

  assert.match(chromecasts, /Quick Connect is off/);
  assert.match(chromecasts, /if the app can reach your server/);
  assert.match(chromecasts, /href="support#remove"/);
  assert.match(removing, /if the app can reach your server/);
  assert.ok(removing.includes(`"${words.sign_out_elsewhere}"`));
  assert.doesNotMatch(words.cast_untrusted_detail, /of its own/);
});

test('says how to have nothing of Google run, in the words of the app', () => {
  const words = JSON.parse(read('apps/client/assets/i18n/en.json'));
  const [google] = findAll(pages['/privacy'], /<h3>Google, when you cast.*<\/h3>([^]+?)(?=<h3>)/g);

  assert.match(google, /Up to version 0\.3\.0 the app has no software of Google's in it/);
  assert.ok(google.includes(`then ${words.playback}, and turn "${words.casts}" off`));
  assert.match(words.casts_about_google, /software from Google.*When this is off, Google hears nothing/);
});

test('leads to parts of the README and files of the repository that are there', () => {
  const parts = findAll(read('README.md'), /^#+ (.+)$/gm).map((title) => title.toLowerCase().replace(/[^\w -]/g, '').replaceAll(' ', '-'));
  for (const link of links.map(String).filter((link) => link.startsWith(REPOSITORY))) {
    const [, part, file] = /^(?:#(.+)|\/blob\/main\/(.+))$/.exec(link.slice(REPOSITORY.length)) ?? [];
    assert.ok(!part || parts.includes(part), link);
    assert.ok(!file || existsSync(new URL(file, root)), link);
  }
});

// The release has every package a second time without its version, see .github/workflows/release.yml.
test('offers the packages by the names that a release gives them', () => {
  const windows = read('tool/build_windows.ps1');
  const [, name] = /\$name = "(.+)"/.exec(windows);
  const scripts = ['release', 'build_macos', 'build_ios', 'build_tvos'].map((script) => read(`tool/${script}.sh`)).join() + windows.replaceAll('$name', name);
  const packages = findAll(page + read('README.md'), /\/releases\/latest\/download\/([\w.-]+)/g);

  assert.ok(packages.length);
  for (const file of packages) {
    // Inno Setup adds the .exe by itself.
    assert.ok(scripts.includes(file.replace('everyfin', 'everyfin-$version').replace(/\.exe$/, '')), file);
  }
});

test('names the devices in one order, at the top and in the list', () => {
  const [line] = findAll(page, /<p class="runs">(.+)<\/p>/g);
  const [list] = findAll(page, /<ul class="kinds">([^]+?)<\/ul>/g);
  const named = findAll(line, /href="#(\w+)"/g);

  assert.deepEqual(named, findIds(list).filter((kind) => named.includes(kind)));
  assert.ok(named.length > 5);
});

test('has servers fetch the plugin from where its guide says', () => {
  const [address] = findAll(page, /<code id="catalogue">(.+)<\/code>/g);

  assert.ok(read('plugin/README.md').split(/\s+/).includes(address.replaceAll('<wbr>', '')));
});

test('names no version, which would be wrong after the next one', () => {
  assert.doesNotMatch(page, /\d+\.\d+\.\d+/);
});

test('comes with headers that let in only our own files, and leave the page for QR codes alone', () => {
  const rules = Object.fromEntries(
    read('site/_headers')
      .split(/\n(?=\/)/)
      .slice(1)
      .map((rule) => [rule.split('\n')[0], rule]),
  );
  const [policy] = findAll(rules['/*'], /Content-Security-Policy: (.+)/g);
  assert.match(policy, /^default-src 'none';.* frame-ancestors 'none'$/);
  for (const part of policy.split('; ')) {
    assert.match(part, /^[\w-]+ '(self|none)'$/);
  }

  for (const text of [...Object.values(pages), lost]) {
    assert.doesNotMatch(text, /<style|\s(style|on\w+)="|<script(?! src=)/);
  }

  // Its own script stands in it, and would no longer run.
  assert.match(rules['/in'], /! Content-Security-Policy\n/);
  assert.doesNotMatch(rules['/in'], /(default|script|style)-src/);

  // Most browsers get the film out of memory. Only our own pages show it inside of them.
  assert.match(rules['/film/*'], /! Content-Security-Policy\n.*default-src 'none'; media-src 'self' blob:;.* frame-ancestors 'self'$/m);
  assert.doesNotMatch(rules['/film/*'], /unsafe|https?:/);

  // Without a word about media, Chrome plays none of them.
  assert.match(rules['/films/*'], /! Content-Security-Policy\n.*default-src 'none'; media-src 'self';/);
});
