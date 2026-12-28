import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const meAddress = 'GET /everyfin/api/limits/1/me';

/// What a server says of the limits of a person who may watch [minutes] a day. Null is for somebody without one. [isAway]
/// is for the one device on which they may take films along.
Map<String, Object?> newAbout({int? minutes = 120, bool isOn = true, bool? isAway}) => {
  'plugin': '0.5.0',
  'features': {
    'limits': {
      'v': [1],
      'on': isOn,
      'minutes': minutes,
      'away': ?isAway,
    },
  },
};

/// Somebody who may only watch for so long each day.
class Limited {
  Limited(
    WidgetTester tester, {
    Duration left = const Duration(minutes: 48),
    String state = 'on',
    Map<String, Object?> answers = const {},
  }) : ctx = TestContext(tester, {
         'GET /Users/Me': {'Id': 'u1', 'Name': 'Kim', 'Policy': const <String, Object?>{}},
         'GET /everyfin/api/about': newAbout(),
         ...answers,
       }) {
    stand(left: left, state: state);
  }

  final TestContext ctx;

  /// How it stands from now on, without a word about it.
  void stand({Duration left = Duration.zero, String state = 'on', int minutes = 120, DateTime? next}) =>
      ctx.server.answers[meAddress] = {
        'state': state,
        'minutes': minutes,
        'left': left.inSeconds,
        'next': (next ?? DateTime(2015, 1, 2, 4)).toUtc().toIso8601String(),
      };

  /// The server says that there is news.
  Future<void> hear() =>
      tell('DisplayMessage', {'Header': 'Everyfin', 'Text': 'Theirs', 'TimeoutMs': '10000', 'Everyfin': 'time'});

  Future<void> tell(String name, Map<String, String> arguments) async {
    ctx.socket.emit(SessionMessageType.generalCommand, {'Name': name, 'Arguments': arguments});
    await ctx.settle();
  }

  /// The time is over, and the server ends what plays.
  Future<void> end({DateTime? next}) async {
    stand(state: 'over', next: next);
    ctx.server.answers['POST /Items/m1/PlaybackInfo'] = refusal;
    ctx.socket
      ..emit(SessionMessageType.generalCommand, {
        'Name': 'DisplayMessage',
        'Arguments': {'Header': 'Everyfin', 'Text': 'Theirs', 'TimeoutMs': '10000', 'Everyfin': 'time'},
      })
      ..emit(SessionMessageType.playstate, {'Command': 'Stop'});
    await ctx.settle();
  }

  static const refusal = {'MediaSources': <Object>[], 'ErrorCode': 'NotAllowed'};
}
