import 'package:core/item_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'audio': 'Sound',
      'delete_detail_episodes_other': 'all {count} episodes',
      'delete_detail_folder': 'the folder',
      'delete_detail_list': 'the list',
      'delete_detail_versions_one': 'the file',
      'delete_detail_versions_other': 'all {count} versions',
      'info_codec': 'Codec',
      'info_forced': 'forced',
      'info_path': 'Place',
      'subtitles_exact_match': 'for this file',
      'video': 'Picture',
    };
  });

  for (final (item, loss) in [
    (const BaseItemDto({'Type': 'Playlist', 'IsFolder': true}), 'the list'),
    (const BaseItemDto({'Type': 'Series', 'RecursiveItemCount': 12, 'ChildCount': 2}), 'all 12 episodes'),
    (const BaseItemDto({'Type': 'MusicAlbum', 'IsFolder': true}), 'the folder'),
    (const BaseItemDto({'Type': 'Movie'}), 'the file'),
    (
      const BaseItemDto({
        'Type': 'Movie',
        'MediaSources': [<String, Object?>{}, <String, Object?>{}],
      }),
      'all 2 versions',
    ),
  ]) {
    test('deleting a ${item.type!.value} takes $loss', () => expect(describeLoss(item), loss));
  }

  test('an episode is named with its series', () {
    final episode = BaseItemDto.of(
      type: BaseItemKind.episode,
      name: 'Harbour',
      seriesName: 'North',
      parentIndexNumber: 1,
      indexNumber: 2,
    );
    expect(nameWhole(episode), startsWith('North · '));
    expect(nameWhole(episode), endsWith(' · Harbour'));
  });

  test('what decides about subtitles comes first', () {
    const found = RemoteSubtitleInfo({'IsHashMatch': true, 'Forced': true, 'ProviderName': 'Open', 'Format': 'srt'});
    expect(describeFound(found), 'for this file  ·  forced  ·  Open  ·  SRT');
  });

  test('only some learn where a file lies', () {
    const film = BaseItemDto({
      'MediaSources': [
        {
          'Name': '1080p',
          'Path': '/films/harbour.mkv',
          'MediaStreams': [
            {'Type': 'Video', 'Index': 0, 'Codec': 'hevc'},
            {'Type': 'Audio', 'Index': 1, 'Codec': 'aac'},
            {'Type': 'EmbeddedImage', 'Index': 2},
          ],
        },
      ],
    });
    final parts = describeMedia(film, hasPath: true);
    expect(parts.map((part) => part.title), ['1080p', 'Picture', 'Sound']);
    expect(parts.first.facts, [(label: 'Place', value: '/films/harbour.mkv')]);
    expect(describeMedia(film, hasPath: false).first.facts, isEmpty);
  });
}
