// Where administrators set how long others may watch.
import assert from 'node:assert/strict';
import { PEOPLE, family } from './family.mjs';
import { clock } from './hands.mjs';
import { walk } from './menus_walk.mjs';

const openMenu = async ({ it, press, rest, see, wait }) => {
  // The first time of all it is only there once the server has said what it can do.
  await wait(() => it.server.requests.includes('/everyfin/api/about'));
  await rest(300);
  await press('Up', 'Up');
  await see('.navigation .selected');
  await press('Left', 'Left', 'Enter');
  await see('.drawer .selected');
};

const open = async app => {
  await openMenu(app);
  await app.choose('Screen time for children');
  await app.see('.covering .setting.selected');
};

{
  const world = family();
  await walk('An administrator gives more for today, and sets the time of each day', async app => {
    const { all, choices, choose, find, gone, isLit, press, says, see, shot, text, wait } = app;
    const { kim, sent } = world;
    kim.devices.push({ id: 'phone', name: "Kim's phone", seen: '2026-12-24T12:00:00Z' });
    const head = () => text('.covering .covering .child-stand');
    const here = async () => await text('.covering .covering .setting.selected') ?? '';
    const row = name => wait(async () => (await here()).startsWith(name));
    await open(app);
    assert.deepEqual(await all('.setting.selected .option-label, .setting.selected .option-detail'), ['Kim', '1h 12m watched today  ·  2h 3m left']);
    assert.deepEqual((await all('.covering .setting')).map(one => one.split('\n').at(-1)), ['1h 12m watched today  ·  2h 3m left', 'No limit']);
    await shot('children');
    await press('Enter');
    await row('15 more minutes');
    await shot('child');
    await press('Enter');
    await wait(async () => await head() === '1h 12m watched today  ·  2h 18m left');
    assert.equal(sent.at(-1)[0], 'kim/today');
    assert.equal(sent.at(-1)[1].more, 15);
    await row('15 more minutes');
    await press('Down', 'Enter');
    await wait(async () => await head() === '1h 12m watched today  ·  2h 3m left');
    assert.equal(sent.at(-1)[1].more, -15);

    await press('Down', 'Down');
    await row('Monday');
    await press('Enter');
    await wait(async () => await text('.drawer .name') === 'Kim  ·  Monday');
    await shot('child-choice');
    assert.equal(await text('.drawer .selected'), 'As every day');
    assert.deepEqual((await choices()).slice(0, 4), ['As every day', 'No time', '15 min', '30 min']);
    const before = sent.length;
    await choose('As every day');
    await gone('.drawer');
    assert.equal(sent.length, before, 'The same again changes nothing');
    await press('Enter');
    await see('.drawer .selected');
    await choose('1h 30m');
    await wait(() => sent.length > before);
    await wait(async () => (await here()).includes('1h 30m'));
    assert.deepEqual(sent.at(-1)[1].days, { sun: 180, sat: 180, mon: 90 });

    await find('Down', 'Downloads');
    assert.match(await here(), /Only on Kim's tablet/);
    await press('Enter');
    await says('On this device, Kim can download films');
    await shot('child-device');
    await choose("Kim's phone");
    await wait(() => sent.at(-1)[0] === 'kim/device');
    await says('A previous device may still play films without your server until');
    await press('Escape');
    await wait("document.querySelectorAll('.covering').length === 1");
    await isLit('Kim');
    await press('Escape');
    await gone('.covering');
    assert.ok(await app.run('!!document.querySelector(".navigation .button.selected .avatar")'), 'The remote is on the face again');
  }, world);
}


const CHANGED = 'Somebody else has changed this just now. Look at it again.';

{
  const world = family();
  await walk('What was not set goes back, and a word says why', async app => {
    const { choose, find, gone, press, says, text, toast, wait } = app;
    const everyDay = async () => (await text('.covering .covering .setting.selected') ?? '').split('\n').at(-1);
    await open(app);
    await press('Enter');
    await find('Down', 'Every day');
    for (const [refusal, shown, words] of [[409, '1h', CHANGED], [500, '1h', null]]) {
      world.refusal = refusal;
      if (refusal === 409) Object.assign(world.kim, { minutes: 60, rev: '60' });
      await press('Enter');
      await app.see('.drawer .selected');
      await choose('3h');
      await gone('.drawer');
      words ? await toast(words) : await app.see('.recording-notice');
      await wait(async () => await everyDay() === shown);
    }
  }, world);
}

{
  const world = family({ isOn: false });
  await walk('The page of the server leads there as well, also while nobody has a limit', async app => {
    const { choose, find, goToPlace, press, run, see, text, wait } = app;
    await goToPlace('Settings');
    await see('.settings');
    await find('Down', 'Server');
    await press('Right');
    await find('Down', 'Screen time for children');
    assert.match(await text('.setting.selected'), /Off/);
    await press('Enter');
    await see('.covering .setting.selected');
    await press('Enter');
    await find('Down', 'Every day');
    await press('Enter');
    await see('.drawer .selected');
    Object.assign(world.features.limits, { on: true, people: 2 });
    await choose('3h');
    await wait(async () => (await text('.covering .covering .setting.selected') ?? '').includes('3h'));
    await press('Escape');
    await wait("document.querySelectorAll('.covering').length === 1");
    await press('Escape');
    await wait(async () => (await text('.setting.selected') ?? '').includes('On for 2 people'));
    assert.ok(await run("!document.querySelector('.covering')"));
  }, world);
}

{
  const world = family();
  const everybody = { ...world, reply: data => data.path === PEOPLE ? (data.json({ people: [] }), true) : world.reply(data) };
  await walk('A server on which everybody is an administrator says so', async app => {
    await openMenu(app);
    await app.choose('Screen time for children');
    await app.says('Everybody on this server is an administrator. They have no limit.');
    await app.press('Escape');
    await app.gone('.covering');
  }, everybody);
}

{
  const world = family();
  world.isAway = true;
  await walk('A server that does not answer is asked again', async app => {
    const { isLit, it, press, rest, run, see, wait } = app;
    await openMenu(app);
    await app.choose('Screen time for children');
    await isLit('Try again');
    let letGo;
    world.held = new Promise(done => { letGo = done; });
    const asked = () => it.server.requests.filter(path => path === PEOPLE).length;
    const before = asked();
    await run('skip(61000)');
    await wait(() => asked() > before);
    await rest(200);
    await isLit('Try again');
    assert.equal(await run("document.querySelector('.covering .fins')"), null, 'It says so for as long as nothing else is known');
    world.isAway = false;
    letGo();
    await isLit('Kim');
  }, { ...world, early: clock });
}

{
  const world = family();
  world.isAway = true;
  await walk('Whoever presses the button sees that it is asked', async app => {
    await openMenu(app);
    await app.choose('Screen time for children');
    await app.isLit('Try again');
    let letGo;
    world.held = new Promise(done => { letGo = done; });
    await app.press('Enter');
    await app.see('.covering .fins');
    world.isAway = false;
    letGo();
    await app.isLit('Kim');
  }, world);
}

for (const given of [{ isAdministrator: false }, { isOn: false }]) {
  const world = family(given);
  await walk(`Nobody finds a way there ${given.isOn === false ? 'while it is off' : 'who is no administrator'}`, async app => {
    await openMenu(app);
    assert.ok(!(await app.choices()).includes('Screen time for children'));
    assert.deepEqual(app.it.server.requests.filter(path => path.includes('/limits/')), []);
  }, world);
}
