import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../components/dialog.dart';
import '../i18n.dart';
import '../scope.dart';
import 'entry.dart';
import 'guest_sheet.dart';
import 'open_title.dart';
import 'picks/picks_page.dart';

/// Goes on with what another app has opened in this one: the code of a device that is to be signed in, a word of
/// the other one of our two apps, or a title. That waits for whoever still has to say who is watching. So does "Pick for us", which
/// somebody can press while they say it.
class LinkHost extends StatefulWidget {
  const LinkHost({super.key, required this.navigator, required this.child});

  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  @override
  State<LinkHost> createState() => _LinkHostState();
}

class _LinkHostState extends State<LinkHost> {
  late final Services _services = ServicesScope.of(context);
  late final List<void Function()> _stops;

  @override
  void initState() {
    super.initState();
    final Services(:guestRequest, :entryCode, :entryWord, :titleWish, :picksWish, :accounts) = _services;
    _stops = [
      for (final one in [guestRequest, entryCode, entryWord, titleWish, picksWish, accounts.question])
        one.listen((_) => _ask()),
    ];
    _ask();
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  /// Somebody else brings other pages, which are only there after this.
  void _ask() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => mounted ? _open() : null)
    ..scheduleFrame();

  void _open() {
    final Services(:guestRequest, :entryCode, :entryWord, :titleWish, :picksWish, :accounts) = _services;
    if (accounts.question.value != null) {
      return;
    }

    final pages = widget.navigator.currentContext!;
    if (guestRequest.value case final DeviceRequest request) {
      guestRequest.value = null;
      _letIn(pages, request);
    }
    if (entryCode.value case final EntryCode code) {
      entryCode.value = null;
      unawaited(letDeviceIn(pages, DeviceNewcomer(_services, code)));
    }
    if (entryWord.value case final EntryWord word) {
      entryWord.value = null;
      unawaited(switch (word) {
        final EntryQuestion question when !isCarApp => letDeviceIn(
          pages,
          SiblingNewcomer(_services.platform, question),
        ),
        final EntryAnswer answer when isCarApp => enterWithAnswer(pages, answer),
        // Only the app for the screen of a car asks, and only the usual one answers.
        _ => Future.value(),
      });
    }
    if (titleWish.value case final TitleWish wish) {
      openWishedTitle(pages, wish);
    }
    if ((picksWish.value, SessionScope.maybeOf(pages)) case (final String who, final Session session)) {
      picksWish.value = null;
      if (who == session.account.id && offersPicks(session)) {
        unawaited(openPicks(pages));
      }
    }
  }

  void _letIn(BuildContext pages, DeviceRequest request) {
    final serverId = request.findServer(_services.accounts);
    unawaited(
      serverId == null
          ? tell(pages, title: t('guests_nobody'), detail: describeStrangeServer(request))
          : letGuestsIn(pages, request, serverId: serverId),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
