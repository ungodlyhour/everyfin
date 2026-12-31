@TestOn('browser')
library;

import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:jellyfin_api/web.dart';
import 'package:test/test.dart';
import 'package:web/web.dart' as web;

/// Runs in a browser: tool/test_in_browser.sh.
void main() {
  late Heard heard;
  late void Function(Object? order) say;
  late Uri server;

  setUp(() async {
    final channel = spawnHybridUri('/test/web_server.dart');
    heard = Heard(channel.stream);
    say = channel.sink.add;
    server = Uri.parse('http://127.0.0.1:${await heard.next}');
  });

  Future<ApiResponse> ask(WebTransport sut, String path, {String method = 'GET', Object? body}) => sut.send(
    ApiRequest(method: method, uri: server.resolve(path), headers: const {'Authorization': 'someone'}, body: body),
  );

  group('WebTransport', () {
    test('brings back what the server says', () async {
      final answer = await ask(WebTransport(), '/echo');

      expect((answer.statusCode, answer.mimeType, answer.redirectedTo), (201, 'application/json', null));
      expect(answer.body, containsPair('authorization', 'someone'));
      expect((answer.body! as Map<String, dynamic>)['size'], 5368709120);
    });

    for (final (body, type, sent) in <(Object, String, String)>[
      (const {'Name': 'Zoë'}, 'application/json; charset=utf-8', '{"Name":"Zoë"}'),
      (const PlainText('Zoë\n"one"'), 'text/plain; charset=utf-8', 'Zoë\n"one"'),
      (PlainText.ofPicture(const [255, 216, 0], type: 'image/jpeg'), 'image/jpeg', '/9gA'),
    ]) {
      test('sends ${body.runtimeType} as $type', () async {
        final answer = await ask(WebTransport(), '/echo', method: 'POST', body: body);

        expect(answer.body, containsPair('method', 'POST'));
        expect(answer.body, containsPair('type', type));
        expect(answer.body, containsPair('sent', sent));
      });
    }

    test('sends more than a browser would for a page that is gone', () async {
      final answer = await ask(WebTransport(), '/echo', method: 'POST', body: PlainText('a' * 200000));

      expect((answer.body! as Map<String, dynamic>)['sent'], hasLength(200000));
    });

    test('says where the answer came from in the end', () async {
      final answer = await ask(WebTransport(), '/moved');

      expect(answer.redirectedTo, server.resolve('/here'));
    });

    test('says what came, also when it is nothing it reads', () async {
      final answer = await ask(WebTransport(), '/page');

      expect((answer.body, answer.mimeType), (null, 'text/html'));
    });

    test('says when an answer is cut short', () async {
      await expectLater(ask(WebTransport(), '/broken?status=200'), throwsFormatException);
    });

    for (final statusCode in [401, 500, 502]) {
      test('still says $statusCode when the reason is cut short', () async {
        final answer = await ask(WebTransport(), '/broken?status=$statusCode');

        expect((answer.statusCode, answer.body), (statusCode, null));
      });
    }

    group('an answer that nobody reads', () {
      Future<(int, int)> count(String path, {int enough = 1 << 31}) async {
        var bytes = 0;
        final answer = await WebTransport().send(
          ApiRequest(
            method: 'GET',
            uri: server.resolve(path),
            headers: const {},
            onBytes: (count) => (bytes += count) >= enough,
          ),
        );
        return (answer.statusCode, bytes);
      }

      test('is counted as it comes', () async => expect(await count('/long'), (200, 4000000)));

      test('comes no further once it is enough', () async {
        final (statusCode, bytes) = await count('/long', enough: 1);

        expect((statusCode, bytes < 4000000), (200, true));
      });

      test('counts nothing of a refusal', () async => expect(await count('/long?status=403'), (403, 0)));
    });

    test('passes on what time it is on the server', () async {
      final dates = <DateTime>[];
      await ask(WebTransport(onDate: dates.add), '/dated');

      expect(dates, [DateTime.utc(2026, 12, 22, 20, 15)]);
    });

    test('gives up on a server that does not answer', () async {
      final sut = WebTransport(responseTimeout: const Duration(milliseconds: 50));

      await expectLater(
        ask(sut, '/slow'),
        throwsA(isA<ServerUnreachable>().having((error) => error.reason, 'reason', 'No answer in time')),
      );
    });

    test('waits for a channel that takes long to open', () async {
      final sut = WebTransport(responseTimeout: const Duration(milliseconds: 50));

      expect((await ask(sut, '/Items/c1/PlaybackInfo', method: 'POST')).statusCode, 200);
    });

    test('asks once more for what was lost on the way', () async {
      expect((await ask(WebTransport(), '/dropped')).statusCode, 200);
    });

    test('does not do again what the server may have done', () async {
      await expectLater(ask(WebTransport(), '/dropped', method: 'POST'), throwsA(isA<ServerUnreachable>()));
    });

    test('has a page that goes tell all it has to of what plays, one thing after the other', () async {
      final sut = WebTransport();
      final question = ask(sut, '/slow');
      final all = ask(sut, '/Sessions/Playing/Stopped', method: 'POST')
          .then((_) => ask(sut, '/Videos/ActiveEncodings', method: 'DELETE'))
          .then((_) => ask(sut, '/LiveStreams/Close', method: 'POST'))
          .timeout(const Duration(milliseconds: 100));

      web.window.dispatchEvent(web.PageTransitionEvent('pagehide'));

      expect((await all).statusCode, 204);
      expect(
        {await heard.next, await heard.next, await heard.next},
        {'/Sessions/Playing/Stopped', '/Videos/ActiveEncodings', '/LiveStreams/Close'},
      );
      expect((await question).statusCode, 200);

      // Somebody goes back to it.
      web.window.dispatchEvent(web.PageTransitionEvent('pageshow'));
      expect((await ask(sut, '/Sessions/Playing/Stopped', method: 'POST')).statusCode, 200);
    });

    test('takes nothing else for heard when the page goes, or all of a long work would go out at once', () async {
      final sut = WebTransport();
      final change = ask(sut, '/slow', method: 'DELETE');

      web.window.dispatchEvent(web.PageTransitionEvent('pagehide'));
      addTearDown(() => web.window.dispatchEvent(web.PageTransitionEvent('pageshow')));

      expect((await change).statusCode, 200);
      expect((await ask(sut, '/slow', method: 'DELETE')).statusCode, 200);
    });

    test('says that nobody is there, and not what somebody searched for', () async {
      await expectLater(
        ask(WebTransport(), '/gone?searchTerm=secret'),
        throwsA(isA<ServerUnreachable>().having((error) => error.reason, 'reason', isNot(contains('secret')))),
      );
    });
  });

  group('WebSocketConnector', () {
    const signedIn = {'Authorization': 'MediaBrowser Client="a", Token="b%2Bc"'};

    test('brings its sign-in in the address, and passes on both ways what is said', () async {
      final line = await const WebSocketConnector().connect(server.resolve('/socket?deviceId=d'), signedIn);
      final messages = Heard(line.messages);

      expect(await heard.next, '/socket?deviceId=d&ApiKey=b%2Bc');
      line.send(const {'MessageType': 'KeepAlive'});
      expect(await heard.next, '{"MessageType":"KeepAlive"}');
      say('{"MessageType":"Play"}');
      expect(await messages.next, {'MessageType': 'Play'});
      say('not one of theirs');
      expect(await messages.next, isNull);
    });

    test('ends with the line', () async {
      final line = await const WebSocketConnector().connect(server.resolve('/socket'), const {});
      expect(await heard.next, '/socket');

      say('hang up');

      await expectLater(line.messages, emitsDone);
    });

    test('says when no line opens', () async {
      await expectLater(
        const WebSocketConnector().connect(server.resolve('/refused'), const {}),
        throwsA(isA<ServerUnreachable>()),
      );
    });
  });
}

/// What comes out of a stream, one after the other.
class Heard {
  Heard(Stream<Object?> stream) : _all = StreamIterator(stream);

  final StreamIterator<Object?> _all;

  Future<Object?> get next async {
    await _all.moveNext();
    return _all.current;
  }
}
