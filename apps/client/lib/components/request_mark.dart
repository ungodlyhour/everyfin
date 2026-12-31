import 'package:core/arrival_words.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../i18n.dart';
import '../icons.dart';
import '../scope.dart';
import '../theme.dart';
import 'item_card.dart';
import 'observe.dart';

/// Around cards that each stand for a request, so that their signs are about that. A film can be there while someone still
/// waits for it in 4K, and a series on its way of which their season is not.
class AskedFor extends InheritedWidget {
  const AskedFor({super.key, required this.entryOf, required super.child});

  final RequestEntry? Function(BaseItemDto item) entryOf;

  static RequestEntry? find(BuildContext context, BaseItemDto item) =>
      context.dependOnInheritedWidgetOfExactType<AskedFor>()?.entryOf(item);

  @override
  bool updateShouldNotify(AskedFor old) => true;
}

/// The sign on the picture of something outside our library: how it stands with it, and how far a download is.
/// Follows [Requests.revision] by itself.
class RequestMark extends StatelessWidget {
  const RequestMark({super.key, required this.item});

  final BaseItemDto item;

  /// What the sign says to a screen reader. The caption below the card says everything else.
  String? _describeSign(Standing standing, Download? download, {required DateTime now}) => switch (standing) {
    Standing.there => t('in_library'),
    Standing.loading => describeUnsaid(download, said: captionComing(download, now: now)),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final requests = SessionScope.of(context).requests;
    return Observe(
      requests.revision,
      builder: (_, _) {
        final entry = AskedFor.find(context, item);
        final download = entry == null ? requests.reportOf(item).download : entry.download;
        final standing = entry?.standing ?? requests.reportOf(item).standing;
        final sign = requests.signOn(item, entry: entry);
        return Stack(
          children: [
            if (sign != null)
              RequestSign(
                _lookOf(sign),
                label: switch (sign) {
                  TitleSign.missing => t('not_in_library'),
                  TitleSign.kept => null,
                  _ => _describeSign(standing, download, now: requests.now()),
                },
              ),
            if (download?.progress case final double progress when standing == Standing.loading)
              Positioned(left: 8, right: 8, bottom: 8, child: ProgressLine(progress: progress)),
          ],
        );
      },
    );
  }
}

/// One of [signOf], in the corner of a picture.
class RequestSign extends StatelessWidget {
  const RequestSign(this.sign, {super.key, this.label});

  final ({IconData icon, Color color}) sign;

  /// What it says to a screen reader.
  final String? label;

  @override
  Widget build(BuildContext context) => PositionedDirectional(
    top: 8,
    end: 8,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: sign.icon == AppIcons.add ? Palette.focus : Palette.scrim,
        shape: BoxShape.circle,
      ),
      child: Icon(sign.icon, size: 24, color: sign.color, semanticLabel: label),
    ),
  );
}

/// See [signFor].
({IconData icon, Color color})? signOf(Standing standing, {bool isKept = false}) =>
    switch (signFor(standing, isKept: isKept)) {
      final sign? => _lookOf(sign),
      null => null,
    };

({IconData icon, Color color}) _lookOf(TitleSign sign) => switch (sign) {
  TitleSign.missing => (icon: AppIcons.add, color: Palette.onFocus),
  TitleSign.kept => (icon: AppIcons.lock, color: Palette.text),
  TitleSign.asked => (icon: AppIcons.schedule, color: Palette.text),
  TitleSign.onItsWay => (icon: AppIcons.onItsWay, color: Palette.accent),
  TitleSign.partlyThere => (icon: AppIcons.partlyThere, color: Palette.text),
  TitleSign.there => (icon: AppIcons.play, color: Palette.text),
};
