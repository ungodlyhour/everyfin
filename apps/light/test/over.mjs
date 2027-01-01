// What lies over a page keeps the remote until it is gone, and what somebody does there goes on.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { decides, row } from './requests_walk.mjs';
import { SeerrServer } from './seerr_server.mjs';
import { serveSimple } from './simple_server.mjs';

const exits = `window.tizen = { application: { getCurrentApplication: () => ({ exit: () => { window.hasLeft = true; } }) } };`;
/** Tells how many timers are running that take a while. */
const counts = `{ const running = new Set;
  for (const [set, clear] of [['setTimeout', 'clearTimeout'], ['setInterval', 'clearInterval']]) {
    const [start, stop] = [window[set], window[clear]];
    window[set] = (work, time, ...more) => {
      const timer = start((...all) => { if (set === 'setTimeout') running.delete(timer); return work(...all); }, time, ...more);
      if (time > 900) running.add(timer);
      return timer;
    };
    window[clear] = timer => { running.delete(timer); stop(timer); };
  }
  window.countTimers = () => running.size;
}`;

/** The app of Alex, who decides about requests and looks after the home pages of others. */
async function walk(what, steps, seerr = new SeerrServer({ permissions: decides })) {
  const it = await serveSimple(process.env.LIGHT_BUILD, { on: false, features: seerr.about().features, reply: request => seerr.reply(request) });
  const [me, ...others] = it.server.people;
  it.care.looksAfter = true;
  for (const other of others) it.helpers[other.Id] = [me.Id];
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: counts + exits + it.signIn(['Alex', 'Sam']) });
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

/** A service for requests that says nothing to [questions] until it is let go. */
function slow(questions) {
  const seerr = new SeerrServer({ permissions: decides });
  seerr.hold(questions);
  return seerr;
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

  walk('What comes to Home behind the question about leaving has no highlight', async app => {
    const { gone, goTo, lit, press, rest, run, see, seerr, wait } = app;
    const [asking] = seerr.held;
    await wait(() => asking.count);
    await press('Escape', 'Escape');
    await see('.question .button.selected');
    asking.letGo();
    await wait(() => seerr.asked.includes('movie/103'));
    await rest(1200);
    assert.equal((await lit()).length, 1);
    await see('.question .button.selected');
    await press('Escape', 'Down');
    await gone('.question');
    await see('.home .card.selected');
    await goTo('Your requests');
    await press('Escape', 'Escape', 'Right', 'Enter');
    await gone('.question');
    assert.ok(!await run('window.hasLeft'));
    await press('Escape', 'Enter');
    assert.ok(await run('window.hasLeft'));
  }, slow(/^GET user\/1\/requests/)),

  walk('Nothing of the bar stays when the page changes behind the question about leaving', async app => {
    const { it, press, rest, run, see } = app;
    const change = async (isSimple, place) => {
      it.on = isSimple;
      it.tell('simple-switch');
      await see(place);
      await rest(1500);
    };
    const count = () => run('countTimers()');
    await rest(1500);
    await change(true, '.six-place.selected');
    const usual = await count();
    for (let i = 0; i < 2; i++) {
      await change(false, '.home .card.selected');
      await press('Escape', 'Escape');
      await see('.question');
      await change(true, '.six-place.selected');
      assert.equal(await count(), usual);
    }
  }),

  walk('The list of people to look after stays over Home, and gives the highlight back', async app => {
    const { changeHome, choose, gone, isLit, lit, openMenu, press, see, wait } = app;
    const open = async () => {
      await openMenu();
      await choose("Put on somebody's home page");
      await isLit('Sam');
    };
    const [card] = await lit();
    await open();
    await changeHome('on');
    assert.deepEqual(await lit(), ['Sam']);
    await press('Escape');
    await gone('.drawer');
    await wait(async () => (await lit())[0] === card);
    await open();
    await changeHome('off');
    await press('Down', 'Enter');
    await see('.care .care-place.selected');
  }),

  walk('The list of people to look after has the digits to itself', async app => {
    const { choose, gone, goTo, isLit, lit, openMenu, press, rest, text, wait } = app;
    await press('Up', 'Left', 'Down');
    await wait(row('Suggestions for you'));
    await press(...Array(7).fill('Right'));
    await goTo('Suggestions for you');
    const [card] = await lit();
    await openMenu();
    await choose("Put on somebody's home page");
    await isLit('Sam');
    const field = await text('.search .field');
    await press(5);
    await rest(300);
    assert.equal(await text('.search .field'), field);
    assert.deepEqual(await lit(), ['Sam']);
    await press('Escape');
    await gone('.drawer');
    await wait(async () => (await lit())[0] === card);
  }),

  walk('The settings have the highlight back from the list of people to look after', async app => {
    const { gone, isLit, press, see, text } = app;
    await press('Up', ...Array(14).fill('Right'), 'Enter');
    await see('.setting-name.selected');
    await press('Down', 'Enter');
    for (let i = 0; i < 12 && !(await text('.setting.selected')).startsWith('People I look after'); i++) await press('Down');
    await press('Enter');
    await isLit('Sam');
    await press('Escape');
    await gone('.drawer');
    await isLit('People I look after');
  }),
]);
