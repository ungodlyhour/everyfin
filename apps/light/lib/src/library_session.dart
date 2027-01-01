import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

/// A refused request is not enough. Ask about this sign-in, on the original connection
/// so that a refusal there does not start another check.
class SignInCheck implements ApiTransport {
  SignInCheck(this.original, this.account, this.accounts, this.onExpired);

  final JellyfinClient original;
  final Account account;
  final AccountStore accounts;
  final void Function() onExpired;
  Future<void>? _checking;
  bool _closed = false;

  late final client = JellyfinClient(
    route: original.route,
    identity: original.identity,
    transport: this,
    token: account.token,
  );

  void close() => _closed = true;

  @override
  Future<ApiResponse> send(ApiRequest request) async {
    final answer = await original.transport.send(request);
    if (answer.statusCode == 401 && !_closed) {
      await (_checking ??= _check().whenComplete(() => _checking = null));
    }
    return answer;
  }

  /// Something else may have taken over the address, so this also asks who answers.
  static Future<bool> isRefused(JellyfinClient client, Account account) async {
    try {
      await client.user.getCurrentUser();
      return false;
    } on RequestRejected catch (error) {
      return error.isUnauthorized && (await client.system.getPublicSystemInfo()).id == account.serverId;
    }
  }

  Future<void> _check() async {
    try {
      if (!await isRefused(original, account) || _closed) return;
    } on Exception {
      return;
    }
    final current = accounts.active.value;
    if (current?.id != account.id || current?.token != account.token) return;
    try {
      await accounts.expire(account.token!);
    } on Exception {
      // The page must still go away if the device could not save the change.
    }
    if (!_closed && accounts.active.value == null) onExpired();
  }
}

/// Only a change of person needs to wait for the last turn on the shared device.
Future<void> endPlayer(QueuePlayer player, {bool close = true}) async {
  if (close) {
    await player.close();
    await player.playback.closed;
  } else {
    await player.stop();
  }
  await player.playback.reported.timeout(lastReportLimit, onTimeout: () {});
}
