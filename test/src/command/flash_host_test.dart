import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';
import 'package:zuraffa_tui/src/command/flash_host.dart';

void main() {
  group('FlashHost', () {
    test('shows the latest message and notifies listeners', () {
      final host = FlashHost();
      var notifications = 0;
      host.addListener(() => notifications++);

      host.show(const FlashMessage('saved'));
      expect(host.current!.text, 'saved');
      expect(host.hasMessage, isTrue);

      host.show(const FlashMessage('overwritten', kind: FlashKind.failure));
      expect(host.current!.text, 'overwritten');
      expect(host.current!.kind, FlashKind.failure);
      expect(notifications, 2);
    });

    test('a message with a duration clears itself', () {
      fakeAsync((async) {
        final host = FlashHost();
        host.show(
          const FlashMessage('transient', duration: Duration(seconds: 2)),
        );
        expect(host.current, isNotNull);

        async.elapse(const Duration(seconds: 1));
        expect(host.current, isNotNull);

        async.elapse(const Duration(seconds: 2));
        expect(host.current, isNull);
      });
    });

    test('a zero duration stays until replaced or cleared', () {
      fakeAsync((async) {
        final host = FlashHost();
        host.show(const FlashMessage('sticky', duration: Duration.zero));
        async.elapse(const Duration(minutes: 5));
        expect(host.current!.text, 'sticky');
        host.clear();
        expect(host.current, isNull);
      });
    });

    test('a newer message cancels the older clear timer', () {
      fakeAsync((async) {
        final host = FlashHost();
        host.show(const FlashMessage('first', duration: Duration(seconds: 1)));
        async.elapse(const Duration(milliseconds: 500));
        host.show(const FlashMessage('second', duration: Duration(seconds: 1)));
        async.elapse(const Duration(milliseconds: 600));
        expect(host.current!.text, 'second');
        async.elapse(const Duration(milliseconds: 500));
        expect(host.current, isNull);
      });
    });

    test('dispose cancels the pending timer', () {
      fakeAsync((async) {
        final host = FlashHost();
        host.show(const FlashMessage('bye', duration: Duration(seconds: 1)));
        host.dispose();
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('clear after dispose is a no-op', () {
      final host = FlashHost();
      var notifications = 0;
      host.addListener(() => notifications++);
      host.show(const FlashMessage('sticky', duration: Duration.zero));
      notifications = 0;

      host.dispose();
      host.clear();

      expect(notifications, 0);
    });
  });
}
