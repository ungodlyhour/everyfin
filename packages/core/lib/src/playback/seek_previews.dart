import 'package:jellyfin_api/jellyfin_api.dart';

/// One small picture on a sheet of them.
typedef SeekPreview = ({int sheet, int column, int row});

/// Small pictures of a whole video, which the server keeps by the hundred on one sheet.
class SeekPreviews {
  const SeekPreviews._({required String sourceId, required TrickplayInfoDto info}) : _sourceId = sourceId, _info = info;

  /// Null when the server has made none. Takes the sharpest that are not wider than needed.
  static SeekPreviews? of(BaseItemDto item, MediaSourceInfo source, {required int maxWidth}) {
    final sizes = switch (item.trickplay?[source.id]) {
      final Map<String, Object?> sizes => [
        for (final size in sizes.values)
          if (size is Map<String, Object?>) TrickplayInfoDto(size),
      ],
      _ => <TrickplayInfoDto>[],
    }..removeWhere((info) => !_isComplete(info));
    if (sizes.isEmpty) {
      return null;
    }

    sizes.sort((a, b) => a.width!.compareTo(b.width!));
    final best = sizes.where((info) => info.width! <= maxWidth).lastOrNull ?? sizes.first;
    return SeekPreviews._(sourceId: source.id!, info: best);
  }

  static bool _isComplete(TrickplayInfoDto info) => [
    info.width,
    info.height,
    info.tileWidth,
    info.tileHeight,
    info.thumbnailCount,
    info.interval,
  ].every((number) => (number ?? 0) > 0);

  final String _sourceId;
  final TrickplayInfoDto _info;

  int get columns => _info.tileWidth!;

  double get aspectRatio => _info.width! / _info.height!;

  int get width => _info.width!;

  int get height => _info.height!;

  /// How many pixels across half a sheet are. A picture of a sheet can be read at that size in one go.
  int get halfWidth => width * columns ~/ 2;

  int get sheetCount => (_info.thumbnailCount! / (columns * _info.tileHeight!)).ceil();

  /// How much of the video is on one sheet.
  Duration get sheetLength => Duration(milliseconds: _info.interval!) * (columns * _info.tileHeight!);

  SeekPreview at(Duration position) {
    final index = (position.inMilliseconds ~/ _info.interval!).clamp(0, _info.thumbnailCount! - 1);
    final place = index % (columns * _info.tileHeight!);
    return (sheet: index ~/ (columns * _info.tileHeight!), column: place % columns, row: place ~/ columns);
  }

  /// The same for as long as the video is, although they are looked up anew each time something is drawn.
  @override
  bool operator ==(Object other) =>
      other is SeekPreviews &&
      (other._sourceId, other.width, other._info.thumbnailCount) == (_sourceId, width, _info.thumbnailCount);

  @override
  int get hashCode => Object.hash(_sourceId, width, _info.thumbnailCount);

  Uri sheetUri(JellyfinClient client, int sheet) =>
      client.resolveWithToken('/Videos/$_sourceId/Trickplay/$width/$sheet.jpg', {'mediaSourceId': _sourceId});
}
