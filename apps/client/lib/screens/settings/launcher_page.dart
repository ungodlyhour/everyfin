import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/option_menu.dart';
import '../../components/question.dart';
import '../../components/toasts.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import 'settings_page.dart';

Timer waitForHome(BuildContext context, Launchers launchers, bool Function() ready) {
  bool isFree() =>
      ready() &&
      (ModalRoute.isCurrentOf(context) ?? true) &&
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed &&
      SessionScope.of(context).player.isIdle &&
      ServicesScope.of(context).sinceLastPress >= calmDelay;
  return Timer.periodic(calmDelay, (timer) {
    if (launchers.mayAsk && !isFree()) return;
    timer.cancel();
    if (launchers.mayAsk) unawaited(offerLaunchers(context, launchers, isFree));
  });
}

/// Called once the home page has settled. Someone may have left it while the desktop was being read.
Future<void> offerLaunchers(BuildContext context, Launchers launchers, bool Function() isFree) async {
  final LauncherState state;
  try {
    state = await launchers.refresh();
  } on Exception {
    return;
  }
  final offer = state.offer;
  if (offer == null || !context.mounted || !isFree() || !launchers.mayAsk) return;

  final both = offer == LauncherAction.addSteam;
  launchers.noteAsked();
  final answer = await askQuestion<LauncherAction?>(
    context,
    title: t(both ? 'launchers_ask_both' : 'launchers_ask_menu', {'app': appTitle}),
    detail: t('launchers_keep'),
    answers: [(t('yes'), offer), if (both) (t('launchers_only_menu'), LauncherAction.addMenu), (t('not_now'), null)],
  );
  if (answer != null && context.mounted) {
    await _change(context, launchers, answer, fromHome: true);
  }
}

Future<void> _change(BuildContext context, Launchers launchers, LauncherAction action, {bool fromHome = false}) async {
  final toasts = ServicesScope.of(context).toasts;
  void say(String words, IconData icon) => toasts.show(Toast(words, icon: icon, subject: 'launchers'));
  try {
    if (fromHome && action == LauncherAction.addSteam) say(t('launchers_wait'), AppIcons.gamepad);
    if (!await launchers.change(action)) {
      say(switch (launchers.state.value?.menu) {
        MenuEntry.occupied => t('launchers_occupied'),
        MenuEntry.changed => t('launchers_changed'),
        _ => t('launchers_failed'),
      }, AppIcons.error);
    } else if (fromHome) {
      say(t(action == LauncherAction.addSteam ? 'launchers_in_steam' : 'launchers_in_menu'), AppIcons.check);
    }
  } on TimeoutException {
    say(t('launchers_timeout'), AppIcons.info);
  } on Exception {
    say(t('launchers_failed'), AppIcons.error);
  }
}

class LauncherPage extends StatelessWidget {
  const LauncherPage({super.key, required this.launchers});

  final Launchers launchers;

  @override
  Widget build(BuildContext context) => SettingsPage.of(
    title: t('launchers'),
    child: LoadView(
      load: launchers.refresh,
      isPulled: false,
      onFailure: SettingsPage.showFailure,
      builder: (context, _) => Observe(launchers.state, builder: (context, state) => _rows(context, state!)),
    ),
  );

  Widget _rows(BuildContext context, LauncherState state) => Observe(
    launchers.busy,
    builder: (context, busy) => OptionList<LauncherAction?>(
      isAutofocused: true,
      onSelect: (option) => unawaited(_change(context, launchers, option.value!)),
      options: [
        if (state.menu != MenuEntry.package)
          Option(
            value: state.inMenu,
            begins: const OptionGroup(),
            isEnabled: busy == null && state.inMenu != null,
            label: t('launchers_menu'),
            icon: AppIcons.apps,
            detail: switch (state.menu) {
              MenuEntry.ours => t('launchers_remove'),
              MenuEntry.elsewhere => t('launchers_managed'),
              MenuEntry.occupied => t('launchers_occupied'),
              MenuEntry.changed => t('launchers_changed'),
              _ => t('launchers_add_menu'),
            },
          ),
        Option(
          value: state.inSteam,
          begins: state.menu == MenuEntry.package ? const OptionGroup() : null,
          isEnabled: busy == null && state.inSteam != null,
          label: t('launchers_steam'),
          icon: AppIcons.gamepad,
          detail: switch (state.steam) {
            _ when busy == LauncherAction.addSteam => t('launchers_wait'),
            SteamEntry.unavailable => t('launchers_no_steam'),
            SteamEntry.flatpak => t('launchers_flatpak'),
            SteamEntry.unreadable => t('launchers_unreadable'),
            SteamEntry.absent => switch (state.menu) {
              MenuEntry.occupied => t('launchers_occupied'),
              MenuEntry.changed => t('launchers_changed'),
              MenuEntry.absent => t('launchers_add_both'),
              _ => t('launchers_add_steam'),
            },
            SteamEntry.needsPictures => t('launchers_pictures'),
            SteamEntry.complete => t('launchers_remove_steam'),
          },
        ),
      ],
    ),
  );
}
