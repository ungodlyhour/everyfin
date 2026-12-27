import 'package:jellyfin_api/jellyfin_api.dart';

import '../ports.dart';

/// Somewhere else that what plays here can go to.
sealed class OtherDevice {
  const OtherDevice();

  String get id;
  String get name;

  /// Where its screen is, in numbers, as somebody at home sees it. Null when that is not known, or when it has none.
  String? get screen;
}

/// An app that is signed in to the server.
class OtherApp extends OtherDevice {
  const OtherApp(this.session);

  /// How a server may write an address of the older kind.
  static const _asNewer = '::ffff:';

  final SessionInfoDto session;

  @override
  String get id => session.id!;

  @override
  String get name => session.deviceName ?? '';

  @override
  String? get screen => session.remoteEndPoint?.replaceFirst(_asNewer, '');
}

/// A Chromecast or a speaker at home.
class OtherCast extends OtherDevice {
  const OtherCast(this.device);

  final CastNeighbour device;

  @override
  String get id => device.id;

  @override
  String get name => device.name;

  @override
  String? get screen => device.hasPicture ? device.address : null;
}

/// All that somebody can choose from, put together while they look at it. Newcomers go to the end, so that nothing moves
/// under a finger.
class DeviceList {
  List<OtherDevice> _shown = const [];

  /// Those that are there by now, in the order to show them. A TV on which an app of [userId] is open is there once, as that
  /// app: it can do more. With the app of somebody else it is there twice, because what goes to that counts as theirs.
  List<OtherDevice> update({
    required String userId,
    required List<SessionInfoDto> apps,
    required List<CastNeighbour> casts,
  }) {
    final open = [for (final session in apps) OtherApp(session)];
    final own = {
      for (final app in open)
        if (app.session.userId == userId) ?app.screen,
    };
    final left = [
      ...open,
      for (final device in casts.map(OtherCast.new))
        if (!own.contains(device.screen)) device,
    ];
    final known = {for (final shown in _shown) shown.id};
    final kept = <OtherDevice>[];
    for (final shown in _shown) {
      final index = _findPlace(shown, left, known: known);
      if (index >= 0) {
        kept.add(left.removeAt(index));
      }
    }
    return _shown = [...kept, ...left];
  }

  /// Where [shown] is in [there], or what has come in its place on the same TV. Whatever is [known] has a place already.
  static int _findPlace(OtherDevice shown, List<OtherDevice> there, {required Set<String> known}) {
    final index = there.indexWhere((other) => other.id == shown.id);
    return index >= 0
        ? index
        : there.indexWhere(
            (other) =>
                other.runtimeType != shown.runtimeType &&
                other.screen != null &&
                other.screen == shown.screen &&
                !known.contains(other.id),
          );
  }
}
