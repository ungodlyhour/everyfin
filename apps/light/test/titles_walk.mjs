// A way through the pages about one thing, each with a browser and a server of its own.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveTitles } from './titles_server.mjs';
import { television } from './watch_tv.mjs';

export const ALL = '.detail .row-title';
export const LIT = '.selected';

/** Opens the page of [name], with everything drawn at [zoom] percent and these [settings], and goes through it. What is
 * [late] comes with it.release(), and what is [away] stays so until it.away is null. Music is like what it.alike says. It plays
 * [onTv] with the player of one, [adapt] changes the library before anybody asks for it, and [early] runs before the app. */
export async function walk(what, name, steps, { zoom = 100, settings = {}, late, away, refusal = 503, alike, onTv = false, early = '', adapt } = {}) {
  const it = await serveTitles(process.env.LIGHT_BUILD, adapt);
  if (late) it.release = it.keepBack(late);
  Object.assign(it, { away, refusal, alike });
  it.show(name);
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: early + (onTv ? `(${television})(true);` : '') + it.signIn({ display_size: zoom, ...settings }) });
  const app = handsOn(page);
  app.lit = () => app.text(LIT);
  app.reads = (selector, words) => app.wait(async () => (await app.text(selector))?.includes(words));
  app.goes = async (key, words) => { await app.press(key); await app.reads(LIT, words); };
  app.asked = pattern => it.server.requests.filter(path => pattern.test(path)).length;
  app.menu = async name => {
    await app.down('Enter');
    await app.see('.item-menu .selected');
    await app.up('Enter');
    for (let i = 0; i < 12 && await app.lit() !== name; i++) await app.press('Down');
    await app.press('Enter');
  };
  try {
    await app.see('.home .card.selected');
    await (name === 'programme' ? app.menu('Details') : app.press('Enter'));
    await steps(app, it);
    assert.deepEqual(page.problems, []);
    console.log(what);
  } catch (error) {
    throw Error(what, { cause: error });
  } finally {
    await page.close();
    it.server.close();
  }
}
