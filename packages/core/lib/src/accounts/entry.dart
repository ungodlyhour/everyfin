import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import 'device_request.dart';

/// What an app that is on no server yet and one with people in it say to each other, so that these let somebody in there. On one
/// phone it is that for the screen of a car and the usual one, and the system lets nobody else say or hear any of it, see
/// `Sibling.kt`. Between two devices the question is an [EntryCode], and the answer a letter.
sealed class EntryWord {
  const EntryWord();

  /// Null for what a newer version may say and this one does not know.
  static EntryWord? tryParse(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }

    return switch (json) {
      {
        'client': final String client,
        'version': final String version,
        'device': final String device,
        'deviceId': final String deviceId,
      } =>
        EntryQuestion(ClientIdentity(client: client, version: version, device: device, deviceId: deviceId)),
      {
        'serverId': final String serverId,
        'addresses': final List<Object?> addresses,
        'secrets': final List<Object?> secrets,
      } =>
        EntryAnswer(
          serverId: serverId,
          addresses: [for (final address in addresses.whereType<String>()) ?Uri.tryParse(address)],
          secrets: [...secrets.whereType<String>()],
        ),
      {'address': final String address} => EntryAddress(address),
      _ => null,
    };
  }

  Map<String, Object> _toJson();

  String toText() => jsonEncode(_toJson());
}

/// An app wants to be signed in as the [device] that it is for the server.
class EntryQuestion extends EntryWord {
  const EntryQuestion(this.device);

  final ClientIdentity device;

  @override
  Map<String, Object> _toJson() => {
    'client': device.client,
    'version': device.version,
    'device': device.device,
    'deviceId': device.deviceId,
  };
}

/// Where the server is, and what the one that has asked gets a sign-in of its own with for each person. That of nobody here is
/// in it.
class EntryAnswer extends EntryWord {
  const EntryAnswer({required this.serverId, required this.addresses, this.secrets = const []});

  /// Another one may answer at an address at home when the phone is elsewhere, and hears nothing of the [secrets].
  final String serverId;

  /// The one in use comes first.
  final List<Uri> addresses;

  /// Those of the numbers of Quick Connect, and whoever is to watch has the first. Empty where the server lets nobody in without
  /// their password.
  final List<String> secrets;

  @override
  Map<String, Object> _toJson() => {
    'serverId': serverId,
    'addresses': [for (final address in addresses) '$address'],
    'secrets': secrets,
  };
}

/// Only where the server is, as somebody has typed it into our page on the web, on a phone without the app.
class EntryAddress extends EntryWord {
  const EntryAddress(this.address);

  final String address;

  @override
  Map<String, Object> _toJson() => {'address': address};
}

/// Has the server of [client] wait for the device that has asked the [question], as a TV does for itself when it shows a code. The
/// `request` is for whoever says who may be in, and after that the `answer` is for the device. Until then nobody gets in with it.
Future<({DeviceRequest request, EntryAnswer answer})> expectEntry(
  EntryQuestion question, {
  required JellyfinClient client,
  required String serverId,
  required List<Uri> addresses,
  required String name,
}) async {
  final api = JellyfinClient(
    route: client.route,
    identity: question.device,
    transport: client.transport,
  ).authentication;
  // It goes on with fewer of them, but not without the first.
  final [first, ...others] = [for (var i = 0; i < placesInCode; i++) api.initiateQuickConnect()];
  final given = await Future.wait<QuickConnectResult?>([
    first,
    for (final other in others) other.then<QuickConnectResult?>((one) => one).onError<ApiException>((_, _) => null),
  ]);
  final numbers = [...given.nonNulls];
  return (
    request: DeviceRequest(
      server: addresses.first,
      codes: [for (final number in numbers) number.code ?? ''],
      device: name,
    ),
    answer: EntryAnswer(
      serverId: serverId,
      addresses: addresses,
      secrets: [for (final number in numbers) number.secret ?? ''],
    ),
  );
}
