// Finds out how one title is played here: from where, with which tracks, and with what around it.
import { describe } from './abilities.js';
import { Refused } from './server.js';
import { readLines, readStyled } from './subtitles.js';

const TICKS = 1e7;
const HLS = 'application/x-mpegurl';
const fileTypes = { mp4: 'video/mp4', m4v: 'video/mp4', webm: 'video/webm' };
const songTypes = { mp3: 'audio/mpeg', flac: 'audio/flac', ogg: 'audio/ogg', oga: 'audio/ogg', opus: 'audio/ogg', wav: 'audio/wav', webm: 'audio/webm' };
/** The server may have to read a whole film to get subtitles out of it. Nobody waits longer for them than this. */
const GRACE = 1500;
const MINUTES = 60000;
let count = 0;

const orElse = (promise, other) => promise.catch(() => other);
const listTracks = (source, type) => (source.MediaStreams || []).filter((stream) => stream.Type === type);

/** The number of the track in [source] that is most like one of the title before. As in the app (track_memory.dart). */
function findAlike(wanted, source, type) {
  if (!wanted) return undefined;
  let best;
  let most = 0;
  listTracks(source, type).forEach((other, place) => {
    const isSameLanguage = !!wanted.language && wanted.language === other.Language;
    const isSameTitle = !!wanted.title && wanted.title === other.DisplayTitle;
    if (!isSameLanguage && !isSameTitle) return;
    const score = (wanted.codec === other.Codec) + (wanted.place === place) + 2 * isSameTitle + 2 * isSameLanguage;
    if (score > most) [best, most] = [other.Index, score];
  });
  return best;
}

/** What tells the tracks of [title] from others in another file, where their numbers mean nothing. */
export function rememberTracks({ source, audio, subtitle }) {
  const read = (type, index) => {
    const tracks = listTracks(source, type);
    const place = tracks.findIndex((stream) => stream.Index === index);
    const { Language, DisplayTitle, Codec } = tracks[place] || {};
    return place < 0 ? null : { language: Language, title: DisplayTitle, codec: Codec, place };
  };
  // Nobody has said no to subtitles where there were none.
  const isOff = subtitle < 0 && listTracks(source, 'Subtitle').length > 0;
  return { audio: read('Audio', audio), subtitle: isOff ? 'off' : read('Subtitle', subtitle), version: source.Name };
}

function carry(like, { MediaSources = [] }) {
  const source = (MediaSources.length > 1 && MediaSources.find((it) => it.Name === like.version)) || MediaSources[0];
  if (!source) return {};
  return {
    source: source.Id,
    audio: findAlike(like.audio, source, 'Audio'),
    subtitle: like.subtitle === 'off' ? -1 : findAlike(like.subtitle, source, 'Subtitle'),
  };
}

/** The smallest pictures there are to look for a place. */
function findPreviews({ Trickplay }, sourceId) {
  const kinds = Object.values((Trickplay || {})[sourceId] || {}).sort((a, b) => a.Width - b.Width);
  return kinds.find((kind) => kind.Width >= 240) || kinds.pop() || null;
}

/** Stands for the track [subtitle] among what failed with a title, because its words cannot be drawn here. */
export const markWords = (subtitle) => `words ${subtitle}`;

/**
 * [tracks] has what somebody has chosen. Those that are [like] the ones before are taken for the rest. [without] is what failed
 * with this title already, see `describe` and `markWords`.
 */
export async function openTitle(server, id, { from = 0, tracks = {}, like, without = [], limit, device }) {
  const item = await server.ask(`/Items/${id}?userId=${server.user}`);
  const isSong = item.MediaType === 'Audio';
  const chosen = Object.assign(like ? carry(like, item) : {}, tracks);
  const [own = {}] = item.MediaSources || [];
  const wanted = chosen.source || own.Id;
  const isKnownBeyond = without.includes(markWords(chosen.subtitle));

  const choose = async (areWordsDrawn) => {
    const { profile } = describe(Object.assign({ limit, without, areWordsDrawn }, device));
    const wish = {
      UserId: server.user,
      DeviceProfile: profile,
      MaxStreamingBitrate: limit,
      StartTimeTicks: Math.round(from * TICKS),
      // Jellyfin 10.11 forgets which tracks were asked for when no version is named.
      MediaSourceId: wanted,
      AudioStreamIndex: chosen.audio,
      SubtitleStreamIndex: chosen.subtitle,
      EnableDirectPlay: !without.includes('file'),
      EnableDirectStream: true,
      EnableTranscoding: true,
      AllowVideoStreamCopy: !without.includes('copy'),
      AllowAudioStreamCopy: !without.includes('copy'),
      AutoOpenLiveStream: true,
    };
    const play = await server.ask(`/Items/${id}/PlaybackInfo?userId=${server.user}`, { body: wish, patience: 60000 });
    const source = (play.MediaSources || [])[0];
    if (play.ErrorCode === 'NotAllowed') throw new Refused(403);
    if (play.ErrorCode || !source) throw new Refused(415);
    const pick = (index, own) => (index === undefined || index === null ? own : index);
    return {
      play: play.PlaySessionId,
      source,
      audio: pick(chosen.audio, source.DefaultAudioStreamIndex),
      subtitle: pick(pick(chosen.subtitle, source.DefaultSubtitleStreamIndex), -1),
    };
  };
  // Where the server may not do that, what can be drawn here is better than nothing.
  const draw = () => orElse(choose(true), null);
  const readWords = async ({ source, subtitle }) => {
    const track = listTracks(source, 'Subtitle').find((stream) => stream.Index === subtitle);
    if (!track || track.DeliveryMethod !== 'External' || track.IsExternalUrl || !track.DeliveryUrl) return null;
    const isStyled = /\.(ass|ssa)(\?|$)/i.test(track.DeliveryUrl);
    return isStyled
      ? readStyled(await server.read(track.DeliveryUrl, { patience: 20 * MINUTES }))
      : readLines(await server.ask(track.DeliveryUrl.replace(/\.vtt(\?|$)/i, '.js$1'), { patience: 20 * MINUTES }));
  };

  const [segments, lyrics, first] = await Promise.all([
    isSong ? null : orElse(server.ask(`/MediaSegments/${wanted || id}`), null),
    isSong && item.HasLyrics !== false ? orElse(server.ask(`/Audio/${id}/Lyrics`), null) : null,
    isKnownBeyond ? draw().then((drawn) => drawn || choose(false)) : choose(false),
  ]);
  let opened = first;
  const reading = orElse(readWords(first), null);
  let words = await Promise.race([reading, new Promise((done) => setTimeout(done, GRACE))]);
  const isLate = words === undefined;
  if (words && words.isBeyond && !isKnownBeyond) {
    const drawn = await draw();
    if (drawn) [opened, words] = [drawn, null];
  }

  const { play, source, audio, subtitle } = opened;
  const isFile = source.SupportsDirectPlay && !without.includes('file');
  const [container] = String(source.Container).split(',');
  const kind = isSong ? 'Audio' : 'Videos';
  if (!isFile && !source.TranscodingUrl) throw new Refused(415);
  const isEpisode = item.Type === 'Episode';
  count += 1;
  return {
    key: `title-${count}`,
    id,
    item,
    isSong,
    isEpisode,
    play,
    source,
    audio,
    subtitle,
    words: words || null,
    /** What the words are once the server has them. Null when they are there, or never will be. */
    lateWords: isLate ? reading : null,
    without,
    from,
    segments: (segments && segments.Items) || [],
    lyrics: (lyrics && lyrics.Lyrics) || [],
    previews: findPreviews(item, source.Id),
    url: server.link(
      isFile ? `/${kind}/${id}/stream.${container}?static=true&mediaSourceId=${source.Id}&tag=${source.ETag || ''}` : source.TranscodingUrl,
    ),
    type: isFile ? (isSong ? songTypes[container] || 'audio/mp4' : fileTypes[container] || 'video/mp4') : HLS,
    isConverted: !isFile,
    end: (source.RunTimeTicks || item.RunTimeTicks || 0) / TICKS,
    /** Before version 12 the server compares the end of a shorter version with the length of the title. */
    whole: Math.max(source.RunTimeTicks || 0, item.RunTimeTicks || 0) / TICKS,
    title: item.Name,
    line: isSong ? (item.Artists || []).join(', ') : isEpisode ? item.SeriesName : '',
  };
}

/** What to leave out the next time, when [title] did not play. Null when there is nothing left to try. */
export function findNextTry({ isConverted, without, source, isSong }) {
  const isDeep = listTracks(source, 'Video').some((stream) => stream.VideoRange === 'HDR');
  if (!isConverted) return without.concat('file');
  if (isDeep && !without.includes('hdr')) return without.concat('hdr');
  if (!isSong && !without.includes('copy')) return without.concat('copy');
  return null;
}
