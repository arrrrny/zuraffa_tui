/// The TUI composition unit for the Zuraffa v8 bootstrap.
///
/// `TuiModule` is a [ZfaModule] descriptor, not a service locator: it owns
/// the TUI session's three bootstrap phases and exposes the capability ports
/// (theme, key bindings, TTY guard) it was constructed with. Every port is
/// injected through the constructor — there is no `GetIt` registry and no
/// `ZuraffaDIContainer` (v8 removed the global locator).
library;

import 'package:zuraffa_core/durable.dart';
import 'package:zuraffa_core/runtime.dart';

import '../edge/tty_guard.dart';
import '../input/key_bindings.dart';
import '../theme/theme.dart';

/// The TUI runtime as a [ZfaModule].
///
/// ```dart
/// final module = TuiModule(
///   theme: ZuraffaTuiTheme.defaultTheme(),
///   keys: KeyBindings.defaults(),
/// );
/// ```
///
/// The module registers no entity descriptors and configures no store
/// adapters: a TUI has no durable entities of its own. Its [start] enforces
/// the non-TTY contract (unless [requireTty] is `false`) and returns the
/// typed failure instead of throwing; [stop] is idempotent.
class TuiModule extends ZfaModule {
  TuiModule({
    ZuraffaTuiTheme? theme,
    KeyBindings? keys,
    TtyGuard ttyGuard = const TtyGuard(),
    bool requireTty = true,
  }) : _theme = theme ?? ZuraffaTuiTheme.defaultTheme(),
       _keys = keys ?? KeyBindings.defaults(),
       _ttyGuard = ttyGuard,
       _requireTty = requireTty;

  final ZuraffaTuiTheme _theme;
  final KeyBindings _keys;
  final TtyGuard _ttyGuard;
  final bool _requireTty;

  bool _started = false;
  bool _stopped = false;

  /// The theme this module injects into the session.
  ZuraffaTuiTheme get theme => _theme;

  /// The key bindings this module injects into the session.
  KeyBindings get keys => _keys;

  /// Whether [start] has completed successfully (and [stop] has not run).
  bool get isStarted => _started;

  @override
  String get id => 'zuraffa_tui';

  @override
  Set<String> get dependsOn => const <String>{};

  @override
  void registerDescriptors(ZfaTypeRegistry registry) {
    // A TUI owns no durable entities: nothing to register before recovery.
  }

  @override
  void configure(ZfaBootstrapBuilder builder) {
    // No store adapters, failure classifiers or reaction registrars: the TUI
    // is a presentation surface over the app's already-configured kernel.
  }

  @override
  Future<Result<void, AppFailure>> start(ZfaContext context) async {
    if (_started) return const Ok<void, AppFailure>(null);
    try {
      context.throwIfCancelled();
      if (_requireTty) _ttyGuard.requireTty();
    } on ZfaContextAbortedException catch (aborted) {
      return Err<void, AppFailure>(aborted.failure);
    } on TuiNonTtyException catch (error) {
      return Err<void, AppFailure>(
        AppFailure.policyDenied(message: error.message, code: 'tui.non_tty'),
      );
    } on TuiException catch (error) {
      return Err<void, AppFailure>(
        AppFailure.unexpected(message: error.message, code: 'tui.engine_init'),
      );
    }
    _started = true;
    _stopped = false;
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    _started = false;
  }
}
