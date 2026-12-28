import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

BaseItemDto newEpisode(int number, {int season = 2, int? end}) => BaseItemDto.of(
  id: 'e$season-$number',
  type: BaseItemKind.episode,
  parentIndexNumber: season,
  indexNumber: number,
  indexNumberEnd: end,
);

Download newDownload(List<(int season, int number)> episodes) => Download([
  ComingFile(
    id: 'a',
    stage: DownloadStage.loading,
    episodes: [for (final (season, number) in episodes) (season: season, number: number, name: 'The $number')],
  ),
]);

void main() {
  List<String?> idsOf(List<BaseItemDto> episodes) => [for (final episode in episodes) episode.id];

  for (final (name, episodes, coming, ids) in [
    ('at the end', [newEpisode(1), newEpisode(2)], [(2, 3), (2, 4)], ['e2-1', 'e2-2', 'coming-2-3', 'coming-2-4']),
    ('at the start', [newEpisode(3)], [(2, 2), (2, 1)], ['coming-2-1', 'coming-2-2', 'e2-3']),
    ('between others', [newEpisode(1), newEpisode(3)], [(2, 2)], ['e2-1', 'coming-2-2', 'e2-3']),
    ('behind those without a number', [BaseItemDto.of(id: 'one')], [(2, 1)], ['one', 'coming-2-1']),
    ('in an empty season', <BaseItemDto>[], [(2, 1)], ['coming-2-1']),
    ('and not again when it is there', [newEpisode(1), newEpisode(2)], [(2, 2)], ['e2-1', 'e2-2']),
    ('and not again when it is in one with another', [newEpisode(1, end: 2)], [(2, 2), (2, 3)], ['e2-1', 'coming-2-3']),
    ('and not when it is of another season', [newEpisode(1)], [(1, 2)], ['e2-1']),
    (
      'behind specials that belong there',
      [newEpisode(1), newEpisode(9, season: 0), newEpisode(2)],
      [(2, 3)],
      ['e2-1', 'e0-9', 'e2-2', 'coming-2-3'],
    ),
  ]) {
    test('an episode on its way stands $name', () {
      expect(idsOf(withComing(episodes, newDownload(coming), season: 2)), ids);
    });
  }

  test('one that is on its way is missing, and nothing else of the kind', () {
    final [here, coming] = withComing([newEpisode(1)], newDownload([(2, 2)]), season: 2);

    expect((here.isComing, here.isMissing), (false, false));
    expect((coming.isComing, coming.isMissing, coming.canPlay), (true, true, false));
    expect((coming.name, coming.episodeCode), ('The 2', 'S2 E2'));
  });

  test('nothing changes without anything on its way, or without a number', () {
    final episodes = [newEpisode(1)];

    expect(identical(withComing(episodes, null, season: 2), episodes), isTrue);
    expect(identical(withComing(episodes, newDownload([(2, 2)]), season: null), episodes), isTrue);
  });
}
