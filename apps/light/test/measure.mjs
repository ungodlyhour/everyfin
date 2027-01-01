// The walks that a TV takes by itself to report times and memory: measure/*.js. Needs the build that has them, from
// MEASURE=/report tool/build_light.sh.
import assert from 'node:assert/strict';
import { openBrowser, sleep } from '../../../tool/cast_page/browser.mjs';
import { serve } from './server.mjs';
import { television, watchAnswers, watchLibrary } from './watch_tv.mjs';

const server = await serve(process.env.LIGHT_BUILD + 'Trial', 0, { prepare: watchLibrary, reply: watchAnswers([]) });
// The player of a TV reads the list of a channel.
server.live.film = '/Videos/channel/master.m3u8?VideoCodec=h264';
const person = server.people[0];
const account = { serverId: 'x', serverName: 'Home', userId: person.Id, userName: person.Name, token: person.token, baseUrl: server.origin };
const stored = { accounts: JSON.stringify([account]), active_account: 'x/' + person.Id, ask_who: 'off' };
const page = await openBrowser(process.env.BROWSER, server.origin, {
  early: `(${television})(true); window.lightHurry = 5;
    for (const [name, value] of Object.entries(${JSON.stringify(stored)})) localStorage.setItem('everyfin-light:' + name, value);`,
});
try {
  const reports = new Map();
  while (!reports.has('end')) {
    await sleep(100);
    assert.deepEqual(page.problems, []);
    for (const report of server.reports.splice(0).map(JSON.parse)) {
      assert.equal(report.stopped, undefined, `The walk "${report.step}" stops: ${report.stopped}`);
      assert.deepEqual(report.errors ?? [], [], `During the walk "${report.step}": ${page.logged.slice(-3).join('\n')}`);
      reports.set(report.step, report);
    }
  }
  assert.deepEqual([...reports.keys()], ['home', 'title', 'watch', 'live', 'library', 'search', 'music', 'end']);
  const { home, title, watch, live, library, search, music } = Object.fromEntries(reports);
  assert.ok(home.hits > 0 && home.marks.picture > 0);
  assert.ok(title.open > 0 && title.back > 0);
  assert.ok(watch.firstMovement > 0 && watch.words && watch.arrows.hits === 10);
  assert.ok(watch.jumps.length === 10 && watch.jumps.every(jump => jump.ms > 0));
  assert.equal(server.requests.filter(path => path.includes('/Trickplay/')).length, 1, 'one sheet has the pictures of all jumps');
  assert.ok(live.firstMovement > 0 && live.rounds.every(round => round.response.hits === 60 && round.cells > 0));
  assert.ok(library.size > 1000 && library.jump > 0);
  assert.ok(search.results > 0);
  assert.ok(music.song > 0 && music.playing);
  console.log('Every walk of the measurements goes its whole way');
} finally {
  await page.close();
  server.close();
}
