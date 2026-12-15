/// Transient status messages ("flashes") for Zuraffa TUIs (issue #15).
library;

import 'dart:async';

import 'package:meta/meta.dart';

/// The tone of a [FlashMessage].
enum FlashKind {
  /// Neutral information.
  info,

  /// A write completed.
  success,

  /// A write failed.
  failure,
}

/// One transient status line.
@immutable
class FlashMessage {
  const FlashMessage(
    this.text, {
    this.kind = FlashKind.info,
    this.duration = const Duration(seconds: 2),
  });

  /// The line to render.
  final String text;

  /// The tone the host renders it with.
  final FlashKind kind;

  /// How long the message stays visible; [Duration.zero] keeps it until it is
  /// replaced or [FlashHost.clear] is called.
  final Duration duration;

  @override
  bool operator ==(Object other) =>
      other is FlashMessage &&
      other.text == text &&
      other.kind == kind &&
      other.duration == duration;

  @override
  int get hashCode => Object.hash(text, kind, duration);

  @override
  String toString() => 'FlashMessage($text, kind: $kind)';
}

/// The flash host: holds the current [FlashMessage] and notifies listeners.
///
/// A [TuiCommand] feeds it on success/failure through its message mappers, and
/// a widget (e.g. `CommandBuilder`) renders [current] while it is live. Each
/// message clears itself after its [FlashMessage.duration] unless a newer one
/// replaces it first; a zero duration stays until [clear].
class FlashHost {
  FlashMessage? _current;
  Timer? _timer;
  final List<void Function()> _listeners = <void Function()>[];
  bool _disposed = false;

  /// The message currently displayed, or `null`.
  FlashMessage? get current => _current;

  /// Whether a message is currently displayed.
  bool get hasMessage => _current != null;

  /// Registers [listener] to run whenever the message changes.
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Removes a listener registered with [addListener].
  void removeListener(void Function() listener) => _listeners.remove(listener);

  /// Shows [message], replacing the current one and restarting its timer.
  void show(FlashMessage message) {
    if (_disposed) return;
    _timer?.cancel();
    _timer = null;
    _current = message;
    if (message.duration > Duration.zero) {
      _timer = Timer(message.duration, clear);
    }
    _notify();
  }

  /// Clears the current message. A no-op after [dispose].
  void clear() {
    if (_disposed) return;
    _timer?.cancel();
    _timer = null;
    if (_current == null) return;
    _current = null;
    _notify();
  }

  /// Releases the host: cancels the pending timer and drops listeners.
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _listeners.clear();
  }

  void _notify() {
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }
}
