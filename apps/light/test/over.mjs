// What lies over a page keeps the remote until it is gone, and what somebody does there goes on.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { decides } from './requests_walk.mjs';
import { SeerrServer } from './seerr_server.mjs';
import { serveSimple } from './simple_server.mjs';

/** The app of Alex, who decides about requests. */
async function walk(what, steps) {
  const seerr = new SeerrServer({ permissions: decides });
  const it = await serveSimple(process.env.LIGHT_BUILD, { on: false, features: seerr.about().features, reply: request => seerr.reply(request) });
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: it.signIn(['Alex', 'Sam']) });
  const hands = handsOn(page);
  const { all, down, press, rest, run, see, text, up, wait } = hands;
  const app = {
    ...hands, it, seerr,
    lit: () => all('.selected'),
    isLit: words => wait(async () => (await all('.selected')).join(' & ').startsWith(words)),
    async goTo(name) {
      for (let i = 0; i < 20 && !(await text('.row.active .row-title') ?? '').startsWith(name); i++) {
        await press('Down');
        await rest(200);
      }
    },
    async openMenu() {
      await down('Enter');
      await see('.item-menu .selected');
      await up('Enter');
    },
    async choose(name) {
      for (let i = 0; i < 12 && !(await text('.item-menu .selected')).endsWith(name); i++) await press('Down');
      await press('Enter');
    },
    /** Another device of Alex has changed the rows of Home. */
    async changeHome(next) {
      const before = it.server.requests.length;
      it.server.followed = { merged_next_up: [next, ++changes] };
      await run(`for (const hidden of [true, false]) {
        Object.defineProperty(document, 'hidden', { configurable: true, value: hidden });
        document.dispatchEvent(new Event('visibilitychange'));
      }`);
      await wait(() => it.server.requests.slice(before).includes('/DisplayPreferences/settings'));
      // Home waits for a moment of rest before it takes what is new.
      await rest(1200);
    },
  };
  let changes = 0;
  try {
    await see('.home .card.selected');
    await steps(app);
    console.log(what);
  } catch (error) {
    if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/over-problem.png`);
    throw Error(what, { cause: error });
  } finally {
    await page.close();
    it.server.close();
  }
}

/** Goes to a request of their own that waits. */
async function goToRequest({ goTo, press, text }) {
  await goTo('Your requests');
  for (let i = 0; i < 8 && !(await text('.card.selected')).startsWith('North Window'); i++) await press('Right');
}

await Promise.all([
  walk('A request on Home is taken back while Home gets something new', async app => {
    const { changeHome, choose, gone, isLit, lit, openMenu, press, says, see, seerr } = app;
    await goToRequest(app);
    await openMenu();
    await changeHome('on');
    await choose('Take back');
    await see('.asking .button.selected');
    assert.equal((await lit()).length, 1);
    await changeHome('off');
    await press('Right');
    await isLit('Take back');
    await press('Enter');
    await says('Taken back');
    await gone('.asking');
    assert.ok(!seerr.wishes.some(wish => wish.number === 107));
    await see('.home .card.selected');
    const [before] = await lit();
    await press('Up');
    await app.wait(async () => (await lit())[0] !== before);
  }),

  walk('A request on Home is approved while Home gets something new', async app => {
    const { changeHome, choose, lit, openMenu, press, says, see, seerr, wait } = app;
    await goToRequest(app);
    await openMenu();
    await changeHome('on');
    await choose('Approve');
    await says('Approved');
    assert.equal(seerr.wishes.find(wish => wish.number === 107).status, 2);
    await see('.home .card.selected');
    const [before] = await lit();
    await press('Up');
    await wait(async () => (await lit())[0] !== before);
  }),
]);
