import '../constants.dart';
import 'letter_key.dart';

/// What the QR code of a device says that is on no server yet: who it is, and where a phone can hand it the answer. Only a phone
/// that has seen the code can write one that the device can read.
class EntryCode {
  const EntryCode({
    required this.key,
    required this.deviceId,
    required this.device,
    this.addresses = const [],
    this.isOutdated = false,
  });

  final LetterKey key;

  /// By which servers know it.
  final String deviceId;

  /// What it is called.
  final String device;

  /// Where it listens at home, as host and port.
  final List<String> addresses;

  /// Whether the device has a version that shows no number, see `EntryPair`. A phone tells it nothing.
  final bool isOutdated;

  static final _doorstep = Uri.parse(doorstepAddress);
  static const _sign = 'new';
  static const _version = 2;
  static const _longestName = 24;
  static final _isId = RegExp(r'^[\w-]{1,64}$');
  static final _shape = RegExp(r'^\d{1,3}(\.\d{1,3}){3}:\d{1,5}$');
  static const _lastPort = 65535;

  /// Our page, which has any phone open the app that is on it. Behind a # no browser sends any of it to anyone.
  Uri getAddress() {
    final facts = [
      'key=$key',
      'id=$deviceId',
      'v=$_version',
      if (addresses.isNotEmpty) 'by=${addresses.take(addressesInCode).join(',')}',
      'on=${Uri.encodeQueryComponent(_shorten(device))}',
    ].join('&');
    return Uri.parse('$_doorstep#$_sign?$facts');
  }

  /// Null when [text] is something else.
  static EntryCode? tryParse(String text) {
    final read = Uri.tryParse(text);
    if (read == null || read.host != _doorstep.host || read.path != _doorstep.path) {
      return null;
    }

    final facts = _readFacts(read.fragment) ?? _readFacts(_decode(read.fragment));
    final key = LetterKey.tryParse(facts?['key'] ?? '');
    final id = facts?['id'] ?? '';
    return key == null || !_isId.hasMatch(id)
        ? null
        : EntryCode(
            key: key,
            deviceId: id,
            device: _shorten(facts!['on'] ?? ''),
            addresses: [...?facts['by']?.split(',').where(_isAtHome).take(addressesInCode)],
            isOutdated: (int.tryParse(facts['v'] ?? '') ?? 1) < _version,
          );
  }

  /// Also what was read: anybody can make a code, and a question about it has to stay in sight.
  static String _shorten(String name) => String.fromCharCodes(name.runes.take(_longestName));

  /// Anybody can print a code, and a phone sends nothing to any other place because of one.
  static bool _isAtHome(String address) {
    if (!_shape.hasMatch(address) || !homeNetworks.any((network) => network.hasMatch(address))) {
      return false;
    }

    final [host, port] = address.split(':');
    return host.split('.').every((part) => int.parse(part) < 256) && int.parse(port) <= _lastPort;
  }

  /// Some cameras encode everything behind the # again.
  static String _decode(String fragment) {
    try {
      return Uri.decodeComponent(fragment);
    } on FormatException {
      return '';
    }
  }

  static Map<String, String>? _readFacts(String fragment) {
    if (!fragment.startsWith('$_sign?')) {
      return null;
    }

    try {
      return Uri.tryParse(fragment.substring(_sign.length))?.queryParameters;
    } on FormatException {
      return null;
    }
  }
}
