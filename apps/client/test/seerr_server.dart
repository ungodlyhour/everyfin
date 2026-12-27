import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

const seerrAddress = 'http://server:5055';

/// Someone there who is Zed on our server.
Map<String, Object?> newSeerrPerson({int permissions = 32}) => {
  'id': 1,
  'jellyfinUserId': 'u1',
  'displayName': 'Zed',
  'permissions': permissions,
};

/// The service for requests beside the server, which signs in whoever asks. [policy] is what our server lets them do.
Map<String, Object?> newSeerrAnswers({int permissions = 32, Map<String, Object?> policy = const {}}) => {
  'GET /Users/Me': {'Id': 'u1', 'Name': 'Zed', 'Policy': policy},
  'GET /QuickConnect/Enabled': true,
  'POST /QuickConnect/Authorize': true,
  'GET /api/v1/settings/public': {'initialized': true, 'applicationTitle': 'Seerr', 'mediaServerType': 2},
  'POST /api/v1/auth/jellyfin/quickconnect/initiate': {'code': '123456', 'secret': 'made up'},
  'POST /api/v1/auth/jellyfin/quickconnect/authenticate': ApiResponse(
    200,
    newSeerrPerson(permissions: permissions),
    null,
    const {'connect.sid': 'session'},
  ),
  'GET /api/v1/auth/me': newSeerrPerson(permissions: permissions),
  'POST /api/v1/auth/logout': {'status': 'ok'},
  'GET /api/v1/backdrops': ['/a.jpg'],
  'GET /imageproxy/tmdb/t/p/w185/a.jpg': const ApiResponse(200, null, null, {}, 'image/jpeg'),
};

const throughServer = '/everyfin/api/requests/1';

/// What the plugin on our server says of requests.
Map<String, Object?> sayRequests({bool isOn = true, String state = 'on'}) => {
  'plugin': '0.5.0',
  'features': {
    'requests': {
      'v': [1],
      'on': isOn,
      'state': state,
    },
  },
};

/// The same through our server, for whom the plugin [says] it is there. Nobody can get to the service itself.
Map<String, Object?> newServerAnswers({
  Map<String, Object?>? says,
  int permissions = 32,
  Map<String, Object?> policy = const {},
}) => {
  'GET /everyfin/api/about': says ?? sayRequests(),
  'GET /Users/Me': {'Id': 'u1', 'Name': 'Zed', 'Policy': policy},
  'GET $throughServer/api/v1/settings/public': const {
    'applicationTitle': 'Seerr',
    'initialized': true,
    'mediaServerType': 2,
  },
  'GET $throughServer/api/v1/auth/me': newSeerrPerson(permissions: permissions),
  'GET $throughServer/api/v1/settings/discover': const <Object?>[],
  'GET $throughServer/api/v1/user/1/requests': const {'results': <Object?>[]},
  'GET $throughServer/api/v1/user/1/quota': const {'movie': <String, Object?>{}, 'tv': <String, Object?>{}},
};

extension Seerr on TestContext {
  /// Has the plugin told Zed so before the app starts.
  Future<void> tellRequests([Map<String, Object?>? says]) =>
      platform.store.write('s1/u1/plugin', jsonEncode(says ?? sayRequests()));

  /// Has Zed signed in there before the app starts.
  Future<void> connectSeerr() async {
    await services.requestsStore.setAddress('s1', Uri.parse(seerrAddress));
    await services.requestsStore.setCookie('s1/u1', 'session', url: Uri.parse(seerrAddress));
  }

  /// Gives Zed an age limit.
  void limit() => session.profile.user.value = UserDto.of(
    id: 'u1',
    name: 'Zed',
    policy: const UserPolicy({'MaxParentalRating': 9}),
  );

  /// What went to the service, as `METHOD /path`.
  List<String> get askedSeerr => [
    for (final ApiRequest(:method, :uri) in server.requests)
      if (uri.path.startsWith('/api/v1')) '$method ${uri.path.substring('/api/v1'.length)}',
  ];
}
