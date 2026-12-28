import 'package:flutter/widgets.dart';

import '../scope.dart';
import 'sight_listener.dart';
import 'while_in_front.dart';

/// Does something from time to time, as long as somebody can see the page: neither behind another one nor while the app is
/// out of sight. What came due meanwhile is done once as soon as they are back. See [WhileInFront].
class WhileSeen extends StatefulWidget {
  const WhileSeen({super.key, required this.every, required this.onTurn, required this.child});

  final Duration every;
  final VoidCallback onTurn;
  final Widget child;

  @override
  State<WhileSeen> createState() => _WhileSeenState();
}

class _WhileSeenState extends State<WhileSeen> {
  late final SightListener _app;
  bool _isDue = false;

  @override
  void initState() {
    super.initState();
    _app = SightListener(ServicesScope.of(context).platform, onShow: () => _isDue ? _turn() : null);
  }

  void _turn() {
    _isDue = !_app.isInSight;
    if (!_isDue) {
      widget.onTurn();
    }
  }

  @override
  void dispose() {
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      WhileInFront(every: widget.every, onTurn: _turn, catchesUp: true, child: widget.child);
}
