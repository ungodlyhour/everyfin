import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'fake_line.dart';
import 'fakes.dart';
import 'seerr_recordings.dart';

const theirId = 'e78a92f53b2b433ea2699c3788d98911';
const initiate = 'POST /api/v1/auth/jellyfin/quickconnect/initiate';
const authenticate = 'POST /api/v1/auth/jellyfin/quickconnect/authenticate';

/// Where the plugin on our server asks the service.
const throughServer = '/everyfin/api/requests/1';

/// Says that nobody is signed in, or that they may not.
const ended = ApiResponse(403, {'status': 403, 'error': 'You do not have permission to access this endpoint'});

/// Our server and the service for requests beside it. Whoever comes with a session of [sessions] is signed in there.
class SeerrServer extends FakeServer {
  SeerrServer([Map<String, Object?> answers = const {}])
    : super({
        'GET /Users/Me': {'Id': theirId, 'Name': 'asker', 'Policy': <String, Object?>{}},
        'GET /DisplayPreferences/usersettings': const <String, Object?>{},
        'GET /System/Info/Public': {'Id': 's1', 'LocalAddress': 'http://10.0.0.5:8096'},
        'GET /QuickConnect/Enabled': true,
        'POST /QuickConnect/Authorize': true,
        initiate: recorded('initiate'),
        'POST /api/v1/auth/logout': {'status': 'ok'},
        'GET /api/v1/backdrops': ['/a.jpg'],
        'GET /imageproxy/tmdb/t/p/w185/a.jpg': aPicture,
      }) {
    this.answers.addAll({
      'GET /api/v1/settings/public': recorded('settings-public'),
      'GET /api/v1/auth/me': (ApiRequest request) => _isSignedIn(request) ? me : ended,
      authenticate: (ApiRequest request) {
        final session = 's%3A${++signIns}.sig';
        sessions.add(session);
        return ApiResponse(200, me, null, {'connect.sid': session});
      },
      ...answers,
    });
  }

  final sessions = <String>{};
  int signIns = 0;

  /// What the plugin on our server hands on is noted as the service hears it, and comes back as the plugin says it. Unless
  /// a test says what the plugin answers.
  @override
  Future<ApiResponse> send(ApiRequest request) async {
    final ApiRequest(:method, :uri, :body) = request;
    if (!uri.path.startsWith('$throughServer/api/') || answers.containsKey('$method ${uri.path}')) {
      return super.send(request);
    }

    try {
      final path = uri.path.substring(throughServer.length);
      final session = {'Cookie': 'connect.sid=${sessions.first}'};
      final answer = await super.send(
        ApiRequest(
          method: method,
          uri: uri.replace(path: path),
          headers: session,
          body: body,
        ),
      );
      return switch (answer) {
        ApiResponse(statusCode: 401) => ApiResponse(403, answer.body),
        ApiResponse(statusCode: 404, body: null) => const ApiResponse(404, {'message': 'Not found.'}),
        ApiResponse(statusCode: 500) => const ApiResponse(424, {'state': 'failed'}),
        ApiResponse(statusCode: > 501) => const ApiResponse(424, {'state': 'unreachable'}),
        _ => answer,
      };
    } on ServerUnreachable {
      return const ApiResponse(424, {'state': 'unreachable'});
    }
  }

  Map<String, Object?> me = recordedBody('auth-me-asker');

  bool _isSignedIn(ApiRequest request) =>
      sessions.contains(request.headers['Cookie']?.replaceFirst('connect.sid=', ''));

  /// Only answers whoever is signed in.
  Object? Function(ApiRequest) forThem(Object? answer) =>
      (request) => _isSignedIn(request) ? answer : ended;

  /// What went to the service, as `METHOD /path`.
  List<String> get asked => [
    for (final ApiRequest(:method, :uri) in requests)
      if (uri.path.startsWith('/api/v1')) '$method ${uri.path.substring('/api/v1'.length)}',
  ];
}

Account newAccount({String userId = theirId}) =>
    Account(serverId: 's1', serverName: 'Home', userId: userId, userName: 'asker', token: 'token');

/// Our plugin on the server of [client], with what [store] has of its last answer.
ServerPlugin newPlugin(JellyfinClient client, {required KeyValueStore store}) => ServerPlugin(
  client: client,
  events: FakeLine().events(client),
  store: store,
  accountId: newAccount().id,
  isKnown: () => true,
  logger: MemoryLogger(),
);
