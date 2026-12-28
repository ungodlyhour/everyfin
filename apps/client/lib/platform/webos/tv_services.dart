import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/services.dart';

typedef TvAnswer = Map<String, Object?>;

/// The bus of the TV, on which its services answer questions. The program around the app passes them on (`channels.cc`). What an app
/// may ask is in `appinfo.json`, and a TV refuses the rest.
class TvServices {
  TvServices(this._logger);

  static const _limit = Duration(seconds: 2);
  static const _bus = 'luna://';
  static const _questions = MethodChannel('everyfin/bus', JSONMethodCodec());
  static const _answers = EventChannel('everyfin/bus/answers', JSONMethodCodec());

  final Logger _logger;

  /// What services say to those who [follow] them, each with the number of the question.
  late final Stream<({int number, TvAnswer answer})> _heard = _answers.receiveBroadcastStream().expand(
    (told) => switch (told) {
      {'number': final int number, 'answer': final Map<Object?, Object?> answer} => [
        (number: number, answer: answer.cast()),
      ],
      _ => const [],
    },
  );
  int _followed = 0;
  final _refused = <String>{};

  /// Whether the TV has ever said no to what an app wants from there.
  bool hasRefused(String address) => _refused.contains(address);

  /// Null when the TV refuses, or says nothing at all.
  Future<TvAnswer?> ask(String address, [TvAnswer question = const {}]) async =>
      _understand(await put(address, question), address);

  /// What the TV says, also when that is a no. Null when it says nothing within the [limit], or something that is no answer. Without a
  /// limit this waits for as long as the TV takes. Some services only answer who has a certain [name] on the bus. Without one it is the
  /// app.
  Future<TvAnswer?> put(String address, TvAnswer question, {String name = '', Duration? limit = _limit}) async {
    final asked = _questions.invokeMethod<Object?>('ask', {
      ..._describe(address, question, name: name),
      if (limit == null) 'isPatient': true,
    });
    try {
      final answer = await (limit == null ? asked : asked.timeout(limit));
      if (answer is Map<Object?, Object?>) {
        return answer.cast();
      }

      _logger.debug('The TV did not answer $address, but said something else');
      return null;
    } on Exception catch (error) {
      _logger.debug('The TV did not answer $address: $error');
      return null;
    }
  }

  /// Hears now how things are, and again each time that changes, for as long as the app runs.
  void follow(String address, TvAnswer question, {required void Function(TvAnswer answer) onAnswer}) => hear(
    address,
    question,
    onAnswer: (said) {
      if (_understand(said, address) case final TvAnswer answer) {
        onAnswer(answer);
      }
    },
  );

  /// The same with every no, and only until somebody calls what comes back. For the [name] see [put].
  void Function() hear(
    String address,
    TvAnswer question, {
    String name = '',
    required void Function(TvAnswer answer) onAnswer,
  }) {
    final number = ++_followed;
    final hearing = _heard.where((told) => told.number == number).listen((told) => onAnswer(told.answer));
    unawaited(
      _tell('follow', {
        ..._describe(address, {...question, 'subscribe': true}, name: name),
        'number': number,
      }),
    );
    return () {
      unawaited(hearing.cancel());
      unawaited(_tell('forget', {'number': number}));
    };
  }

  static Map<String, Object?> _describe(String address, TvAnswer question, {required String name}) => {
    'address': _bus + address,
    'question': question,
    if (name.isNotEmpty) 'name': name,
  };

  Future<void> _tell(String what, Map<String, Object?> how) async {
    try {
      await _questions.invokeMethod<void>(what, how);
    } on Exception catch (error) {
      _logger.debug('The TV did not take "$what" $how: $error');
    }
  }

  TvAnswer? _understand(TvAnswer? answer, String address) {
    if (answer == null || answer['returnValue'] != false) {
      return answer;
    }

    _refused.add(address);
    _logger.debug('The TV refused $address: ${answer['errorText']}');
    return null;
  }
}
