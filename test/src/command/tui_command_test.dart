import 'dart:async';

import 'package:test/test.dart';
import 'package:zuraffa_core/runtime.dart';
import 'package:zuraffa_tui/src/command/command_registry.dart';
import 'package:zuraffa_tui/src/command/command_state.dart';
import 'package:zuraffa_tui/src/command/flash_host.dart';
import 'package:zuraffa_tui/src/command/tui_command.dart';

void main() {
  group('TuiCommand state transitions', () {
    test('idle -> running -> success, notifying listeners', () async {
      final completer = Completer<int>();
      final command = TuiCommand<int>(action: (_) => completer.future);
      final seen = <CommandState<int>>[];
      command.addListener(() => seen.add(command.state));

      expect(command.state, isA<CommandIdle<int>>());
      final result = command.run();
      expect(command.state, isA<CommandRunning<int>>());
      expect(command.isRunning, isTrue);

      completer.complete(7);
      expect(await result, 7);
      expect(command.state, const CommandSuccess<int>(7));
      expect(seen, [const CommandRunning<int>(), const CommandSuccess<int>(7)]);
    });

    test(
      'a throwing action lands in failure with the error retained',
      () async {
        final command = TuiCommand<int>(
          action: (_) async => throw StateError('nope'),
        );
        final result = await command.run();
        expect(result, isNull);
        final state = command.state;
        expect(state, isA<CommandFailure<int>>());
        expect((state as CommandFailure<int>).error, isA<StateError>());
      },
    );

    test('a new run from idle starts a fresh generation', () async {
      var calls = 0;
      final command = TuiCommand<int>(action: (_) async => ++calls);
      expect(await command.run(), 1);
      expect(await command.run(), 2);
      expect(command.state, const CommandSuccess<int>(2));
    });

    test('supports a void action (the common write shape)', () async {
      var ran = false;
      final command = TuiCommand<void>(
        action: (_) async {
          ran = true;
        },
      );
      await command.run();
      expect(ran, isTrue);
      expect(command.state, isA<CommandSuccess<void>>());
    });
  });

  group('TuiCommand re-run policy', () {
    test('ignore (default) drops a re-run while running', () async {
      final first = Completer<int>();
      var calls = 0;
      final command = TuiCommand<int>(
        action: (_) {
          calls++;
          return first.future;
        },
      );

      final running = command.run();
      final second = command.run();

      expect(calls, 1);
      expect(await second, isNull);
      first.complete(1);
      expect(await running, 1);
      expect(command.state, const CommandSuccess<int>(1));
    });

    test('queue runs the re-run after the in-flight run settles', () async {
      final completers = [Completer<int>(), Completer<int>()];
      var calls = 0;
      final command = TuiCommand<int>(
        policy: CommandRunPolicy.queue,
        action: (_) => completers[calls++].future,
      );

      final first = command.run();
      final second = command.run();
      expect(calls, 1);

      completers[0].complete(1);
      expect(await first, 1);
      expect(calls, 2);
      expect(command.state, isA<CommandRunning<int>>());

      completers[1].complete(2);
      expect(await second, 2);
      expect(command.state, const CommandSuccess<int>(2));
    });

    test(
      'a queued re-run is dropped when the in-flight run is cancelled',
      () async {
        final first = Completer<int>();
        var calls = 0;
        final command = TuiCommand<int>(
          policy: CommandRunPolicy.queue,
          action: (_) {
            calls++;
            return first.future;
          },
        );

        final running = command.run();
        final queued = command.run();
        command.cancel();

        expect(await queued, isNull);
        first.complete(1);
        expect(await running, isNull);
        expect(calls, 1);
        expect(command.state, isA<CommandIdle<int>>());
      },
    );
  });

  group('TuiCommand cancellation', () {
    test(
      'cancel stops the UI state and ignores the future completion',
      () async {
        final completer = Completer<int>();
        late CancellationToken token;
        final command = TuiCommand<int>(
          action: (t) {
            token = t;
            return completer.future;
          },
        );

        final running = command.run();
        command.cancel('user left the screen');

        expect(command.state, isA<CommandIdle<int>>());
        expect(token.isCancelled, isTrue);
        expect(token.reason, 'user left the screen');

        completer.complete(9);
        expect(await running, isNull);
        expect(command.state, isA<CommandIdle<int>>());
      },
    );

    test('cancel is a no-op when idle', () {
      final command = TuiCommand<int>(action: (_) async => 1);
      command.cancel();
      expect(command.state, isA<CommandIdle<int>>());
    });

    test('a cancelled action that throws is not surfaced as failure', () async {
      final completer = Completer<int>();
      final command = TuiCommand<int>(action: (_) => completer.future);
      final running = command.run();
      command.cancel();
      completer.completeError(StateError('late'));
      expect(await running, isNull);
      expect(command.state, isA<CommandIdle<int>>());
    });
  });

  group('TuiCommand lifecycle', () {
    test('dispose from a settle listener completes a queued run', () async {
      final first = Completer<int>();
      var calls = 0;
      final command = TuiCommand<int>(
        policy: CommandRunPolicy.queue,
        action: (_) {
          calls++;
          return first.future;
        },
      );
      command.addListener(() {
        if (command.state is CommandSuccess<int>) command.dispose();
      });

      final running = command.run();
      final queued = command.run();
      first.complete(1);

      expect(await running, 1);
      expect(await queued, isNull);
      expect(calls, 1);
      expect(command.state, const CommandSuccess<int>(1));
    });

    test(
      'a throwing mapper does not escape run() or stall the queue',
      () async {
        final flash = FlashNotifier();
        addTearDown(flash.dispose);
        final completers = [Completer<int>(), Completer<int>()];
        var calls = 0;
        final command = TuiCommand<int>(
          policy: CommandRunPolicy.queue,
          flash: flash,
          successMessage: (_) => throw StateError('mapper boom'),
          action: (_) => completers[calls++].future,
        );

        final first = command.run();
        final second = command.run();
        completers[0].complete(1);

        expect(await first, 1);
        expect(calls, 2);
        expect(flash.current, isNull);

        completers[1].complete(2);
        expect(await second, 2);
        expect(command.state, const CommandSuccess<int>(2));
      },
    );

    test('token is the in-flight token, null once settled', () async {
      final completer = Completer<int>();
      final command = TuiCommand<int>(action: (_) => completer.future);
      final running = command.run();
      expect(command.token, isNotNull);
      completer.complete(1);
      await running;
      expect(command.token, isNull);
    });

    test('reset returns a settled command to idle', () async {
      final command = TuiCommand<int>(action: (_) async => 1);
      await command.run();
      expect(command.state, const CommandSuccess<int>(1));
      command.reset();
      expect(command.state, isA<CommandIdle<int>>());
    });

    test('reset is a no-op while running', () async {
      final completer = Completer<int>();
      final command = TuiCommand<int>(action: (_) => completer.future);
      final running = command.run();
      command.reset();
      expect(command.state, isA<CommandRunning<int>>());
      completer.complete(1);
      await running;
    });

    test('dispose drops listeners', () async {
      final command = TuiCommand<int>(action: (_) async => 1);
      var notifications = 0;
      command.addListener(() => notifications++);
      command.dispose();
      await command.run();
      expect(notifications, 0);
    });
  });

  group('TuiCommand registry', () {
    test('registers while running and clears on success', () async {
      final registry = TuiCommandRegistry();
      final completer = Completer<int>();
      final command = TuiCommand<int>(
        registry: registry,
        action: (_) => completer.future,
      );

      expect(registry.hasPending, isFalse);
      final running = command.run();
      expect(registry.hasPending, isTrue);
      expect(registry.pendingCount, 1);

      completer.complete(1);
      await running;
      expect(registry.hasPending, isFalse);
    });

    test('tracks several commands and clears each as it settles', () async {
      final registry = TuiCommandRegistry();
      final first = Completer<int>();
      final second = Completer<int>();
      final a = TuiCommand<int>(
        registry: registry,
        action: (_) => first.future,
      );
      final b = TuiCommand<int>(
        registry: registry,
        action: (_) => second.future,
      );

      final runningA = a.run();
      final runningB = b.run();
      expect(registry.pendingCount, 2);
      expect(registry.canQuit, isFalse);

      first.complete(1);
      await runningA;
      expect(registry.pendingCount, 1);
      expect(registry.canQuit, isFalse);

      second.complete(2);
      await runningB;
      expect(registry.canQuit, isTrue);
      expect(registry.pending, isEmpty);
    });

    test('dispose while running unregisters the command', () async {
      final registry = TuiCommandRegistry();
      final completer = Completer<int>();
      final command = TuiCommand<int>(
        registry: registry,
        action: (_) => completer.future,
      );
      final running = command.run();
      expect(registry.hasPending, isTrue);
      command.dispose();
      expect(registry.hasPending, isFalse);
      completer.complete(1);
      await running;
    });

    test('clears on failure and on cancel', () async {
      final registry = TuiCommandRegistry();
      final failing = TuiCommand<int>(
        registry: registry,
        action: (_) async => throw StateError('x'),
      );
      await failing.run();
      expect(registry.hasPending, isFalse);

      final completer = Completer<int>();
      final cancelled = TuiCommand<int>(
        registry: registry,
        action: (_) => completer.future,
      );
      final running = cancelled.run();
      expect(registry.hasPending, isTrue);
      cancelled.cancel();
      expect(registry.hasPending, isFalse);
      completer.complete(1);
      await running;
    });
  });

  group('TuiCommand flash', () {
    test(
      'failure is fed to the flash host through the message mapper',
      () async {
        final flash = FlashNotifier();
        final command = TuiCommand<int>(
          flash: flash,
          failureMessage: (error) => 'save failed: $error',
          action: (_) async => throw StateError('disk full'),
        );

        await command.run();

        expect(flash.current, isNotNull);
        expect(flash.current!.text, 'save failed: Bad state: disk full');
        expect(flash.current!.kind, FlashKind.failure);
      },
    );

    test('success is flashed when a success mapper is supplied', () async {
      final flash = FlashNotifier();
      final command = TuiCommand<int>(
        flash: flash,
        successMessage: (value) => 'saved $value',
        action: (_) async => 3,
      );

      await command.run();

      expect(flash.current!.text, 'saved 3');
      expect(flash.current!.kind, FlashKind.success);
    });

    test('no mapper means no flash', () async {
      final flash = FlashNotifier();
      final command = TuiCommand<int>(
        flash: flash,
        action: (_) async => throw StateError('quiet'),
      );

      await command.run();

      expect(flash.current, isNull);
    });
  });
}
