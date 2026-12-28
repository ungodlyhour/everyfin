import 'package:flutter/widgets.dart';

import 'while_in_front.dart';

/// Does something from time to time, as long as somebody can see the page: neither behind another one nor while the app is
/// out of sight. What came due meanwhile is done once as soon as they are back. See [WhileInFront].
class WhileSeen extends StatelessWidget {
  const WhileSeen({super.key, required this.every, required this.onTurn, required this.child});

  final Duration every;
  final VoidCallback onTurn;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      WhileInFront(every: every, onTurn: onTurn, catchesUp: true, needsSight: true, child: child);
}
