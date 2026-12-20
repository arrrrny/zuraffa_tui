import 'package:test/test.dart';
import 'package:zuraffa_core/durable.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/edge/tty_guard.dart';
import 'package:zuraffa_tui/src/input/key_bindings.dart';
import 'package:zuraffa_tui/src/module/tui_module.dart';
import 'package:zuraffa_tui/src/theme/theme.dart';

/// A [TtyGuard] that always reports a non-interactive terminal, so the
/// non-TTY mapping is tested independently of the runner's stdout.
class _NonTtyGuard extends TtyGuard {
  const _NonTtyGuard();

  @override
  void requireTty() => throw const TuiNonTtyException('no tty');
}

void main() {
  group('TuiModule (ZfaModule, v8)', () {
    test('exposes a stable id and no dependencies', () {
      final module = TuiModule(requireTty: false);
      expect(module.id, 'zuraffa_tui');
      expect(module.dependsOn, isEmpty);
    });

    test('injects the constructor-supplied ports', () {
      final theme = ZuraffaTuiThemeDefaults.defaultTheme();
      final keys = KeyBindingsBehavior.defaults();
      final module = TuiModule(theme: theme, keys: keys, requireTty: false);

      expect(module.theme, same(theme));
      expect(module.keys, same(keys));
    });

    test('registerDescriptors and configure are no-ops for a TUI', () {
      final module = TuiModule(requireTty: false);
      expect(
        () => module.registerDescriptors(ZfaTypeRegistry()),
        returnsNormally,
      );
      expect(() => module.configure(ZfaBootstrapBuilder()), returnsNormally);
    });

    test('start returns Ok when the TTY gate is satisfied', () async {
      final module = TuiModule(requireTty: false);
      final result = await module.start(ZfaContext.root());

      expect(result.isOk, isTrue);
      expect(module.isStarted, isTrue);
    });

    test('start maps a non-TTY host to a policyDenied failure', () async {
      // Inject the non-TTY failure instead of reading the ambient stdout: the
      // test runner pipes stdout here, but under a real TTY the default guard
      // would pass and this test would fail.
      final module = TuiModule(ttyGuard: const _NonTtyGuard());
      final result = await module.start(ZfaContext.root());

      expect(result.isErr, isTrue);
      expect(result.errorOrNull, isA<PolicyDeniedFailure>());
      expect(result.errorOrNull!.code, 'tui.non_tty');
      expect(module.isStarted, isFalse);
    });

    test('start on a cancelled context returns the typed abort', () async {
      final context = ZfaContext.root();
      context.cancellation.cancel('operator quit');
      final module = TuiModule(requireTty: false);

      final result = await module.start(context);

      expect(result.isErr, isTrue);
      expect(result.errorOrNull, isA<CancelledFailure>());
    });

    test('start is idempotent and stop is idempotent', () async {
      final module = TuiModule(requireTty: false);
      final context = ZfaContext.root();

      expect((await module.start(context)).isOk, isTrue);
      expect((await module.start(context)).isOk, isTrue);
      expect(module.isStarted, isTrue);

      await module.stop();
      expect(module.isStarted, isFalse);
      await module.stop();
      expect(module.isStarted, isFalse);
    });

    test('stop before start is safe (partial start teardown)', () async {
      final module = TuiModule(requireTty: false);
      await module.stop();
      expect(module.isStarted, isFalse);
    });
  });
}
