import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';
import '../theme.dart';
import 'detail_text.dart';
import 'edges.dart';
import 'observe.dart';
import 'room.dart';

class Toast {
  const Toast(
    this.text, {
    this.title,
    this.icon,
    this.picture,
    this.onTap,
    this.subject,
    this.isAboutPeople = false,
    this.duration = noticeDuration,
  });

  final String? title;
  final String text;
  final IconData? icon;
  final Widget? picture;
  final VoidCallback? onTap;

  /// A newer toast about the same thing takes the place of the older one.
  final String? subject;

  /// Whether it is about who can use this device. Any other is for whoever is there when it comes.
  final bool isAboutPeople;
  final Duration duration;
}

/// Short messages, whichever screen is open. They never take the remote.
class Toasts {
  Toasts({required bool Function() isQuiet}) : _isQuiet = isQuiet;

  static const _most = 3;

  /// Whether nobody is to be told anything right now.
  final bool Function() _isQuiet;
  bool get isQuiet => _isQuiet();

  final shown = Observable<List<Toast>>(const []);

  /// How much stands at the foot of the page in front, see [setFoot].
  final foot = Observable<double?>(null);
  final _feet = <Object, double?>{};

  /// Messages at the foot of the screen stand above what a page has there. Of the pages that are there [height] is null
  /// for those that are covered, and the one that came last is in front.
  void setFoot(Object page, double? height) {
    _feet[page] = height;
    foot.value = _feet.values.nonNulls.lastOrNull;
  }

  void removeFoot(Object page) {
    _feet.remove(page);
    foot.value = _feet.values.nonNulls.lastOrNull;
  }

  void show(Toast toast) {
    if (_isQuiet()) {
      return;
    }

    final others = shown.value.where((other) => toast.subject == null || other.subject != toast.subject);
    final all = [...others, toast];
    shown.value = all.sublist(max(0, all.length - _most));
  }

  /// For the next person, who has nothing to do with what the one before was told.
  void startOver() => shown.value = [...shown.value.where((toast) => toast.isAboutPeople)];

  void remove(Toast toast) => shown.value = [...shown.value.where((other) => other != toast)];
}

/// Shows them in the corner, and in a small room above what stands at the foot.
class ToastHost extends StatelessWidget {
  const ToastHost({super.key, required this.toasts, required this.child});

  final Toasts toasts;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sides = Room.marginsOf(context);
    final edges = WithinEdges.of(context);
    final fold = Fold.of(context);
    final hinge = fold.hinge;
    final start = hinge == null || fold.across != null
        ? sides.start
        : sides.start +
              (Directionality.of(context) == TextDirection.ltr
                  ? hinge.right
                  : MediaQuery.widthOf(context) - hinge.left);
    final isAtFoot = Room.of(context).isTight;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Stack(
      children: [
        child,
        Observe(
          toasts.foot,
          builder: (context, foot) => PositionedDirectional(
            top: fold.across?.bottom ?? (isAtFoot ? null : 32 + edges.top),
            bottom: fold.across != null
                ? edges.bottom
                : isAtFoot
                ? 12 + max(foot ?? edges.bottom, keyboard)
                : null,
            start: start,
            end: sides.end,
            child: Observe(
              toasts.shown,
              builder: (context, shown) {
                final messages = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 12,
                  children: [
                    for (final toast in shown)
                      _ToastView(key: ObjectKey(toast), toast: toast, onOver: () => toasts.remove(toast)),
                  ],
                );
                return fold.across == null
                    ? messages
                    : Align(
                        alignment: AlignmentDirectional.bottomEnd,
                        child: SingleChildScrollView(
                          primary: false,
                          padding: const EdgeInsets.only(bottom: 12),
                          child: messages,
                        ),
                      );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ToastView extends StatefulWidget {
  const _ToastView({super.key, required this.toast, required this.onOver});

  final Toast toast;
  final VoidCallback onOver;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView> {
  late final Timer _end;

  @override
  void initState() {
    super.initState();
    _end = Timer(widget.toast.duration, widget.onOver);
  }

  @override
  void dispose() {
    _end.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Toast(:text, :title, :icon, :picture, :onTap) = widget.toast;
    final notice = Notice(text, title: title, icon: icon, picture: picture);
    if (onTap == null) {
      return IgnorePointer(child: notice);
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          widget.onOver();
          onTap();
        },
        child: notice,
      ),
    );
  }
}

/// A short message in front of a page, for as long as it is there.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.title, this.icon, this.picture});

  final Widget? picture;

  static const _width = 440.0;

  final String text;
  final String? title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      constraints: const BoxConstraints(maxWidth: _width),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(color: Palette.surfaceRaised, borderRadius: BorderRadius.circular(Sizes.radius)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          ?picture,
          if (icon case final IconData icon) Icon(icon, size: 24, color: Palette.accent),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title case final String title)
                  Text(title, style: TextStyles.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                DetailText(
                  text,
                  style: title == null ? TextStyles.label : TextStyles.small,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
