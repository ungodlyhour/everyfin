import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../scope.dart';

/// Closes the page that [context] is on, also when something else is in front of it by now.
void closePage(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) {
    return;
  }

  route.isCurrent ? Navigator.of(context).pop() : Navigator.of(context).removeRoute(route);
}

/// Around every page of what is not in our library, and every menu and question about it. Takes that away when this person
/// may no longer see it.
class OutsideGate extends StatefulWidget {
  const OutsideGate({super.key, required this.child, this.openIn = SeerrState.connected, this.whilePresent});

  final Widget child;

  /// The row this page came from, when losing it must also close the page.
  final Observable<Shelf?>? whilePresent;

  /// Where the page has something for someone.
  final Set<SeerrState> openIn;

  @override
  State<OutsideGate> createState() => _OutsideGateState();
}

class _OutsideGateState extends State<OutsideGate> {
  late final void Function() _stop;
  void Function()? _stopRow;

  @override
  void initState() {
    super.initState();
    final state = SessionScope.of(context).seerr.state;
    _stop = state.listen(_follow);
    if (widget.whilePresent case final row?) {
      _stopRow = row.listen(_followRow);
      if (row.value == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _followRow(null));
      }
    }
    // It may have closed just before someone got here.
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow(state.value));
  }

  @override
  void dispose() {
    _stopRow?.call();
    _stop();
    super.dispose();
  }

  void _followRow(Shelf? row) {
    if (!mounted || row != null) {
      return;
    }

    if (ModalRoute.of(context) case final route? when route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  void _follow(SeerrState state) => mounted && !widget.openIn.contains(state) ? closePage(context) : null;

  @override
  Widget build(BuildContext context) => widget.child;
}
