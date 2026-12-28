import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The services of an LG TV, as the program around the app passes them on (`channels.cc`).
class TvBus {
  TvBus() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(_requests, _answer)
      ..setMockStreamHandler(
        _subscriptions,
        MockStreamHandler.inline(
          onListen: (_, sink) {
            _sink = sink;
          },
        ),
      );
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(_requests, null)
        ..setMockStreamHandler(_subscriptions, null);
    });
  }

  static const _configService = 'com.webos.service.config/getConfigs';
  static const _requests = MethodChannel('everyfin/bus', JSONMethodCodec());
  static const _subscriptions = EventChannel('everyfin/bus/answers', JSONMethodCodec());

  /// What each service says. Without an answer here the TV refuses the question, as it does where an app lacks a permission.
  final answers = <String, Object?>{};

  /// What the TV is made of, by name. A question with one of the [secrets] in it is refused as a whole.
  final configs = <String, Object?>{};
  final secrets = <String>{};

  /// Services that never say anything.
  final silent = <String>{};

  /// Services that say nothing before that.
  final late = <String, Future<void>>{};

  /// Services whose answer the program around the app has to wait for, however long that takes.
  final patient = <String>{};

  /// Under which name each was asked, which is none for the app itself.
  final asked = <({String address, Map<String, Object?> question, String? name})>[];
  final _followers = <String, int>{};
  MockStreamHandlerEventSink? _sink;

  Iterable<Map<String, Object?>> questionsFor(String address) => [
    for (final question in asked)
      if (question.address == address) question.question,
  ];

  bool isFollowed(String address) => _followers.containsKey(address);

  /// Tells whoever follows [address].
  Future<void> say(String address, Object? answer) async {
    _sink!.success({'number': _followers[address], 'answer': answer});
    await pumpEventQueue();
  }

  Future<Object?> _answer(MethodCall call) async {
    final asks = (call.arguments as Map<Object?, Object?>).cast<String, Object?>();
    if (call.method == 'forget') {
      _followers.removeWhere((_, number) => number == asks['number']);
      return null;
    }

    final address = (asks['address']! as String).replaceFirst('luna://', '');
    final question = (asks['question']! as Map<Object?, Object?>).cast<String, Object?>();
    asked.add((address: address, question: question, name: asks['name'] as String?));
    if (asks['isPatient'] == true) {
      patient.add(address);
    }
    if (silent.contains(address)) {
      return Completer<Object?>().future;
    }

    if (call.method == 'ask') {
      await late[address];
    }
    final answer =
        (address == _configService ? _describe(question) : answers[address]) ??
        {'returnValue': false, 'errorCode': -1, 'errorText': 'Denied method call'};
    if (call.method == 'ask') {
      return answer;
    }

    _followers[address] = asks['number']! as int;
    scheduleMicrotask(() => say(address, answer));
    return null;
  }

  Map<String, Object?>? _describe(Map<String, Object?> question) {
    final names = (question['configNames']! as List<Object?>).cast<String>();
    return configs.isEmpty || names.any(secrets.contains)
        ? null
        : {
            'returnValue': true,
            'configs': {
              for (final name in names)
                if (configs.containsKey(name)) name: configs[name],
            },
            'missingConfigs': names.where((name) => !configs.containsKey(name)).toList(),
          };
  }
}
