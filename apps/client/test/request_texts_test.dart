import 'package:client/i18n.dart';
import 'package:client/screens/requests/request_texts.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'outside.dart';

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.localeTestValue = const Locale('en', 'GB');
    return loadStrings();
  });

  group('describeStanding', () {
    final film = newOutsideFilm();
    final series = newOutsideSeries();
    final later = newOutsideFilm(release: DateTime.utc(2027, 3, 5));
    final soon = DateTime(today.year, today.month, today.day, 21, 37);
    OutsideTitle standingAt(Standing standing, {BaseItemDto? item, Download? download, TitleRequest? request}) =>
        OutsideTitle(
          item: item ?? film,
          normal: Report(standing: standing, download: download, requests: [?request]),
        );

    for (final (name, title, sentence) in [
      (
        'in the library by now',
        OutsideTitle(
          item: film,
          normal: const Report(standing: Standing.loading),
          inLibrary: const BaseItemDto({}),
        ),
        "It's in your library now.",
      ),
      (
        'kept from this person',
        OutsideTitle(
          item: film,
          normal: const Report(standing: Standing.there, serverId: 'm1'),
          canBeKept: true,
        ),
        "It's on your server, but not shared with you.",
      ),
      (
        'gone from the server',
        OutsideTitle(
          item: film,
          normal: const Report(standing: Standing.there, serverId: 'm1'),
        ),
        "It was on your server, but isn't there any more.",
      ),
      (
        'arrived a moment ago',
        standingAt(Standing.there),
        "It has arrived. It'll be in your library in a few minutes.",
      ),
      ('blocked', standingAt(Standing.blocked), "This can't be requested on your server."),
      ('loading, and nobody knows how far', standingAt(Standing.loading), 'On its way.'),
      (
        'loading',
        standingAt(Standing.loading, download: newDownload(arrivals: [soon])),
        'On its way: 40%. It should be here about 21:45.',
      ),
      (
        'asked for by this person',
        standingAt(Standing.waiting, request: newRequest()),
        "Requested yesterday. It's waiting for approval.",
      ),
      (
        'asked for by someone else',
        standingAt(Standing.waiting, request: newRequest(askerId: 2)),
        "Someone else has already requested this. It's waiting for approval.",
      ),
      (
        'not passed on',
        standingAt(Standing.failed),
        "Approved, but it couldn't be passed on. Whoever runs your server can try again.",
      ),
      ('approved', standingAt(Standing.approved), 'Approved. Whoever runs your server takes care of it.'),
      for (final (name, outlook, sentence) in [
        ('not out yet', Outlook(cinemaDay: DateTime(2027, 3, 5)), 'It comes out on 5 March.'),
        (
          'not to be watched at home yet',
          Outlook(cinemaDay: DateTime(2026, 12, 4), homeDay: DateTime(2026, 12, 23)),
          'It comes out for watching at home tomorrow.',
        ),
        (
          'in cinemas',
          Outlook(cinemaDay: DateTime(2026, 12, 4)),
          "It's in cinemas, and nobody knows yet when it comes out for watching at home.",
        ),
      ])
        (
          'approved, and $name',
          OutsideTitle(
            item: film,
            outlook: outlook,
            normal: const Report(standing: Standing.approved),
          ),
          'Approved. $sentence',
        ),
      (
        'approved since yesterday',
        standingAt(Standing.approved, request: newRequest(status: RequestStatus.approved)),
        "Approved yesterday. It hasn't turned up anywhere yet.",
      ),
      (
        'a series of which the next episode comes out soon',
        OutsideTitle(
          item: series,
          outlook: Outlook(episodes: [(season: 1, day: DateTime(2026, 12, 25))]),
          normal: const Report(standing: Standing.approved),
        ),
        'Approved. The next episode comes out on 25 December.',
      ),
      (
        'declined',
        standingAt(Standing.declined, request: newRequest(status: RequestStatus.declined)),
        'Declined yesterday.',
      ),
      ('free', OutsideTitle(item: film), 'Not in your library.'),
      ('free, and not out yet', OutsideTitle(item: later), 'Not in your library. Comes out on 5 March 2027.'),
      (
        'asked for in 4K only',
        OutsideTitle(
          item: film,
          in4k: const Report(standing: Standing.approved),
        ),
        'Not in your library. The 4K version is requested.',
      ),
      (
        'loading in 4K',
        OutsideTitle(
          item: film,
          in4k: Report(
            standing: Standing.loading,
            download: newDownload(arrivals: [soon]),
          ),
        ),
        'Not in your library. In 4K · On its way: 40%. It should be here about 21:45.',
      ),
      (
        'asked for in 4K as well',
        OutsideTitle(
          item: film,
          normal: Report(standing: Standing.waiting, requests: [newRequest()]),
          in4k: const Report(standing: Standing.waiting),
        ),
        "Requested yesterday. It's waiting for approval. The 4K version is requested.",
      ),
    ]) {
      test('for a title that is $name', () {
        expect(describeStanding(title, me: me, allowance: const Allowance(), canAsk: true, today: today), sentence);
      });
    }

    const waits = Standing.waiting;
    const loads = Standing.loading;
    const approved = Standing.approved;
    TitleRequest asked(List<int> seasons, {int by = 1, RequestStatus status = RequestStatus.waiting}) =>
        newRequest(seasons: seasons, askerId: by, status: status);
    final stands = newDownload(episodes: 3, season: 3, arrivals: [soon]);
    for (final (name, person, seasons, requests, sentence) in [
      (
        "one's own that wait",
        me,
        {1: waits, 2: waits},
        [
          asked([2, 1]),
        ],
        'Seasons 1–2 requested yesterday. Waiting for approval.',
      ),
      (
        'somebody else asked for',
        me,
        {1: waits},
        [
          asked([1], by: 2),
        ],
        'Someone else has already requested Season 1. Waiting for approval.',
      ),
      (
        'somebody asked for, to whoever decides',
        decider,
        {1: waits, 3: waits},
        [
          asked([3], by: 2),
          asked([1], by: 3),
        ],
        'Season 3 requested by Ann, yesterday.',
      ),
      (
        "one's own that wait before those that load for somebody else",
        me,
        {1: waits, 2: waits, 3: loads},
        [
          asked([3], by: 2, status: RequestStatus.approved),
          asked([1, 2]),
        ],
        'Seasons 1–2 requested yesterday. Waiting for approval. On its way: 3 episodes of Season 3, 40%. '
            'They should be here about 21:45.',
      ),
      (
        "one's own that is approved before those that wait for somebody else",
        me,
        {1: waits, 2: approved},
        [
          asked([1], by: 2),
          asked([2], status: RequestStatus.approved),
        ],
        "Season 2 was approved yesterday. It hasn't turned up anywhere yet. "
            'Someone else has already requested Season 1. Waiting for approval.',
      ),
      (
        'that load and one that waits, all for somebody else',
        me,
        {1: loads, 2: loads, 3: loads, 5: waits},
        [
          asked([5], by: 2),
          asked([1, 2, 3], by: 2, status: RequestStatus.approved),
        ],
        'On its way: 3 episodes of Seasons 1–3, 40%. They should be here about 21:45. '
            'Someone else has already requested Season 5. Waiting for approval.',
      ),
      (
        'that are approved',
        me,
        {1: approved, 2: approved, 3: Standing.there},
        [
          asked([1, 2], by: 2, status: RequestStatus.approved),
        ],
        "Seasons 1–2 were approved yesterday. They haven't turned up anywhere yet.",
      ),
      (
        'that were not passed on',
        me,
        {4: Standing.failed},
        [
          asked([4], status: RequestStatus.failed),
        ],
        "Season 4 is approved, but couldn't be passed on. Whoever runs your server can try again.",
      ),
      (
        'that nobody asked for here',
        me,
        {1: approved},
        <TitleRequest>[],
        'Season 1 is approved. Whoever runs your server takes care of it.',
      ),
    ]) {
      test('for seasons $name', () {
        final standing = [loads, waits, approved, Standing.failed].firstWhere(seasons.containsValue);
        final title = OutsideTitle(
          item: series,
          normal: Report(
            standing: standing,
            seasons: seasons,
            requests: requests,
            download: standing == loads ? stands : null,
          ),
        );

        expect(describeStanding(title, me: person, allowance: const Allowance(), canAsk: true, today: today), sentence);
      });
    }

    test('says when the next episode of approved seasons comes out, and nothing of others', () {
      String describe(List<int> seasons) => describeStanding(
        OutsideTitle(
          item: series,
          outlook: Outlook(episodes: [(season: 3, day: DateTime(2027, 1, 4)), (season: 4, day: DateTime(2027, 9))]),
          normal: Report(standing: approved, seasons: {for (final number in seasons) number: approved}),
        ),
        me: me,
        allowance: const Allowance(),
        canAsk: true,
        today: today,
      );

      expect(describe([3]), 'Season 3 is approved. The next episode comes out on 4 January.');
      expect(describe([3, 4]), 'Seasons 3–4 are approved. The next episode comes out on 4 January.');
      expect(describe([1]), 'Season 1 is approved. Whoever runs your server takes care of it.');
    });

    test('names the seasons that load also when nobody knows how far they are', () {
      final title = OutsideTitle(
        item: const BaseItemDto({'Type': 'Series'}),
        normal: const Report(standing: loads, seasons: {3: loads}),
      );

      expect(
        describeStanding(title, me: me, allowance: const Allowance(), canAsk: true, today: today),
        'On its way: Season 3.',
      );
    });

    for (final (name, title, sentence) in [
      ('who asked', standingAt(Standing.waiting, request: newRequest(askerId: 2)), 'Requested by Ann, yesterday.'),
      (
        'about their own request',
        standingAt(Standing.waiting, request: newRequest()),
        "Requested yesterday. It's waiting for approval.",
      ),
      ('no more than what happened to it', standingAt(Standing.failed), "Approved, but it couldn't be passed on."),
    ]) {
      test('tells whoever decides $name', () {
        expect(
          describeStanding(title, me: decider, allowance: const Allowance(), canAsk: true, today: today),
          sentence,
        );
      });
    }

    test('knows a download that has ended from one that was never found', () {
      String describe({required bool wasLoading}) => describeStanding(
        standingAt(Standing.approved),
        me: me,
        allowance: const Allowance(),
        canAsk: true,
        today: today,
        wasLoading: wasLoading,
      );

      expect(
        describe(wasLoading: true),
        "The download has ended. If all went well, it'll be in your library in a few minutes.",
      );
      expect(describe(wasLoading: false), 'Approved. Whoever runs your server takes care of it.');
    });

    for (final (name, allowance, item, canAsk, sentence) in [
      (
        'has some left',
        const Allowance(limit: 5, used: 2),
        film,
        true,
        'Not in your library. 3 of 5 film requests left.',
      ),
      (
        'has seasons left',
        const Allowance(limit: 10, used: 3),
        series,
        true,
        'Not in your library. 7 of 10 season requests left.',
      ),
      (
        'has to wait',
        Allowance(limit: 1, used: 1, days: 30, nextOn: today.add(const Duration(days: 1))),
        film,
        true,
        "You've used your 1 film request. The next one is possible tomorrow.",
      ),
      ('gets no more', const Allowance(limit: 3, used: 4), series, true, "You've used your 3 season requests."),
      ('may not ask at all', const Allowance(limit: 5, used: 5), film, false, 'Not in your library.'),
    ]) {
      test('for someone who $name', () {
        expect(
          describeStanding(
            OutsideTitle(item: item),
            me: me,
            allowance: allowance,
            canAsk: canAsk,
            today: today,
          ),
          sentence,
        );
      });
    }
  });

  test('describeStanding says why what was declined cannot be asked for again', () {
    String describe({required bool canAsk}) => describeStanding(
      OutsideTitle(
        item: newOutsideFilm(),
        normal: Report(
          standing: Standing.declined,
          requests: [newRequest(status: RequestStatus.declined)],
        ),
      ),
      me: me,
      allowance: Allowance(limit: 2, used: 2, days: 7, nextOn: today.add(const Duration(days: 1))),
      canAsk: canAsk,
      today: today,
    );

    expect(
      describe(canAsk: true),
      "Declined yesterday. You've used your 2 film requests. The next one is possible tomorrow.",
    );
    expect(describe(canAsk: false), 'Declined yesterday.');
  });

  test('describeWish says who would like what', () {
    expect(describeWish(newRequest(askerId: 2), today: today), 'Ann would like this. Requested yesterday.');
    expect(
      describeWish(newRequest(askerId: 2, seasons: [3, 1]), today: today),
      'Ann would like Seasons 1, 3. Requested yesterday.',
    );
  });

  for (final (days, text) in [
    (-200, 'on 5 June 2026'),
    (-2, 'on 20 December'),
    (-1, 'yesterday'),
    (0, 'today'),
    (1, 'tomorrow'),
    (20, 'on 11 January'),
    (200, 'on 10 July 2027'),
  ]) {
    test('describeWhen says "$text"', () {
      expect(describeWhen(today.add(Duration(days: days)).toUtc(), today: today), text);
    });
  }

  for (final (seasons, text) in [
    ([4], 'Season 4'),
    ([2, 1], 'Seasons 1–2'),
    ([1, 2, 3, 5, 8, 9], 'Seasons 1–3, 5, 8–9'),
    ([0], 'Specials'),
    ([0, 1, 3], 'Seasons 1, 3, Specials'),
  ]) {
    test('describeSeasons puts $seasons as "$text"', () => expect(describeSeasons(seasons), text));
  }
}
