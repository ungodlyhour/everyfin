// The titles of the pretended server, what each person has done with them, and the lists that somebody can ask for.

import { TICKS } from './guide.js';
import { describeItem, plain } from './shapes.js';

const HOUR = 3_600_000;
const FOLDERS = new Set(['Series', 'Season', 'MusicAlbum', 'MusicArtist', 'BoxSet', 'Playlist']);
/** From this share of a film on somebody has seen it. */
const SEEN = 0.9;
/** The app goes on from no earlier place, see `minimumResumePosition` in packages/core. */
const BEGUN = 10 * 1000 * TICKS;

/** What people have watched before the visitor comes: which part, how many hours ago, and whether they love it. */
const HABITS = {
  // As in the picture of the start page, img/screens/tv-home-*.
  Alex: { Spring: [0.42, 1, true], Sintel: [0.5, 26], 'Sprite Fright': [0.3, 38], 'Tears of Steel': [0.4, 50], 'Llama Drama': [1, 5], 'Big Buck Bunny': [1, 99, true], Charge: [1, 120], Aria: [1, 30], 'Goldberg Variations': [0, 0, true] },
  Sam: { 'Big Buck Bunny': [0.55, 2, true], 'Wing It!': [0.7, 20, true], 'Llama Drama': [1, 9], 'Gran Dillama': [1, 8], 'The Daily Dweebs': [1, 60, true] },
  Robin: { 'Cosmos Laundromat': [0.6, 3], Hero: [0.75, 28], Sintel: [1, 70, true], 'Elephants Dream': [1, 75], 'Peer Gynt': [0, 0, true] },
  Kim: { 'Coffee Run': [0.65, 4, true], Singularity: [0.6, 27], Spring: [1, 48, true] },
};
/** By the names that servers have for them, what a list is put in order by. */
const ORDERS = {
  SortName: (it) => plain(it.SortName ?? it.Name),
  SeriesSortName: (it) => plain(it.SeriesName ?? it.SortName ?? ''),
  IsFolder: (it) => !it.IsFolder,
  DateCreated: (it) => it.DateCreated ?? '',
  DateLastContentAdded: (it) => it.DateCreated ?? '',
  PremiereDate: (it) => it.PremiereDate ?? '',
  ProductionYear: (it) => it.ProductionYear ?? 0,
  IndexNumber: (it) => it.IndexNumber ?? 0,
  ParentIndexNumber: (it) => it.ParentIndexNumber ?? 0,
  Runtime: (it) => it.RunTimeTicks ?? 0,
  Album: (it) => plain(it.Album ?? ''),
  AlbumArtist: (it) => plain(it.AlbumArtist ?? ''),
  Artist: (it) => plain(it.Artists?.[0] ?? ''),
  CommunityRating: () => 0,
  CriticRating: () => 0,
  OfficialRating: () => '',
  Random: () => Math.random(),
};
const OF_PERSON = {
  DatePlayed: (data) => data.LastPlayedDate ?? '',
  SeriesDatePlayed: (data) => data.LastPlayedDate ?? '',
  PlayCount: (data) => data.PlayCount,
  IsFavoriteOrLiked: (data) => data.IsFavorite,
};
const FILTERS = {
  IsPlayed: (data) => data.Played,
  IsUnplayed: (data) => !data.Played,
  IsFavorite: (data) => data.IsFavorite,
  IsFavoriteOrLikes: (data) => data.IsFavorite,
  IsResumable: (data) => data.PlaybackPositionTicks > 0,
};

const has = (wanted, own) => !wanted || (own ?? []).some((name) => wanted.includes(name));
const names = (things) => things?.map(({ Name }) => Name);
const ids = (things) => things?.map(({ Id }) => Id);
const compare = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

export class Library {
  #data = new Map();

  constructor(recorded, now) {
    this.items = new Map(recorded.items.map((item) => [item.Id, { ...item }]));
    this.now = now;
    for (const { Id, Name } of recorded.people) this.#data.set(Id, this.#remember(HABITS[Name]));
  }

  #remember(habits) {
    const data = new Map();
    for (const [name, [share, hours, isFavorite = false]] of Object.entries(habits)) {
      const item = [...this.items.values()].find((item) => item.Name === name);
      const isSeen = share === 1;
      data.set(item.Id, {
        PlaybackPositionTicks: isSeen ? 0 : Math.round(item.RunTimeTicks * share),
        PlayCount: share ? 1 : 0,
        IsFavorite: isFavorite,
        Played: isSeen,
        ...(share && { LastPlayedDate: new Date(this.now() - hours * HOUR).toISOString() }),
      });
    }
    return data;
  }

  get all() {
    return [...this.items.values()];
  }

  /** What is right inside of something, in its own order. */
  childrenOf(item) {
    if (item.Holds) return item.Holds.map((id) => this.items.get(id)).filter(Boolean);
    return this.all.filter(({ ParentId }) => ParentId === item.Id);
  }

  /** Whatever can be played in there. */
  partsOf(item) {
    return FOLDERS.has(item.Type) ? this.childrenOf(item).flatMap((child) => this.partsOf(child)) : [item];
  }

  isInside(item, parentId) {
    if (this.items.get(parentId)?.Holds) return this.items.get(parentId).Holds.includes(item.Id);
    for (let at = item; at; at = this.items.get(at.ParentId)) {
      if (at.ParentId === parentId) return true;
    }
    return false;
  }

  /** What [person] has to do with a title. A folder is watched once all that is in it is. */
  dataOf(item, person) {
    const own = this.#data.get(person.Id).get(item.Id) ?? { PlaybackPositionTicks: 0, PlayCount: 0, IsFavorite: false, Played: false };
    const data = { ...own, Key: item.Id, ItemId: item.Id };
    if (FOLDERS.has(item.Type)) {
      const parts = this.partsOf(item).map((part) => this.dataOf(part, person));
      data.UnplayedItemCount = parts.filter(({ Played }) => !Played).length;
      data.Played = parts.length > 0 && data.UnplayedItemCount === 0;
      data.LastPlayedDate = parts.map((part) => part.LastPlayedDate).filter(Boolean).sort().at(-1);
    } else if (item.RunTimeTicks && data.PlaybackPositionTicks) {
      data.PlayedPercentage = (100 * data.PlaybackPositionTicks) / item.RunTimeTicks;
    }
    return data;
  }

  /** Says of which titles something is new. */
  change(item, person, news) {
    const { Key, ItemId, UnplayedItemCount, PlayedPercentage, ...known } = this.dataOf(item, person);
    this.#data.get(person.Id).set(item.Id, { ...known, ...news });
    const changed = [item];
    for (let at = item; (at = this.items.get(at.ParentId)); ) changed.push(at);
    return changed.map((one) => this.dataOf(one, person));
  }

  /** The same for everything in a folder. */
  mark(item, person, isPlayed) {
    const news = { Played: isPlayed, PlaybackPositionTicks: 0, PlayCount: isPlayed ? 1 : 0, LastPlayedDate: isPlayed ? new Date(this.now()).toISOString() : undefined };
    return [...this.partsOf(item).flatMap((part) => this.change(part, person, news)), ...(FOLDERS.has(item.Type) ? [this.dataOf(item, person)] : [])];
  }

  /** Where somebody stopped. */
  stop(item, person, ticks) {
    const share = item.RunTimeTicks ? ticks / item.RunTimeTicks : 0;
    const known = this.dataOf(item, person);
    const isKept = item.MediaType === 'Video' && ticks >= BEGUN && share < SEEN;
    return this.change(item, person, {
      PlaybackPositionTicks: isKept ? ticks : 0,
      Played: known.Played || share >= SEEN,
      PlayCount: known.PlayCount + (share >= SEEN ? 1 : 0),
      LastPlayedDate: new Date(this.now()).toISOString(),
    });
  }

  describe(item, person) {
    return { ...describeItem(item), ...this.#count(item), UserData: this.dataOf(item, person) };
  }

  /** What changes for a list when somebody puts titles in or takes them out. */
  #count(item) {
    if (!item.Holds) return {};
    const inside = this.childrenOf(item);
    const ticks = inside.reduce((sum, { RunTimeTicks = 0 }) => sum + RunTimeTicks, 0);
    return { ChildCount: inside.length, RecursiveItemCount: inside.length, RunTimeTicks: ticks, ...(item.Type === 'Playlist' && { CumulativeRunTimeTicks: ticks }) };
  }

  /** The titles that fit all of [asked], in the order that it wants. */
  find(asked, person, from = this.all) {
    const { parentId, recursive, includeItemTypes, excludeItemTypes, mediaTypes, searchTerm, filters, years } = asked;
    const isStream = (kind, languages) => (item) => !languages || item.Source?.MediaStreams.some((stream) => stream.Type === kind && languages.includes(stream.Language));
    const tests = [
      asked.ids && ((item) => asked.ids.includes(item.Id)),
      parentId && ((item) => (recursive || this.items.get(parentId)?.Holds ? this.isInside(item, parentId) : item.ParentId === parentId)),
      includeItemTypes && ((item) => includeItemTypes.includes(item.Type)),
      excludeItemTypes && ((item) => !excludeItemTypes.includes(item.Type)),
      asked.excludeItemIds && ((item) => !asked.excludeItemIds.includes(item.Id)),
      mediaTypes && ((item) => mediaTypes.includes(item.MediaType)),
      searchTerm && ((item) => rank(item.Name, searchTerm) < 3),
      filters && ((item) => filters.every((name) => FILTERS[name](this.dataOf(item, person)))),
      asked.isFavorite !== undefined && ((item) => this.dataOf(item, person).IsFavorite === asked.isFavorite),
      asked.isPlayed !== undefined && ((item) => this.dataOf(item, person).Played === asked.isPlayed),
      years && ((item) => years.includes(`${item.ProductionYear}`)),
      asked.genres && ((item) => has(asked.genres, item.Genres)),
      asked.genreIds && ((item) => has(asked.genreIds, ids(item.GenreItems))),
      asked.studios && ((item) => has(asked.studios, names(item.Studios))),
      asked.studioIds && ((item) => has(asked.studioIds, ids(item.Studios))),
      asked.personIds && ((item) => has(asked.personIds, ids(item.People))),
      asked.artistIds && ((item) => has(asked.artistIds, ids(item.ArtistItems))),
      asked.albumArtistIds && ((item) => has(asked.albumArtistIds, ids(item.AlbumArtists))),
      asked.contributingArtistIds && ((item) => has(asked.contributingArtistIds, ids(item.ArtistItems)) && !has(asked.contributingArtistIds, ids(item.AlbumArtists))),
      asked.albumIds && ((item) => asked.albumIds.includes(item.AlbumId)),
      asked.nameStartsWith && ((item) => plain(item.SortName ?? item.Name).startsWith(plain(asked.nameStartsWith))),
      asked.nameLessThan && ((item) => plain(item.SortName ?? item.Name) < plain(asked.nameLessThan)),
      asked.nameStartsWithOrGreater && ((item) => plain(item.SortName ?? item.Name) >= plain(asked.nameStartsWithOrGreater)),
      asked.parentIndexNumber !== undefined && ((item) => item.ParentIndexNumber === Number(asked.parentIndexNumber)),
      asked.isHd !== undefined && ((item) => item.Source?.MediaStreams.some(({ Width }) => Width >= 1200) === asked.isHd),
      asked.minPremiereDate && ((item) => (item.PremiereDate ?? '') >= asked.minPremiereDate),
      asked.maxPremiereDate && ((item) => (item.PremiereDate ?? '9') <= asked.maxPremiereDate),
      asked.audioLanguages && isStream('Audio', asked.audioLanguages),
      asked.seriesStatus && ((item) => item.Type !== 'Series' || asked.seriesStatus.includes('Ended')),
      // Nothing here has any of these.
      ...['hasSubtitles', 'hasTrailer', 'hasSpecialFeature', 'hasThemeSong', 'hasThemeVideo', 'is4K', 'is3D', 'isMissing', 'isUnaired', 'isLocked'].map(
        (name) => asked[name] !== undefined && (() => asked[name] === false),
      ),
      ...['officialRatings', 'tags', 'subtitleLanguages', 'videoTypes'].map((name) => asked[name] && (() => false)),
    ].filter(Boolean);
    return this.sort(from.filter((item) => tests.every((test) => test(item))), asked, person);
  }

  sort(items, { sortBy = [], sortOrder = [], searchTerm, ids: wanted }, person) {
    if (searchTerm) return [...items].sort((a, b) => rank(a.Name, searchTerm) - rank(b.Name, searchTerm) || compare(plain(a.Name), plain(b.Name)));
    if (wanted && !sortBy.length) return [...items].sort((a, b) => wanted.indexOf(a.Id) - wanted.indexOf(b.Id));
    if (!sortBy.length) return items;
    const keys = new Map(items.map((item) => [item, sortBy.map((name) => (ORDERS[name] ? ORDERS[name](item) : (OF_PERSON[name]?.(this.dataOf(item, person)) ?? 0)))]));
    return [...items].sort((a, b) => {
      for (let at = 0; at < sortBy.length; at++) {
        const order = compare(keys.get(a)[at], keys.get(b)[at]);
        if (order) return (sortOrder[at] ?? sortOrder.at(-1)) === 'Descending' ? -order : order;
      }
      return 0;
    });
  }

  resume(asked, person) {
    return this.find({ ...asked, recursive: true, filters: ['IsResumable'], sortBy: ['DatePlayed'], sortOrder: ['Descending'] }, person);
  }

  /** The episode that comes after the last one that somebody has seen of a series. */
  nextUp({ seriesId, parentId, enableResumable = true, nextUpDateCutoff = '' }, person) {
    const found = [];
    for (const series of this.find({ includeItemTypes: ['Series'], recursive: true, parentId, ids: seriesId && [seriesId] }, person)) {
      const episodes = this.episodesOf(series.Id);
      const last = episodes.findLastIndex((episode) => this.dataOf(episode, person).Played);
      const next = episodes[last + 1];
      const isBegun = last >= 0 || (next && this.dataOf(next, person).PlaybackPositionTicks > 0);
      if (!next || (!isBegun && !seriesId) || (!enableResumable && this.dataOf(next, person).PlaybackPositionTicks > 0)) continue;
      if (last >= 0 && this.dataOf(episodes[last], person).LastPlayedDate < nextUpDateCutoff) continue;
      found.push(next);
    }
    return found;
  }

  episodesOf(seriesId) {
    return this.all.filter(({ Type, SeriesId }) => Type === 'Episode' && SeriesId === seriesId).sort((a, b) => a.ParentIndexNumber - b.ParentIndexNumber || a.IndexNumber - b.IndexNumber);
  }

  /** What has most in common with a title. */
  similar(item, person) {
    const count = (other) => (other.Genres ?? []).filter((genre) => item.Genres?.includes(genre)).length;
    return this.all
      .filter((other) => other.Type === item.Type && other.Id !== item.Id && count(other) > 0)
      .sort((a, b) => count(b) - count(a) || this.dataOf(a, person).PlayCount - this.dataOf(b, person).PlayCount || compare(plain(a.Name), plain(b.Name)));
  }

  /** Newest first, and each only as the folder that it came in, unless somebody wants every single one. */
  latest({ parentId, includeItemTypes, groupItems = true }) {
    const folders = { Audio: 'MusicAlbum', Episode: 'Series' };
    const kinds = includeItemTypes?.map((kind) => (groupItems && folders[kind]) || kind) ?? ['Movie', 'Series', 'MusicAlbum'];
    return this.all.filter((item) => kinds.includes(item.Type) && (!parentId || this.isInside(item, parentId))).sort((a, b) => compare(b.DateCreated, a.DateCreated));
  }
}

/** How well a name fits what somebody types: from its beginning, from that of a word, in the middle, or not at all. */
export function rank(name, term) {
  const [text, wanted] = [plain(name), plain(term.trim())];
  if (text.startsWith(wanted)) return 0;
  const at = text.indexOf(wanted);
  if (at < 0) return 3;
  return /[^\p{L}\p{N}]/u.test(text[at - 1]) ? 1 : 2;
}

