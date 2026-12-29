import 'package:flutter/widgets.dart';

/// Tells [builder] when someone goes down the page: for what would be a lot to ask the server for everyone who only
/// presses Play. A page that shows all it has at once has no way down, so there it is told as soon as the page [isReady].
class OnWayDown extends StatefulWidget {
  const OnWayDown({super.key, required this.isReady, required this.builder});

  /// Whether everything else on the page is there.
  final bool isReady;
  final Widget Function(BuildContext context, {required bool isGoingDown}) builder;

  @override
  State<OnWayDown> createState() => _OnWayDownState();
}

class _OnWayDownState extends State<OnWayDown> {
  bool _isGoingDown = false;

  /// Of the page itself. Rows only move sideways.
  ScrollPosition? _page;

  @override
  void initState() {
    super.initState();
    _compareSoon();
  }

  @override
  void didUpdateWidget(OnWayDown old) {
    super.didUpdateWidget(old);
    if (widget.isReady && !old.isReady) {
      _compareSoon();
    }
  }

  /// What has just come is part of it only once it is laid out.
  void _compareSoon() => WidgetsBinding.instance.addPostFrameCallback((_) => _compare());

  void _compare() {
    final page = _page;
    final hasNoWay = page != null && page.hasContentDimensions && page.maxScrollExtent <= 0;
    if (mounted && widget.isReady && hasNoWay) {
      _go();
    }
  }

  void _go() {
    if (!_isGoingDown) {
      setState(() => _isGoingDown = true);
    }
  }

  bool _onMetrics(ScrollMetricsNotification change) {
    if (change.metrics.axis == Axis.vertical) {
      _page = Scrollable.maybeOf(change.context)?.position;
      _compare();
    }
    return false;
  }

  /// The page moves as soon as the highlight is on its first row.
  bool _onScroll(ScrollUpdateNotification update) {
    if (update.metrics.axis == Axis.vertical) {
      _go();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollMetricsNotification>(
    onNotification: _onMetrics,
    child: NotificationListener<ScrollUpdateNotification>(
      onNotification: _onScroll,
      child: widget.builder(context, isGoingDown: widget.isReady && _isGoingDown),
    ),
  );
}
