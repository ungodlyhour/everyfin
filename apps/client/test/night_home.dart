import 'dart:async';

import 'package:client/components/button_tiles.dart';
import 'package:client/constants.dart';
import 'package:client/screens/downloads/here_view.dart';
import 'package:client/screens/downloads/take_along.dart';
import 'package:client/screens/home_shell.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/fake_nights.dart';
import '../../../packages/core/test/fake_pieces.dart';
import 'downloads_home.dart';
import 'harness.dart';

const _small = Quality.upTo(1500000);

/// Words that are somewhere in a text on the screen.
Matcher says(String words) => contains(contains(words));

/// Somebody with a phone, and a server that makes films smaller while nobody watches.
class NightHome {
  NightHome._(this._home, this.nights);

  final DownloadsHome _home;
  final FakeNights nights;

  static Map<String, Object?> _newFilm(String id, {Map<String, Object?> extra = const {}}) => {
    ...newTitle(id),
    'RunTimeTicks': 180000000,
    'MediaSources': [
      {
        ...newFile(id, size: 9000000),
        'Bitrate': 4000000,
        'RunTimeTicks': 180000000,
        'MediaStreams': [
          {'Type': 'Video', 'Index': 0, 'Codec': 'h264', 'Width': 1920, 'Height': 1080, 'ReferenceFrameRate': 25},
          {'Type': 'Audio', 'Index': 1, 'Codec': 'aac', 'BitRate': 8000, 'DisplayTitle': 'Sound 1'},
        ],
      },
    ],
    ...extra,
  };

  static Future<NightHome> start(
    WidgetTester tester, {
    DownloadTime? time,
    Quality? quality = _small,
    Size phone = DownloadsHome.phone,
    double textScale = 1,
  }) async {
    final home = DownloadsHome.converting(
      tester,
      films: [
        _newFilm('film', extra: {'Name': 'The Long Way Home'}),
        for (final id in ['e1', 'e2'])
          _newFilm(
            id,
            extra: {
              'Name': id,
              'Type': 'Episode',
              'SeriesId': 'series',
              'SeriesName': 'Harbour Lights',
              'SeasonId': 'season',
              'ParentIndexNumber': 1,
              'IndexNumber': id == 'e1' ? 1 : 2,
            },
          ),
      ],
    );
    home.conversions.film = FakeFilm(codec: 'avc1');
    final nights = home.addNights();
    final now = testNow(tester).toLocal();
    nights.readyAt = DateTime(now.year, now.month, now.day + 1, 4, 3).toUtc();
    await home.start(phone: phone, textScale: textScale);
    home.ctx.session.preferences
      ..downloadQuality.value = quality
      ..downloadTime.value = time;
    return NightHome._(home, nights);
  }

  Map<String, Map<String, Object?>> get items => _home.items;
  TestContext get ctx => _home.ctx;
  PersonDownloads get here => _home.here;
  FakeConversions get conversions => _home.conversions;
  FakeTitles get titles => _home.titles;

  BuildContext get around => ctx.tester.element(find.byType(HomeShell, skipOffstage: false));

  Future<void> tap(Finder what) async {
    await ctx.fingers.tap(ctx.tester.getCenter(what.hitTestable().first));
    await ctx.settle();
  }

  Future<void> take(String id, {bool isAsked = false}) async {
    unawaited(takeAlong(around, [BaseItemDto(items[id]!)], isAsked: isAsked));
    await ctx.settle();
  }

  Finder button(String label) =>
      find.byWidgetPredicate((widget) => widget is BroadButton && widget.label == label).hitTestable();

  List<String> get buttons => [
    for (final button in ctx.tester.widgetList<BroadButton>(find.byType(BroadButton).hitTestable())) button.label,
  ];

  bool isLit(String label) => ctx.tester.widget<BroadButton>(button(label)).isFocused;

  Future<void> openList() async {
    openHere(around);
    await ctx.settle();
  }

  bool get isConverting => conversions.asked.any((path) => path.contains('master.m3u8'));

  static String _read(Widget widget) => (widget as RichText).text.toPlainText().replaceAll('\u00a0', ' ');

  List<String> get texts => [
    for (final text in ctx.tester.widgetList(find.byType(RichText).hitTestable())) _read(text),
  ];

  /// It is quiet on the page until the next look at the server.
  Future<void> wait() => ctx.settle(nightInterval + const Duration(seconds: 1));

  Future<void> finish() => _home.finish();
}
