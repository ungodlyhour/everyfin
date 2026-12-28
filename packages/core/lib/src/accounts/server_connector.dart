import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../ports.dart';
import '../report.dart';
import 'server_address.dart';

class ServerInfo {
  const ServerInfo({
    required this.id,
    required this.name,
    required this.version,
    required this.baseUrl,
    this.addressesToKeep = const [],
  });

  final String id;
  final String name;
  final String version;
  final Uri baseUrl;

  /// Other addresses already checked by the app beside this one. Null where another server answers now.
  /// Signing in need not wait for them.
  final List<Future<Uri?>> addressesToKeep;

  /// Where someone who is signed in lets in the device that shows this [code] of Quick Connect.
  Uri getCodePage(String code) => Uri.parse('$baseUrl/web/#/quickconnect?code=$code');
}

/// Those that say more about the server come later.
enum ConnectFailure { invalidAddress, unreachable, notJellyfin, notTrusted, clockUnset, notReady, tooOld, notSetUp }

class ConnectException implements Exception {
  const ConnectException(this.failure);

  final ConnectFailure failure;

  @override
  String toString() => 'Connection failed: ${failure.name}';
}

class ServerConnector {
  const ServerConnector(this._transport, this._logger);

  static const _infoPath = '/System/Info/Public';

  final ApiTransport _transport;
  final Logger _logger;

  /// Tries every candidate at once and returns the best one that answers.
  Future<ServerInfo> connect(String input) async {
    final candidates = addressCandidates(input);
    if (candidates.isEmpty) {
      throw const ConnectException(ConnectFailure.invalidAddress);
    }

    var failure = ConnectFailure.unreachable;
    for (final attempt in [for (final candidate in candidates) _attempt(candidate)]) {
      switch (await attempt) {
        case (final ServerInfo info, _):
          return info;
        case (_, final ConnectFailure reason) when reason.index > failure.index:
          failure = reason;
        case _:
      }
    }
    throw ConnectException(failure);
  }

  /// The server that answers at [address] itself. Null when there is none that this app works with.
  Future<ServerInfo?> find(Uri address) async => (await _attempt(address)).$1;

  /// The other app has checked these [addresses] before. An address for outside may be silent at home.
  /// The first answer with the right [id] is enough to start signing in.
  Future<ServerInfo?> findFromSibling(Iterable<Uri> addresses, {required String id}) async {
    Future<({ServerInfo? server, Uri? keep})> ask(Uri address) async {
      String? seen;
      final (server, _) = await _attempt(address, onId: (value) => seen = value);
      return (server: server, keep: seen == null || seen == id ? address : null);
    }

    final answers = addresses.map(ask).toList();
    final servers = Stream.fromFutures(answers).map((answer) => answer.server);
    final first = await servers.firstWhere((server) => server?.id == id, orElse: () => null);
    if (first == null) {
      return null;
    }

    return ServerInfo(
      id: id,
      name: first.name,
      version: first.version,
      baseUrl: first.baseUrl,
      addressesToKeep: [
        for (final answer in answers)
          answer.then((other) => other.keep?.host == first.baseUrl.host ? null : other.keep),
      ],
    );
  }

  /// Asks whether the server with this [id] answers at [address] itself. Returns why not, or null when it does.
  Future<ServerUnreachable?> check(Uri address, {required String id}) async => switch (await _attempt(address)) {
    (final ServerInfo info, _) when info.id == id && info.baseUrl == address => null,
    (_, ConnectFailure.clockUnset) => const CertificateNotTrusted('', isClockUnset: true),
    (_, ConnectFailure.notTrusted) => const CertificateNotTrusted(''),
    _ => const ServerUnreachable('Not at this address', wasHeard: false),
  };

  Future<(ServerInfo?, ConnectFailure?)> _attempt(Uri baseUrl, {void Function(String id)? onId}) async {
    final uri = baseUrl.replace(path: '${baseUrl.path}$_infoPath');
    final ApiResponse response;
    try {
      response = await _transport
          .send(ApiRequest(method: 'GET', uri: uri, headers: const {}))
          .timeout(connectAttemptTimeout);
    } on FormatException {
      return (null, ConnectFailure.notJellyfin);
    } on Exception catch (error) {
      // Nobody has signed in there yet, so the report would not know what to hide.
      _logger.debug('No answer from $uri: $error'.replaceAll(serverNamed(uri.host), 'server'));
      return (null, _describe(error));
    }

    final (status, body) = (response.statusCode, response.body);
    // Only a server that is starting writes this name small. It says so also when it was set up long ago.
    final isStarting = body is Map && body.containsKey('startupWizardCompleted');
    if (isStarting || (status != 200 && ApiException.fromStatus(status, uri.path) is ServerUnreachable)) {
      return (null, ConnectFailure.notReady);
    }

    if (status != 200 || body is! Map<String, Object?>) {
      return (null, ConnectFailure.notJellyfin);
    }

    // Any website may have answered, so the facts can be of any type.
    final (id, name, version) = (body['Id'], body['ServerName'], body['Version']);
    if (id is String) {
      onId?.call(id);
    }
    if (id is! String || version is! String) {
      return (null, ConnectFailure.notJellyfin);
    }

    if (!isSupportedVersion(version)) {
      return (null, ConnectFailure.tooOld);
    }

    if (body['StartupWizardCompleted'] != true) {
      return (null, ConnectFailure.notSetUp);
    }

    return (
      ServerInfo(
        id: id,
        name: name is String ? name : baseUrl.host,
        version: version,
        baseUrl: landedAt(baseUrl, response, _infoPath),
      ),
      null,
    );
  }

  static ConnectFailure _describe(Exception error) => switch (error) {
    CertificateNotTrusted(isClockUnset: true) => ConnectFailure.clockUnset,
    CertificateNotTrusted() => ConnectFailure.notTrusted,
    _ => ConnectFailure.unreachable,
  };
}

/// Where a server is that was asked for [path] at [baseUrl]. Follows a redirect for good, because sign-in is a POST and
/// those are not redirected.
Uri landedAt(Uri baseUrl, ApiResponse response, String path) {
  final landed = response.redirectedTo;
  if (landed == null || !landed.path.endsWith(path)) {
    return baseUrl;
  }

  return Uri(
    scheme: landed.scheme,
    host: landed.host,
    port: landed.hasPort ? landed.port : null,
    path: landed.path.substring(0, landed.path.length - path.length),
  );
}

bool isSupportedVersion(String version) {
  final parts = version.split('.').map(int.tryParse).toList();
  final major = parts.firstOrNull ?? 0;
  final minor = parts.elementAtOrNull(1) ?? 0;
  return major > minimumServerVersion.major ||
      (major == minimumServerVersion.major && minor >= minimumServerVersion.minor);
}
