import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { linesOf } from './lines.mjs';
import { SeerrServer } from './seerr_server.mjs';
import { serve } from './server.mjs';

const keys = { PageUp: 33, PageDown: 34, Enter: 13, Escape: 27, Left: 37, Up: 38, Right: 39, Down: 40 };
export const decides = 2;
export const asks = 32;

/** What a page asks about every 15 seconds comes twice in a second. */
export const hurry = hurryFrom(15000);

/** What takes at least [least] milliseconds, but no longer than a few minutes, takes half a second. */
export function hurryFrom(least) {
  return `const later = setTimeout; setTimeout = (run, time, ...more) => later(run, time >= ${least} && time < 400000 ? 500 : time, ...more);`;
}

/** The app with somebody signed in, on a server whose plugin leads to [seerr], or without one. */
async function open(seerr, early) {
  const people = new Map();
  const server = await serve(process.env.LIGHT_BUILD || 'apps/light/build/Everyfin', 0, {
    sample: true,
    prepare({ items }) {
      const charge = items.find(item => item.Name === 'Charge');
      const caminandes = items.find(item => item.Name === 'Caminandes');
      charge.ProviderIds = { Tmdb: '106' };
      caminandes.ProviderIds = { Tmdb: '202' };
      for (const item of items) {
        if (item.Type === 'BoxSet') item.ProviderIds = { Tmdb: '501' };
        for (const person of item.People || []) people.set(person.Id, person.Name);
      }
      if (seerr) seerr.library[106] = charge.Id;
      if (seerr?.here[202]) seerr.library[202] = caminandes.Id;
    },
    reply(request) {
      if (request.path === '/Persons') {
        const Items = Array.from(people, ([Id, Name]) => ({ Id, Name, Type: 'Person' }));
        request.json({ Items, TotalRecordCount: Items.length });
        return true;
      }
      const id = /^\/Items\/(\w+)$/.exec(request.path)?.[1];
      if (!people.has(id)) return seerr?.reply(request) ?? false;
      request.json({ Id: id, Name: people.get(id), Type: 'Person', ProviderIds: { Tmdb: '403' } });
      return true;
    },
  });
  const lines = linesOf(server.http);
  const page = await openBrowser(process.env.BROWSER || 'chromium', server.origin, { width: 1280, height: 720, early });
  const run = expression => page.run(expression);
  const event = (type, name) => {
    const key = keys[name] >= 37 ? 'Arrow' + name : name;
    return page.send('Input.dispatchKeyEvent', { type, key, windowsVirtualKeyCode: keys[name] });
  };
  const press = async (...names) => {
    for (const name of names) for (const type of ['keyDown', 'keyUp']) await event(type, name);
  };
  const type = async text => {
    for (const key of text) {
      await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key, text: key });
      await page.send('Input.dispatchKeyEvent', { type: 'keyUp', key });
    }
  };
  const rest = time => new Promise(done => setTimeout(done, time));
  const wait = async expression => {
    for (const end = Date.now() + 12000; Date.now() < end; await rest(30)) {
      if (page.problems.length) throw Error(page.problems.join('\n'));
      if (typeof expression === 'function' ? expression() : await run(expression)) return;
    }
    throw Error('Missing ' + expression + '\n' + await run('document.body.innerText.slice(0, 600)'));
  };
  const see = selector => wait(`!!document.querySelector(${JSON.stringify(selector)})`);
  const read = selector => run(`document.querySelector(${JSON.stringify(selector)})?.textContent`);
  const reads = (selector, text) => wait(`document.querySelector(${JSON.stringify(selector)})?.textContent.includes(${JSON.stringify(text)})`);
  await see('.address input.selected');
  await type(server.origin);
  await press('Enter', 'Enter');
  await see('.login-list .selected');
  await press('Enter');
  await see('.sign-in .selected');
  await type('films');
  await press('Enter', 'Enter');
  await see('.home .card.selected');
  const close = async () => {
    await page.close?.();
    server.close();
  };
  return { run, event, press, type, rest, wait, see, read, reads, server, lines, close };
}

export async function openDiscover({ press, reads, see }) {
  await reads('.navigation', 'Discover');
  await press('Up', 'Right');
  await see('.outside .card .caption');
  await press('Down');
}

/** Walks through the app as somebody with [permissions]. */
export async function walk(what, permissions, steps, { seerr = new SeerrServer({ permissions }), early } = {}) {
  const app = await open(seerr, early);
  try {
    await steps(app, seerr);
    console.log(what);
  } catch (error) {
    throw Error(what, { cause: error });
  } finally {
    await app.close();
  }
}

/** The row of a page with this name, for an expression in the page. */
export const row = name => `[...document.querySelectorAll('.row')].find(row => row.querySelector('.row-title')?.textContent.includes(${JSON.stringify(name)}))`;
