import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  final key = LetterKey.random();

  EntryCode newCode({String device = 'Living room', List<String> addresses = const ['192.168.1.5:41234']}) =>
      EntryCode(key: key, deviceId: 'a1b2', device: device, addresses: addresses);

  List<Object?> describe(EntryCode? code) => [code?.key.name, code?.deviceId, code?.device, code?.addresses];

  group('EntryCode', () {
    test('arrives as it was shown, also through a camera that encodes it again', () {
      for (final code in [newCode(), newCode(device: 'Zoë & Söhne + 1'), newCode(addresses: const [])]) {
        final shown = '${code.getAddress()}';
        final [page, facts] = shown.split('#');

        expect(describe(EntryCode.tryParse(shown)), describe(code));
        expect(describe(EntryCode.tryParse('$page#${Uri.encodeComponent(facts)}')), describe(code));
      }
    });

    test('knows a device whose version shows no number', () {
      final shown = '${newCode().getAddress()}';

      expect(EntryCode.tryParse(shown)!.isOutdated, isFalse);
      expect(EntryCode.tryParse(shown.replaceFirst('&v=2', ''))!.isOutdated, isTrue);
      expect(EntryCode.tryParse(shown.replaceFirst('&v=2', '&v=3'))!.isOutdated, isFalse);
    });

    test('has a short name, also where somebody has written the code by hand', () {
      final long = 'The TV in the kitchen 📺📺📺';
      final shown = '${newCode(device: 'x').getAddress()}'.replaceFirst('on=x', 'on=${Uri.encodeQueryComponent(long)}');

      expect(EntryCode.tryParse(shown)!.device, 'The TV in the kitchen 📺📺');
    });

    test('says everything behind the #, where no browser sends it on', () {
      final address = newCode().getAddress();

      expect('$address', startsWith('https://everyfin.org/in#new?key=$key&'));
      expect(address.query, isEmpty);
    });

    test('is small enough to be read from afar', () {
      final code = newCode(
        device: 'The television in the living room',
        addresses: const ['192.168.178.105:41234', '192.168.178.106:41234', '192.168.178.107:41234'],
      );

      expect(EntryCode.tryParse('${code.getAddress()}')!.addresses, hasLength(2));
      expect(QrCode('${code.getAddress()}').size, lessThanOrEqualTo(57));
    });

    for (final (address, isKept) in [
      ('10.0.0.5:1', true),
      ('172.16.0.5:65535', true),
      ('192.168.1.5:41234', true),
      ('192.168.1.5:99999', false),
      ('192.168.1.500:80', false),
      ('172.32.0.5:80', false),
      ('8.8.8.8:80', false),
      ('127.0.0.1:8096', false),
      ('example.org:80', false),
    ]) {
      test('${isKept ? 'keeps' : 'leaves out'} the address $address', () {
        final code = newCode(addresses: [address]);

        expect(EntryCode.tryParse('${code.getAddress()}')!.addresses, isKept ? [address] : isEmpty);
      });
    }

    test('is nothing else that leads to our page', () {
      for (final text in [
        '',
        'https://everyfin.org/in',
        'https://everyfin.org/in#new',
        'https://everyfin.org/in#new?key=abc&id=a',
        'https://everyfin.org/in#new?key=$key&id=a/b',
        'https://everyfin.org/in#new?key=$key&id=a&on=%E4%',
        'https://everyfin.org/other#new?key=$key&id=a',
        'https://example.org/in#new?key=$key&id=a',
        'https://everyfin.org/in#http://10.0.0.2:8096?code=123456',
      ]) {
        expect(EntryCode.tryParse(text), isNull, reason: text);
      }
      expect(DeviceRequest.tryParse('${newCode().getAddress()}'), isNull);
    });
  });
}
