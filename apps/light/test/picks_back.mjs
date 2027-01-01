// "Pick for us" lies over the page it was opened from, and leads back there.
import assert from 'node:assert/strict';
import { PEOPLE, family } from './family.mjs';
import { ordinary, walk } from './menus_walk.mjs';
import { picksWorld } from './picks_server.mjs';
import { READY, fromFace, openDetails, openFilm, pickFrom } from './picks_walk.mjs';

const handful = ({ all }) => all('.picks-cards .card .caption');
/** Once a film plays. The controls can be in sight, and go first. */
const stop = async ({ press, rest, run, see, wait }) => {
  await wait("window.tv?.state === 'playing'");
  for (let i = 0; i < 3 && await run("!!document.querySelector('.watch')"); i++) await press('Escape'), await rest(500);
  await see(READY);
};

{
  const picks = picksWorld({ people: ['Alex', 'Sam'] });
  await walk('It leads back to the page of a title, also after another one and after a film', async app => {
    const { gone, press, run, see, shot, text, wait } = app;
    await openFilm(app);
    await see('.detail .backdrop .art');
    const title = await text('.detail .copy');
    for (const open of [() => openDetails(app), async () => { await press('Enter'); await stop(app); }]) {
      await pickFrom(app);
      await open();
      await press('Escape');
      await see('.detail .corner.selected');
      assert.equal(await text('.detail .copy'), title);
      await gone('.picks');
    }
    assert.equal(picks.played.length, 1);
    await shot('back-title');
    await press('Down');
    await see('.detail .hero .selected');
    await wait("!!document.querySelector('.detail .backdrop .art')");
    await press('Escape');
    await see('.home .card.selected');
  }, { ...picks.world, onTv: true });
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam'] });
  await walk('The people lie over it as well, and the page below is as it was', async app => {
    const { press, rest, run, see, wait } = app;
    await openFilm(app);
    await see('.detail .backdrop .art');
    await run("document.querySelector('.detail').isOld = true");
    await pickFrom(app);
    await wait("!!document.querySelector('.picks .backdrop .art')");
    assert.equal(await run("document.querySelectorAll('.backdrop .art').length"), 1, 'One large picture at a time');
    await fromFace(app, 'Manage people');
    await see('.people .selected');
    await press('Escape');
    await see('.picks .corner.selected');
    await press('Down', 'Escape');
    await see('.detail .corner.selected');
    assert.ok(await run("document.querySelector('.detail').isOld"));
    await wait("!!document.querySelector('.detail .backdrop .art')");
    await rest(300);
    await press('Down', 'Escape');
    await see('.home .card.selected');
  }, { ...picks.world, onTv: true });
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam', 'Kim'] });
  await walk('It can be opened from itself, and the first one goes on as it was', async app => {
    const { press, run, see, wait } = app;
    const chosen = () => run("[...document.querySelectorAll('.picks')].pop().querySelectorAll('.chosen .pick-name').length");
    await openFilm(app);
    await pickFrom(app, '.picks .pick-face.selected');
    await press('Enter');
    await wait(async () => (await handful(app)).length === 5);
    assert.equal(await chosen(), 2);
    await fromFace(app, 'Pick for us');
    await wait(async () => await run("document.querySelectorAll('.picks').length") === 2);
    await see('.picks ~ .picks .selected');
    await press('Escape');
    await see('.picks .corner.selected');
    assert.equal(await chosen(), 2);
    await press('Down', 'Right', 'Enter');
    await wait(async () => await chosen() !== 2);
    await see('.picks .pick-play');
    await press('Down', 'Enter');
    await stop(app);
    assert.equal(picks.played.length, 1);
    await press('Escape');
    await see('.detail .corner.selected');
  }, { ...picks.world, onTv: true });
}

{
  const picks = picksWorld({ people: ['Alex', 'Sam'] });
  await walk('A channel goes on below it until a film takes its place, and its page comes back', async app => {
    const { choose, find, goToPlace, isLit, it, openMenu, press, rest, run, see, text, wait } = app;
    const show = ordinary(it);
    await goToPlace('Live TV');
    await see('.guide .live-cell.selected');
    await find('Down', show.now);
    await press('Enter');
    await wait("tv.state === 'playing'");
    await press('Up');
    await see('.channel-list .selected');
    await openMenu();
    await choose("What's coming up");
    await see('.channel-page .planned');
    const channel = await text('.channel-page .split-info .name');
    await pickFrom(app);
    await rest(300);
    assert.equal(await run('tv.state'), 'playing');
    assert.equal(await run('tv.opens.length'), 1);
    await press('Enter');
    await see('.watch');
    await wait('tv.opens.length === 2');
    await stop(app);
    assert.equal(picks.played.length, 1, 'The first press was enough');
    await press('Escape');
    await see('.channel-page .planned');
    await see('.channel-page .corner.selected');
    assert.equal(await text('.channel-page .split-info .name'), channel);
    await press('Down', 'Right');
    await see('.channel-page .planned.selected');
    await press('Left');
    await isLit('Watch');
    await press('Escape');
    await see('.live-tv .live-cell.selected, .live-tv .live-row.selected');
  }, { ...picks.world, onTv: true });
}

{
  const world = family();
  const picks = picksWorld({ people: ['Alex', 'Sam'], policy: world.policy, features: world.features });
  await walk('It leads back to the time of the children, and that to the page below', async app => {
    const { press, see, wait } = app;
    await openFilm(app);
    await fromFace(app, 'Screen time for children');
    await see('.settings.alone .setting.selected');
    await pickFrom(app);
    await openDetails(app);
    await press('Escape');
    await see('.settings.alone .corner.selected');
    await press('Down');
    await wait(async () => (await app.lit()).startsWith('Kim'));
    await press('Escape');
    await see('.detail .corner.selected');
    await press('Down');
    await see('.detail .hero .selected');
  }, { ...picks.world, onTv: true, reply: data => data.path.startsWith(PEOPLE) ? world.reply(data) : picks.world.reply(data) });
}
