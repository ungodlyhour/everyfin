import 'dart:async';

import 'package:flutter/widgets.dart';

import '../constants.dart';
import 'hands.dart';

/// Keeps the remote on the screen in front. One behind it may still be loading, or lose what the remote was on. Where
/// it then wants the remote counts once someone comes back to it, and not before.
class FrontScreen extends StatefulWidget {
  const FrontScreen({super.key, required this.navigator, this.onPageChanged, required this.child});

  final GlobalKey<NavigatorState> navigator;
  final VoidCallback? onPageChanged;
  final Widget child;

  /// A route has come to the front, or the first route has changed its open place.
  static void pageChanged(BuildContext context) =>
      context.findAncestorWidgetOfExactType<FrontScreen>()?.onPageChanged?.call();

  /// Notes that select went down, or that a mouse or a finger has pressed something [at] a place of the window. Returns
  /// whether that is left over from a double press, whose first half has opened another page already. Someone who presses
  /// elsewhere means what is there. A menu or a question is no page: they start at what may be pressed quickly. Nor is it
  /// one when someone was typing before and still is, as with a PIN that has to be entered twice.
  static bool notePress(BuildContext context, {Offset? at, required bool isTyping}) =>
      context.findAncestorStateOfType<_FrontScreenState>()?._notePress(at, isTyping: isTyping) ?? false;

  /// Notes that something inside [context] has just changed. For a moment, [onPress] gets each press there first: with its
  /// place in the window, or none for select. It returns whether the press was for what was there before.
  static void noteChange(BuildContext context, bool Function(Offset? at) onPress) =>
      context.findAncestorStateOfType<_FrontScreenState>()?._noteChange(context, onPress);

  /// Gives a press to what was there a moment ago, see [noteChange]. Returns whether that was something else.
  static bool pressBefore(BuildContext context, {Offset? at}) =>
      context.findAncestorStateOfType<_FrontScreenState>()?._pressBefore(context, at) ?? false;

  @override
  State<FrontScreen> createState() => _FrontScreenState();
}

typedef _Change = ({BuildContext context, bool Function(Offset? at) onPress, Timer end});

class _FrontScreenState extends State<FrontScreen> {
  /// The press that let someone in counts as well. They get pages of their own, which know nothing of it.
  Timer _lastPress = _startPress();
  late final Hands? _hands = Hands.of(context);
  ModalRoute<void>? _pressedOn;
  bool _wasTyping = false;

  /// The oldest first.
  final _changes = <_Change>[];

  static Timer _startPress() => Timer(doublePressDelay, () {});

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_takeBack);
  }

  @override
  void dispose() {
    _lastPress.cancel();
    for (final change in _changes) {
      change.end.cancel();
    }
    FocusManager.instance.removeListener(_takeBack);
    super.dispose();
  }

  bool _notePress(Offset? place, {required bool isTyping}) {
    final isInPlace = _areTogether(_hands?.pressed, place);
    _hands?.pressed = place;
    final wasJustPressed = _lastPress.isActive && isInPlace && !(isTyping && _wasTyping);
    _lastPress.cancel();
    _lastPress = _startPress();
    _wasTyping = isTyping;

    final navigator = widget.navigator.currentState;
    final front = navigator == null ? null : _frontOf(navigator);
    if (front == null || !front.opaque || front == _pressedOn) {
      return false;
    }

    // Only the second half of a double press is left over. Whoever goes on pressing means it.
    _pressedOn = front;
    return wasJustPressed;
  }

  void _noteChange(BuildContext context, bool Function(Offset? at) onPress) =>
      _changes.add((context: context, onPress: onPress, end: Timer(reactionTime, () => _changes.removeAt(0))));

  bool _pressBefore(BuildContext pressed, Offset? place) =>
      [..._changes].any((change) => _isInside(pressed, change.context) && change.onPress(place));

  static bool _isInside(BuildContext one, BuildContext other) {
    var isInside = false;
    one.visitAncestorElements((element) => !(isInside = element == other));
    return isInside;
  }

  /// Keys have no place, and are together with other keys.
  static bool _areTogether(Offset? one, Offset? other) =>
      one == null || other == null ? one == other : (one - other).distance <= doublePressReach;

  void _takeBack() {
    final navigator = widget.navigator.currentState;
    if (navigator == null || !navigator.focusNode.hasFocus) {
      return;
    }

    // One that was only just opened is not there yet, and gets the remote by itself.
    if (_frontOf(navigator)?.subtreeContext case final BuildContext context) {
      final scope = FocusScope.of(context, createDependency: false);
      if (!scope.hasFocus) {
        scope.requestFocus();
      }
    }
  }

  static ModalRoute<void>? _frontOf(NavigatorState navigator) {
    ModalRoute<void>? front;
    navigator.popUntil((route) {
      front = route is ModalRoute<void> ? route : null;
      return true;
    });
    return front;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Around a menu or a question that nobody can answer before they have read it. A press right after it has come was for what
/// stood there before, such as the second half of a double press.
class ReadFirst extends StatefulWidget {
  const ReadFirst({super.key, required this.child});

  final Widget child;

  @override
  State<ReadFirst> createState() => _ReadFirstState();
}

class _ReadFirstState extends State<ReadFirst> {
  @override
  void initState() {
    super.initState();
    FrontScreen.noteChange(context, (_) => true);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
