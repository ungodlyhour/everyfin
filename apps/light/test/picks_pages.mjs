// Every page with a face in its corner leads to "Pick for us", and is there again after that.
import assert from 'node:assert/strict';
import { walk } from './menus_walk.mjs';
import { picksWorld } from './picks_server.mjs';
import { openDetails, openFilm, pickFrom } from './picks_walk.mjs';

const until = async ({ press, rest, run }, key, test) => {
  for (let i = 0; i < 14 && !await run(test); i++) await press(key), await rest(150);
  assert.ok(await run(test), test);
};
const more = async ({ choose, find, press, see }, name) => {
  await find('Right', 'More');
  await press('Enter');
  await see('.drawer .selected');
  await choose(name);
};
const openSetting = async ({ find, goToPlace, press, see }, page, name) => {
  await goToPlace('Settings');
  await see('.settings .selected');
  await find('Down', page);
  await press('Right');
  await find('Down', name);
  await press('Enter');
  await see('.settings.alone .selected');
};
const openAlbum = async ({ find, goToPlace, press, see }) => {
  await goToPlace('Music');
  await see('.library.shelves .card.selected');
  await find('Right', 'Peer Gynt');
  await press('Enter');
  await see('.album .play.selected');
};
/** How somebody gets to them from Home. */
const ways = {
  'somebody in a film': async app => {
    await openFilm(app);
    await until(app, 'Down', "!!document.querySelector('.card.selected')");
    await app.press('Enter');
    await app.gone('.detail .story-stop');
    await app.see('.detail .hero .button.selected');
  },
  'the whole story': async app => {
    await openFilm(app);
    await until(app, 'Up', "!!document.querySelector('.story-stop.selected')");
    await app.press('Enter');
    await app.see('.story');
  },
  'what is in a file': async app => {
    await openFilm(app);
    await more(app, 'About the file');
    await app.see('.story');
  },
  'an album': openAlbum,
  'whoever made it': async app => {
    await openAlbum(app);
    await more(app, 'Go to Edvard Grieg');
    await app.see('.artist .hero .button.selected');
  },
  'a playlist': async ({ find, goToPlace, press, see }) => {
    await goToPlace('Playlists');
    await see('.library .card');
    await press('Down');
    await find('Right', 'Short Films');
    await press('Enter');
    await see('.playlist .selected');
  },
  'a collection': async ({ goToPlace, press, see }) => {
    await goToPlace('Collections');
    await see('.library .card');
    await press('Down', 'Enter');
    await see('.detail .hero .button.selected');
  },
  'a season': async app => {
    await app.goTo('New in Series');
    await app.press('Enter');
    await app.see('.detail .hero .button.selected');
    await app.find('Right', 'More');
    await until(app, 'Down', "!!document.querySelector('.seasons .button.selected')");
    await app.press('Enter');
    await app.see('.season .entry.selected');
  },
  'the rows of Home': app => openSetting(app, 'Home', 'Rows'),
  'the libraries': app => openSetting(app, 'Home', 'Arrange libraries'),
  'a licence': async app => {
    await openSetting(app, 'About', 'Licences');
    await app.press('Down', 'Enter');
    await app.see('.licence');
  },
};

{
  const picks = picksWorld({ people: ['Alex', 'Sam'] });
  await walk('Every page that it can be opened from is there again', async app => {
    const { press, rest, run, see, wait } = app;
    const shown = () => run("(({ className, innerText }) => className + innerText.replace(/Ends at \\S+|\\s/g, ''))(document.querySelector('#screen > :not(.picks):not(.toasts)'))");
    for (const [name, open] of Object.entries(ways)) {
      await open(app);
      await rest(700);
      const before = await shown();
      await pickFrom(app);
      await openDetails(app);
      await press('Escape');
      await see('.corner.selected');
      await wait(async () => await shown() === before).catch(async cause => { throw Error(name, { cause }); });
      await run('location.reload()');
      await see('.home .card.selected');
    }
  }, { ...picks.world, onTv: true });
}
