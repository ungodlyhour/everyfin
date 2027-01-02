import 'package:jellyfin_api/jellyfin_api.dart';

import '../library/library_change.dart';
import '../realtime/server_events.dart';
import 'queue_player.dart';

/// Tells the player what the server says was watched, for what waits there to go by it.
class ElsewhereWatch {
  ElsewhereWatch({required ServerEvents events, required QueuePlayer player}) : _events = events, _player = player;

  final ServerEvents _events;
  final QueuePlayer _player;
  List<void Function()> _stops = const [];

  void start() => _stops = [
    _events.gaps.listen((_) => _player.hearOfElsewhere(const LibraryChange.anything())),
    _events.all.listen(_onEvent).cancel,
  ];

  void stop() {
    for (final stop in _stops) {
      stop();
    }
  }

  void _onEvent(ServerEvent event) {
    if (event.type == SessionMessageType.userDataChanged) {
      _player.hearOfElsewhere(LibraryChange.fromMarks(event.data));
    }
  }
}
