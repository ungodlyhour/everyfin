// The guide of the pretended channels. Each day of a channel begins at six in the evening of whoever looks, with the same line of
// programmes, so that something good is on in the evening wherever that is.
import { clean } from './shapes.js';

const [MINUTE, DAY] = [60_000, 86_400_000];
const STARTS_AT = 18;
const [DAYS_BEFORE, DAYS_AFTER] = [2, 7];
export const TICKS = 10_000;
/** What an ID begins with that names a place in the guide. The rest says which one. */
const MARK = 'ec0d';

const pad = (number, digits) => number.toString(16).padStart(digits, '0');
/** A number for a name that is always the same one. */
const countLetters = (text) => [...text].reduce((sum, letter) => sum + letter.codePointAt(0), 0);

export class Guide {
  #channels;
  #programmes;
  #episodes;
  #days = new Map();

  constructor({ channels, programmes, episodes }) {
    this.#channels = channels;
    this.#programmes = programmes;
    this.#episodes = episodes;
  }

  /** How far it goes, both ways. */
  static reach(now) {
    return { from: now - DAYS_BEFORE * DAY, to: now + DAYS_AFTER * DAY };
  }

  /** What is on somewhere between [from] and [to], in its order. */
  list(channelIds, from, to) {
    const found = [];
    this.#channels.forEach((channel, at) => {
      if (channelIds && !channelIds.includes(channel.Id)) return;
      for (let day = this.#dayOf(from); this.#begin(day) < to; day++) {
        found.push(...this.#read(at, day).filter(({ start, end }) => end > from && start < to));
      }
    });
    return found;
  }

  /** The one with this ID, or null. */
  find(id) {
    const [, channel, day, place] = id.match(new RegExp(`^${MARK}(..)(.{6})(..)0+$`))?.map((part) => parseInt(part, 16)) ?? [];
    return this.#channels[channel] ? (this.#read(channel, day)[place] ?? null) : null;
  }

  onNow(channelId, now) {
    return this.list([channelId], now, now + 1)[0];
  }

  /** The day of the guide that a moment belongs to, counted as calendars do. */
  #dayOf(moment) {
    const local = new Date(moment);
    const day = Date.UTC(local.getFullYear(), local.getMonth(), local.getDate()) / DAY;
    return moment < this.#begin(day) ? day - 1 : day;
  }

  /** A day may have 23 or 25 hours, so this asks the clock of the visitor. */
  #begin(day) {
    const date = new Date(day * DAY);
    return new Date(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate(), STARTS_AT).getTime();
  }

  #read(at, day) {
    const key = `${at} ${day}`;
    if (!this.#days.has(key)) this.#days.set(key, this.#write(at, day));
    return this.#days.get(key);
  }

  #write(at, day) {
    const { Id: channelId, Line: line } = this.#channels[at];
    const [listed, close] = [[], this.#begin(day + 1)];
    for (let start = this.#begin(day); start < close; ) {
      const place = listed.length;
      const name = line[place % line.length];
      const { Minutes, IsSeries, IsLive } = this.#programmes[name];
      const end = Math.min(start + Minutes * MINUTE, close);
      const episode = (countLetters(name) + day + place) % this.#episodes.length;
      listed.push({
        id: `${MARK}${pad(at, 2)}${pad(day, 6)}${pad(place, 2)}`.padEnd(32, '0'),
        name,
        channelId,
        start,
        end,
        episode: IsSeries ? { IndexNumber: episode + 1, EpisodeTitle: this.#episodes[episode] } : {},
        isRepeat: !IsLive && (countLetters(name) + countLetters(channelId) + day) % 3 > 0,
      });
      start = end;
    }
    return listed;
  }

  /** As a server writes it. */
  describe({ id, name, channelId, start, end, episode, isRepeat }) {
    const { Name, ChannelNumber, ImageTags } = this.#channels.find(({ Id }) => Id === channelId);
    return {
      ...clean(this.#programmes[name]),
      ...episode,
      Id: id,
      Type: 'Program',
      MediaType: 'Video',
      ImageTags: { Primary: 'try' },
      ParentId: channelId,
      ChannelId: channelId,
      ChannelName: Name,
      ChannelNumber,
      ChannelPrimaryImageTag: ImageTags.Primary,
      StartDate: new Date(start).toISOString(),
      EndDate: new Date(end).toISOString(),
      RunTimeTicks: (end - start) * TICKS,
      IsRepeat: isRepeat,
    };
  }

  picturesOf(name) {
    return this.#programmes[name].Pictures;
  }
}
