import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Tells a password manager whose password a page asks for, where nobody types the [name]. It keeps a new one under it.
class KnownName extends StatefulWidget {
  const KnownName(this.name, {super.key, required this.child});

  final String name;
  final Widget child;

  @override
  State<KnownName> createState() => _KnownNameState();
}

class _KnownNameState extends State<KnownName> implements AutofillClient {
  AutofillGroupState? _group;

  @override
  String get autofillId => 'name-$hashCode';

  @override
  TextInputConfiguration get textInputConfiguration => TextInputConfiguration(
    autofillConfiguration: AutofillConfiguration(
      uniqueIdentifier: autofillId,
      autofillHints: const [AutofillHints.username],
      currentEditingValue: TextEditingValue(text: widget.name),
    ),
  );

  /// Who this is about stays as it is.
  @override
  void autofill(TextEditingValue newEditingValue) {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _group?.unregister(autofillId);
    _group = AutofillGroup.maybeOf(context)?..register(this);
  }

  @override
  void dispose() {
    _group?.unregister(autofillId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
