import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fakes.dart';
import 'queue_player_test.dart' as queue;

const film = 'dced0000000000000000000000000001';
const later = 'dced0000000000000000000000000002';
const account = Account(serverId: 's1', serverName: 'Home', userId: 'rose', userName: 'Rose', token: 't');
const page = '/everyfin/api/simple/1/rose';

Map<String, Object?> example(String name) =>
    jsonDecode(readFile('../../plugin/examples/$name.json')) as Map<String, Object?>;

/// Somebody whose first page is the six places, with a player that pretends.
class SimpleContext {
  SimpleContext({bool isOffered = true}) {
    playing.server.answers.addAll({
      'GET /everyfin/api/about': isOffered ? example('about/simple') : 404,
      'GET /Users/Me': {'Id': 'rose', 'Policy': <String, Object?>{}},
      'GET $page': {...example('simple/owner'), 'on': true},
      'GET /Items': {
        'Items': [
          {'Id': film, 'Name': 'Spring', 'Type': 'Movie'},
          {'Id': later, 'Name': 'Summer', 'Type': 'Episode'},
        ],
      },
    });
    if (isOffered) store.values['${account.id}/plugin'] = jsonEncode(example('about/simple'));
  }

  final playing = queue.TestContext();
  final store = MemoryStore();
  final line = FakeLine();
  bool isKnown = true;

  FakeServer get server => playing.server;

  late final events = line.events(server.client());
  late final profile = playing.profile..user.value = const UserDto({'Policy': <String, Object?>{}});
  late final plugin = ServerPlugin(
    client: server.client(),
    events: events,
    store: store,
    accountId: account.id,
    isKnown: () => isKnown,
    logger: playing.logger,
  );
  late final home = SimpleHome(
    client: server.client(),
    plugin: plugin,
    account: account,
    profile: profile,
    store: store,
    isKnown: () => isKnown,
    now: () => DateTime.utc(2026, 12, 27, 12),
  );

  int get reads => server.requests.where((request) => request.uri.path == page && request.method == 'GET').length;

  /// The plugin's answer once a helper has turned the page on or off.
  Future<void> turn({required bool isOn}) async {
    server.answers['GET /everyfin/api/about'] = {
      'plugin': '0.5.0',
      'features': {
        'simple': {
          'on': true,
          'enabled': isOn,
          'v': [1],
        },
      },
    };
    await plugin.ask();
  }
}
