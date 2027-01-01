// A channel that is on, and everything that lies over it or over the pages of Live TV.
import assert from 'node:assert/strict';
import { walk } from './menus_walk.mjs';

let release;
const late = new Promise(resolve => { release = resolve; });
await walk('Live TV finds its place in the bar also while a menu is over Home', async app => {
  const { all, goToPlace, openMenu, press, rest, see } = app;
  assert.ok(!(await all('.navigation .button')).includes('Live TV'));
  await openMenu();
  release();
  await rest(500);
  await press('Escape');
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
}, {
  reply({ path, search, headers, json, server }) {
    if (path !== '/LiveTv/Channels') return false;
    late.then(() => server.answer({ method: 'GET', path, search, headers: new Headers(headers) })).then(answer => json(answer.json));
    return true;
  },
});
