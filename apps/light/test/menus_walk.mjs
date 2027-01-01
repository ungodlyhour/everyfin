import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';
import { television } from './watch_tv.mjs';

const only = process.argv[2];

/** The app of Alex, in a [world] with a policy, features of our plugin and answers of its own. Something [early] runs before the app.
 *  The first of some [people] is the one who is here, [settings] are theirs, and [own] is what else the TV
 *  knows of them. */
export async function walk(what, steps, world = {}) {
  if (only && !what.includes(only)) return;
  const it = await serveSimple(process.env.LIGHT_BUILD, { on: false, ...world });
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: (world.early ?? '') + (world.onTv ? `(${television})(true);` : '') + it.signIn(world.people ?? ['Alex'], world.settings, world.own) });
  const hands = handsOn(page);
  const { all, down, press, rest, run, see, text, up, wait } = hands;
  const lit = () => text('.selected');
  const app = {
    ...hands, it, lit,
    isLit: words => wait(async () => (await lit() ?? '').startsWith(words)),
    shot: async name => process.env.LIGHT_SHOTS && (await rest(500), await page.shoot(`${process.env.LIGHT_SHOTS}/${name}.png`)),
    /** Moves on by [key] until [name] is lit. */
    async find(key, name) {
      for (let i = 0; i < 30; i++) {
        if ((await lit() ?? '').startsWith(name)) return;
        await press(key);
        await rest(150);
      }
      throw Error(`${name} is not there, but ${await lit()}`);
    },
    async goTo(row) {
      for (let i = 0; i < 20 && !(await text('.row.active .row-title') ?? '').startsWith(row); i++) {
        await press('Down');
        await rest(200);
      }
    },
    async goToPlace(name) {
      for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
      await app.find('Right', name);
      await press('Enter');
    },
    async openMenu() {
      await down('Enter');
      await see('.drawer .selected');
      await up('Enter');
      // What only the server knows comes a moment later.
      await rest(300);
    },
    /** Goes through a menu, which only has the lines that are in sight, and comes back. */
    async choices() {
      const names = [];
      for (let name; (name = await text('.drawer .selected .option-label')) !== names.at(-1); await press('Down')) names.push(name);
      await press(...names.map(() => 'Up'));
      return names;
    },
    async choose(name) {
      const label = () => text('.drawer .selected .option-label');
      for (let before; (await label()) !== name; await press('Down')) {
        if (before === await label()) throw Error(`${name} is not there, but ${before}`);
        before = await label();
      }
      await press('Enter');
    },
    toast: words => wait(async () => (await all('.recording-notice .toast-words')).includes(words)),
  };
  try {
    await see(world.start ?? '.home .card.selected');
    await steps(app);
    assert.deepEqual(it.answers.unanswered, []);
    console.log(what);
  } catch (error) {
    if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/menus-problem.png`);
    throw Error(what, { cause: error });
  } finally {
    await page.close();
    it.server.close();
  }
}

/** A series that is on now, and a later one on the same channel, neither of which anybody records, whatever the time is. */
export function ordinary({ answers: { guide, recorded } }) {
  const isPlain = ({ name }) => recorded.programmes[name].IsSeries && !['Harbour Lights', 'Night Ferry'].includes(name);
  const now = Date.now();
  for (const { Id, Name } of recorded.channels) {
    const [show, ...next] = guide.list([Id], now, now + 86400000);
    const later = next.find(one => isPlain(one) && one.name !== show.name);
    if (isPlain(show) && later) return { channel: Name, now: show.name, later: later.name };
  }
  throw Error('There is always one');
}

export const holds = (it, name) => it.answers.library.all.find(one => one.Name === name)?.Holds ?? [];
