import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  late MemoryStore store;
  late Music music;
  late PersonPreferences preferences;

  setUp(() {
    store = MemoryStore();
    final client = FakeServer(const {}).client();
    final logger = MemoryLogger();
    music = Music(
      client: client,
      library: Library(client: client, logger: logger),
      logger: logger,
      store: store,
      accountId: 'p',
    );
    preferences = PersonPreferences(store, 'p');
  });

  MusicListSettings newSut(MusicQuery start) => MusicListSettings(music: music, preferences: preferences, start: start);

  const rock = FilterChoices({
    FilterGroup.genres: {'Rock'},
  });

  test('a list of a library comes back in its order, with what it was narrowed down by', () {
    final start = musicIn('v1', MusicKind.albums);

    newSut(start).save(
      start.copyWith(sort: MusicSort.added, isReversed: true, choices: rock),
      before: start,
    );

    final restored = newSut(start).restore();
    expect((restored.sort, restored.isReversed), (MusicSort.added, true));
    expect(restored.choices[FilterGroup.genres], {'Rock'});
    expect(newSut(musicIn('v1', MusicKind.songs)).restore().choices.isEmpty, isTrue);
  });

  test('a list of everything keeps its order alone, and one without orders has none', () {
    const songs = MusicQuery(MusicKind.songs, artistId: 'a1');

    newSut(songs).save(
      songs.copyWith(sort: MusicSort.title, choices: rock),
      before: songs,
    );

    expect(newSut(songs).restore().sort, MusicSort.title);
    expect(newSut(songs).restore().choices.isEmpty, isTrue);
    expect(newSut(musicIn('v1', MusicKind.genres)).restore().sort, MusicSort.name);
  });

  test('playlists are asked for outside the library', () {
    expect(musicIn('v1', MusicKind.playlists).parentId, isNull);
    expect(musicIn('v1', MusicKind.artists).parentId, 'v1');
  });
}
