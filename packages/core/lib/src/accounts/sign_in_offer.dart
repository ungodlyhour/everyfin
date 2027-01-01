import 'package:jellyfin_api/jellyfin_api.dart';

import '../ports.dart';
import 'account.dart';
import 'server_connector.dart';
import 'sign_in.dart';

/// What a page for signing in on a [server] asks it. Whatever the server does not say is no reason to let nobody in.
class SignInOffer {
  SignInOffer(
    this.server, {
    required JellyfinClient client,
    required AccountStore accounts,
    required Logger logger,
    this.person,
  }) : _client = client,
       _accounts = accounts,
       _logger = logger;

  final ServerInfo server;
  final JellyfinClient _client;
  final AccountStore _accounts;
  final Logger _logger;

  /// Who has been here before, and comes first now.
  final Account? person;

  late final _asking = newSignIn();

  UserDto? get returning => switch (person) {
    final Account person => UserDto.of(id: person.userId, name: person.userName, primaryImageTag: person.imageTag),
    null => null,
  };

  /// One try, which can be called off without the others.
  SignIn newSignIn() => SignIn(server: server, client: _client, accounts: _accounts);

  /// See [SignIn.accountOf].
  Account accountOf(UserDto user) => _asking.accountOf(user);

  /// Servers may keep this list private, so an empty one is normal. Null when the server did not say.
  Future<List<UserDto>?> getPeople() async {
    try {
      final people = await _asking.getPublicUsers();
      final id = person?.userId;
      return [
        ?people.where((person) => person.id == id).firstOrNull ?? returning,
        ...people.where((person) => person.id != id),
      ];
    } on Exception catch (error) {
      _logger.debug('No public users: $error');
      return null;
    }
  }

  /// Whether the server lets a device in by a code. When it does not say, that shows once someone tries.
  Future<bool> hasCode() async {
    try {
      return await _asking.isQuickConnectEnabled();
    } on Exception catch (error) {
      _logger.debug('Unknown whether there are codes: $error');
      return true;
    }
  }

  /// What whoever runs the server has to say. Empty when that is nothing.
  Future<String> getNotice() async {
    try {
      return await _asking.getMessage();
    } on Exception catch (error) {
      _logger.debug('No message from the server: $error');
      return '';
    }
  }
}

/// `123456` as `123 456`, which is easier to carry over to another device.
String groupCode(String code) => code.replaceAllMapped(RegExp('...(?=.)'), (part) => '${part[0]} ');
