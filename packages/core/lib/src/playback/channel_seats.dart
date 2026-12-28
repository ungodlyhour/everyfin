import 'dart:convert';
import 'dart:math';

import '../constants.dart';
import '../ports.dart';

/// Someone else can get the same number once this one was silent for too long, so whose it is goes by the [id].
typedef _Seat = ({int number, int id, int heardAt});

/// Several copies of the app can share what a device keeps, as the tabs of a browser do, and then a server takes them for one. It
/// counts how often a channel is open, but knows one viewer of it for each device. So the second copy would take the place of
/// the first there, and one of them would never give the channel back. Each takes a seat instead that no other has, and says as
/// that whose channel it is.
///
/// A seat stays taken for as long as the server may still count whoever had it, also when that one ended without a word.
class ChannelSeats {
  ChannelSeats({required SharedNote note, DateTime Function() now = DateTime.now}) : _note = note, _now = now;

  static final _random = Random();

  /// No count of seats gets there.
  static const _firstId = 1000;
  static const _ids = 1 << 31;

  final SharedNote _note;

  /// The same for all copies.
  final DateTime Function() _now;
  _Seat? _mine;

  /// The first one is that of the device itself. Where nobody can say which ones are taken, it is one that nobody else has.
  Future<int> take() async {
    final id = _firstId + _random.nextInt(_ids);
    final number = await _takeFree(id).timeout(seatLimit).onError((_, _) => id);
    _mine = (number: number, id: id, heardAt: _heardNow);
    return number;
  }

  Future<int> _takeFree(int id) async {
    var number = 1;
    await _change((others) {
      while (others.any((seat) => seat.number == number)) {
        number++;
      }
      return (number: number, id: id, heardAt: _heardNow);
    });
    return number;
  }

  int get _heardNow => _now().millisecondsSinceEpoch;

  /// The server has just heard of the channel.
  void keep() => _changeMine((mine, others) {
    final isGone = others.any((seat) => seat.number == mine.number);
    return isGone ? null : (number: mine.number, id: mine.id, heardAt: _heardNow);
  });

  /// The server has the channel back.
  void free() {
    _changeMine((_, _) => null);
    leave();
  }

  /// The server is left to take the channel back by itself.
  void leave() => _mine = null;

  /// Nobody has to wait for this. What is not noted only sets two copies less far apart.
  void _changeMine(_Seat? Function(_Seat mine, List<_Seat> others) write) {
    if (_mine case final _Seat mine) {
      _change((others) => write(mine, others), of: mine.id).ignore();
    }
  }

  /// Notes what [write] makes of the seat with the ID [of], beside those of the others.
  Future<void> _change(_Seat? Function(List<_Seat> others) write, {int? of}) => _note.change((text) {
    final others = _read(text).where((seat) => seat.id != of).toList();
    return jsonEncode([
      for (final (:number, :id, :heardAt) in [...others, ?write(others)])
        {'number': number, 'id': id, 'heardAt': heardAt},
    ]);
  });

  /// Those that are still taken.
  Iterable<_Seat> _read(String? text) sync* {
    for (final seat in jsonDecode(text ?? '[]') as List<Object?>) {
      if (seat case {
        'number': final int number,
        'id': final int id,
        'heardAt': final int heardAt,
      } when _isTaken(heardAt)) {
        yield (number: number, id: id, heardAt: heardAt);
      }
    }
  }

  /// A clock may be put back.
  bool _isTaken(int heardAt) =>
      _now().difference(DateTime.fromMillisecondsSinceEpoch(heardAt)).abs() < leftConversionLimit;
}
