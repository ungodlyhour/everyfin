// What the tests about watching together begin with.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { Groups } from './group_server.mjs';
import { handsOn } from './hands.mjs';
import { television } from './watch_tv.mjs';

/** A server with groups, in which everybody [may] start one, before whatever else it has. */
export const world = ({ may = () => 'CreateAndJoinGroups', ...more } = {}) => ({
  onTv: true,
  ...more,
  reply(request) {
    const { method, path, search, headers, body, json, send, server, state } = request;
    if (path === '/Users/Me') {
      server.answer({ method, path, search, headers: new Headers(headers) }).then(({ json: person }) => json({ ...person, Policy: { ...person.Policy, SyncPlayAccess: may(person) } }));
      return true;
    }
    state.groups ??= new Groups({ lines: state.lines, people: state.server.people });
    const answer = state.groups.answer({ method, path, headers, body });
    if (answer === undefined) return more.reply?.(request) ?? false;
    answer?.status ? send(answer.status) : answer ? json(answer) : send(204);
    return true;
  },
});

/** From the face to the groups. */
export async function openGroups(hands) {
  const { press, run, see, text } = hands;
  for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
  await press(...Array(14).fill('Left'), 'Enter');
  await see('.drawer .selected');
  // The people who are known here stand first.
  for (let i = 0; i < 9 && !(await text('.drawer .selected')).startsWith('Watch together'); i++) await press('Down');
  await press('Enter');
  await see('.drawer .glyph.settings');
}

export async function startGroup(hands) {
  // What the server says about it comes over the line.
  await hands.wait(() => hands.it.lines.size > 0);
  await openGroups(hands);
  await hands.press('Enter');
  await hands.see('.navigation .to-group');
}

export const isOn = (app, state = 'playing') => app.wait(`tv.state === '${state}'`);

/** Somebody else, at another TV. */
export async function welcome(it, name, steps) {
  const page = await openBrowser(process.env.BROWSER, it.server.origin, { early: `(${television})(true);` + it.signIn([name]) });
  const hands = handsOn(page);
  try {
    await hands.see('.home .card.selected');
    await steps({ ...hands, page });
  } finally {
    await page.close();
  }
}

const PAGES = { film: 'watch', 'another film': 'watch', channel: 'live-tv', album: 'listening', 'another album': 'listening' };

/** Somebody else in the group has chosen this. */
export function choose(it, kind) {
  const { library, people, recorded } = it.answers;
  const film = name => [library.all.find(one => one.Name === name).Id];
  const album = name => library.all.filter(one => one.Type === 'Audio' && one.Album === name).map(one => one.Id);
  const queues = {
    film: () => film('Spring'),
    'another film': () => film('Big Buck Bunny'),
    channel: () => [recorded.channels[2].Id],
    album: () => album('Goldberg Variations'),
    'another album': () => album('Peer Gynt'),
  };
  const headers = { authorization: people.find(one => one.Name === 'Alex').token };
  const body = { PlayingQueue: queues[kind](), PlayingItemPosition: 0, StartPositionTicks: 0 };
  it.groups.answer({ method: 'POST', path: '/SyncPlay/SetNewQueue', headers, body });
}

/** The layers that are in sight, and the one in front where a menu would be. */
export const look = ({ run }) => run(`(() => {
  const nameOf = layer => layer?.className.split(' ')[0];
  const layers = Array.from(document.querySelectorAll('#screen > *')).filter(one => one.className && !one.matches('.toasts, .corner'));
  return {
    all: layers.filter(one => getComputedStyle(one).display !== 'none').map(nameOf),
    front: nameOf(document.elementFromPoint(innerWidth * 0.8, innerHeight / 2).closest('#screen > *')),
  };
})()`);

/** Each of them has the screen and the remote for itself. */
export async function goOnWith(app, ...kinds) {
  const { all, it, wait } = app;
  for (const kind of kinds) {
    choose(it, kind);
    const page = PAGES[kind];
    try {
      await wait(async () => (await look(app)).front === page && it.groups.all[0].state === 'Playing');
    } catch (error) {
      throw Error(`The ${kind} is not in front, but ${JSON.stringify(await look(app))}`, { cause: error });
    }
    await isOn(app);
    if (page === 'listening') {
      await app.see('.listening .controls .selected');
      assert.equal((await all('.selected')).length, 1);
    } else {
      assert.deepEqual((await look(app)).all, [page], 'the picture is below the app');
    }
  }
}

/** Leads back from what plays, and returns what has the remote there. */
export async function leave({ gone, leaveVideo, lit, press, run }) {
  if (await run('!!document.querySelector(".watch")')) {
    await leaveVideo();
  } else {
    await press('Escape');
    await gone('.listening');
  }
  return lit();
}
