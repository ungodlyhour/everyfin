import { walk } from './menus_walk.mjs';

const ME = '/everyfin/api/limits/1/me';
const minute = 60000;

/** Alex, who may only watch for so long each day on the server of [world]. The steps also get [limit], which says how it stands. */
export function walkLimited(what, steps, { left = 48, state = 'on', reply, ...world } = {}) {
  const asked = [];
  const limit = {
    asked,
    left,
    state,
    minutes: 120,
    next: new Date(new Date(Date.now() + 86400000).setHours(4, 0, 0, 0)).toISOString(),
  };
  return walk(what, app => {
    const tell = (name, more) => { for (const line of app.it.lines) line.say({ MessageType: 'GeneralCommand', Data: { Name: 'DisplayMessage', Arguments: { Header: 'Everyfin', Text: 'Theirs', TimeoutMs: '10000', Everyfin: name, ...more } } }); };
    return steps({
      ...app,
      limit: Object.assign(limit, {
        /** The server says that there is news: this is how it stands by now. */
        hear(now = {}) { Object.assign(limit, now); tell('time'); },
        /** The time is over, and the server ends what plays. */
        end(now = {}) {
          limit.hear({ state: 'over', left: 0, ...now });
          for (const line of app.it.lines) line.say({ MessageType: 'Playstate', Data: { Command: 'Stop' } });
        },
      }),
    });
  }, {
    ...world,
    features: { limits: { v: [1], on: true, minutes: limit.minutes }, ...world.features },
    reply(data) {
      const { path, json, method } = data;
      if (path === ME) {
        asked.push(Date.now());
        json({ state: limit.state, minutes: limit.minutes, left: Math.round(limit.left * minute / 1000), next: limit.next });
        return true;
      }
      if (method === 'POST' && limit.state !== 'on' && path.endsWith('/PlaybackInfo')) return json({ MediaSources: [], ErrorCode: 'NotAllowed' }), true;
      return reply?.(data) ?? false;
    },
  });
}
