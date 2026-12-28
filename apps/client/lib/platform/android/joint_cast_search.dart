import 'dart:async';

import 'package:core/core.dart';

import '../shared/cast_notices.dart';

/// Our own search together with that of Google, which finds only devices that know our page. Whatever both find is there once,
/// as we have found it, because Google does not say what is on there.
class JointCastSearch implements CastSearch {
  const JointCastSearch(this._own, this._google);

  final CastSearch _own;
  final GoogleCast _google;

  @override
  Stream<List<CastNeighbour>> search({bool onlyFCast = false}) => onlyFCast
      ? _own.search(onlyFCast: true)
      : Stream.multi((listener) {
          final roll = CastRoll();
          List<CastNeighbour>? ours;
          var googles = const <CastNeighbour>[];
          void tell() {
            if (ours == null) {
              return;
            }

            if (roll.update([...?ours, ...googles]) case final List<CastNeighbour> there) {
              listener.add(there);
            }
          }

          final searches = [
            _own.search().listen((there) {
              ours = there;
              tell();
            }, onError: listener.addError),
            _google.search().listen((there) {
              googles = there;
              tell();
            }, onError: (_) {}), // Nothing is missing then but devices that do not answer us.
          ];
          listener.onCancel = () => [for (final search in searches) search.cancel()].wait;
        });
}
