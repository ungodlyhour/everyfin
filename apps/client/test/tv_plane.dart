import 'dart:convert';

import 'package:client/platform/webos/film_plane.dart';

/// The plane of a TV with webOS 4, as the program around the app passes it on (`plane.cc`).
class TvPlane implements NativePlane {
  /// What it says to who asks for it. Null where the TV has none.
  bool? answer = true;

  /// Whether the TV says that it is done, as soon as it is asked.
  bool isQuick = true;
  bool isWilling = true;
  int opened = 0;
  final asked = <String>[];
  late PlaneTold tell;
  int _tasks = 0;

  int _begin(String what) {
    asked.add(what);
    if (!isWilling) {
      return -1;
    }

    final task = ++_tasks;
    if (isQuick) {
      Future.microtask(() => tell(task, 1, ''));
    }
    return task;
  }

  @override
  bool? open(String appId, PlaneTold onTold) {
    opened++;
    tell = onTold;
    return answer;
  }

  @override
  int take(String film) {
    asked.add('take $film');
    return 0;
  }

  @override
  int setState(PlaneState state, {required bool isSeen}) => _begin('${isSeen ? 'front' : 'behind'} ${state.name}');

  @override
  int describe(String picture) => _begin('describe ${((jsonDecode(picture) as Map)['video'] as Map)['width']}');

  @override
  int fill() => _begin('fill');
}
