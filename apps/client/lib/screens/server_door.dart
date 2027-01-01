import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/avatar.dart';
import '../components/dialog.dart';
import '../components/load_view.dart';
import '../i18n.dart';
import '../scope.dart';
import 'text_entry_screen.dart';

/// What the pages for signing in on a [server] show of it.
class ServerDoor extends SignInOffer {
  ServerDoor(this._services, super.server, {super.person})
    : super(
        client: _services.createClient(OneAddress(server.baseUrl)),
        accounts: _services.accounts,
        logger: _services.logger,
      );

  final Services _services;
  late final _route = OneAddress(server.baseUrl);

  Widget faceOf(UserDto person, {required double size}) =>
      Avatar(account: accountOf(person), size: size, route: _route);

  /// Why someone is not let in. With a [name], what was typed for them is still there to be looked at.
  String describeRefusal(Exception error, {String? name, String? password}) => switch (error) {
    RequestRejected(isUnauthorized: true) when name != null && password == '' => t('sign_in_error_blank', {
      'server': server.name,
      'name': name,
    }),
    RequestRejected(isUnauthorized: true) when name != null => t('sign_in_error_check', {
      'server': server.name,
      'name': name,
    }),
    RequestRejected(isUnauthorized: true) => t('sign_in_error_password'),
    RequestRejected(statusCode: 403) => t('sign_in_error_refused'),
    _ => describeError(error),
  };

  /// Nothing of a server that nobody here is on stays on the device, not even who is on it.
  void close() {
    if (_services.accounts.addressesOf(server.id) == null) {
      _services.pictures.removeServer(server.id).ignore();
    }
  }
}

/// Starts over for [name] without their password. Returns their new one, or null when it stays as it was.
Future<String?> resetPassword(BuildContext context, SignIn signIn, String name) async {
  final ForgotPasswordResult start;
  try {
    start = await holdWhile(context, signIn.forgotPassword(name));
  } on RequestRejected catch (error) {
    if (error.statusCode != 403) {
      rethrow;
    }

    // Beside the lines for a password it would read as if nobody could sign in with one.
    if (context.mounted) {
      await tell(context, title: t('error_server_forbids'), detail: t('reset_ask'));
    }
    return null;
  }
  if (!context.mounted) {
    return null;
  }

  switch (start.action) {
    case ForgotPasswordAction.pinCode:
      return _enterResetPin(context, signIn, file: start.pinFile ?? '');
    case ForgotPasswordAction.inNetworkRequired:
      await tell(context, title: t('reset_at_home'));
    case _:
      await tell(context, title: t('reset_ask'), detail: t('reset_ask_detail'));
  }
  return null;
}

Future<String?> _enterResetPin(BuildContext context, SignIn signIn, {required String file}) async {
  var detail = t('reset_pin_detail', {'file': file});
  while (context.mounted) {
    final typed = await enterText(context, title: t('reset_pin'), detail: detail);
    if (typed == null || !context.mounted) {
      return null;
    }

    final password = await holdWhile(context, signIn.redeemPin(typed));
    if (!context.mounted) {
      return null;
    }

    if (password != null) {
      await tell(context, title: t('reset_done', {'password': password}), detail: t('reset_done_detail'));
      return password;
    }

    detail = t('reset_pin_wrong', {'file': file});
  }
  return null;
}
