import 'package:jellyfin_api/jellyfin_api.dart';

/// Titles that play from this device.
abstract interface class TitlesHere {
  /// The file of a title that plays from here, and which of its versions that is. Null when there is none. There can be
  /// several: of [version], if that is given, and copies with the sound of the track with [audioIndex] go before others.
  ({MediaSourceInfo source, Uri uri})? findFile(String itemId, {String? version, int? audioIndex});

  /// Whether the server has not heard yet where somebody has got to in a title here.
  bool isUntold(String id);
}
