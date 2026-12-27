import 'dart:async';

import 'package:client/components/file_badges.dart';
import 'package:client/components/room.dart';
import 'package:client/components/room_text.dart';
import 'package:client/file_words.dart';
import 'package:client/screens/details/details_heading.dart';
import 'package:client/screens/details/story.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/open_item.dart';
import 'package:client/theme.dart';
import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'downloads_home.dart';
import 'harness.dart';
import 'music_server.dart';
import 'test_mouse.dart';

const _phone = Size(390, 844);
const _tablet = Size(820, 1180);

/// Of those that are short enough to be written large.
const _threeLines = 'WOMMWOMMWOMMWO MWOMMWOMMWOMMW WOMMWOMMWOMMWO';

const _all = [
  FileBadge(BadgeKind.size, '4K'),
  FileBadge(BadgeKind.codec, 'HEVC'),
  FileBadge(BadgeKind.colours, 'HDR10+', isSpecial: true),
  FileBadge(BadgeKind.sound, 'Dolby Atmos 7.1', isSpecial: true),
  FileBadge(BadgeKind.subtitles, '43 subtitles'),
  FileBadge(BadgeKind.file, 'MKV · 25.9 Mbps'),
  FileBadge(BadgeKind.threeD, '3D'),
];

Map<String, Object?> _newSource(String id, {required String codec, required int width}) => {
  'Id': id,
  'Name': codec,
  'Container': 'mkv',
  'Bitrate': 8200000,
  'SupportsDirectPlay': true,
  'DefaultAudioStreamIndex': 1,
  'MediaStreams': [
    {'Type': 'Video', 'Index': 0, 'Codec': codec, 'Width': width, 'Height': 1080, 'VideoRangeType': 'HDR10'},
    {
      'Type': 'Audio',
      'Index': 1,
      'Codec': 'ac3',
      'Language': 'eng',
      'LocalizedLanguage': 'English',
      'ChannelLayout': '5.1',
      'Channels': 6,
    },
    {
      'Type': 'Audio',
      'Index': 2,
      'Codec': 'aac',
      'Language': 'fre',
      'LocalizedLanguage': 'French',
      'ChannelLayout': 'stereo',
      'Channels': 2,
    },
  ],
};

final _film = newFilm(
  1,
  extra: {
    'MediaSources': [_newSource('m1', codec: 'hevc', width: 3840)],
    'MediaStreams': _newSource('m1', codec: 'hevc', width: 3840)['MediaStreams'],
  },
);

/// What is to be seen, from left to right and from top to bottom.
List<List<String>> _rowsOf(WidgetTester tester) {
  final texts = find.descendant(of: find.byType(FileBadges), matching: find.byType(Text));
  final places = {
    for (final element in texts.evaluate())
      (element.widget as Text).data!: tester.getRect(find.byWidget(element.widget)),
  };
  final tops = {for (final place in places.values) place.top}.toList()..sort();
  return [
    for (final top in tops)
      [
        for (final MapEntry(:key, :value) in places.entries)
          if (value.top == top) key,
      ]..sort((a, b) => places[a]!.left.compareTo(places[b]!.left)),
  ];
}

Future<TestContext> _open(
  WidgetTester tester,
  Map<String, Object?> item, {
  Size? phone,
  Size? window,
  Object? answer,
}) async {
  final ctx = TestContext(tester, {'GET /Items/${item['Id']}': answer ?? item});
  await ctx.start(phone: phone, window: window);
  openItem(tester.element(find.byType(HomeShell, skipOffstage: false)), BaseItemDto(item));
  await ctx.settle();
  return ctx;
}

Finder _inHeading(String text) => find.descendant(of: find.byType(DetailsHeading), matching: find.textContaining(text));

void main() {
  setUpAll(TestContext.loadRealText);

  group('in a row', () {
    Future<void> pump(
      WidgetTester tester, {
      List<FileBadge> badges = _all,
      double width = 700,
      int rows = 1,
      TextDirection direction = TextDirection.ltr,
      TextScaler scaler = TextScaler.noScaling,
    }) => tester.pumpWidget(
      Directionality(
        textDirection: direction,
        child: MediaQuery(
          data: MediaQueryData(textScaler: scaler),
          child: TypefaceScope(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: SizedBox(
                width: width,
                child: FileBadges(badges, rows: rows),
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets('are all of them where there is room', (tester) async {
      await pump(tester);

      expect(_rowsOf(tester), [
        [for (final badge in _all) badge.text],
      ]);
    });

    for (final (width, rows, expected) in [
      (
        460.0,
        1,
        [
          ['4K', 'HEVC', 'HDR10+', 'Dolby Atmos 7.1', '43 subtitles', '3D'],
        ],
      ),
      (
        355.0,
        1,
        [
          ['4K', 'HEVC', 'HDR10+', 'Dolby Atmos 7.1', '3D'],
        ],
      ),
      (
        270.0,
        1,
        [
          ['4K', 'HDR10+', 'Dolby Atmos 7.1'],
        ],
      ),
      (
        130.0,
        1,
        [
          ['4K', 'HDR10+'],
        ],
      ),
      (20.0, 1, <List<String>>[]),
      (
        420.0,
        2,
        [
          ['4K', 'HEVC', 'HDR10+'],
          ['Dolby Atmos 7.1', '43 subtitles', 'MKV · 25.9 Mbps', '3D'],
        ],
      ),
      (
        358.0,
        2,
        [
          ['4K', 'HEVC', 'HDR10+', 'Dolby Atmos 7.1'],
          ['43 subtitles', 'MKV · 25.9 Mbps', '3D'],
        ],
      ),
      (
        240.0,
        2,
        [
          ['4K', 'HEVC', 'HDR10+'],
          ['Dolby Atmos 7.1', '3D'],
        ],
      ),
    ]) {
      testWidgets('lose what matters least first, with $width in $rows', (tester) async {
        await pump(tester, width: width, rows: rows);

        expect(_rowsOf(tester), expected);
        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          expect(tester.getRect(find.byWidget(text)).right, lessThanOrEqualTo(width));
        }
      });
    }

    testWidgets('fit with large texts as well', (tester) async {
      await pump(tester, scaler: RoomText.scaler(const Room(step: RoomStep.narrow), growth: 2), width: 358);

      expect(_rowsOf(tester), [
        ['4K', 'HDR10+'],
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('begin at the right where people read from there, and stay readable', (tester) async {
      await pump(tester, direction: TextDirection.rtl);

      expect(_rowsOf(tester).single, [for (final badge in _all.reversed) badge.text]);
      expect(tester.widget<Text>(find.text('HDR10+')).textDirection, TextDirection.ltr);
      expect(tester.widget<Text>(find.text('43 subtitles')).textDirection, isNull);
    });

    testWidgets('are as high before anything is known', (tester) async {
      for (final rows in [1, 2]) {
        await pump(tester, badges: const [], rows: rows);
        final before = tester.getSize(find.byType(FileBadges)).height;
        await pump(tester, rows: rows);

        expect(tester.getSize(find.byType(FileBadges)).height, before);
      }
    });

    testWidgets('are one sentence for a screen reader, with what does not fit', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, width: 130);

      expect(
        find.bySemanticsLabel('The file: 4K, HEVC, HDR10+, Dolby Atmos 7.1, 43 subtitles, MKV, 25.9 Mbps, 3D'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('4K'), findsNothing);
      semantics.dispose();
    });

    for (final badge in [_all[0], _all[2], _all[3]]) {
      testWidgets('${badge.text} can be read on any picture', (tester) async {
        await pump(tester, badges: [badge]);

        final words = tester.widget<Text>(find.text(badge.text)).style!.color!;
        final box = tester.widget<Container>(
          find.ancestor(of: find.text(badge.text), matching: find.byType(Container)),
        );
        final ground = (box.decoration! as BoxDecoration).color!;
        expect(ground.a, 1);
        expect((words.computeLuminance() + 0.05) / (ground.computeLuminance() + 0.05), greaterThan(4.5));
      });
    }
  });

  group('on the page of a title', () {
    testWidgets('say what the file is, once', (tester) async {
      final ctx = await _open(tester, _film);

      expect(_rowsOf(tester), [
        ['4K', 'HEVC', 'HDR10', 'Dolby Digital 5.1', 'MKV · 8.2 Mbps'],
      ]);
      expect(_inHeading('4K'), findsOneWidget);
      expect(_inHeading('HDR10'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('are said with the heading, and copied with spaces between them', (tester) async {
      final semantics = tester.ensureSemantics();
      final ctx = await _open(tester, _film, window: const Size(1280, 800));
      final mouse = TestMouse(ctx);

      expect(
        tester.getSemantics(_inHeading('Film 1')).label,
        contains('The file: 4K, HEVC, HDR10, Dolby Digital 5.1, MKV, 8.2 Mbps'),
      );
      await mouse.pointAt(_inHeading('Film 1'));
      await mouse.press(button: kSecondaryButton);
      await mouse.click(find.text('Select all'));

      expect(ctx.services.hands!.marked.value?.text, contains('\n4K HEVC HDR10 Dolby Digital 5.1 MKV · 8.2 Mbps'));
      semantics.dispose();
      await ctx.finish();
    });

    testWidgets('are never on the way of the remote', (tester) async {
      final ctx = await _open(tester, {..._film, 'Overview': 'It rains.'});

      expect(ctx.isHighlighted('Play'), isTrue);
      await ctx.press([up]);
      expect(ctx.isHighlighted('Play'), isFalse);
      await ctx.press([down]);

      expect(ctx.isHighlighted('Play'), isTrue);
      await ctx.finish();
    });

    testWidgets('follow the sound that is chosen', (tester) async {
      final ctx = await _open(tester, _film);
      final asked = ctx.server.to('/Items/m1').length;

      await ctx.press([down, select, down, select]);

      expect(find.text('Audio: French, stereo'), findsOneWidget);
      expect(_rowsOf(tester).single, contains('AAC Stereo'));
      expect(_rowsOf(tester).single, isNot(contains('Dolby Digital 5.1')));
      expect(ctx.server.to('/Items/m1').length, asked);
      await ctx.finish();
    });

    testWidgets('say nothing of the sound when nobody knows which of two would play', (tester) async {
      final source = {..._newSource('m1', codec: 'hevc', width: 3840), 'DefaultAudioStreamIndex': null};
      final ctx = await _open(tester, {
        ..._film,
        'MediaSources': [source],
      });

      expect(_rowsOf(tester).single, ['4K', 'HEVC', 'HDR10', 'MKV · 8.2 Mbps']);
      await ctx.finish();
    });

    for (final (name, facts) in [
      ('a film', const <String, Object?>{}),
      ('an episode', const {'Type': 'Episode', 'SeriesName': _threeLines}),
    ]) {
      testWidgets('leave the story what is left below a name of three lines, for $name', (tester) async {
        final ctx = await _open(tester, phone: const Size(1024, 768), {
          ..._film,
          'Name': _threeLines,
          'Taglines': ['Nobody goes home.'],
          'Overview': 'It rains. ' * 60,
          ...facts,
        });

        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.text(_threeLines).first).height, greaterThan(3 * 46));
        final story = find.byType(Story);
        final lines = tester.widget<Story>(story).lineCount;
        expect(lines, lessThan(3));
        expect(tester.getSize(story).height, closeTo(Story.heightFor(tester.element(story), lines), 1));
        expect(_rowsOf(tester), hasLength(1));
        await ctx.finish();
      });
    }

    testWidgets('follow the version that is chosen', (tester) async {
      final sources = [_newSource('m1', codec: 'hevc', width: 3840), _newSource('small', codec: 'h264', width: 1920)];
      final film = {..._film, 'MediaSources': sources};
      final ctx = TestContext(tester, {
        'GET /Items/m1': film,
        'GET /Items/small': {...film, 'Id': 'small', 'Video3DFormat': 'HalfSideBySide'},
      });
      await ctx.start();
      openItem(tester.element(find.byType(HomeShell)), BaseItemDto(film));
      await ctx.settle();

      await ctx.press([down, select, down, select]);

      expect(find.text('Version: h264'), findsOneWidget);
      expect(_rowsOf(tester), [
        ['1080p', 'H.264', 'HDR10', 'Dolby Digital 5.1', 'MKV · 8.2 Mbps', '3D'],
      ]);
      await ctx.finish();
    });

    testWidgets('leave the line of facts as it was, for whoever turns them off', (tester) async {
      final ctx = await _open(tester, _film);

      ctx.session.preferences.hasFileBadges.value = false;
      await ctx.settle();

      expect(find.byType(FileBadges), findsNothing);
      expect(_inHeading('4K     HDR10     Ends at'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('cost the server no question', (tester) async {
      final asked = <List<String>>[];
      for (final isOn in [true, false]) {
        final ctx = TestContext(tester, {'GET /Items/m1': _film});
        PersonPreferences(ctx.platform.store, 's1/u1').hasFileBadges.value = isOn;
        await ctx.start();
        openItem(tester.element(find.byType(HomeShell)), BaseItemDto(_film));
        await ctx.settle();
        expect(find.byType(FileBadges), isOn ? findsOneWidget : findsNothing);
        asked.add([for (final request in ctx.server.requests) request.uri.path]..sort());
        await ctx.finish();
      }

      expect(asked.first, asked.last);
    });

    for (final (name, item) in [
      ('a series', {'Id': 'x', 'Name': 'Harbour', 'Type': 'Series'}),
      ('a collection', {'Id': 'x', 'Name': 'Harbour', 'Type': 'BoxSet'}),
      ('a book', {'Id': 'x', 'Name': 'Harbour', 'Type': 'Book', 'MediaSources': _film['MediaSources']}),
      ('an episode that is not there', {..._film, 'Type': 'Episode', 'LocationType': 'Virtual'}),
    ]) {
      testWidgets('are not there for $name', (tester) async {
        final ctx = await _open(tester, item);

        expect(find.byType(DetailsHeading), findsOneWidget);
        expect(find.byType(FileBadges), findsNothing);
        await ctx.finish();
      });
    }

    for (final (name, phone) in [('a TV', null), ('a phone', _phone), ('a tablet', _tablet)]) {
      testWidgets('have their place from the start on $name', (tester) async {
        final card = {
          for (final key in ['Id', 'Name', 'Type', 'ProductionYear', 'RunTimeTicks']) key: _film[key],
        };
        final rest = Completer<Object?>();
        final ctx = await _open(tester, card, phone: phone, answer: rest);
        ({double name, double badges, double height, double end}) measure() => (
          name: tester.getTopLeft(_inHeading('Film 1')).dy,
          badges: tester.getTopLeft(find.byType(FileBadges)).dy,
          height: tester.getSize(find.byType(FileBadges)).height,
          end: tester.getBottomLeft(find.byType(DetailsHeading)).dy,
        );
        final before = measure();
        expect(_rowsOf(tester), isEmpty);

        rest.complete({..._film, 'Overview': ''});
        await ctx.settle();

        expect(_rowsOf(tester), hasLength(phone == _phone ? 2 : 1));
        final after = measure();
        expect((after.name, after.badges, after.height), (before.name, before.badges, before.height));
        await ctx.finish();
      });
    }

    testWidgets('leave no gap on a phone when the server says nothing after all', (tester) async {
      final ctx = await _open(tester, phone: _phone, {
        'Id': 'x',
        'Name': 'Harbour',
        'Type': 'Recording',
        'Status': 'Completed',
      });

      expect(find.byType(DetailsScreen), findsOneWidget);
      expect(find.byType(FileBadges), findsNothing);
      await ctx.finish();
    });

    testWidgets('take one row for an audiobook on a phone', (tester) async {
      final ctx = await _open(tester, phone: _phone, {
        'Id': 'x',
        'Name': 'Harbour',
        'Type': 'AudioBook',
        'MediaType': 'Audio',
        'MediaSources': [
          {
            'Id': 'x',
            'Container': 'm4b',
            'MediaStreams': [
              {'Type': 'Audio', 'Index': 0, 'Codec': 'aac', 'Channels': 1, 'SampleRate': 44100, 'BitRate': 64000},
            ],
          },
        ],
      });

      expect(_rowsOf(tester), [
        ['AAC', '44.1 kHz', '64 kbps'],
      ]);
      expect(tester.widget<FileBadges>(find.byType(FileBadges)).rows, 1);
      await ctx.finish();
    });
  });

  group('on the page of an album', () {
    Future<TestContext> openAlbum(WidgetTester tester, {required List<String> codecs, Size? phone}) async {
      final songs = [
        for (final (index, codec) in codecs.indexed)
          newSong(
            index + 1,
            extra: {
              'MediaStreams': [
                {'Type': 'EmbeddedImage', 'Index': 0, 'Codec': 'mjpeg'},
                {
                  'Type': 'Audio',
                  'Index': 1,
                  'Codec': codec,
                  'BitDepth': 24,
                  'SampleRate': 96000,
                  'BitRate': 900000 + index * 200000,
                },
              ],
            },
          ),
      ];
      final ctx = TestContext(tester, {...MusicServer().all(), 'GET /Items': newPage(songs)});
      await ctx.start(phone: phone);
      openItem(tester.element(find.byType(HomeShell, skipOffstage: false)), BaseItemDto(newAlbum(1)));
      await ctx.settle();
      return ctx;
    }

    for (final phone in [null, _phone, _tablet]) {
      testWidgets('say what its songs have in common on ${phone ?? 'a TV'}', (tester) async {
        final ctx = await openAlbum(tester, codecs: ['flac', 'flac'], phone: phone);

        expect(_rowsOf(tester), [
          ['FLAC', '24-bit / 96 kHz'],
        ]);
        ctx.session.preferences.hasFileBadges.value = false;
        await ctx.settle();
        expect(find.byType(FileBadges), findsNothing);
        await ctx.finish();
      });
    }

    testWidgets('leave room for what is here of it, below a name that takes two lines', (tester) async {
      final home = DownloadsHome(tester);
      home.items['album']!['Name'] = 'Small Rooms with Very Long Names for Quiet Evenings';
      for (final number in [1, 2]) {
        home.items['song$number']!['MediaStreams'] = [
          {'Type': 'Audio', 'Index': 0, 'Codec': 'flac', 'BitDepth': 24, 'SampleRate': 96000},
        ];
      }
      home.have(['album']);
      await home.ctx.start();
      // What is here is read once the first page is there.
      await home.ctx.settle(const Duration(seconds: 2));

      openItem(tester.element(find.byType(HomeShell)), BaseItemDto(home.items['album']!));
      await home.ctx.settle();

      expect(find.textContaining('On this'), findsOneWidget);
      expect(_rowsOf(tester).single, contains('24-bit / 96 kHz'));
      expect(tester.takeException(), isNull);
      await home.finish();
    });

    testWidgets('are not there without songs', (tester) async {
      final ctx = await openAlbum(tester, codecs: const []);

      expect(find.byType(FileBadges), findsNothing);
      await ctx.finish();
    });
  });
}
