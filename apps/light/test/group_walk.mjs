// What the tests about watching together begin with.
import { Groups } from './group_server.mjs';

/** A server with groups, in which everybody [may] start one. */
export const world = ({ may = () => 'CreateAndJoinGroups', ...more } = {}) => ({
  onTv: true,
  ...more,
  reply({ method, path, search, headers, body, json, send, server, state }) {
    if (path === '/Users/Me') {
      server.answer({ method, path, search, headers: new Headers(headers) }).then(({ json: person }) => json({ ...person, Policy: { ...person.Policy, SyncPlayAccess: may(person) } }));
      return true;
    }
    state.groups ??= new Groups({ lines: state.lines, people: state.server.people });
    const answer = state.groups.answer({ method, path, headers, body });
    if (answer === undefined) return false;
    answer?.status ? send(answer.status) : answer ? json(answer) : send(204);
    return true;
  },
});

/** From the face to the groups. */
export async function openGroups(hands) {
  const { press, run, see, text, wait } = hands;
  for (let i = 0; i < 20 && !await run('!!document.querySelector(".navigation .selected")'); i++) await press('Up');
  await press(...Array(12).fill('Left'), 'Enter');
  await see('.drawer .selected');
  await wait(async () => (await text('.drawer .selected')).startsWith('Watch together'));
  await press('Enter');
  await see('.drawer .glyph.settings');
}

export async function startGroup(hands) {
  await openGroups(hands);
  await hands.press('Enter');
  await hands.see('.navigation .to-group');
}

export const isOn = (app, state = 'playing') => app.wait(`tv.state === '${state}'`);
