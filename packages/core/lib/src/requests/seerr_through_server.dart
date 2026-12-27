import 'package:jellyfin_api/jellyfin_api.dart';

import 'seerr_client.dart';

/// The way to the service through our plugin on the server, which asks it in the name of whoever is signed in. What the
/// service answers comes as it said it, so this only reads what the plugin says itself. docs/plugin.md has the rest.
class SeerrThroughServer implements ApiTransport {
  const SeerrThroughServer(this._client);

  final JellyfinClient _client;

  @override
  Future<ApiResponse> send(ApiRequest request) async {
    final ApiRequest(:method, :uri, :body) = request;
    final response = await _client.route.reach(isRepeatable: method == 'GET', () async {
      final response = await _client.transport.send(
        ApiRequest(
          method: method,
          // Handed on as it is written, and the service does not take every way to write it.
          uri: _client.resolve(uri.path).replace(query: uri.hasQuery ? uri.query : null),
          headers: {'Authorization': _client.authorization},
          body: body,
        ),
      );
      return response.statusCode > 501 ? throw ServerUnreachable('${response.statusCode} for ${uri.path}') : response;
    });
    return _read(response, uri.path);
  }

  static ApiResponse _read(ApiResponse response, String path) => switch (response) {
    // The plugin answers with nothing above 499, because that would mean that our server is away.
    ApiResponse(statusCode: 424, body: {'state': 'failed'} && final body) => ApiResponse(500, body),
    ApiResponse(statusCode: 424) => throw SeerrUnreachable('Nothing behind the server for $path'),
    ApiResponse(statusCode: 403, body: {'state': 'unknown_there'}) => throw const SeerrRefused(Refusal.noAccount),
    ApiResponse(statusCode: 403 || 404, body: {'state': _}) ||
    ApiResponse(statusCode: 404, body: null) => throw const SeerrRefused(Refusal.notOffered),
    ApiResponse(statusCode: >= 400, body: null) => throw RequestRejected(response.statusCode, path),
    _ => response,
  };
}
