import 'package:nocterm_plus/nocterm.dart' as nocterm;

import 'form.dart';

/// A labeled, validated, single-line text input for Zuraffa TUIs (issue #8).
///
/// Wraps nocterm's [nocterm.TextField] with the editing behaviors an operator
/// form needs: a controlled [value], cursor/selection editing, backspace and
/// delete, paste, [masked] input for secrets, an optional [validator] whose
/// message renders under the field (and blocks submit), and [onSubmit] /
/// [onCancel] callbacks.
///
/// Inside a [TuiForm] the field follows the form's focus order: [focused] is
/// inherited from the enclosing [TuiFormScope] unless set explicitly, and
/// Enter submits the form when the field has no [onSubmit] of its own.
class TuiTextField extends nocterm.StatefulComponent {
  const TuiTextField({
    super.key,
    this.value = '',
    this.label,
    this.placeholder,
    this.validator,
    this.onChanged,
    this.onSubmit,
    this.onCancel,
    this.masked = false,
    this.obscuringCharacter = '•',
    this.focused,
    this.maxLength,
    this.enabled = true,
  });

  /// The controlled value. A change from the parent is adopted by the field;
  /// edits made in the field are reported through [onChanged].
  final String value;

  /// An optional label rendered above the field.
  final String? label;

  /// Placeholder text shown while the field is empty.
  final String? placeholder;

  /// Returns an error line for an invalid value, or null when it is valid.
  ///
  /// The message renders under the field and Enter does not submit while it
  /// is non-null.
  final String? Function(String value)? validator;

  /// Called with the current text whenever it (or the selection) changes.
  final void Function(String value)? onChanged;

  /// Called with the text when Enter is pressed on a valid value.
  ///
  /// When null inside a [TuiForm], Enter submits the form instead.
  final void Function(String value)? onSubmit;

  /// Called when Escape is pressed. When null inside a [TuiForm], Escape
  /// cancels the form instead.
  final void Function()? onCancel;

  /// Whether the value renders as [obscuringCharacter] repeated.
  final bool masked;

  /// The character [masked] renders in place of the value.
  final String obscuringCharacter;

  /// Whether the field owns the keyboard. When null, the field inherits the
  /// focus of the enclosing [TuiFormScope] (and defaults to focused outside
  /// a form).
  final bool? focused;

  /// The maximum number of characters the field accepts.
  final int? maxLength;

  /// Whether the field accepts input.
  final bool enabled;

  @override
  nocterm.State<TuiTextField> createState() => _TuiTextFieldState();
}

class _TuiTextFieldState extends nocterm.State<TuiTextField> {
  late final nocterm.TextEditingController _controller;
  String? _error;
  TuiFormScope? _scope;
  bool _adopting = false;

  @override
  void initState() {
    super.initState();
    _controller = nocterm.TextEditingController(text: component.value);
    _controller.addListener(_handleChanged);
    _error = component.validator?.call(component.value);
  }

  @override
  void didUpdateComponent(TuiTextField oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (oldComponent.value != component.value &&
        component.value != _controller.text) {
      final selection = _controller.selection;
      _adopting = true;
      _controller.text = component.value;
      // The `text` setter collapses the selection to the end; a controlled
      // field keeps the user's cursor where it was, clamped to the new text.
      _controller.selection = nocterm.TextSelection(
        baseOffset: selection.baseOffset.clamp(0, component.value.length),
        extentOffset: selection.extentOffset.clamp(0, component.value.length),
      );
      _adopting = false;
      _error = component.validator?.call(component.value);
    }
    if (oldComponent.validator != component.validator) {
      _error = component.validator?.call(_controller.text);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleChanged);
    _controller.dispose();
    super.dispose();
  }

  void _handleChanged() {
    if (_adopting) return;
    final value = _controller.text;
    component.onChanged?.call(value);
    setState(() => _error = component.validator?.call(value));
    _scope?.notifyChanged();
  }

  bool _handleKey(nocterm.KeyboardEvent event) {
    final key = event.logicalKey;
    if (key == nocterm.LogicalKey.escape) {
      final onCancel = component.onCancel;
      if (onCancel != null) {
        onCancel();
      } else {
        _scope?.cancel();
      }
      return true;
    }
    if (key == nocterm.LogicalKey.enter) {
      final error = component.validator?.call(_controller.text);
      if (error != null) {
        setState(() => _error = error);
        return true;
      }
      setState(() => _error = null);
      final onSubmit = component.onSubmit;
      if (onSubmit != null) {
        onSubmit(_controller.text);
      } else {
        _scope?.submit();
      }
      return true;
    }
    // Tab (and every other key) keeps bubbling: the form owns focus order and
    // the text field owns text editing.
    return false;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    _scope = TuiFormScope.maybeOf(context);
    final focused = component.focused ?? _scope?.focused ?? true;

    final children = <nocterm.Component>[
      if (component.label != null) nocterm.Text(component.label!),
      nocterm.TextField(
        controller: _controller,
        focused: focused,
        placeholder: component.placeholder,
        obscureText: component.masked,
        obscuringCharacter: component.obscuringCharacter,
        maxLength: component.maxLength,
        enabled: component.enabled,
        onKeyEvent: _handleKey,
      ),
      if (_error != null) nocterm.Text(_error!),
    ];

    if (children.length == 1) return children.single;
    return nocterm.Column(children: children);
  }
}
