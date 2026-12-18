import 'package:nocterm_plus/nocterm.dart' as nocterm;

import 'form.dart';

/// A numeric input with `+` / `-` steps and an optional digit-entry mode
/// (issue #8).
///
/// `+` (or `=`) adds [step] and `-` subtracts it, always clamped to
/// [min]..[max]. With [digitEntry], typed digits build the value shown in
/// the field; Enter commits the typed number (clamped), backspace edits the
/// digits and Escape drops them.
class NumberStepper extends nocterm.StatefulComponent {
  const NumberStepper({
    super.key,
    this.value = 0,
    this.min = 0,
    this.max = 100,
    this.step = 1,
    this.digitEntry = false,
    this.focused,
    this.onChanged,
    this.label,
  }) : assert(min <= max, 'min must be <= max'),
       assert(step > 0, 'step must be > 0');

  /// The controlled value. A change from the parent is adopted; steps and
  /// commits are reported through [onChanged].
  final int value;

  /// The lower bound (inclusive).
  final int min;

  /// The upper bound (inclusive).
  final int max;

  /// How far `+` / `-` move the value.
  final int step;

  /// Whether typed digits build the value.
  final bool digitEntry;

  /// Whether the stepper owns the keyboard. When null, it inherits the focus
  /// of the enclosing [TuiFormScope] (and defaults to focused outside a form).
  final bool? focused;

  /// Called with the new value whenever it changes.
  final void Function(int value)? onChanged;

  /// An optional label rendered above the value.
  final String? label;

  @override
  nocterm.State<NumberStepper> createState() => _NumberStepperState();
}

class _NumberStepperState extends nocterm.State<NumberStepper> {
  late int _value;
  String _digits = '';

  @override
  void initState() {
    super.initState();
    _value = component.value.clamp(component.min, component.max);
  }

  @override
  void didUpdateComponent(NumberStepper oldComponent) {
    super.didUpdateComponent(oldComponent);
    final valueChanged = oldComponent.value != component.value;
    final boundsChanged =
        oldComponent.min != component.min || oldComponent.max != component.max;
    if (valueChanged) {
      _value = component.value.clamp(component.min, component.max);
    } else if (boundsChanged) {
      final clamped = _value.clamp(component.min, component.max);
      if (clamped != _value) {
        _value = clamped;
        final onChanged = component.onChanged;
        if (onChanged != null) {
          // Report after the frame: the parent typically rebuilds in
          // onChanged, which is illegal while this build is still running.
          nocterm.SchedulerBinding.instance.addPostFrameCallback((_) {
            if (mounted) onChanged(clamped);
          });
        }
      }
    }
    if (valueChanged || boundsChanged) _digits = '';
  }

  void _setValue(int next) {
    final clamped = next.clamp(component.min, component.max);
    if (clamped == _value) return;
    setState(() => _value = clamped);
    component.onChanged?.call(clamped);
  }

  bool _handleKey(nocterm.KeyboardEvent event) {
    final key = event.logicalKey;

    if (key == nocterm.LogicalKey.tab) return false;

    if (key == nocterm.LogicalKey.escape) {
      if (_digits.isNotEmpty) {
        setState(() => _digits = '');
        return true;
      }
      return false;
    }

    if (key == nocterm.LogicalKey.enter) {
      if (_digits.isEmpty) return false;
      final parsed = int.tryParse(_digits);
      setState(() => _digits = '');
      if (parsed == null) return false;
      _setValue(parsed);
      return true;
    }

    if (key == nocterm.LogicalKey.backspace) {
      if (component.digitEntry && _digits.isNotEmpty) {
        setState(() => _digits = _digits.substring(0, _digits.length - 1));
        return true;
      }
      return false;
    }

    final character = event.character;
    if (key == nocterm.LogicalKey.add ||
        key == nocterm.LogicalKey.equal ||
        character == '+') {
      _setValue(_value + component.step);
      return true;
    }
    if (key == nocterm.LogicalKey.minus || character == '-') {
      _setValue(_value - component.step);
      return true;
    }

    if (component.digitEntry &&
        character != null &&
        character.length == 1 &&
        character.codeUnitAt(0) >= 0x30 &&
        character.codeUnitAt(0) <= 0x39) {
      setState(() => _digits += character);
      return true;
    }

    return false;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final focused =
        component.focused ?? TuiFormScope.maybeOf(context)?.focused ?? true;
    final display = _digits.isNotEmpty ? _digits : '$_value';

    return nocterm.Focusable(
      focused: focused,
      onKeyEvent: _handleKey,
      child: nocterm.Column(
        children: [
          if (component.label != null) nocterm.Text(component.label!),
          nocterm.Text('- $display +'),
        ],
      ),
    );
  }
}
