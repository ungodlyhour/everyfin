import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../realtime/server_events.dart';
import 'library.dart';
import 'library_change.dart';

/// Tells the library what happens on the server: something was added, or watched on another device.
class LibraryNews {
  LibraryNews({
    required ServerEvents events,
    required Library library,
    required bool Function() isBusy,
    required bool Function(ServerEvent event) isOwnEcho,
    required void Function() onContent,
  }) : _events = events,
       _library = library,
       _isBusy = isBusy,
       _isOwnEcho = isOwnEcho,
       _onContent = onContent;

  final ServerEvents _events;
  final Library _library;

  /// Whether nobody sees what shows it. It waits for as long, until [tell] or [tellSoon].
  final bool Function() _isBusy;
  final bool Function(ServerEvent event) _isOwnEcho;
  final void Function() _onContent;
  List<void Function()> _stops = const [];
  Timer? _quiet;

  /// What happened and is not on screen yet.
  LibraryChange? _pending;

  void start() =>
      _stops = [_events.gaps.listen((_) => tell(const LibraryChange.anything())), _events.all.listen(_onEvent).cancel];

  void stop() {
    for (final stop in _stops) {
      stop();
    }
    _quiet?.cancel();
  }

  void _onEvent(ServerEvent event) {
    final change = switch (event.type) {
      SessionMessageType.libraryChanged => LibraryChange.fromContent(event.data),
      SessionMessageType.userDataChanged when !_isOwnEcho(event) => LibraryChange.fromMarks(event.data),
      _ => null,
    };
    if (change != null) {
      _remember(change);
      tellSoon();
    }
  }

  /// Changes come in bursts, so wait for the end.
  void tellSoon() {
    _quiet?.cancel();
    _quiet = Timer(refreshDelay, _tell);
  }

  void tell(LibraryChange change) {
    _remember(change);
    _tell();
  }

  void _remember(LibraryChange change) => _pending = switch (_pending) {
    final LibraryChange pending => pending + change,
    null => change,
  };

  void _tell() {
    final change = _pending;
    if (change == null || _isBusy()) {
      return;
    }

    _pending = null;
    _library.markChanged(change);
    if (change.isContent) {
      _onContent();
    }
  }
}
