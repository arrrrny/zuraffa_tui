import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/command/command_state.dart';
import 'package:zuraffa_tui/src/command/flash_host.dart';
import 'package:zuraffa_tui/src/command/tui_command.dart';
import 'package:zuraffa_tui/src/widgets/command_builder.dart';

import '../../helpers/tui_harness.dart';

class _CountingFlashNotifier extends FlashNotifier {
  int added = 0;
  int removed = 0;

  @override
  void addListener(void Function() listener) {
    added++;
    super.addListener(listener);
  }

  @override
  void removeListener(void Function() listener) {
    removed++;
    super.removeListener(listener);
  }
}

class _CountingCommand extends TuiCommand<int> {
  _CountingCommand() : super(action: (_) async => 1);

  int added = 0;
  int removed = 0;

  @override
  void addListener(void Function() listener) {
    added++;
    super.addListener(listener);
  }

  @override
  void removeListener(void Function() listener) {
    removed++;
    super.removeListener(listener);
  }
}

/// Mounts [first], then [second] once the test calls the swap callback it
/// hands to [onReady] — the parent rebuild that drives `didUpdateComponent`.
class _SwapProbe extends nocterm.StatefulComponent {
  const _SwapProbe({
    required this.first,
    required this.second,
    required this.onReady,
  });

  final nocterm.Component first;
  final nocterm.Component second;
  final void Function(void Function() swap) onReady;

  @override
  nocterm.State<_SwapProbe> createState() => _SwapProbeState();
}

class _SwapProbeState extends nocterm.State<_SwapProbe> {
  bool _second = false;

  @override
  void initState() {
    super.initState();
    component.onReady(() => setState(() => _second = true));
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) =>
      _second ? component.second : component.first;
}

nocterm.Component _stateLabel(
  nocterm.BuildContext context,
  CommandState<int> state,
) => switch (state) {
  CommandIdle<int>() => const nocterm.Text('idle'),
  CommandRunning<int>() => const nocterm.Text('running'),
  CommandSuccess<int>(:final value) => nocterm.Text('ok $value'),
  CommandFailure<int>(:final error) => nocterm.Text('err $error'),
};

void main() {
  group('CommandBuilder (issue #15)', () {
    test('renders idle, running and success in order', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 6));
      addTearDown(harness.dispose);
      final completer = Completer<int>();
      final command = TuiCommand<int>(action: (_) => completer.future);

      await harness.mount(
        CommandBuilder<int>(command: command, builder: _stateLabel),
      );
      expect(harness.lastFrameText, contains('idle'));

      final running = command.run();
      await harness.pumpAndSettle();
      expect(command.state, isA<CommandRunning<int>>());
      // No custom running builder: the default indeterminate progress bar.
      expect(harness.lastFrameText, contains('█'));

      completer.complete(3);
      await running;
      await harness.pumpAndSettle();
      expect(harness.lastFrameText, contains('ok 3'));
    });

    test('renders the failure state', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 6));
      addTearDown(harness.dispose);
      final command = TuiCommand<int>(
        action: (_) async => throw StateError('boom'),
      );

      await harness.mount(
        CommandBuilder<int>(command: command, builder: _stateLabel),
      );
      await command.run();
      await harness.pumpAndSettle();

      expect(harness.lastFrameText, contains('err Bad state: boom'));
    });

    test('a custom running builder replaces the default progress', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 6));
      addTearDown(harness.dispose);
      final completer = Completer<int>();
      final command = TuiCommand<int>(action: (_) => completer.future);

      await harness.mount(
        CommandBuilder<int>(
          command: command,
          builder: _stateLabel,
          running: (_) => const nocterm.Text('working…'),
        ),
      );
      unawaited(command.run());
      await harness.pumpAndSettle();

      expect(harness.lastFrameText, contains('working…'));
      completer.complete(1);
      await harness.pumpAndSettle();
    });

    test('renders the live flash message above the settled state', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 6));
      addTearDown(harness.dispose);
      final flash = FlashNotifier();
      addTearDown(flash.dispose);
      final command = TuiCommand<int>(action: (_) async => 1);

      await harness.mount(
        CommandBuilder<int>(
          command: command,
          builder: _stateLabel,
          flash: flash,
        ),
      );
      await command.run();
      await harness.pumpAndSettle();

      flash.show(const FlashNotice('saved!', kind: FlashKind.success));
      await harness.pumpAndSettle();

      expect(harness.lastFrameText, contains('saved!'));
      expect(harness.lastFrameText, contains('ok 1'));
    });

    test('didUpdateComponent re-binds to the new command and flash', () async {
      final harness = TuiHarness(size: const nocterm.Size(40, 6));
      addTearDown(harness.dispose);
      final commandA = _CountingCommand();
      final commandB = _CountingCommand();
      final flashA = _CountingFlashNotifier();
      final flashB = _CountingFlashNotifier();
      addTearDown(flashA.dispose);
      addTearDown(flashB.dispose);
      late void Function() swap;

      await harness.mount(
        _SwapProbe(
          first: CommandBuilder<int>(
            command: commandA,
            flash: flashA,
            builder: _stateLabel,
          ),
          second: CommandBuilder<int>(
            command: commandB,
            flash: flashB,
            builder: _stateLabel,
          ),
          onReady: (fn) => swap = fn,
        ),
      );
      expect(commandA.added, 1);
      expect(flashA.added, 1);

      swap();
      await harness.pumpAndSettle();

      expect(commandA.removed, 1);
      expect(flashA.removed, 1);
      expect(commandB.added, 1);
      expect(flashB.added, 1);
    });

    test('unsubscribes from the command when unmounted', () async {
      final completer = Completer<int>();
      final command = TuiCommand<int>(action: (_) => completer.future);
      final harness = TuiHarness(size: const nocterm.Size(40, 6));
      await harness.mount(
        CommandBuilder<int>(command: command, builder: _stateLabel),
      );
      final running = command.run();
      await harness.pumpAndSettle();
      harness.dispose();

      // No listener is left behind, so settling the command after the widget
      // is gone does not throw from a disposed state.
      completer.complete(1);
      await running;
      expect(command.state, const CommandSuccess<int>(1));
    });
  });
}
