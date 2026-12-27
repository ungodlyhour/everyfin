// What the server hears of what plays, in the order in which it happens. Nothing of it can disturb what plays.
const TICKS = 1e7;
/** The server begins a conversion anew for pieces that the player asked for and has given up since. It takes some seconds. */
const AGAIN = [250, 1000, 4000, 12000];
/** How long to wait before the server is told again where a title stopped, when it did not hear that. As in the app (constants.dart). */
const RETRIES = [1000, 5000];
/** What comes next is told after it, so not for ever. */
const ENOUGH = 15000;

/** Without this the server keeps the place of the last report, also of what was watched to the end. To say it twice changes nothing. */
async function insist(work) {
  const since = Date.now();
  for (const delay of RETRIES) {
    try {
      return await work();
    } catch (problem) {
      const isRefused = problem.status > 0 && problem.status < 500;
      if (isRefused || Date.now() - since > ENOUGH) throw problem;
      await new Promise((done) => setTimeout(done, delay));
    }
  }
  return work();
}

export function reportTo(server, onRefused) {
  let last = Promise.resolve();
  const told = new Set();
  const enqueue = (work) => (last = last.then(work).catch(onRefused));
  const describe = ({ id, source, play, audio, subtitle, isConverted }, { at, isPaused, queue }) => ({
    ItemId: id,
    MediaSourceId: source.Id,
    PlaySessionId: play,
    PlayMethod: isConverted ? 'Transcode' : 'DirectPlay',
    AudioStreamIndex: audio,
    SubtitleStreamIndex: subtitle,
    PositionTicks: Math.round(at * TICKS),
    IsPaused: isPaused,
    CanSeek: true,
    NowPlayingQueue: queue && queue.map((item, place) => ({ Id: item, PlaylistItemId: String(place) })),
  });
  const end = ({ play }) => server.tell(`/Videos/ActiveEncodings?deviceId=${encodeURIComponent(server.id)}&playSessionId=${play}`, undefined, 'DELETE');

  return {
    /** Where [title] is. The first time that it is there at all. */
    tell(title, place) {
      return enqueue(() => {
        const isNew = !told.has(title.key);
        told.add(title.key);
        const { queue } = place;
        return server.tell(`/Sessions/Playing${isNew ? '' : '/Progress'}`, describe(title, Object.assign({}, place, { queue: isNew ? queue : undefined })));
      });
    },
    /** [title] is over, or was only got ready. Completes when the server has said that it knows. */
    stop(title, { at }) {
      return enqueue(async () => {
        const endAll = () => title.isConverted && end(title).catch(() => {});
        try {
          // A stop is answered only when what was converted is gone, and at once when that went before.
          endAll();
          if (told.delete(title.key)) {
            const { ItemId, MediaSourceId, PlaySessionId, PositionTicks } = describe(title, { at });
            await insist(() => server.tell('/Sessions/Playing/Stopped', { ItemId, MediaSourceId, PlaySessionId, PositionTicks }));
          }
        } finally {
          AGAIN.forEach((delay) => setTimeout(endAll, delay));
        }
      });
    },
    get isDone() {
      return last;
    },
  };
}
