import 'package:cast/cast.dart';
import 'package:cast/fcast.dart' show FCastLine;
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/cast/test/hex.dart';
import '../../../packages/cast/test/pretended_device.dart';
import '../../../packages/cast/test/pretended_fcast.dart';
import '../../../packages/cast/test/pretended_everyfin_page.dart';
import '../../../packages/cast/test/pretended_jellyfin_page.dart';
import '../../../packages/core/test/pretended_google_cast.dart';
import 'harness.dart';

const den = (
  id: 'den',
  name: 'Den',
  model: 'Chromecast',
  address: '192.168.1.7',
  port: 8009,
  hasPicture: true,
  fcast: null,
  playing: '',
);
const kitchen = (
  id: 'kitchen',
  name: 'Kitchen',
  model: 'Mini',
  address: '192.168.1.8',
  port: 8009,
  hasPicture: false,
  fcast: null,
  playing: '',
);

/// Can be read, and shows nothing.
final emptyProof = hex('12130a097369676e61747572651206646576696365');

class _Ways implements Ways {
  @override
  String? findOwn({required String towards}) => '192.168.1.3';

  @override
  Future<List<String>> lookUp(String name) async => const ['192.168.1.2'];
}

/// Plays whatever it is asked for, and forgets what it hears.
class _Shelf implements PretendedJellyfin {
  const _Shelf(this._ctx);

  final CastContext _ctx;

  @override
  Future<Json> getItem(String id) async => newFilm(int.parse(id.substring(1)));

  @override
  Future<PretendedStream> open(
    String id, {
    required int from,
    required int? bitrate,
    String? source,
    int? audio,
    int? subtitle,
  }) async => (address: '/videos/$id', source: id, run: id, audio: audio, subtitle: subtitle);

  @override
  Future<void> load(PretendedStream stream, {required double from}) async =>
      _ctx.isStreamless ? throw const ServerUnreachable('gone') : null;

  @override
  Future<void> report(String what, Json state) async {}

  @override
  void close() {}
}

/// Somebody at home with Chromecasts, which play what this app sends them.
class CastContext extends TestContext {
  /// With [hasGoogle] the app has Google's code, which leads to our own page.
  CastContext(WidgetTester tester, {bool hasGoogle = false, Map<String, Object?> answers = const {}})
    : super(tester, {
        'POST /QuickConnect/Initiate': {'Code': 'code', 'Secret': 'secret'},
        'POST /QuickConnect/Authorize': true,
        'POST /Users/AuthenticateWithQuickConnect': {
          'AccessToken': 'cast-token',
          'User': {'Id': 'u1'},
        },
        'POST /Sessions/Logout': 204,
        'GET /Sessions': const <Object>[],
        ...answers,
      }) {
    castReach = (
      ways: _Ways(),
      open: _open,
      openFCast: (device) => FCastLine.open(receiver),
      google: hasGoogle ? PretendedGoogleCast({den.id: device}, page: 'ours') : null,
    );
    platform.castSearch = search;
  }

  final search = FakeCastSearch();
  final receiver = PretendedFCast();

  /// Whom the app wanted to speak with, one after the other.
  final lines = <String>[];

  /// Whether nothing more comes of a film.
  bool isStreamless = false;

  /// How the films of the next page come.
  Duration Function(int? bitrate) takes = (_) => const Duration(milliseconds: 900);

  late final device =
      PretendedDevice(
          pages: {
            jellyfinCastPage: () => PretendedJellyfinPage(
              open: ({required address, required token, required name}) => _Shelf(this),
              now: () => testNow(tester),
              takes: takes,
            ),
            'ours': () => PretendedEveryfinPage(
              now: () => testNow(tester),
              ask: (_) => isStreamless ? 'cannotPlay' : null,
              onReport: (_, {required id, required at, required isOver}) {},
              reportTime: () => Duration.zero,
            ),
          },
        )
        ..proof = emptyProof
        ..isActiveInput = true
        ..delay = const Duration(seconds: 2);

  /// What the device has on.
  String? get playing => (device.page as PretendedJellyfinPage?)?.itemId;

  PretendedJellyfinPage get page => device.page! as PretendedJellyfinPage;

  PretendedEveryfinPage get ours => device.page! as PretendedEveryfinPage;

  Future<CastLine> _open(CastNeighbour neighbour) async {
    lines.add(neighbour.id);
    return device.connect();
  }

  /// Chooses the device without a page, although it does not show that it is real.
  Future<void> cast() async {
    session.devices.asker = (_) async => true;
    final choice = session.devices.cast(den);
    await settle(const Duration(seconds: 20));
    expect((await choice).isMade, isTrue);
  }

  /// Mum has films [ids] on in the den with her own phone, on our page.
  Future<void> playElsewhere(List<String> ids) async {
    device.show('ours');
    await settle();
    ours.hear('other', mediaNamespace, {
      'type': 'LOAD',
      'currentTime': 0,
      'media': {'contentId': ids.first},
      'customData': {
        'run': 'theirs',
        'server': {'address': 'http://server', 'user': 'u2'},
        'items': ids,
        'index': 0,
        'tracks': const <String, Object?>{},
      },
    });
    await settle(const Duration(seconds: 2));
  }

  /// Time for whoever was here to be gone, and for the line to be cut, which is outside the test's clock.
  Future<void> leave() async {
    await settle(const Duration(seconds: 5));
    await settleMessages();
    await settle();
  }

  /// What plays there would play on without us.
  @override
  Future<void> finish() async {
    device.page?.end();
    await super.finish();
    await leave();
  }
}
