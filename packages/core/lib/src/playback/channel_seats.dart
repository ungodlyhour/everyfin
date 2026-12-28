import '../constants.dart';
import '../ports.dart';

/// Several copies of the app can share what a device keeps, as the tabs of a browser do, and then a server takes them for one. It
/// counts how often a channel is open, but knows one viewer of it for each device. So the second copy would take the place of
/// the first there, and one of them would never give the channel back. Each takes a seat instead that no other has, and says as
/// that whose channel it is.
///
/// A seat stays taken for as long as the server may still count whoever had it, also when that one ended without a word.
class ChannelSeats {
  ChannelSeats({required KeyValueStore store, DateTime Function() now = DateTime.now}) : _store = store, _now = now;

  static const _key = 'channel_seat';

  final KeyValueStore _store;

  /// The same for all copies.
  final DateTime Function() _now;
  int? _mine;

  /// The first one is that of the device itself.
  int take() {
    var seat = 1;
    while (_isTaken(seat)) {
      seat++;
    }
    _mine = seat;
    keep();
    return seat;
  }

  bool _isTaken(int seat) {
    final heardAt = int.tryParse(_store.read('$_key/$seat') ?? '');
    final silence = heardAt == null ? null : _now().difference(DateTime.fromMillisecondsSinceEpoch(heardAt)).abs();
    return silence != null && silence < leftConversionLimit;
  }

  /// The server has just heard of the channel.
  void keep() => _note('${_now().millisecondsSinceEpoch}');

  /// The server has the channel back.
  void free() {
    _note(null);
    leave();
  }

  /// The server is left to take the channel back by itself.
  void leave() => _mine = null;

  /// Nobody has to wait for this. What is not kept only sets two copies less far apart.
  void _note(String? heardAt) => _mine == null ? null : _store.write('$_key/$_mine', heardAt).ignore();
}
