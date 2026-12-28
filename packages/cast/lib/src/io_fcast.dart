import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'cast_exception.dart';
import 'constants.dart';
import 'der.dart';
import 'digest.dart';
import 'fcast_line.dart';

Future<FCastLine> openFCastLine(
  InternetAddress address, {
  int port = fcastPort,
  String? fingerprint,
  int? advertisedVersion,
}) async {
  try {
    final socket = await RawSocket.connect(address, port, timeout: openLimit);
    return await FCastLine.open(_Channel(socket), fingerprint: fingerprint, advertisedVersion: advertisedVersion);
  } on IOException {
    throw const CastUnreachable('Could not reach FCast receiver');
  }
}

String fcastFingerprint(Uint8List certificate) {
  final fields = Der.read(certificate).split(3).first.parts;
  final key = fields[fields.first.tag == Der.field(0) ? 6 : 5];
  return base64.encode(Digest.sha256.of(key.whole));
}

class _Channel implements FCastChannel {
  _Channel(this._socket) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    _listen();
  }

  RawSocket _socket;
  late StreamSubscription<RawSocketEvent> _events;
  final _incoming = StreamController<Uint8List>(sync: true);
  final _pending = Queue<Uint8List>();
  int _waiting = 0;
  bool _closed = false;

  void _listen() {
    _events = _socket.listen(
      (event) {
        switch (event) {
          case RawSocketEvent.read:
            if (_socket.read(64 * 1024) case final Uint8List data) {
              _incoming.add(data);
            }
          case RawSocketEvent.write:
            _write();
          case RawSocketEvent.readClosed:
            cut();
        }
      },
      onDone: cut,
      onError: (_) => cut(),
    );
  }

  @override
  Stream<Uint8List> get incoming => _incoming.stream;

  @override
  Future<void> secure(String fingerprint) async {
    if (_pending.isNotEmpty) {
      throw const FormatException('Early greeting');
    }
    final secure = await RawSecureSocket.secure(
      _socket,
      subscription: _events,
      context: SecurityContext()..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_3,
      onBadCertificate: (certificate) => fcastFingerprint(certificate.der) == fingerprint,
    );
    _socket = secure;
    if (_closed || fcastFingerprint(secure.peerCertificate!.der) != fingerprint) {
      unawaited(secure.close());
      throw const FormatException('Wrong FCast receiver');
    }
    _listen();
  }

  @override
  void add(Uint8List bytes) {
    if (_closed) {
      return;
    }
    _waiting += bytes.length;
    if (_waiting > 512 * 1024 + 4 || _pending.length >= 128) {
      cut();
      return;
    }
    _pending.add(bytes);
    _write();
  }

  void _write() {
    while (_pending.isNotEmpty && !_closed) {
      final bytes = _pending.removeFirst();
      final count = _socket.write(bytes);
      _waiting -= count;
      if (count < bytes.length) {
        _pending.addFirst(Uint8List.sublistView(bytes, count));
        _socket.writeEventsEnabled = true;
        return;
      }
    }
  }

  @override
  void cut() {
    if (!_closed) {
      _closed = true;
      unawaited(_socket.close());
      scheduleMicrotask(_incoming.close);
    }
  }
}
