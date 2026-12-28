import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';

Account _person(String id, {String server = 's1', String? pin = '1234', bool isSignedIn = true}) =>
    Account(serverId: server, serverName: 'Home', userId: id, userName: id, token: isSignedIn ? id : null, pin: pin);

void main() {
  final kim = _person('kim');

  /// Of whom the server is asked, and what it says of them.
  Future<(Set<String>, List<String>)> find(List<Account> people, {Object? Function(String id)? say}) async {
    final asked = <String>{};
    final found = await findParents(
      kim,
      people,
      logger: MemoryLogger(),
      clientOf: (account) {
        asked.add(account.userId);
        return FakeServer({
          'GET /Users/Me': say == null
              ? {
                  'Id': account.userId,
                  'Policy': {'IsAdministrator': true},
                }
              : say(account.userId),
        }).client();
      },
    );
    return (asked, [for (final account in found) account.userId]);
  }

  test('only somebody else of that server with a PIN is asked about', () async {
    final people = [
      kim,
      _person('dad'),
      _person('open', pin: null),
      _person('gone', isSignedIn: false),
      _person('elsewhere', server: 's2'),
      _person('mum'),
    ];

    final (asked, found) = await find(people);
    expect(asked, {'dad', 'mum'});
    expect(found, ['dad', 'mum']);
  });

  test('whoever is no administrator, or whom the server does not answer, gives nothing', () async {
    final people = [_person('amy'), _person('ben'), _person('cat')];
    final (_, found) = await find(
      people,
      say: (id) => switch (id) {
        'amy' => {
          'Id': id,
          'Policy': {'IsAdministrator': false},
        },
        'ben' => 401,
        _ => const ServerUnreachable('away'),
      },
    );

    expect(found, isEmpty);
  });
}
