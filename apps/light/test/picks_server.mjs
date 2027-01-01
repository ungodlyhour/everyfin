const ADDRESS = '/everyfin/api/picks/1';
const minute = 60000 * 10000;

/** "Pick for us" of the sample server, as plugin/Everyfin/Picks/README.md describes it, for the [world] of a walk. So many
 *  titles go out at once. */
export function picksWorld({ atOnce = 10, features, reply, ...world } = {}) {
  let opened = 0;
  const picks = {
    rounds: new Map(), asked: [], played: [],
    /** What does not suit somebody, by their names and those of the titles. */
    unsuited: {},
    /** In minutes, by the name of whoever has a limit. */
    left: {},
    /** Whose sign-in is over. */
    refused: [],
    /** All of them are held back until this is over. */
    held: null,
    fault: null,
  };
  const nameOf = (server, headers) => server.people.find(person => headers.authorization?.includes(person.token))?.Name;
  const titlesOf = (server, kind) => server.library.all
    .filter(item => item.Type === (kind === 'film' ? 'Movie' : 'Series') && !(item.UserData ?? {}).Played)
    .sort((one, other) => one.Name < other.Name ? -1 : 1);

  async function answer({ method, path, search, headers, body, json, send, server }) {
    const who = nameOf(server, headers);
    if (picks.refused.includes(who)) return send(401, '{}');
    if (picks.fault) return send(picks.fault, '{}');
    const [id, what] = path.slice(ADDRESS.length + 1).split('/');
    const ready = id => json({ state: 'ready', id, people: picks.rounds.get(id).size });
    if (!id) {
      picks.rounds.set(`r${++opened}`, new Set([who]));
      return ready(`r${opened}`);
    }
    const people = picks.rounds.get(id);
    if (!people) return json({ state: 'gone' });
    if (what === 'people') {
      people[method === 'POST' ? 'add' : 'delete'](who);
      return ready(id);
    }
    const suits = item => ![...people].some(name => picks.unsuited[name]?.includes(item.Name));
    if (what === 'play') {
      const item = server.library.items.get(body.title);
      picks.played.push([item.Name, [...people].sort().join(' ')]);
      await picks.held;
      return json(suits(item) ? { state: 'ready', start: item.Id, versions: [item.Id] } : { state: 'not_for_you' });
    }
    const query = new URLSearchParams(search);
    const [kind, longest, from] = [query.get('kind'), Number(query.get('minutes') || 0), Number(query.get('from'))];
    picks.asked.push([[...people].sort().join(' '), kind, longest, from]);
    await picks.held;
    const all = titlesOf(server, kind).filter(item => !longest || item.RunTimeTicks <= longest * minute);
    const firstOf = item => kind === 'film' ? item.Id : server.library.all.find(one => one.Type === 'Episode' && one.SeriesId === item.Id)?.Id ?? item.Id;
    return json({
      state: 'ready',
      titles: all.slice(from, from + atOnce).filter(suits)
        .map(item => ({ id: item.Id, start: firstOf(item), versions: [firstOf(item)], why: { genre: item.Genres?.[0] ?? null, rating: null } })),
      next: from + atOnce < all.length ? from + atOnce : null,
    });
  }

  return Object.assign(picks, {
    world: {
      people: ['Alex', 'Robin', 'Kim', 'Sam'],
      ...world,
      features: { picks: { v: [1], on: true }, limits: { v: [1], on: true, minutes: null }, ...features },
      reply(data) {
        const { path, headers, json, send, server } = data;
        if (path.startsWith(ADDRESS)) return void answer(data) ?? true;
        if (path === '/Users/Me' && picks.refused.includes(nameOf(server, headers))) return send(401, '{}'), true;
        if (path === '/everyfin/api/limits/1/me') {
          const left = picks.left[nameOf(server, headers)];
          json(left == null ? { state: 'off', minutes: null, left: null, next: null } : { state: left ? 'on' : 'over', minutes: 120, left: left * 60, next: null });
          return true;
        }
        return reply?.(data) ?? false;
      },
    },
  });
}
