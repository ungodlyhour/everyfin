import 'dart:io';
import 'dart:typed_data';

import 'package:client/platform/shared/lan_letter_boxes.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final heard = <Uint8List>[];
  final letter = Uint8List.fromList([1, 2, 3]);
  late LetterBox box;

  Future<void> open({List<String> own = const ['192.168.1.5'], List<int>? answer = const []}) async {
    heard.clear();
    final sut = LanLetterBoxes(findOwn: () async => [for (final address in own) InternetAddress(address)]);
    box = await sut.open(
      'name',
      onLetter: (letter) {
        heard.add(letter);
        return answer == null ? null : Uint8List.fromList(answer);
      },
    );
    addTearDown(box.close);
  }

  /// The box as this computer reaches itself.
  Uri here(String path) => box.addresses.first.replace(host: '127.0.0.1', path: path);

  const sut = LanLetterBoxes();

  test('takes a letter to the box at its address', () async {
    await open();

    expect(await sut.deliver(here('/name'), letter), isEmpty);
    expect(heard, [letter]);
  });

  test('brings back what was written there', () async {
    await open(answer: [4, 5]);

    expect(await sut.deliver(here('/name'), letter), [4, 5]);
  });

  test('takes no answer that is longer than a letter', () async {
    await open(answer: Uint8List(20000));

    expect(await sut.deliver(here('/name'), letter), isNull);
  });

  test('says so when the letter cannot be read there', () async {
    await open(answer: null);

    expect(await sut.deliver(here('/name'), letter), isNull);
  });

  test('takes nothing at another address, nothing empty and nothing long', () async {
    await open();

    expect(await sut.deliver(here('/other'), letter), isNull);
    expect(await sut.deliver(here('/name'), Uint8List(0)), isNull);
    expect(await sut.deliver(here('/name'), Uint8List(20000)), isNull);
    expect(heard, isEmpty);
  });

  test('reaches nobody once the box is closed', () async {
    await open();
    box.close();
    await pumpEventQueue();

    expect(await sut.deliver(here('/name'), letter), isNull);
  });

  test('is only where a phone at home is, the likeliest network first', () async {
    await open(own: ['172.17.0.1', '100.64.0.1', '169.254.1.1', '10.0.0.7', '192.168.1.5', '203.0.113.1']);

    expect([for (final address in box.addresses) address.host], ['192.168.1.5', '10.0.0.7', '172.17.0.1']);
  });
}
