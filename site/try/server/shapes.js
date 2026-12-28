// What a server says of everything, whether there is something to say or not. The recorded facts leave that out.

/** What belongs to the try-out alone, and no server would say. */
const OWN = ['Pictures', 'Plays', 'Source', 'Holds', 'Line', 'Minutes', 'Picture'];
const EMPTY = { Taglines: [], Genres: [], GenreItems: [], Studios: [], People: [], Tags: [], ExternalUrls: [], RemoteTrailers: [], Chapters: [] };

export function clean(facts) {
  const said = { ...facts };
  for (const name of OWN) delete said[name];
  return said;
}

/** A title as the page of it is told, which is more than any list needs. */
export const describeItem = (item) => ({
  ...EMPTY,
  BackdropImageTags: [],
  ImageTags: {},
  PlayAccess: 'Full',
  CanDelete: false,
  CanDownload: false,
  ...clean(item),
  ...(item.Source && { MediaSources: [{ ...item.Source, SupportsDirectPlay: false, SupportsDirectStream: false }], MediaStreams: item.Source.MediaStreams }),
});

/** For names that people type without the marks over their letters. */
export const plain = (text) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
