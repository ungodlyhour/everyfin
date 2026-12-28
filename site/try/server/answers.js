// A Jellyfin that is only pretended. It answers in the browser of whoever tries the app, from what was recorded of a real one, and
// forgets everything as soon as they leave. It knows no other questions than those of the app. What it does not know it says and notes.
import { Guide } from './guide.js';
import { Library, rank } from './library.js';
import { Recordings } from './recordings.js';
import { moveTimes, PIECE, readClocks, Stream } from './stream.js';

/** What can stand in an address more than once, or with a sign between. */
const LISTS = `ids fields enableImageTypes includeItemTypes excludeItemTypes excludeItemIds mediaTypes filters sortBy sortOrder years genreIds studioIds
  personIds personTypes artistIds albumArtistIds contributingArtistIds albumIds seriesStatus videoTypes imageTypes entryIds channelIds audioLanguages
  subtitleLanguages excludeArtistIds excludePersonTypes type mediaType`.split(/\s+/);
/** Names may have a comma in them. */
const NAMES = 'genres studios tags officialRatings artists albums'.split(' ');
/** What is a yes or a no. Everywhere else those are words, such as those that somebody looks for. */
const FLAG = /^((is|has|enable|include|exclude|add|collapse|disable|group|inherit)[A-Z\d]|recursive$)/;
/** These only say how much an answer may leave out, and none here leaves out anything. */
const IGNORED = new Set(`userId fields enableImages enableImageTypes imageTypeLimit enableUserData enableTotalRecordCount tag quality collapseBoxSetItems
  recursive includeHidden groupItems enableRewatching hasAired deviceId ApiKey excludeActiveSessions isLibraryItem status enableFavoriteSorting inheritFromParent
  mediaSourceId locationTypes excludeLocationTypes imageTypes containing isDisabled isHidden disableFirstEpisode categoryLimit`.split(/\s+/));
const KNOWN = {
  list: `parentId ids includeItemTypes excludeItemTypes excludeItemIds mediaTypes searchTerm filters isFavorite isPlayed years genres genreIds studios studioIds
    personIds artistIds albumArtistIds contributingArtistIds albumIds nameStartsWith nameLessThan nameStartsWithOrGreater parentIndexNumber isHd minPremiereDate
    maxPremiereDate audioLanguages seriesStatus hasSubtitles hasTrailer hasSpecialFeature hasThemeSong hasThemeVideo is4K is3D isMissing isUnaired isLocked
    officialRatings tags subtitleLanguages videoTypes sortBy sortOrder startIndex limit`.split(/\s+/),
  programmes: 'channelIds minStartDate maxStartDate minEndDate maxEndDate isAiring isMovie isSeries isNews isKids isSports genres genreIds sortBy sortOrder startIndex limit seriesTimerId librarySeriesId'.split(' '),
};
const FLAGS = { isMovie: 'IsMovie', isSeries: 'IsSeries', isNews: 'IsNews', isKids: 'IsKids', isSports: 'IsSports' };
/** A film on a channel shows itself, and everything else one of the long parts. */
const FILLERS = ['Big Buck Bunny', 'Spring'];
/** What a server never counts down to, though apps ask for it. */
const FOREVER = 8.64e15;

const page = (items, { startIndex = 0, limit = Infinity } = {}) => ({ Items: items.slice(+startIndex, +startIndex + +limit), TotalRecordCount: items.length, StartIndex: +startIndex });
const hex = () => [...crypto.getRandomValues(new Uint8Array(16))].map((byte) => byte.toString(16).padStart(2, '0')).join('');

/** What stands behind the ? of an address, by its names. */
export function readQuestion(search) {
  const asked = {};
  for (const [name, value] of new URLSearchParams(search)) {
    if (LISTS.includes(name) || NAMES.includes(name)) (asked[name] ??= []).push(...value.split(NAMES.includes(name) ? '|' : ','));
    else asked[name] = FLAG.test(name) ? value === 'true' : value;
  }
  return asked;
}

export class Server {
  #open = new Map();
  #clocks = new Map();
  #kept = new Map();
  #sockets = new Set();
  #greeting;

  /**
   * [recorded] is library.json. [readFile] gets what lies beside the page, and [placeOf] says where that is on the server.
   * [greeting] is a title and a text for whoever comes. [takesPieces] says whether a script can hand the browser what plays. An
   * older iPhone gets it from the network by itself, where there is no server.
   */
  constructor(recorded, { readFile, placeOf, greeting = null, takesPieces = true, now = Date.now }) {
    Object.assign(this, { recorded, readFile, placeOf, takesPieces, now });
    this.#greeting = greeting;
    this.guide = new Guide(recorded);
    this.library = new Library(recorded, now);
    this.recordings = new Recordings(this.guide, recorded.channels, now);
    this.people = recorded.people.map((person) => ({ ...person, configuration: { ...recorded.configuration }, password: '', token: `try-${person.Name.toLowerCase()}` }));
    /** What nobody has an answer for. The tests want this to stay empty. */
    this.unanswered = [];
    /** How often something was opened to play it. */
    this.opened = 0;
  }

  // ---- People ----

  describePerson({ Name, Id, Picture, configuration, password }) {
    const now = new Date(this.now()).toISOString();
    return {
      ...{ Name, Id, ServerId: this.recorded.server.Id, ...(Picture && { PrimaryImageTag: 'try' }), HasPassword: !!password, HasConfiguredPassword: !!password, HasConfiguredEasyPassword: false },
      ...{ EnableAutoLogin: false, LastLoginDate: now, LastActivityDate: now, Configuration: configuration },
      // There is nobody to watch together with, and no other device.
      Policy: { ...this.recorded.policy, SyncPlayAccess: 'None', EnableSharedDeviceControl: false, EnableContentDownloading: false },
    };
  }

  personOf(headers, asked) {
    const token = /Token="([^"]*)"/.exec(headers.get('Authorization') ?? '')?.[1] ?? asked.ApiKey ?? asked.api_key;
    return this.people.find((person) => person.token === decodeURIComponent(token ?? ''));
  }

  // ---- What the server says by itself ----

  /** [socket] hears of what changes for [person] until what comes back is called. */
  connect(person, socket) {
    const line = { person, socket };
    this.#sockets.add(line);
    return () => this.#sockets.delete(line);
  }

  tell(type, data, person) {
    for (const line of this.#sockets) {
      if (!person || line.person === person) line.socket({ MessageType: type, MessageId: hex(), Data: data });
    }
  }

  /** Shows a few words in the app, as a server can. */
  say(title, text) {
    this.tell('GeneralCommand', { Name: 'DisplayMessage', Arguments: { Header: title, Text: text, TimeoutMs: '7000' } });
  }

  #changed(list, person) {
    this.tell('UserDataChanged', { UserId: person.Id, UserDataList: list }, person);
    return list[0];
  }

  #changedLists(changed) {
    this.tell('LibraryChanged', { FoldersAddedTo: [], FoldersRemovedFrom: [], ItemsAdded: [], ItemsRemoved: [], ItemsUpdated: [], CollectionFolders: [], ...changed });
  }

  // ---- Titles ----

  /** Whatever has a page of its own, by its ID. */
  #lookUp(id) {
    const { views, channels, genres, musicGenres, studios, makers } = this.recorded;
    const programme = this.guide.find(id);
    const recording = this.recordings.find(id);
    return (
      this.library.items.get(id) ??
      (programme && { ...this.guide.describe(programme), ...this.recordings.noteOf(id), Pictures: this.guide.picturesOf(programme.name) }) ??
      (recording && this.recordings.describe(recording)) ??
      [...views, ...channels, ...genres, ...musicGenres, ...studios, ...makers].find(({ Id }) => Id === id)
    );
  }

  #describe(item, person) {
    if (item.Type === 'TvChannel') item = { ...item, CurrentProgram: this.guide.describe(this.guide.onNow(item.Id, this.now())) };
    const isOwn = item.Type === 'Playlist' || item.Type === 'BoxSet';
    return { ...this.library.describe(item, person), ServerId: this.recorded.server.Id, ...(isOwn && { CanDelete: true }), ...(item.Type === 'CollectionFolder' && { UserData: this.library.dataOf(item, person) }) };
  }

  #page(items, asked, person) {
    const found = page(items, asked);
    return { ...found, Items: found.Items.map((item) => this.#describe(item, person)) };
  }

  /** Lists, which may be about anything. */
  #list(asked, person) {
    const wanted = new Set(asked.includeItemTypes ?? []);
    const from = [...this.library.all];
    const { channels, views } = this.recorded;
    if (wanted.has('TvChannel') || wanted.has('LiveTvChannel') || asked.ids) from.push(...channels.map((channel) => ({ ...channel, SortName: channel.Name })));
    if (wanted.has('Program') || wanted.has('LiveTvProgram')) {
      // There are thousands of them, and a search wants few, so only those are described.
      const isMeant = ({ name }) => !asked.searchTerm || rank(name, asked.searchTerm) < 3;
      from.push(...this.#programmes({}, person).filter(isMeant).map((one) => this.#describeProgramme(one)));
    }
    if (asked.ids) from.push(...asked.ids.filter((id) => !this.library.items.has(id)).map((id) => this.#lookUp(id)).filter((item) => item && item.Type !== 'TvChannel'), ...views);
    const isOfRecordings = views.find(({ Id }) => Id === asked.parentId)?.Name === 'Recordings';
    if (isOfRecordings) return this.library.sort(this.recordings.made.map((one) => this.recordings.describe(one)), asked, person);
    const kinds = asked.includeItemTypes?.map((kind) => ({ LiveTvChannel: 'TvChannel', LiveTvProgram: 'Program' })[kind] ?? kind);
    return this.library.find({ ...asked, ...(kinds && { includeItemTypes: kinds }) }, person, from);
  }

  #genres(asked, person) {
    const { views, genres, musicGenres } = this.recorded;
    const isMusic = views.find(({ Id }) => Id === asked.parentId)?.CollectionType === 'music';
    const about = this.library.find({ parentId: asked.parentId, recursive: true, includeItemTypes: asked.includeItemTypes }, person);
    const used = new Set(about.flatMap(({ GenreItems = [] }) => GenreItems.map(({ Id }) => Id)));
    return this.library.find({ ...asked, parentId: undefined, includeItemTypes: undefined }, person, (isMusic ? musicGenres : genres).filter(({ Id }) => used.has(Id)));
  }

  #studios(asked, person) {
    const about = this.library.find({ parentId: asked.parentId, recursive: true, includeItemTypes: asked.includeItemTypes }, person);
    const used = new Set(about.flatMap(({ Studios = [] }) => Studios.map(({ Id }) => Id)));
    return this.library.find({ ...asked, parentId: undefined, includeItemTypes: undefined }, person, this.recorded.studios.filter(({ Id }) => used.has(Id)));
  }

  #people(asked, person) {
    const { personTypes, appearsInItemId } = asked;
    const about = appearsInItemId ? [this.library.items.get(appearsInItemId)] : this.library.all;
    const used = new Set(about.flatMap((item) => item?.People ?? []).filter(({ Type }) => !personTypes || personTypes.includes(Type)).map(({ Id }) => Id));
    return this.library.find({ ...asked, parentId: undefined }, person, this.recorded.makers.filter(({ Id }) => used.has(Id)));
  }

  // ---- Live TV ----

  #channels(asked, person) {
    const now = this.now();
    const flags = Object.entries(FLAGS).filter(([name]) => asked[name] !== undefined);
    const fits = (channel) => {
      const { name } = this.guide.onNow(channel.Id, now);
      return flags.every(([asks, says]) => !!this.recorded.programmes[name][says] === asked[asks]);
    };
    const isFavorite = (channel) => this.library.dataOf(channel, person).IsFavorite;
    const found = this.recorded.channels.filter((channel) => fits(channel) && (asked.isFavorite === undefined || isFavorite(channel) === asked.isFavorite));
    if (asked.sortBy?.includes('DatePlayed')) {
      const at = (channel) => this.library.dataOf(channel, person).LastPlayedDate ?? '';
      found.sort((a, b) => at(b).localeCompare(at(a)));
    }
    return asked.enableFavoriteSorting ? [...found.filter(isFavorite), ...found.filter((channel) => !isFavorite(channel))] : found;
  }

  #programmes(asked, person) {
    const [now, time] = [this.now(), (text, other) => (text ? Date.parse(text) : other)];
    const reach = Guide.reach(now);
    // What has begun already counts as not over yet.
    const from = asked.isAiring ? now : asked.hasAired === false ? now : reach.from;
    const to = asked.isAiring ? now + 1 : reach.to;
    const starts = [time(asked.minStartDate, -FOREVER), time(asked.maxStartDate, FOREVER)];
    const ends = [time(asked.minEndDate, -FOREVER), time(asked.maxEndDate, FOREVER)];
    const flags = Object.entries(FLAGS).filter(([name]) => asked[name] !== undefined);
    const about = this.library.items.get(asked.librarySeriesId)?.Name;
    const listed = this.guide.list(asked.channelIds, Math.max(from, Math.min(ends[0], to)), Math.min(to, starts[1] + 1)).filter((one) => {
      const facts = this.recorded.programmes[one.name];
      return (
        one.start >= starts[0] && one.start <= starts[1] && one.end >= ends[0] && one.end <= ends[1] &&
        flags.every(([asks, says]) => !!facts[says] === asked[asks]) &&
        (!asked.genres || facts.Genres.some((genre) => asked.genres.includes(genre))) &&
        (!asked.genreIds || facts.GenreItems.some(({ Id }) => asked.genreIds.includes(Id))) &&
        (asked.librarySeriesId === undefined || one.name === about) &&
        (!asked.seriesTimerId || this.recordings.noteOf(one.id).SeriesTimerId === asked.seriesTimerId)
      );
    });
    const sort = asked.sortBy?.[0] ?? 'StartDate';
    const isBack = asked.sortOrder?.[0] === 'Descending';
    listed.sort((a, b) => (sort === 'StartDate' ? a.start - b.start : a.name.localeCompare(b.name) || a.start - b.start) * (isBack ? -1 : 1));
    return listed;
  }

  #programmePage(asked, person) {
    const found = page(this.#programmes(asked, person), asked);
    return { ...found, Items: found.Items.map((one) => this.#describeProgramme(one)) };
  }

  #describeProgramme(programme) {
    return { ...this.guide.describe(programme), ...this.recordings.noteOf(programme.id), ServerId: this.recorded.server.Id, UserData: { PlaybackPositionTicks: 0, PlayCount: 0, IsFavorite: false, Played: false, Key: programme.id, ItemId: programme.id } };
  }

  /** Those that somebody would rather see come first: what goes out live, and films. What is on another channel as well comes last there. */
  #recommended(asked, person) {
    const listed = this.#programmes({ ...asked, isAiring: asked.isAiring ?? true }, person);
    const isThere = (one, at) => listed.findIndex(({ name }) => name === one.name) < at;
    const worth = (one, at) => (isThere(one, at) ? 0 : 1 + (this.recorded.programmes[one.name].IsLive ? 2 : 0) + (this.recorded.programmes[one.name].IsMovie ? 1 : 0));
    const sorted = listed.map((one, at) => [one, worth(one, at)]).sort(([, a], [, b]) => b - a);
    return page(sorted.map(([one]) => this.#describeProgramme(one)), asked);
  }

  // ---- What plays ----

  /** The film that stands for a programme. */
  #filmFor(name) {
    const { all } = this.library;
    const own = all.find((item) => item.Plays && (item.Name === name || item.SeriesName === name) && item.MediaType === 'Video');
    return own ?? all.find((item) => item.Name === FILLERS[name.length % FILLERS.length]);
  }

  #askPlayback(item) {
    this.opened++;
    const session = hex();
    if (item.Plays) {
      const video = item.Source.MediaStreams.find(({ Type }) => Type === 'Video');
      const facts = new URLSearchParams({ ...(video && { VideoCodec: 'h264', VideoBitrate: video.BitRate }), AudioCodec: 'aac', SegmentContainer: 'mp4' });
      return this.#offer(item.Source, session, `${this.placeOf(`play/${item.Plays}/main.m3u8`)}?${facts}`);
    }

    const isChannel = item.Type === 'TvChannel';
    const recording = this.recordings.find(item.Id);
    if (!isChannel && !recording) return { MediaSources: [], PlaySessionId: session, ErrorCode: 'NotAllowed' };
    if (!this.takesPieces) {
      this.say('Not in this browser', 'It is too old for channels and recordings of the try-out. Its films and music play.');
      return { MediaSources: [], PlaySessionId: session, ErrorCode: 'NoCompatibleStream' };
    }
    const film = this.#filmFor(isChannel ? this.guide.onNow(item.Id, this.now()).name : recording.programme.name);
    const count = Math.round(film.RunTimeTicks / 10_000 / PIECE);
    // Somebody may stop a recording that is being watched, or throw it away.
    let latest = recording;
    const readEnd = () => (latest = this.recordings.find(item.Id) ?? latest).until;
    const stream = isChannel
      ? new Stream({ plays: film.Plays, count, began: this.now(), isTunedIn: true, first: Math.floor(this.now() / PIECE) % count })
      : new Stream({ plays: film.Plays, count, began: recording.began, readEnd });
    this.#open.set(session, stream);
    const isGrowing = isChannel || recording.isRunning;
    const source = {
      ...film.Source,
      ...{ Id: isChannel ? hex() : item.Id, Name: item.Name, Container: 'ts', Size: undefined, RunTimeTicks: isGrowing ? undefined : item.RunTimeTicks, IsInfiniteStream: isGrowing },
      ...(isChannel && { Protocol: 'Http', Path: `/LiveTv/LiveStreamFiles/${session}/stream.ts`, RequiresOpening: true, RequiresClosing: true, LiveStreamId: session }),
    };
    return this.#offer(source, session, `/videos/${item.Id}/master.m3u8?${new URLSearchParams({ PlaySessionId: session, VideoCodec: 'h264', AudioCodec: 'aac', SegmentContainer: 'mp4', ...(isChannel && { LiveStreamId: session }) })}`);
  }

  #offer(source, session, address) {
    return {
      MediaSources: [{ ...source, SupportsDirectPlay: false, SupportsDirectStream: false, SupportsTranscoding: true, TranscodingUrl: address, TranscodingSubProtocol: 'hls', TranscodingContainer: 'mp4' }],
      PlaySessionId: session,
    };
  }

  #readStream(session) {
    const stream = this.#open.get(session);
    // Beside the list lies the file behind it, which has the very same text.
    return stream ? { text: stream.list(this.now(), `hls/${session}/`), type: 'application/vnd.apple.mpegurl' } : { status: 404 };
  }

  async #readPiece(session, name) {
    const stream = this.#open.get(session);
    if (!stream) return { status: 404 };
    const folder = `play/${stream.plays}/`;
    const begin = async () => (await this.readFile(`${folder}begin.mp4`)).arrayBuffer();
    if (name === 'begin.mp4') return { bytes: await begin(), type: 'video/mp4' };
    if (!this.#clocks.has(folder)) this.#clocks.set(folder, begin().then(readClocks));
    const { place, shift } = stream.source(parseInt(name));
    const piece = await (await this.readFile(`${folder}${place}.m4s`)).arrayBuffer();
    return { bytes: moveTimes(piece, await this.#clocks.get(folder), shift), type: 'video/mp4' };
  }

  /** Where the picture of something lies, as wide as it is wanted at least. */
  #picture(item, kind, { fillWidth, maxWidth, width, fillHeight, maxHeight }) {
    const [name, ...widths] = item?.Pictures?.[kind] ?? item?.Pictures?.Primary ?? [];
    if (!name) return { status: 404 };
    const wanted = Number(fillWidth ?? maxWidth ?? width ?? (fillHeight ?? maxHeight ?? Infinity));
    const fitting = widths.find((width) => width >= wanted) ?? widths.at(-1);
    return { file: `pictures/${name}-${fitting}.webp` };
  }

  // ---- Lists that people make ----

  #make(kind, { Name, Ids = [], MediaType }) {
    const id = hex();
    const home = this.recorded.views.find(({ CollectionType }) => CollectionType === (kind === 'BoxSet' ? 'boxsets' : 'playlists')).Id;
    this.library.items.set(id, {
      ...{ Id: id, Name, SortName: Name, Type: kind, IsFolder: true, ParentId: home, DateCreated: new Date(this.now()).toISOString(), LocationType: 'FileSystem', Holds: [] },
      MediaType: MediaType ?? this.library.items.get(Ids[0])?.MediaType ?? 'Unknown',
    });
    this.#fill(id, Ids);
    return { Id: id };
  }

  /** A folder is put into a list as all that is in it. */
  #fill(id, ids, position) {
    const list = this.library.items.get(id);
    const isWhole = list.Type === 'BoxSet';
    const added = ids.map((one) => this.library.items.get(one)).filter(Boolean).flatMap((item) => (isWhole ? [item] : this.library.partsOf(item))).map(({ Id }) => Id);
    const known = list.Holds.filter((one) => !added.includes(one));
    known.splice(position ?? known.length, 0, ...added);
    list.Holds = known;
    this.#changedLists({ ItemsUpdated: [id] });
    return { status: 204 };
  }

  #takeOut(id, ids) {
    const list = this.library.items.get(id);
    list.Holds = list.Holds.filter((one) => !ids.includes(one));
    this.#changedLists({ ItemsUpdated: [id] });
    return { status: 204 };
  }

  // ---- The questions ----

  #routes = [
    ['GET /System/Info/Public', () => this.recorded.server],
    ['GET /System/Info', () => this.recorded.server],
    ['GET /System/Endpoint', () => ({ IsLocal: false, IsInNetwork: true })],
    ['GET /System/Ping', () => 'Jellyfin Server'],
    ['GET /GetUtcTime', () => ({ RequestReceptionTime: new Date(this.now()).toISOString(), ResponseTransmissionTime: new Date(this.now()).toISOString() })],
    ['GET /Branding/Configuration', () => ({ SplashscreenEnabled: false })],
    ['GET /QuickConnect/Enabled', () => false],
    ['POST /QuickConnect/Initiate', () => ({ status: 401 })],
    ['POST /ClientLog/Document', () => {
      this.say('Only a try-out', 'Nothing was sent to anybody.');
      return { FileName: 'try-out.log' };
    }],
    ['GET /Playback/BitrateTest', ({ asked }) => ({ bytes: new Uint8Array(Math.min(Number(asked.size ?? 0), 1e7)).buffer, type: 'application/octet-stream' })],
    // A server without our plugin.
    ['GET /everyfin/api/*', () => ({ status: 404 })],

    ['GET /Users/Public', () => this.people.map((one) => this.describePerson(one)), 'open'],
    ['GET /Users', () => this.people.map((one) => this.describePerson(one))],
    ['GET /Users/Me', ({ person }) => this.describePerson(person)],
    ['POST /Users/AuthenticateByName', ({ body }) => this.#signIn(body), 'open'],
    ['POST /Users/ForgotPassword', () => ({ Action: 'ContactAdmin' }), 'open'],
    ['POST /Users/Configuration', ({ person, body }) => {
      person.configuration = { ...person.configuration, ...body };
      this.tell('UserUpdated', this.describePerson(person), person);
      return { status: 204 };
    }],
    ['POST /Users/Password', ({ person, body }) => {
      if (!body.ResetPassword && person.password && body.CurrentPw !== person.password) return { status: 403 };
      person.password = body.ResetPassword ? '' : (body.NewPw ?? '');
      return { status: 204 };
    }],
    ['GET /UserImage', ({ asked }) => {
      const { Picture: [name, width] = [] } = this.people.find(({ Id }) => Id === asked.userId) ?? {};
      return name ? { file: `pictures/${name}-${width}.webp` } : { status: 404 };
    }, 'open'],
    ['DELETE /UserImage', ({ person }) => {
      delete person.Picture;
      this.tell('UserUpdated', this.describePerson(person), person);
      return { status: 204 };
    }],
    ['GET /Devices', () => page([])],
    ['GET /DisplayPreferences/:id', ({ id, asked, person }) => ({ ...this.recorded.display, ...this.#kept.get(`${person.Id} ${id} ${asked.client}`), Id: id, Client: asked.client })],
    ['POST /DisplayPreferences/:id', ({ id, asked, person, body }) => this.#kept.set(`${person.Id} ${id} ${asked.client}`, body) && { status: 204 }],
    ['GET /Localization/Cultures', () => this.recorded.cultures],

    ['GET /Sessions', () => []],
    // From now on the app can show words of its server.
    ['POST /Sessions/Capabilities/Full', () => {
      if (this.#greeting) this.say(...this.#greeting);
      this.#greeting = null;
      return { status: 204 };
    }],
    ['POST /Sessions/Logout', () => ({ status: 204 })],
    ['POST /Sessions/Playing/Ping', () => ({ status: 204 })],
    ['POST /Sessions/Playing', () => ({ status: 204 })],
    ['POST /Sessions/Playing/Progress', ({ body, person }) => this.#note(body, person)],
    ['POST /Sessions/Playing/Stopped', ({ body, person }) => {
      this.#open.delete(body.PlaySessionId);
      return this.#note(body, person);
    }],
    ['POST /LiveStreams/Close', () => ({ status: 204 })],
    ['DELETE /Videos/ActiveEncodings', () => ({ status: 204 })],
    ['GET /SyncPlay/List', () => []],
    ['GET /Channels', () => page([])],

    ['GET /UserViews', ({ asked, person }) => {
      const { MyMediaExcludes = [], OrderedViews = [] } = person.configuration;
      const order = ({ Id }) => (OrderedViews.includes(Id) ? OrderedViews.indexOf(Id) : OrderedViews.length);
      const shown = this.recorded.views.filter(({ Id }) => asked.includeHidden || !MyMediaExcludes.includes(Id));
      return this.#page([...shown].sort((a, b) => order(a) - order(b)), {}, person);
    }],
    ['GET /UserViews/GroupingOptions', () => []],
    ['GET /UserItems/Resume', ({ asked, person }) => this.#page(this.library.resume(asked, person), asked, person), 'list'],
    ['GET /UserItems/:id/UserData', ({ item, person }) => this.library.dataOf(item, person)],
    ['POST /UserItems/:id/UserData', ({ item, person, body }) => this.#changed(this.library.change(item, person, Object.fromEntries(Object.entries(body).filter(([, value]) => value !== null))), person)],
    ['POST /UserPlayedItems/:id', ({ item, person }) => this.#mark(item, person, true)],
    ['DELETE /UserPlayedItems/:id', ({ item, person }) => this.#mark(item, person, false)],
    ['POST /UserFavoriteItems/:id', ({ item, person }) => this.#changed(this.library.change(item, person, { IsFavorite: true }), person)],
    ['DELETE /UserFavoriteItems/:id', ({ item, person }) => this.#changed(this.library.change(item, person, { IsFavorite: false }), person)],

    ['GET /Items', ({ asked, person }) => this.#page(this.#list({ recursive: false, ...asked }, person), asked, person), 'list'],
    ['GET /Items/Latest', ({ asked, person }) => this.#page(this.library.latest(asked), asked, person).Items],
    ['GET /Items/Suggestions', ({ asked, person }) => this.#page(this.library.find({ recursive: true, includeItemTypes: asked.type ?? ['Movie', 'Series'], sortBy: ['Random'] }, person), asked, person)],
    ['GET /Items/Filters', ({ asked, person }) => {
      const found = this.library.find({ ...asked, recursive: true }, person);
      const all = (read) => [...new Set(found.flatMap(read))].filter(Boolean).sort();
      return { Genres: all(({ Genres = [] }) => Genres), Tags: [], OfficialRatings: [], Years: all(({ ProductionYear }) => [ProductionYear]) };
    }],
    ['GET /Items/Filters2', ({ asked, person }) => {
      const found = this.library.find({ parentId: asked.parentId, includeItemTypes: asked.includeItemTypes, recursive: true }, person);
      const hasEnglish = found.some(({ Source }) => Source?.MediaStreams.some(({ Type, Language }) => Type === 'Audio' && Language === 'eng'));
      return { Genres: this.#genres(asked, person).map(({ Name, Id }) => ({ Name, Id })), Tags: [], AudioLanguages: hasEnglish ? [{ Name: 'English', Value: 'eng' }] : [], SubtitleLanguages: [] };
    }],
    ['GET /Items/:id', ({ item, person }) => this.#describe(item, person)],
    ['POST /Items/:id', ({ item, body }) => {
      if (!item.Holds) return { status: 403 };
      Object.assign(item, { Name: body.Name ?? item.Name, SortName: body.Name ?? item.SortName, Overview: body.Overview ?? item.Overview });
      this.#changedLists({ ItemsUpdated: [item.Id] });
      return { status: 204 };
    }],
    ['DELETE /Items/:id', ({ item }) => {
      if (item.Type === 'Recording') this.recordings.remove(item.Id);
      else if (item.Holds) this.library.items.delete(item.Id);
      else return { status: 403 };
      this.#changedLists({ ItemsRemoved: [item.Id] });
      return { status: 204 };
    }],
    ['GET /Items/:id/Images/:kind', ({ item, kind, asked }) => this.#picture(item, kind, asked), 'open'],
    ['GET /Items/:id/Images/:kind/:index', ({ item, kind, asked }) => this.#picture(item, kind, asked), 'open'],
    ['GET /Items/:id/Similar', ({ item, asked, person }) => this.#page(this.library.similar(item, person), asked, person)],
    ['GET /Items/:id/Collections', ({ item, asked, person }) => this.#page(this.library.all.filter(({ Type, Holds }) => Type === 'BoxSet' && Holds.includes(item.Id)), asked, person)],
    ['GET /Items/:id/ThemeMedia', () => ({ ThemeVideosResult: page([]), ThemeSongsResult: page([]), SoundtrackSongsResult: page([]) })],
    ['GET /Items/:id/Intros', () => page([])],
    ['GET /Items/:id/LocalTrailers', () => []],
    ['GET /Items/:id/SpecialFeatures', () => []],
    ['GET /Items/:id/InstantMix', ({ item, asked, person }) => {
      const wanted = new Set(item.Genres ?? [item.Name]);
      const songs = this.library.find({ recursive: true, includeItemTypes: ['Audio'], sortBy: ['Random'] }, person);
      const isNear = ({ Id, Genres }) => Id === item.Id || Genres.some((genre) => wanted.has(genre));
      return this.#page([...songs.filter(({ Id }) => Id === item.Id), ...songs.filter((song) => song.Id !== item.Id && isNear(song)), ...songs.filter((song) => !isNear(song))], asked, person);
    }],
    ['POST /Items/:id/PlaybackInfo', ({ item }) => this.#askPlayback(item)],
    ['GET /Videos/:id/AdditionalParts', () => page([])],
    ['GET /Videos/:id/Trickplay/:width/:sheet', ({ item }) => (item.Trickplay ? { file: `previews/${item.Plays}.webp` } : { status: 404 })],
    ['GET /MediaSegments/:id', () => page([])],
    ['GET /Audio/:id/Lyrics', () => ({ status: 404 })],
    ['GET /videos/:id/:list.m3u8', ({ asked }) => this.#readStream(asked.PlaySessionId), 'open'],
    ['GET /videos/:id/hls/:session/:name', ({ session, name }) => (name.endsWith('.m3u8') ? this.#readStream(session) : this.#readPiece(session, name)), 'open'],

    ['GET /Movies/Recommendations', ({ asked, person }) => {
      const seen = this.library.find({ recursive: true, includeItemTypes: ['Movie'], sortBy: ['DatePlayed'], sortOrder: ['Descending'] }, person).filter((item) => this.library.dataOf(item, person).LastPlayedDate);
      const about = (item, kind) => ({ BaselineItemName: item.Name, CategoryId: item.Id, RecommendationType: kind, Items: this.#page(this.library.similar(item, person), { limit: asked.itemLimit ?? 8 }, person).Items });
      return seen.slice(0, 2).map((item) => about(item, this.library.dataOf(item, person).IsFavorite ? 'SimilarToLikedItem' : 'SimilarToRecentlyPlayed'));
    }],
    ['GET /Genres', ({ asked, person }) => this.#page(this.#genres(asked, person), asked, person), 'list'],
    ['GET /MusicGenres', ({ asked, person }) => this.#page(this.library.find(asked, person, this.recorded.musicGenres), asked, person), 'list'],
    ['GET /Studios', ({ asked, person }) => this.#page(this.#studios(asked, person), asked, person), 'list'],
    ['GET /Persons', ({ asked, person }) => this.#page(this.#people(asked, person), asked, person)],
    ['GET /Persons/:name', ({ name, person }) => {
      const found = this.recorded.makers.find((one) => one.Name === name);
      return found ? this.#describe(found, person) : { status: 404 };
    }],
    ['GET /Artists', ({ asked, person }) => this.#page(this.library.find({ ...asked, includeItemTypes: ['MusicArtist'], recursive: true }, person), asked, person), 'list'],
    ['GET /Artists/AlbumArtists', ({ asked, person }) => this.#page(this.library.find({ ...asked, includeItemTypes: ['MusicArtist'], recursive: true }, person), asked, person), 'list'],

    ['GET /Shows/NextUp', ({ asked, person }) => this.#page(this.library.nextUp(asked, person), asked, person)],
    ['GET /Shows/Upcoming', () => page([])],
    ['GET /Shows/:id/Seasons', ({ item, person }) => this.#page(this.library.childrenOf(item), {}, person)],
    ['GET /Shows/:id/Episodes', ({ item, asked, person }) => {
      const all = this.library.episodesOf(item.Id).filter(({ SeasonId, ParentIndexNumber }) => (!asked.seasonId || SeasonId === asked.seasonId) && (asked.season === undefined || ParentIndexNumber === Number(asked.season)));
      const first = all.findIndex(({ Id }) => Id === asked.startItemId);
      const near = asked.adjacentTo ? all.findIndex(({ Id }) => Id === asked.adjacentTo) : -1;
      return this.#page(near < 0 ? all.slice(Math.max(0, first)) : all.slice(Math.max(0, near - 1), near + 2), asked, person);
    }],

    ['POST /Collections', ({ asked }) => this.#make('BoxSet', { Name: asked.name, Ids: asked.ids })],
    ['POST /Collections/:id/Items', ({ id, asked }) => this.#fill(id, asked.ids)],
    ['DELETE /Collections/:id/Items', ({ id, asked }) => this.#takeOut(id, asked.ids)],
    ['POST /Playlists', ({ body, asked }) => this.#make('Playlist', { Name: asked.name, Ids: asked.ids, MediaType: asked.mediaType?.[0], ...body })],
    ['GET /Playlists/:id', ({ item }) => ({ OpenAccess: false, Shares: [], ItemIds: item.Holds })],
    ['POST /Playlists/:id', ({ item, body }) => {
      if (body.Name) Object.assign(item, { Name: body.Name, SortName: body.Name });
      if (body.Ids) item.Holds = body.Ids;
      this.#changedLists({ ItemsUpdated: [item.Id] });
      return { status: 204 };
    }],
    ['GET /Playlists/:id/Items', ({ item, asked, person }) => {
      const found = this.#page(this.library.childrenOf(item), asked, person);
      return { ...found, Items: found.Items.map((entry) => ({ ...entry, PlaylistItemId: entry.Id })) };
    }],
    ['POST /Playlists/:id/Items', ({ id, asked }) => this.#fill(id, asked.ids, asked.position === undefined ? undefined : Number(asked.position))],
    ['DELETE /Playlists/:id/Items', ({ id, asked }) => this.#takeOut(id, asked.entryIds)],
    ['POST /Playlists/:id/Items/:entry/Move/:place', ({ id, entry, place }) => this.#fill(id, [entry], Number(place))],
    ['GET /Playlists/:id/Users', () => []],
    ['GET /Playlists/:id/Users/:user', ({ user }) => ({ UserId: user, CanEdit: true })],

    ['GET /LiveTv/GuideInfo', () => ({ StartDate: new Date(this.now()).toISOString(), EndDate: new Date(Guide.reach(this.now()).to).toISOString() })],
    ['GET /LiveTv/Info', () => ({ Services: [], IsEnabled: true, EnabledUsers: this.people.map(({ Id }) => Id) })],
    ['GET /LiveTv/Channels', ({ asked, person }) => {
      const found = this.#page(this.#channels(asked, person), asked, person);
      if (asked.addCurrentProgram === false) for (const channel of found.Items) delete channel.CurrentProgram;
      return found;
    }],
    ['GET /LiveTv/Channels/:id', ({ item, person }) => this.#describe(item, person)],
    ['GET /LiveTv/Programs', ({ asked, person }) => this.#programmePage(asked, person), 'programmes'],
    ['POST /LiveTv/Programs', ({ body, person }) => {
      // The same names as in an address, only with a large letter.
      const asked = Object.fromEntries(Object.entries(body).filter(([, value]) => value !== null).map(([name, value]) => [name[0].toLowerCase() + name.slice(1), value]));
      return this.#programmePage(asked, person);
    }],
    ['GET /LiveTv/Programs/Recommended', ({ asked, person }) => this.#recommended(asked, person), 'programmes'],
    ['GET /LiveTv/Programs/:id', ({ id }) => this.#describeProgramme(this.guide.find(id))],
    ['GET /LiveTv/Recordings', ({ asked, person }) => {
      const found = this.recordings.made.filter(({ isRunning }) => asked.isInProgress === undefined || isRunning === asked.isInProgress);
      return this.#page(found.map((one) => this.recordings.describe(one)), asked, person);
    }],
    ['GET /LiveTv/Recordings/Folders', ({ person }) => this.#page(this.recorded.views.filter(({ Name }) => Name === 'Recordings'), {}, person)],
    ['GET /LiveTv/Timers', ({ asked }) => page(this.recordings.timers(asked))],
    ['GET /LiveTv/Timers/Defaults', ({ asked }) => this.recordings.offer(asked.programId) ?? { status: 404 }],
    ['GET /LiveTv/Timers/:id', ({ id }) => this.recordings.timers().find(({ Id }) => Id === id) ?? { status: 404 }],
    ['POST /LiveTv/Timers', ({ body }) => {
      this.tell('TimerCreated', { Id: this.recordings.add(body.ProgramId, body), ProgramId: body.ProgramId });
      return { status: 204 };
    }],
    ['POST /LiveTv/Timers/:id', ({ id, body }) => ({ status: this.recordings.change(id, body) ? 204 : 404 })],
    ['DELETE /LiveTv/Timers/:id', ({ id }) => {
      this.recordings.drop(id);
      this.tell('TimerCancelled', { Id: id });
      return { status: 204 };
    }],
    ['GET /LiveTv/SeriesTimers', () => page(this.recordings.rules)],
    ['GET /LiveTv/SeriesTimers/:id', ({ id }) => this.recordings.rules.find(({ Id }) => Id === id) ?? { status: 404 }],
    ['POST /LiveTv/SeriesTimers', ({ body }) => {
      this.tell('SeriesTimerCreated', { Id: this.recordings.addRule(body), ProgramId: body.ProgramId });
      return { status: 204 };
    }],
    ['POST /LiveTv/SeriesTimers/:id', ({ id, body }) => ({ status: this.recordings.changeRule(id, body) ? 204 : 404 })],
    ['DELETE /LiveTv/SeriesTimers/:id', ({ id }) => {
      this.recordings.dropRule(id);
      this.tell('SeriesTimerCancelled', { Id: id });
      return { status: 204 };
    }],
  ].map(([route, answer, kind]) => {
    const [method, path] = route.split(' ');
    const pattern = path.replace(/[.*]/g, (sign) => (sign === '*' ? '.*' : '\\.')).replace(/:(\w+)/g, '(?<$1>[^/]+?)');
    return { method, pattern: new RegExp(`^${pattern}$`), answer, kind };
  });

  #mark(item, person, isPlayed) {
    const changed = this.library.mark(item, person, isPlayed);
    this.#changed(changed, person);
    return this.library.dataOf(item, person);
  }

  #note({ ItemId, PositionTicks }, person) {
    const item = ItemId && this.#lookUp(ItemId);
    if (item && PositionTicks !== undefined && PositionTicks !== null) this.#changed(this.library.stop(item, person, PositionTicks), person);
    return { status: 204 };
  }

  #signIn({ Username = '', Pw = '' }) {
    const person = this.people.find(({ Name }) => Name.toLowerCase() === Username.toLowerCase());
    if (!person || person.password !== Pw) return { status: 401 };
    return { User: this.describePerson(person), SessionInfo: { Id: hex(), UserId: person.Id, UserName: person.Name }, AccessToken: person.token, ServerId: this.recorded.server.Id };
  }

  /** What a server would say to this. Gives { status, json, text, bytes, file, type }, with only one of the middle four. */
  async answer({ method, path, search = '', headers = new Headers(), body = null }) {
    const asked = readQuestion(search);
    for (const { method: wanted, pattern, answer, kind } of this.#routes) {
      const found = wanted === method && pattern.exec(path);
      if (!found) continue;
      const parts = Object.fromEntries(Object.entries({ ...found.groups }).map(([name, value]) => [name, decodeURIComponent(value)]));
      const person = this.personOf(headers, asked) ?? this.people[0];
      this.#checkNames(`${method} ${path}`, asked, KNOWN[kind]);
      const item = parts.id ? this.#lookUp(parts.id) : undefined;
      if (parts.id && !item && /:?\/(Items|UserItems|UserPlayedItems|UserFavoriteItems|Shows|Playlists|Collections)\/|LiveTv\/(Channels|Programs)\//.test(path)) return { status: 404 };
      const said = await answer({ ...parts, item, asked, person, body: body ?? {} });
      return isAnswer(said) ? { status: 200, ...said } : { status: 200, json: said };
    }
    this.unanswered.push(`${method} ${path}${search}`);
    return { status: 404 };
  }

  #checkNames(question, asked, known) {
    if (!known) return;
    for (const name of Object.keys(asked)) {
      if (!known.includes(name) && !IGNORED.has(name)) this.unanswered.push(`${question}: ${name}`);
    }
  }
}

/** Whether a route has said more than what goes into the answer as JSON. */
const isAnswer = (said) => said !== null && typeof said === 'object' && ['status', 'bytes', 'file', 'text'].some((name) => name in said);

