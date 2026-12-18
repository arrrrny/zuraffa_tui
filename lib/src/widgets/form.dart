import 'package:nocterm_plus/nocterm.dart' as nocterm;

/// One labeled field of a [TuiForm].
///
/// [child] is the input widget (a `TuiTextField`, `MultiSelect`, …). The form
/// renders [label] above it and, when [validator] returns a message, that
/// message below it.
class TuiFormField {
  const TuiFormField({
    required this.label,
    required this.child,
    this.validator,
  });

  /// The label rendered above the field.
  final String label;

  /// The input widget.
  final nocterm.Component child;

  /// Aggregate validity check for this field: an error line, or null when
  /// valid. Re-run whenever any field changes or the form is submitted.
  final String? Function()? validator;
}

/// External handle on a [TuiForm]'s state: aggregate validity and focus.
class TuiFormController {
  _TuiFormState? _state;

  void _attach(_TuiFormState state) => _state = state;

  void _detach(_TuiFormState state) {
    if (identical(_state, state)) _state = null;
  }

  /// Whether every field's validator currently passes.
  bool get isValid => _state?._isValid ?? true;

  /// The index of the field that owns the keyboard.
  int get focusedIndex => _state?._focusIndex ?? 0;

  /// Moves focus to [index] (clamped into range).
  void focus(int index) => _state?._focus(index);
}

/// The focus and submit context a [TuiForm] hands to each field subtree.
///
/// Input widgets read [focused] to know whether they own the keyboard and use
/// [submit] / [cancel] / [notifyChanged] to talk back to the form.
class TuiFormScope extends nocterm.InheritedComponent {
  const TuiFormScope({
    super.key,
    required this.index,
    required this.focused,
    this.onSubmit,
    this.onCancel,
    this.onChanged,
    required super.child,
  });

  /// The index of this field inside the form.
  final int index;

  /// Whether this field currently owns the keyboard.
  final bool focused;

  final void Function()? onSubmit;
  final void Function()? onCancel;
  final void Function()? onChanged;

  static TuiFormScope? maybeOf(nocterm.BuildContext context) =>
      context.dependOnInheritedComponentOfExactType<TuiFormScope>();

  /// Asks the form to validate and submit.
  void submit() => onSubmit?.call();

  /// Asks the form to cancel.
  void cancel() => onCancel?.call();

  /// Tells the form a field changed, so it re-runs its validators.
  void notifyChanged() => onChanged?.call();

  @override
  bool updateShouldNotify(TuiFormScope oldComponent) =>
      index != oldComponent.index ||
      focused != oldComponent.focused ||
      onSubmit != oldComponent.onSubmit ||
      onCancel != oldComponent.onCancel ||
      onChanged != oldComponent.onChanged;
}

/// An ordered, validated list of labeled fields with keyboard focus
/// traversal (issue #8).
///
/// `Tab` moves focus to the next field and `Shift+Tab` to the previous one;
/// the order cycles, so focus never leaves the form. Each field's
/// [TuiFormField.validator] is re-run whenever a field changes, and Enter
/// submits only when every validator passes.
class TuiForm extends nocterm.StatefulComponent {
  const TuiForm({
    super.key,
    required this.fields,
    this.controller,
    this.onSubmit,
    this.onCancel,
  });

  /// The fields, in focus order.
  final List<TuiFormField> fields;

  /// Optional external handle on validity and focus.
  final TuiFormController? controller;

  /// Called when Enter is pressed and every field is valid.
  final void Function()? onSubmit;

  /// Called when Escape is pressed outside a field that handles it.
  final void Function()? onCancel;

  @override
  nocterm.State<TuiForm> createState() => _TuiFormState();
}

class _TuiFormState extends nocterm.State<TuiForm> {
  int _focusIndex = 0;
  List<String?> _errors = const [];
  bool _isValid = true;

  @override
  void initState() {
    super.initState();
    component.controller?._attach(this);
    _revalidate();
  }

  @override
  void didUpdateComponent(TuiForm oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (oldComponent.controller != component.controller) {
      oldComponent.controller?._detach(this);
      component.controller?._attach(this);
    }
    _focusIndex = _clampIndex(_focusIndex);
    _revalidate();
  }

  @override
  void dispose() {
    component.controller?._detach(this);
    super.dispose();
  }

  int _clampIndex(int index) {
    final count = component.fields.length;
    if (count == 0) return 0;
    return index.clamp(0, count - 1);
  }

  void _focus(int index) => setState(() => _focusIndex = _clampIndex(index));

  void _revalidate() {
    _errors = [for (final field in component.fields) field.validator?.call()];
    _isValid = _errors.every((error) => error == null);
  }

  void _handleChanged() => setState(_revalidate);

  void _submit() {
    _revalidate();
    if (!_isValid) {
      setState(() {});
      return;
    }
    component.onSubmit?.call();
  }

  bool _handleKey(nocterm.KeyboardEvent event) {
    final key = event.logicalKey;
    if (key == nocterm.LogicalKey.tab) {
      final count = component.fields.length;
      if (count == 0) return true;
      final delta = event.isShiftPressed ? -1 : 1;
      setState(() => _focusIndex = (_focusIndex + delta + count) % count);
      return true;
    }
    if (key == nocterm.LogicalKey.escape) {
      final onCancel = component.onCancel;
      if (onCancel == null) return false;
      onCancel();
      return true;
    }
    // Fields with nothing to do on Enter let it bubble here, so every field
    // kind submits the form.
    if (key == nocterm.LogicalKey.enter) {
      _submit();
      return true;
    }
    return false;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final sections = <nocterm.Component>[];
    for (var i = 0; i < component.fields.length; i++) {
      final field = component.fields[i];
      final error = i < _errors.length ? _errors[i] : null;
      sections.add(
        nocterm.Column(
          children: [
            nocterm.Text(field.label),
            TuiFormScope(
              index: i,
              focused: i == _focusIndex,
              onSubmit: _submit,
              onCancel: component.onCancel,
              onChanged: _handleChanged,
              child: field.child,
            ),
            if (error != null) nocterm.Text(error),
          ],
        ),
      );
    }

    return nocterm.Focusable(
      focused: true,
      onKeyEvent: _handleKey,
      child: nocterm.Column(children: sections),
    );
  }
}
