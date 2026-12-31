const hex = (letter, number) => (letter + String(number).padStart(4, '0')).padStart(32, '0');
export const photoId = number => hex('a', number);
export const albumPhotoId = number => hex('b', number);
export const libraries = { photos: hex('c', 1), clips: hex('c', 2) };
export const folders = { lake: hex('d', 1), slides: hex('d', 2), harbour: hex('d', 3), live: hex('d', 4) };
export const clipId = number => hex('e', number);

const views = ['great-bridges', 'open-gardens', 'winter-woods', 'the-quiet-forest', 'saltmarsh', 'night-ferry', 'a-place-by-the-water', 'market-to-table'];
const upright = ['spring', 'singularity', 'hero'];
const wide = name => [`tv-${name}-show`, 320, 640, 1040];
const day = (number, hour = 9) => new Date(Date.UTC(2026, 5, 1 + number, hour, 20 + number % 30)).toISOString();

/** Photos with a home video among them, and music videos, as a server has them. */
export function photoLibrary(recorded, { count = 200 } = {}) {
  const film = recorded.items.find(item => item.Name === 'Big Buck Bunny');
  const played = Id => ({ Source: { ...film.Source, Id }, RunTimeTicks: film.RunTimeTicks, MediaType: 'Video' });
  const photo = (Id, number, ParentId, Album, Name) => ({
    Id, Name, SortName: Name.toLowerCase(), Type: 'Photo', MediaType: 'Photo', ParentId, Album,
    PremiereDate: day(Math.floor(number / 7), 9 + number % 7), DateCreated: day(number), ProductionYear: 2026,
    CameraMake: 'Northlight', CameraModel: 'Northlight N5', ExposureTime: 0.004, Aperture: 5, IsoSpeedRating: 200, FocalLength: 35,
    Width: 6000, Height: 4000, Latitude: 63.3833, Longitude: -19.05, Tags: ['holiday', 'coast'], Path: `/photos/${Name}.jpg`,
    ImageTags: { Primary: 'p' + number },
    Pictures: { Primary: number % 5 === 3 ? [`${upright[number % 3]}-poster`, 160, 320, 640] : wide(views[number % views.length]) },
  });
  const folder = (Id, Name, Type, ParentId, Pictures) => ({
    Id, Name, SortName: Name.toLowerCase(), Type, IsFolder: true, ParentId, DateCreated: day(1),
    ...(Pictures && { ImageTags: { Primary: 'cover' }, Pictures: { Primary: Pictures } }),
  });
  recorded.views.push(
    { Id: libraries.photos, Name: 'Photos', Type: 'CollectionFolder', CollectionType: 'homevideos', IsFolder: true },
    { Id: libraries.clips, Name: 'Music videos', Type: 'CollectionFolder', CollectionType: 'musicvideos', IsFolder: true },
  );
  recorded.items.push(
    folder(folders.lake, 'By the Lake', 'PhotoAlbum', libraries.photos, wide('a-place-by-the-water')),
    folder(folders.harbour, 'Harbour', 'PhotoAlbum', libraries.photos, wide('harbour-lights')),
    folder(folders.slides, 'Old Slides', 'Folder', libraries.photos),
    folder(folders.live, 'Live at Home', 'Folder', libraries.clips),
  );
  for (let number = 1; number <= count; number++) {
    const Name = 'Photo ' + String(number).padStart(3, '0');
    const item = photo(photoId(number), number, libraries.photos, 'Photos', Name);
    if (number === 4) Object.assign(item, played(item.Id), { Name: 'Photo 004 First Snow', Type: 'Video' });
    recorded.items.push(item);
  }
  for (let number = 1; number <= 9; number++)
    recorded.items.push(photo(albumPhotoId(number), number, folders.lake, 'By the Lake', 'Lake ' + number));
  const artists = recorded.items.filter(item => item.Type === 'MusicArtist');
  Object.assign(artists[0], {
    Overview: 'Wrote music for plays, for the piano and for whole orchestras, much of it from songs he heard on long walks between the fjords. People still whistle the best known pieces without knowing whose they are.',
    Genres: ['Classical', 'Romantic'], ImageTags: { Primary: 'face' }, Pictures: { Primary: ['charge-poster', 160, 320, 640] },
  });
  // More than the app keeps, for one of them.
  const song = recorded.items.find(item => item.Name === 'Aria');
  for (let number = 1; number <= 1500; number++) {
    const Name = 'Piece ' + String(number).padStart(4, '0');
    recorded.items.push({ ...song, Id: hex('f', number), Name, SortName: Name.toLowerCase(), Album: 'The Long Notebook', IndexNumber: number });
  }
  const songs = ['Morning Mood', 'Prelude in E Minor', 'Aria on the Quay', 'Anitra on the Roof', 'Nocturne by Night', 'Toccata at Home', 'The Hall of the King', 'Raindrops', 'Air for Six'];
  songs.forEach((Name, i) => {
    const artist = artists[i % artists.length];
    recorded.items.push({
      Id: clipId(i + 1), Name, SortName: Name.toLowerCase(), Type: 'MusicVideo', ParentId: i > 6 ? folders.live : libraries.clips,
      Artists: [artist.Name], AlbumArtist: artist.Name, ArtistItems: [{ Id: artist.Id, Name: artist.Name }], ProductionYear: 2019 + i % 4,
      PremiereDate: day(i), DateCreated: day(i), ...played(clipId(i + 1)),
      Genres: ['Classical'], Overview: 'Played in one go, on a quiet evening.',
      ImageTags: { Primary: 'clip' + i }, Pictures: { Primary: [`${['spring', 'hero', 'charge', 'sintel', 'coffee-run', 'wing-it', 'singularity', 'glass-half', 'sprite-fright'][i]}-behind-wide`, 320, 640, 1280] },
    });
  });
}

/** What the sample server does not know: new photos and videos, and what is in a folder at any depth. */
export function answerPhotos({ path, search, json, server }) {
  const asked = new URLSearchParams(search);
  const isLatest = path === '/Items/Latest' && Object.values(libraries).includes(asked.get('parentId'));
  const isPlayed = path === '/Items' && asked.get('filters') === 'IsNotFolder';
  if (!isLatest && !isPlayed) return false;
  if (isLatest) for (const [name, value] of [['sortBy', 'DateCreated'], ['sortOrder', 'Descending'], ['limit', '12']]) asked.set(name, value);
  asked.delete('filters');
  asked.delete('includeItemTypes');
  for (const kind of ['Photo', 'Video', 'MusicVideo']) asked.append('includeItemTypes', kind);
  asked.set('recursive', 'true');
  const headers = new Headers({ Authorization: `MediaBrowser Token="${server.people[0].token}"` });
  server.answer({ method: 'GET', path: '/Items', search: '?' + asked, headers }).then(answer => json(isLatest ? answer.json.Items : answer.json));
  return true;
}
