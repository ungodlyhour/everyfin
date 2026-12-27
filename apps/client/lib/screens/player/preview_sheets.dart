import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../dev/held.dart';
import '../../scope.dart';

typedef _Sheet = ({Uri uri, ui.Image image, int width});

/// The sheets of small pictures that a page with a video holds. One can take 23 MB, more than all the pictures of the page
/// behind it. So only the last one stays unpacked, and while a held key runs over them the next one, both at half their
/// width then. They are kept apart from those pictures, which would have to make room for them. All go with the page.
class PreviewSheets extends StatefulWidget {
  const PreviewSheets({super.key, required this.child});

  final Widget child;

  static PreviewSheetsState of(BuildContext context) => context.getInheritedWidgetOfExactType<_SheetsScope>()!.sheets;

  @override
  State<PreviewSheets> createState() => PreviewSheetsState();
}

class PreviewSheetsState extends State<PreviewSheets> {
  /// How many stay as they came from the server: this one, and one to either side. Each has about half a megabyte.
  static const _mostPacked = 3;

  /// By their addresses, the last one that was used at the end.
  final _packed = <Uri, Future<Uint8List>>{};
  final _last = ValueNotifier<_Sheet?>(null);
  _Sheet? _next;

  /// Ends with the unpacking that was asked for last.
  Future<void> _turn = Future.value();
  int _clears = 0;

  /// Tells when another one is unpacked.
  Listenable get unpacked => _last;

  /// The sheet when it is still unpacked. Whoever gets one gives it back.
  ui.Image? find(Uri uri) => switch (_last.value) {
    (uri: final here, :final image, width: _) when here == uri => image.clone(),
    _ => null,
  };

  /// The same with how wide it was to be, for the mark that has come to it. The one that was [loadNext] is the last now.
  ({ui.Image image, int width})? take(Uri uri) {
    if (_next case final next? when next.uri == uri) {
      _next = null;
      _keep(next);
    }
    return switch (_last.value) {
      (uri: final here, :final image, :final width) when here == uri => (image: image.clone(), width: width),
      _ => null,
    };
  }

  /// Unpacked at most [width] wide, or null when it [isWanted] no more by then. Whoever gets one gives it back.
  Future<ui.Image?> load(Uri uri, {required int width, required bool Function() isWanted}) =>
      _load(uri, width: width, isWanted: isWanted, keep: _keep);

  /// Has it here for the first press of somebody who may look for a place soon.
  Future<void> prepare(Uri uri, {required int width}) async =>
      (await load(uri, width: width, isWanted: () => mounted))?.dispose();

  /// Has it here unpacked beside the last one, for when the mark has run over that.
  Future<void> loadNext(Uri uri, {required int width, required bool Function() isWanted}) async {
    final image = await _load(uri, width: width, isWanted: isWanted, keep: _keepNext);
    image?.dispose();
  }

  /// For when no key is held any more.
  void dropNext() => _keepNext(null);

  Future<ui.Image?> _load(
    Uri uri, {
    required int width,
    required bool Function() isWanted,
    required void Function(_Sheet sheet) keep,
  }) async {
    final clears = _clears;
    bool isStillWanted() => isWanted() && clears == _clears;
    ui.Image? takeWide() {
      final found = take(uri);
      if (found == null || found.width >= width) {
        return found?.image;
      }

      found.image.dispose();
      return null;
    }

    if (takeWide() case final ui.Image image) {
      return image;
    }

    final bytes = await fetch(uri);
    // One after the other, or a mark that goes to and fro has several unpacked at once, and the same one more than once.
    final turn = _turn.then<ui.Image?>((_) async {
      if (!isStillWanted()) {
        return null;
      }

      final known = takeWide();
      if (known != null) {
        return known;
      }

      final image = await _unpack(bytes, width, isStillWanted);
      if (image != null) {
        keep((uri: uri, image: image, width: width));
      }
      return image?.clone();
    });
    _turn = turn.then<void>((_) {}, onError: (_) {});
    return turn;
  }

  /// For when another title is on, which has none of these.
  void clear() {
    _clears++;
    _packed.clear();
    _keep(null);
  }

  Future<ui.Image?> _unpack(Uint8List bytes, int width, bool Function() isWanted) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await PaintingBinding.instance.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (sent, height) =>
          sent > width ? ui.TargetImageSize(width: width) : ui.TargetImageSize(width: sent, height: height),
    );
    if (!isWanted()) {
      codec.dispose();
      return null;
    }

    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    if (!isWanted()) {
      image.dispose();
      return null;
    }

    return image;
  }

  /// Has it here for when it is wanted, but not unpacked.
  Future<Uint8List> fetch(Uri uri) {
    final packed = _packed.remove(uri) ?? _ask(uri);
    _packed[uri] = packed;
    if (_packed.length > _mostPacked) {
      _packed.remove(_packed.keys.first);
    }
    return packed;
  }

  Future<Uint8List> _ask(Uri uri) {
    final packed = ServicesScope.of(
      context,
    ).pictures.load(uri, serverId: SessionScope.of(context).account.serverId, isKept: false);
    // Else a failure would be kept as if it were the sheet.
    packed.then<void>((_) {}, onError: (_) => _packed.removeWhere((_, other) => other == packed));
    return packed;
  }

  void _keep(_Sheet? sheet) {
    _keepNext(null);
    _last.value?.image.dispose();
    _last.value = sheet;
    _count();
  }

  void _keepNext(_Sheet? sheet) {
    _next?.image.dispose();
    _next = sheet;
    _count();
  }

  void _count() => heldForVideo['previews'] = _sizeOf(_last.value) + _sizeOf(_next);

  static int _sizeOf(_Sheet? sheet) => sheet == null ? 0 : sheet.image.width * sheet.image.height * 4;

  @override
  void dispose() {
    _keep(null);
    _last.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SheetsScope(sheets: this, child: widget.child);
}

class _SheetsScope extends InheritedWidget {
  const _SheetsScope({required this.sheets, required super.child});

  final PreviewSheetsState sheets;

  @override
  bool updateShouldNotify(_SheetsScope old) => false;
}
