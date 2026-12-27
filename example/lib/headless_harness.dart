/// Self-contained headless virtual terminal harness for the `zuraffa_tui`
/// example verification suite.
///
/// Mirrors the package's `NoctermTestBinding` usage without importing from
/// `../test/`, so `example/` stays completely standalone and pub.dev-compliant.
library;

import 'package:nocterm_plus/nocterm.dart' as nocterm;

/// Deterministic virtual clock used by [ExampleHarness].
class ExampleClock {
  Duration _elapsed = Duration.zero;

  /// Total virtual time elapsed since creation.
  Duration get elapsed => _elapsed;

  /// Advances the clock forward by [duration].
  void advance(Duration duration) {
    if (duration.isNegative) {
      throw ArgumentError.value(
        duration,
        'duration',
        'The virtual clock cannot go backwards',
      );
    }
    _elapsed += duration;
  }
}

class _ExampleBinding extends nocterm.NoctermTestBinding {
  // ignore: use_super_parameters
  _ExampleBinding({required nocterm.Size size, required this.clock})
    : _size = size,
      super(size: size);

  final ExampleClock clock;
  nocterm.Size _size;

  @override
  nocterm.Size get size => _size;

  void resize(nocterm.Size newSize) => _size = newSize;

  @override
  void handleBeginFrame(Duration rawTimeStamp) {
    super.handleBeginFrame(clock.elapsed);
  }
}

/// Headless virtual terminal harness for offline verification.
class ExampleHarness {
  factory ExampleHarness({nocterm.Size size = const nocterm.Size(80, 24)}) {
    final clock = ExampleClock();
    return ExampleHarness._(_ExampleBinding(size: size, clock: clock), clock);
  }

  ExampleHarness._(this._binding, this.clock);

  final _ExampleBinding _binding;
  final List<String> _frames = <String>[];

  /// The deterministic virtual clock driving frame timestamps.
  final ExampleClock clock;

  static const Map<String, nocterm.LogicalKey> _namedKeys =
      <String, nocterm.LogicalKey>{
        'enter': nocterm.LogicalKey.enter,
        'return': nocterm.LogicalKey.enter,
        'escape': nocterm.LogicalKey.escape,
        'esc': nocterm.LogicalKey.escape,
        'tab': nocterm.LogicalKey.tab,
        'backspace': nocterm.LogicalKey.backspace,
        'delete': nocterm.LogicalKey.delete,
        'space': nocterm.LogicalKey.space,
        'up': nocterm.LogicalKey.arrowUp,
        'arrowup': nocterm.LogicalKey.arrowUp,
        'down': nocterm.LogicalKey.arrowDown,
        'arrowdown': nocterm.LogicalKey.arrowDown,
        'left': nocterm.LogicalKey.arrowLeft,
        'arrowleft': nocterm.LogicalKey.arrowLeft,
        'right': nocterm.LogicalKey.arrowRight,
        'arrowright': nocterm.LogicalKey.arrowRight,
        'home': nocterm.LogicalKey.home,
        'end': nocterm.LogicalKey.end,
        'pageup': nocterm.LogicalKey.pageUp,
        'pagedown': nocterm.LogicalKey.pageDown,
      };

  static final Map<nocterm.LogicalKey, String> _keyCharacters =
      <nocterm.LogicalKey, String>{
        nocterm.LogicalKey.enter: '\n',
        nocterm.LogicalKey.tab: '\t',
        nocterm.LogicalKey.space: ' ',
      };

  /// Current virtual terminal size.
  nocterm.Size get size => _binding.size;

  /// Number of rendered frames.
  int get frameCount => _binding.frameCount;

  /// Last rendered frame as plain text.
  String get lastFrameText {
    final buffer = _binding.lastBuffer;
    if (buffer == null) {
      throw StateError('No frame rendered yet. Call mount() or pump() first.');
    }
    final lines = <String>[];
    for (var y = 0; y < buffer.height; y++) {
      final line = StringBuffer();
      for (var x = 0; x < buffer.width; x++) {
        final cell = buffer.getCell(x, y);
        // Skip the trailing half of a wide glyph so text reads cleanly.
        if (cell.char == '\u200B') continue;
        line.write(cell.char);
      }
      lines.add(line.toString().trimRight());
    }
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines.join('\n');
  }

  /// Mounts [component] and renders the first frame.
  Future<void> mount(nocterm.Component component) async {
    _binding.attachRootComponent(component);
    await pump();
  }

  /// Renders one frame, optionally advancing [clock] by [duration] first.
  Future<void> pump([Duration? duration]) async {
    if (duration != null) clock.advance(duration);
    await _binding.pump();
    _frames.add(lastFrameText);
  }

  /// Pumps frames until nothing is scheduled.
  Future<void> pumpAndSettle({
    Duration step = const Duration(milliseconds: 100),
    int maxIterations = 20,
  }) async {
    await pump();
    var iterations = 0;
    while (_binding.hasScheduledFrame) {
      if (iterations >= maxIterations) {
        throw StateError('pumpAndSettle exceeded $maxIterations frames.');
      }
      iterations++;
      await pump(step);
    }
  }

  /// Delivers [text] as one key event per rune.
  Future<void> type(String text) async {
    for (final rune in text.runes) {
      final character = String.fromCharCode(rune);
      _binding.sendKeyboardEvent(
        nocterm.KeyboardEvent(
          logicalKey:
              nocterm.LogicalKey.fromCharacter(character) ??
              nocterm.LogicalKey(rune, 'char($character)'),
          character: character,
        ),
      );
      await pump();
    }
  }

  /// Delivers a single named or logical key press.
  Future<void> press(
    Object key, {
    bool shift = false,
    bool ctrl = false,
  }) async {
    final logicalKey = key is nocterm.LogicalKey
        ? key
        : _namedKeys[key.toString().toLowerCase()];
    if (logicalKey == null) {
      throw ArgumentError.value(key, 'key', 'Unknown key name');
    }
    _binding.sendKeyboardEvent(
      nocterm.KeyboardEvent(
        logicalKey: logicalKey,
        character: _keyCharacters[logicalKey],
        modifiers: nocterm.ModifierKeys(shift: shift, ctrl: ctrl),
      ),
    );
    await pump();
  }

  /// Dispatches a mouse event into the virtual terminal.
  Future<void> sendMouse(nocterm.MouseEvent event) async {
    _binding.sendMouseEvent(event);
    await pump();
  }

  /// Resizes the virtual terminal without unmounting the tree.
  Future<void> resize(int width, int height) async {
    _binding.resize(nocterm.Size(width.toDouble(), height.toDouble()));
    await pump();
  }

  /// Shuts down the binding so another harness may be created.
  void dispose() {
    _binding.shutdown();
  }
}

/// Runs [body] with a scoped [ExampleHarness] and guarantees teardown.
Future<void> withHarness(
  Future<void> Function(ExampleHarness harness) body, {
  nocterm.Size size = const nocterm.Size(80, 24),
}) async {
  final harness = ExampleHarness(size: size);
  try {
    await body(harness);
  } finally {
    harness.dispose();
  }
}
