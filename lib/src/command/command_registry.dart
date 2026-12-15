/// The pending-command registry for Zuraffa TUIs (issue #15).
///
/// A [TuiCommand] registers itself here while a run is in flight and
/// unregisters when it settles or is cancelled, so the app can refuse to quit
/// while a write is pending:
///
/// ```dart
/// final writes = TuiCommandRegistry();
/// final save = TuiCommand<void>(registry: writes, action: (_) => repo.save());
/// final app = TuiApp(commands: writes, onExitAtRoot: () => exit(0));
/// ```
library;

/// Tracks the commands whose writes are currently in flight.
///
/// Registration is by object identity: the same command is counted once no
/// matter how many listeners or widgets observe it.
class TuiCommandRegistry {
  final Set<Object> _pending = <Object>{};

  /// Whether at least one write is in flight.
  bool get hasPending => _pending.isNotEmpty;

  /// Whether the app may quit: no write is in flight.
  bool get canQuit => !hasPending;

  /// How many writes are in flight.
  int get pendingCount => _pending.length;

  /// The pending commands, unmodifiable.
  List<Object> get pending => List<Object>.unmodifiable(_pending);

  /// Marks [command] as in flight.
  void register(Object command) => _pending.add(command);

  /// Marks [command] as settled. Unknown entries are ignored, so a double
  /// unregister (settle after cancel) is safe.
  void unregister(Object command) => _pending.remove(command);
}
