/// Bridges the v8 signal graph to nocterm rebuilds (ZFC-004).
library;

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:zuraffa_core/runtime.dart';

/// Rebuilds its subtree whenever a [ZfaSignal] read by [builder] changes.
///
/// [builder] runs inside a [ZfaEffect] owned by this component, so every
/// `signal.value` it reads subscribes automatically: writing that signal
/// re-runs the builder and rebuilds the widget. The effect is disposed with
/// the component, so no subscription outlives the widget.
///
/// ```dart
/// SignalBuilder(
///   builder: (_) => Text('pending: ${registry.pending.value}'),
/// )
/// ```
///
/// The builder must be side-effect free: writing a signal it reads would
/// re-enter it during the same run.
class SignalBuilder extends nocterm.StatefulComponent {
  /// Creates a builder over the signals read by [builder].
  const SignalBuilder({super.key, required this.builder});

  /// Builds the child; reads of signal values subscribe this builder.
  final nocterm.Component Function(nocterm.BuildContext context) builder;

  @override
  nocterm.State<SignalBuilder> createState() => _SignalBuilderState();
}

class _SignalBuilderState extends nocterm.State<SignalBuilder> {
  ZfaEffect? _effect;
  nocterm.Component? _child;

  void _track() {
    final child = component.builder(context);
    final changed = child != _child;
    _child = child;
    if (_isFirstRun) {
      _isFirstRun = false;
      return;
    }
    if (changed && mounted) setState(() {});
  }

  bool _isFirstRun = true;

  @override
  void didUpdateComponent(SignalBuilder oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (!identical(oldComponent.builder, component.builder)) {
      // Rebuild the effect on the next build so a new builder subscribes to
      // exactly what it reads; no setState during the update itself.
      _effect?.dispose();
      _effect = null;
      _isFirstRun = true;
    }
  }

  @override
  void dispose() {
    _effect?.dispose();
    _effect = null;
    super.dispose();
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    _effect ??= ZfaEffect(this, _track);
    // Inside a zfaBatch the effect's first run is deferred, so _child is
    // still null here: call the builder once eagerly instead of asserting.
    return _child ??= component.builder(context);
  }
}
