import { linesOf } from './lines.mjs';
import { serve } from './server.mjs';

const minutes = count => count * 60 * 10000000;
const STORY = `${'The nights are long, and the radio answers in a voice she knows. '.repeat(12)}\n\nIt was made with a crew of nine.`;
const person = (Name, Role, Type = 'Actor') => ({ Name, Role, Type, Id: 'person-' + Name.toLowerCase() });
const audio = (Index, Language, LocalizedLanguage) => ({ Type: 'Audio', Index, Language, LocalizedLanguage, Codec: 'aac', Channels: 2, ChannelLayout: 'stereo' });
const list = Items => ({ Items, TotalRecordCount: Items.length });

/** The sample library with titles of which a lot is known, and others of which nothing is. Home has nothing but what [show]
 * puts there, and what matches [away] has only a [refusal], usually that the server is out of reach. Nobody may see the title [unseen] any more. */
export async function serveTitles(folder, adapt) {
  const state = { shown: [], asked: [], unseen: null, isGone: true, plays: [], starts: [], hold: null, away: null, refusal: 503, alike: null, library: null, lacks: null };
  let named;
  const server = await serve(folder, 0, {
    sample: true,
    prepare(recorded) {
      named = name => recorded.items.find(item => item.Name === name);
      const copy = (name, more) => recorded.items.push({ ...named(name), ...more, SortName: more.Name.toLowerCase(), ...(named(name).Source && { Source: { ...named(name).Source, Id: more.Id } }) });
      const sources = ['4K', 'HD'].map((Name, i) => {
        const source = named('Spring').Source, streams = source.MediaStreams.filter(stream => stream.Type === 'Video');
        return { ...source, Name, Id: ['rich', 'rich-hd'][i], RunTimeTicks: minutes(100), MediaStreams: [...streams, audio(1, 'eng', 'English'), audio(2, 'ger', 'German')] };
      });
      copy('Spring', { Id: 'rich', Name: 'The Lamp', Overview: STORY, Taglines: ['Somebody was here.'], RunTimeTicks: minutes(100), MediaSources: sources, PartCount: 2, SpecialFeatureCount: 1,
        People: [person('Mara', 'Ines'), person('Joan', 'The Visitor', 'GuestStar'), person('Nora', '', 'Director')],
        Chapters: ['Ferry', 'Lamp', 'Voice'].map((Name, i) => ({ Name, StartPositionTicks: minutes(i * 30), ImageTag: 'c' + i, ImageDateModified: '2026-12-22T18:00:00.0000000Z' })) });
      copy('Spring', { Id: 'poor', Name: 'Tape 4', Overview: undefined, OriginalTitle: undefined, Taglines: [], People: [], Genres: [], GenreItems: [], Studios: [], Tags: [], ProductionLocations: [], ProductionYear: undefined, PremiereDate: undefined, Pictures: {}, ImageTags: {}, BackdropImageTags: [] });
      copy('Series 1', { Id: 'second', Name: 'Series 2', IndexNumber: 2, Overview: 'The second winter.' });
      for (const [name, number] of [['Salt', 1], ['Low Tide', 2], ['The Log', 3]])
        copy('Llamigos', { Id: 'second-' + number, Name: name, SeasonId: 'second', SeasonName: 'Series 2', ParentId: 'second', ParentIndexNumber: 2, IndexNumber: number });
      for (let number = 4; number <= 16; number++)
        copy('Llamigos', { Id: 'second-' + number, Name: 'Night ' + number, SeasonId: 'second', SeasonName: 'Series 2', ParentId: 'second', ParentIndexNumber: 2, IndexNumber: number });
      for (const song of recorded.items.filter(item => item.AlbumId === named('Peer Gynt').Id)) song.ParentIndexNumber = song.IndexNumber > 2 ? 2 : 1;
      recorded.items.push({ Id: 'person-mara', Name: 'Mara', Type: 'Person', ImageTags: {}, BackdropImageTags: [] });
      recorded.items.push({ ...named('Animals with Plans'), Id: 'hollow', Name: 'Hollow', Holds: [], ChildCount: 0, Genres: [], GenreItems: [], Studios: [], ProductionYear: undefined, PremiereDate: undefined });
      recorded.items.push({ ...named('Short Films for Tonight'), Id: 'nothing', Name: 'Later', Holds: [], ChildCount: 0 });
      recorded.views = recorded.views.filter(view => view.CollectionType === 'movies' || view.CollectionType === 'livetv');
      Object.assign(recorded.display.CustomPrefs, { homesection0: 'latestmedia', homesection1: 'livetv', ...Object.fromEntries([2, 3, 4, 5, 6, 7, 8, 9].map(i => ['homesection' + i, 'none'])) });
      adapt?.(recorded);
    },
    reply({ path, search, json, send, server, method, body, headers }) {
      state.library ??= server.library;
      if (!state.programme) {
        const channel = server.library.recorded?.channels?.[0]?.Id;
        state.programme = server.guide.onNow(channel ?? 'a82ef0b0624a7311832f8f5c05e606c6', Date.now()).id;
        server.library.change(named('The Lamp'), server.people[0], { PlaybackPositionTicks: minutes(37) });
        server.library.change(named('Llama Drama'), server.people[0], { Played: true, PlayCount: 1 });
      }
      if (state.away?.test(path)) {
        send(state.refusal);
        return true;
      }
      if (state.alike && path.endsWith('/Similar')) {
        json(list(state.alike()));
        return true;
      }
      if (path.endsWith('/PlaybackInfo')) state.plays.push(body);
      if (path === '/Sessions/Playing') state.starts.push(body.PositionTicks / minutes(1));
      const patch = async alter => {
        const answer = await server.answer({ method, path, search, body, headers: new Headers(headers) });
        await state.hold?.(path);
        answer.json ? json(alter(answer.json)) : send(answer.status);
      };
      const programme = { Overview: STORY, People: [person('Mara', 'Ines'), person('Nora', '', 'Director')], Genres: ['Drama'] };
      if (path === '/Items' && /[?&]ids=/i.test(search)) {
        state.asked.push(search);
        patch(answer => list(answer.Items.filter(item => item.Name !== state.unseen)));
        return true;
      }
      const answers = {
        '/everyfin/api/about': () => send(404),
        '/Items/Latest': async () => {
          await state.hold?.(path);
          json(state.shown.filter(named).map(name => ({ ...named(name), MediaSources: undefined })));
        },
        '/LiveTv/Programs/Recommended': async () => {
          await state.hold?.(path);
          json(list(state.shown.includes('programme') ? [server.guide.describe(server.guide.find(state.programme))] : []));
        },
        '/Items/rich': () => patch(item => ({ ...item, MediaSources: search.includes('rich-hd') ? item.MediaSources : named('The Lamp').MediaSources })),
        '/Items/rich-hd': async () => {
          await state.hold?.(path);
          json({ ...named('The Lamp'), Id: 'rich-hd', MediaSources: [...named('The Lamp').MediaSources].reverse(), UserData: {} });
        },
        '/Videos/rich/AdditionalParts': () => json(list([{ Id: 'part', Name: 'The Lamp', Type: 'Movie', MediaType: 'Video', RunTimeTicks: minutes(51) }])),
        '/Items/rich/SpecialFeatures': () => json([{ Id: 'extra', Name: 'Four winters', ExtraType: 'BehindTheScenes', Type: 'Video', MediaType: 'Video', RunTimeTicks: minutes(18) }]),
        '/Items/rich/Collections': () => json(list([{ Id: 'hollow', Name: 'Hollow', Type: 'BoxSet', ImageTags: {} }])),
        '/Items/rich/Similar': () => patch(answer => answer),
        '/Items/person-nora': async () => {
          await state.hold?.(path);
          json({ Id: 'person-nora', Name: 'Nora', Type: 'Person' });
        },
        ['/LiveTv/Programs/' + state.programme]: () => state.isGone ? send(404) : patch(item => ({ ...item, ...programme })),
      };
      // A library that somebody took away.
      if (state.lacks && path === '/UserViews') answers[path] = () => patch(answer => list(answer.Items.filter(view => view.Name !== state.lacks)));
      if (!answers[path] && !state.hold?.(path)) return false;
      answers[path] ? answers[path]() : patch(answer => answer);
      return true;
    },
  });
  const viewer = server.people[0];
  const lines = linesOf(server.http);
  const account = { serverId: 'x', serverName: 'Home', userId: viewer.Id, userName: viewer.Name, token: viewer.token, baseUrl: server.origin };
  return Object.assign(state, {
    server,
    show: (...names) => { state.shown = names; },
    /** Does what another device of the same person asks for at this [path], which can end in the name of a title. */
    async mark(path) {
      const [, act, title] = path.split('/');
      const id = named(title)?.Id ?? title;
      await fetch(`${server.origin}/${act}/${id}`, { method: 'POST', headers: { Authorization: `MediaBrowser Token="${viewer.token}"` } });
      for (const line of lines) line.say({ MessageType: 'UserDataChanged', Data: { UserId: viewer.Id, UserDataList: [{ ItemId: id, Key: id }] } });
    },
    /** Another device of the same person stops the title with this [name] at [minute]. */
    async stopElsewhere(name, minute) {
      const id = named(name).Id;
      await fetch(`${server.origin}/Sessions/Playing/Stopped`, { method: 'POST', body: JSON.stringify({ ItemId: id, PositionTicks: minutes(minute) }),
        headers: { Authorization: `MediaBrowser Token="${viewer.token}"`, 'Content-Type': 'application/json' } });
      for (const line of lines) line.say({ MessageType: 'UserDataChanged', Data: { UserId: viewer.Id, UserDataList: [{ ItemId: id, Key: id }] } });
    },
    /** Where the server has this person in the title with this [name]. */
    noteOf(name) {
      const { Played, PlaybackPositionTicks } = state.library.dataOf(named(name), viewer);
      return { isPlayed: Played, minute: Math.round(PlaybackPositionTicks / minutes(1)) };
    },
    /** Keeps back every answer from here on that [pattern] is about, until what this returns is called. */
    keepBack(pattern) {
      let release;
      const later = new Promise(resolve => { release = resolve; });
      state.hold = path => pattern.test(path) ? later : null;
      return () => { state.hold = null; release(); };
    },
    signIn(settings) {
      const stored = { accounts: JSON.stringify([account]), active_account: 'x/' + viewer.Id, ask_who: 'off', ...Object.fromEntries(Object.entries(settings).map(([name, value]) => [`x/${viewer.Id}/${name}`, String(value)])) };
      return `if(!localStorage.length)for(const [k,v] of Object.entries(${JSON.stringify(stored)}))localStorage.setItem('everyfin-light:'+k,v);`;
    },
  });
}
