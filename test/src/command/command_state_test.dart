import 'package:test/test.dart';
import 'package:zuraffa_tui/src/command/command_state.dart';

String describe(CommandState<int> state) => switch (state) {
  CommandIdle<int>() => 'idle',
  CommandRunning<int>() => 'running',
  CommandSuccess<int>(:final value) => 'success:$value',
  CommandFailure<int>(:final error) => 'failure:$error',
};

void main() {
  group('CommandState sealed family', () {
    test('the switch over the family is exhaustive without a default', () {
      expect(describe(const CommandIdle<int>()), 'idle');
      expect(describe(const CommandRunning<int>()), 'running');
      expect(describe(const CommandSuccess<int>(42)), 'success:42');
      expect(describe(CommandFailure<int>('boom')), 'failure:boom');
    });

    test('idle and running carry no payload and compare by type', () {
      expect(const CommandIdle<int>(), const CommandIdle<int>());
      expect(const CommandRunning<int>(), const CommandRunning<int>());
      expect(const CommandIdle<int>(), isNot(const CommandRunning<int>()));
    });

    test('success compares by value', () {
      expect(const CommandSuccess<int>(1), const CommandSuccess<int>(1));
      expect(const CommandSuccess<int>(1), isNot(const CommandSuccess<int>(2)));
    });

    test('failure compares by error', () {
      expect(CommandFailure<int>('a'), CommandFailure<int>('a'));
      expect(CommandFailure<int>('a'), isNot(CommandFailure<int>('b')));
    });

    test('helpers read the payload without a cast', () {
      expect(const CommandIdle<int>().valueOrNull, isNull);
      expect(const CommandRunning<int>().valueOrNull, isNull);
      expect(const CommandSuccess<int>(7).valueOrNull, 7);
      expect(CommandFailure<int>('x').valueOrNull, isNull);
      expect(CommandFailure<int>('x').errorOrNull, 'x');
      expect(const CommandSuccess<int>(7).errorOrNull, isNull);
      expect(const CommandRunning<int>().isRunning, isTrue);
      expect(const CommandIdle<int>().isRunning, isFalse);
    });
  });
}
