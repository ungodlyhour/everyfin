import { readFileSync } from 'node:fs';

export const PEOPLE = '/everyfin/api/limits/1/people';
const example = JSON.parse(readFileSync('plugin/examples/limits/people.json')).people;

/** Alex sets the time of others here. Kim is the first of the plugin's example, and Tom the second. */
export function family({ isOn = true, isAdministrator = true } = {}) {
  const people = structuredClone(example);
  const kim = people[0];
  const sent = [];
  const world = {
    kim, sent,
    policy: { IsAdministrator: isAdministrator },
    features: { limits: { v: [1], on: isOn, minutes: null, people: isAdministrator ? (isOn ? 1 : 0) : null } },
    /** Holds back who there is until this is over. */
    held: null,
    reply({ method, path, body, json, send }) {
      if (!path.startsWith(PEOPLE)) return false;
      if (method === 'GET') {
        Promise.resolve(world.held).then(() => world.isAway ? send(503) : json({ people }));
        return true;
      }
      sent.push([path.slice(PEOPLE.length + 1).replace(kim.id, 'kim'), body]);
      if (world.refusal) return send(world.refusal, '{}'), true;
      if (path.endsWith('/today')) {
        kim.today = { ...kim.today, left: kim.today.left + body.more * 60, extra: kim.today.extra + body.more * 60 };
      } else if (path.endsWith('/device')) {
        if (kim.device) kim.previousUntil = '2027-01-26T03:00:00Z';
        kim.device = kim.devices.find(one => one.id === body.device) ?? null;
      } else {
        Object.assign(kim, { minutes: body.minutes, days: body.days, rev: kim.rev + '+' });
      }
      json(kim);
      return true;
    },
  };
  return world;
}
