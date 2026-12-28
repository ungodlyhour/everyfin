import 'package:flutter/widgets.dart';

/// What a password manager fills in together, and keeps once the page with it goes, if that [isWorthKeeping].
///
/// A group that goes says that the form is finished, and a browser ends all typing then. It would only go once its page has
/// faded out, and by then somebody may be typing on the next one. So it leaves its page as soon as that is left.
class FormGroup extends StatefulWidget {
  const FormGroup({super.key, this.isWorthKeeping, required this.child});

  /// Asked when it goes. All pages can go at once, so there is no frame left to tell the group in. Without it everything is.
  final bool Function()? isWorthKeeping;
  final Widget child;

  @override
  State<FormGroup> createState() => _FormGroupState();
}

class _FormGroupState extends State<FormGroup> {
  final _content = GlobalKey();
  bool _isLeft = false;

  @override
  Widget build(BuildContext context) {
    final content = KeyedSubtree(key: _content, child: widget.child);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) => didPop ? setState(() => _isLeft = true) : null,
      child: _isLeft ? content : _Group(isWorthKeeping: widget.isWorthKeeping, child: content),
    );
  }
}

class _Group extends AutofillGroup {
  const _Group({required this.isWorthKeeping, required super.child});

  final bool Function()? isWorthKeeping;

  @override
  AutofillContextAction get onDisposeAction =>
      isWorthKeeping?.call() ?? true ? AutofillContextAction.commit : AutofillContextAction.cancel;
}
