import 'dart:async';

import 'package:flutter/widgets.dart';

import '../scope.dart';
import 'sight_listener.dart';

/// Does something from time to time, but not behind another page: what is there, such as a video, needs the line more.
/// Nor on a page that is only kept beside the open one, where nothing moves either.
///
/// Whoever asks which page is in front is built again each time that changes. Here that ends at [child].
class WhileInFront extends StatefulWidget {
  const WhileInFront({
    super.key,
    required this.every,
    required this.onTurn,
    this.catchesUp = false,
    this.needsSight = false,
    required this.child,
  });

  final Duration every;
  final VoidCallback onTurn;

  /// Whether what came due behind another page is done once as soon as someone is back, and not only with the next turn.
  /// The turns go on from there.
  final bool catchesUp;

  /// Whether an app that nobody can see counts like another page.
  final bool needsSight;
  final Widget child;

  @override
  State<WhileInFront> createState() => _WhileInFrontState();
}

class _WhileInFrontState extends State<WhileInFront> {
  late Timer _turns;
  late final SightListener? _app;
  bool _isInFront = true;

  /// Whether a turn has come while something else was in front.
  bool _isDue = false;

  @override
  void initState() {
    super.initState();
    _turns = _begin();
    _app = widget.needsSight ? SightListener(ServicesScope.of(context).platform, onShow: _catchUp) : null;
  }

  @override
  void didUpdateWidget(WhileInFront old) {
    super.didUpdateWidget(old);
    if (old.every != widget.every) {
      _turns.cancel();
      _turns = _begin();
    }
  }

  Timer _begin() => Timer.periodic(widget.every, (_) => _turn());

  bool get _isSeen => _isInFront && (_app?.isInSight ?? true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isInFront = (ModalRoute.isCurrentOf(context) ?? true) && TickerMode.valuesOf(context).enabled;
    if (_isInFront && _isDue) {
      // What it changes may be built right now.
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _catchUp() : null);
    }
  }

  void _turn() {
    _isDue = !_isSeen && widget.catchesUp;
    if (_isSeen) {
      widget.onTurn();
    }
  }

  void _catchUp() {
    if (!_isDue || !_isSeen) {
      return;
    }

    _turns.cancel();
    _turns = _begin();
    _turn();
  }

  @override
  void dispose() {
    _turns.cancel();
    _app?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
