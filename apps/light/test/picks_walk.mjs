/** To "Pick for us" from the page that somebody is on, and further from there. */

/** Those that are on their way have no sign for playing yet. */
export const READY = '.picks .card.selected .pick-play';
/** From the face of a page to one of the choices behind it. */
export const fromFace = async ({ choose, press, rest, run, see }, name) => {
  for (let i = 0; i < 9 && !await run("!!document.querySelector('.corner.selected')"); i++) await press('Up'), await rest(100);
  await see('.corner.selected');
  await press('Enter');
  await see('.drawer .selected');
  await choose(name);
};
export const pickFrom = async (app, before = READY) => {
  await fromFace(app, 'Pick for us');
  await app.see(before);
};
export const openDetails = async ({ choose, openMenu, press, see }) => {
  await openMenu();
  await choose('Details');
  await see('.detail .hero .button.selected');
  await press('Escape');
  await see(READY);
};
export const openFilm = async ({ goTo, press, see }) => {
  await goTo('New in Films');
  await press('Right', 'Enter');
  await see('.detail .hero .button.selected');
};
