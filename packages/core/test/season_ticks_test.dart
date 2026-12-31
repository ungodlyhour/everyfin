import 'package:core/core.dart';
import 'package:core/season_ticks.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  SeasonTicks newTicks({
    Map<int, Standing> standings = const {},
    Map<int, Standing> standings4k = const {},
    Allowance allowance = const Allowance(),
    List<int> ticked = const [],
  }) => SeasonTicks(
    title: OutsideTitle(
      item: BaseItemDto.of(id: outsideId(OutsideKind.series, 12), type: BaseItemKind.series),
      seasons: [
        for (final number in const [1, 2, 3, 0])
          BaseItemDto.of(name: 'Season $number', indexNumber: number, childCount: 10 * number + 1),
      ],
      normal: Report(seasons: standings),
      in4k: Report(seasons: standings4k),
    ),
    me: const SeerrPerson(id: 1, serverUserId: 'u1', permissions: 32),
    allowance: allowance,
    now: () => DateTime(2026),
    ticked: ticked,
    canAsk4k: true,
  );

  test('the first line ticks what is missing, without the specials', () {
    final ticks = newTicks(standings: {1: Standing.there})..toggle(0);
    expect(ticks.answer.seasons, [2, 3]);
    ticks.toggle(0);
    expect(ticks.answer.seasons, isEmpty);
  });

  test('no more can be ticked than are left', () {
    final ticks = newTicks(allowance: const Allowance(limit: 2))
      ..toggle(4)
      ..toggle(0);
    expect(ticks.answer.seasons, [0, 1]);
    ticks.toggle(2);
    expect(ticks.answer.seasons, [0, 1]);
    expect(ticks.note, 'request_season_limit');
  });

  test('one that cannot be asked for says why, until the highlight moves on', () {
    final ticks = newTicks(standings: {2: Standing.waiting}, ticked: const [2]);
    expect((ticks.line, ticks.isEmpty, ticks.note), (2, true, 'request_season_requested'));
    ticks.moveTo(3);
    expect(ticks.note, isNull);
  });

  test('another quality keeps what can be had in it as well', () {
    final ticks = newTicks(standings4k: {1: Standing.there})
      ..toggle(0)
      ..changeQuality();
    expect(ticks.answer.seasons, [2, 3]);
    expect(ticks.answer.is4k, isTrue);
  });
}
