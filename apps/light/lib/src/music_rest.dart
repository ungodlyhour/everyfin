/// Only a person wakes the screen. Neither a new song nor a change of page counts.
class MusicRest {
  MusicRest(this._last);

  Duration _last;
  int? place;

  bool touch(Duration now) {
    final asleep = place != null;
    _last = now;
    place = null;
    return asleep;
  }

  void tick(Duration now) {
    final quiet = now - _last - const Duration(minutes: 5);
    if (!quiet.isNegative) place = quiet.inSeconds ~/ 30 % 4;
  }
}
