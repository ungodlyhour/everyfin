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
  late final Stream<({int number, TvAnswer answer})> _heard = _answers.receiveBroadcastStream().map((told) {
    final {'number': number as int, 'answer': answer as Map<Object?, Object?>} = told as Map<Object?, Object?>;
    return (number: number, answer: answer.cast());
  });
  int _followed = 0;
  final _refused = <String>{};

  /// Whether the TV has ever said no to what an app wants from there.
  bool hasRefused(String address) => _refused.contains(address);

  /// Null when the TV refuses, or says nothing at all.
  Future<TvAnswer?> ask(String address, [TvAnswer question = const {}]) async {
    try {
      final answer = await _questions
          .invokeMapMethod<Object?, Object?>('ask', {'address': _bus + address, 'question': question})
          .timeout(_limit);
      return _understand(answer?.cast(), address);
    } on Exception catch (error) {
      _logger.debug('The TV did not answer $address: $error');
      return null;
    }
  }

  /// Hears now how things are, and again each time that changes, for as long as the app runs.
  void follow(String address, TvAnswer question, {required void Function(TvAnswer answer) onAnswer}) {
    final number = ++_followed;
    _heard.where((told) => told.number == number).listen((told) {
      if (_understand(told.answer, address) case final TvAnswer answer) {
        onAnswer(answer);
      }
    });
    unawaited(_begin(address, question, number: number));
  }

  Future<void> _begin(String address, TvAnswer question, {required int number}) async {
    try {
      await _questions.invokeMethod<void>('follow', {
        'address': _bus + address,
        'question': {...question, 'subscribe': true},
        'number': number,
      });
    } on Exception catch (error) {
      _logger.debug('The TV does not tell of $address: $error');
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
