import 'dart:io';

import 'package:nocterm_plus/nocterm.dart';
import 'package:test/test.dart';

import 'project_root.dart';

/// A deterministic virtual clock used by [TuiHarness].
///
/// Every frame the harness renders is timestamped with [elapsed] instead of
/// wall time, so tickers, animations and anything else that reads the frame
/// timestamp advance only when a test calls [advance] (directly or through
/// `harness.pump(duration)`).
class FakeClock {
  Duration _elapsed = Duration.zero;

  /// Total virtual time elapsed since the clock was created.
  Duration get elapsed => _elapsed;

  /// Moves the clock forward by [duration].
  void advance(Duration duration) {
    if (duration.isNegative) {
      throw ArgumentError.value(
        duration,
        'duration',
        'The fake clock cannot go backwards',
      );
    }
    _elapsed += duration;
  }
}

/// Test binding that adds resize and a fake frame clock to nocterm's
/// [NoctermTestBinding].
///
/// Both capabilities ride on virtual dispatch of public members:
///
/// * [size] is read by the binding's frame callback through the getter, so
///   overriding it with a mutable field relayouts the tree at a new size
///   without remounting it (widget state survives a resize).
/// * [handleBeginFrame] receives the wall-clock timestamp from `pump`; the
///   override discards it and forwards the fake clock instead, which is what
///   tickers and animations consume.
class _HarnessBinding extends NoctermTestBinding {
  // `size` is also stored (mutably, for resize), so it cannot be a super
  // parameter: a super parameter is not readable in the initializer list.
  // ignore: use_super_parameters
  _HarnessBinding({required Size size, required this.clock})
    : _size = size,
      super(size: size);

  final FakeClock clock;
  Size _size;

  @override
  Size get size => _size;

  void resize(Size newSize) => _size = newSize;

  @override
  void handleBeginFrame(Duration rawTimeStamp) {
    super.handleBeginFrame(clock.elapsed);
  }
}

/// A virtual terminal harness for testing Zuraffa TUI frames.
///
/// [TuiHarness] mounts a component tree in a headless virtual terminal of a
/// given size, renders frames on demand and exposes the result as text
/// ([lastFrameText]) or as the raw cell grid ([lastFrameCells]). On top of
/// nocterm's tester it adds:
///
/// * scripted input through [type] and [press];
/// * resize through [resize] (state survives, the tree just relayouts);
/// * a [FakeClock] every frame is timestamped with, so ticks are
///   deterministic.
///
/// Golden snapshots live in `test/goldens/<name>.txt`; [expectGolden] writes
/// them when `UPDATE_GOLDENS=1` is set and compares byte-exactly otherwise:
///
/// ```sh
/// UPDATE_GOLDENS=1 dart test test/src/widgets/golden_widgets_test.dart
/// dart test test/src/widgets/golden_widgets_test.dart
/// ```
class TuiHarness {
  factory TuiHarness({Size size = const Size(80, 24)}) {
    final clock = FakeClock();
    return TuiHarness._(_HarnessBinding(size: size, clock: clock), clock);
  }

  TuiHarness._(this._binding, this.clock);

  final _HarnessBinding _binding;
  final List<String> _frames = [];

  /// The virtual clock every frame is timestamped with.
  final FakeClock clock;

  static const Map<String, LogicalKey> _namedKeys = {
    'enter': LogicalKey.enter,
    'return': LogicalKey.enter,
    'escape': LogicalKey.escape,
    'esc': LogicalKey.escape,
    'tab': LogicalKey.tab,
    'backspace': LogicalKey.backspace,
    'delete': LogicalKey.delete,
    'space': LogicalKey.space,
    'up': LogicalKey.arrowUp,
    'arrowup': LogicalKey.arrowUp,
    'down': LogicalKey.arrowDown,
    'arrowdown': LogicalKey.arrowDown,
    'left': LogicalKey.arrowLeft,
    'arrowleft': LogicalKey.arrowLeft,
    'right': LogicalKey.arrowRight,
    'arrowright': LogicalKey.arrowRight,
    'home': LogicalKey.home,
    'end': LogicalKey.end,
    'pageup': LogicalKey.pageUp,
    'pagedown': LogicalKey.pageDown,
  };

  /// The current virtual terminal size.
  Size get size => _binding.size;

  /// How many frames have been rendered so far.
  int get frameCount => _binding.frameCount;

  /// Every rendered frame, oldest first, in [lastFrameText] form.
  List<String> get frames => List<String>.unmodifiable(_frames);

  /// The last rendered frame as text.
  ///
  /// Lines are right-trimmed and trailing blank lines dropped, so the text is
  /// exactly the visible frame content. A wide glyph's continuation cell is
  /// written as a space, so every character sits at its terminal column and
  /// string offsets match the cell grid.
  String get lastFrameText {
    final buffer = _requireBuffer();
    final lines = <String>[];
    for (var y = 0; y < buffer.height; y++) {
      final line = StringBuffer();
      for (var x = 0; x < buffer.width; x++) {
        final cell = buffer.getCell(x, y);
        line.write(cell.char == '\u200B' ? ' ' : cell.char);
      }
      lines.add(line.toString().trimRight());
    }
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines.join('\n');
  }

  /// The last rendered frame as a cell grid: `cells[y][x]` carries the
  /// character and style painted at that terminal position.
  List<List<Cell>> get lastFrameCells {
    final buffer = _requireBuffer();
    return List<List<Cell>>.unmodifiable([
      for (var y = 0; y < buffer.height; y++)
        List<Cell>.unmodifiable([
          for (var x = 0; x < buffer.width; x++) buffer.getCell(x, y),
        ]),
    ]);
  }

  Buffer _requireBuffer() {
    final buffer = _binding.lastBuffer;
    if (buffer == null) {
      throw StateError(
        'No frame has been rendered yet. Call mount() or pump() first.',
      );
    }
    return buffer;
  }

  /// Mounts [component] as the root of the virtual terminal and renders the
  /// first frame.
  Future<void> mount(Component component) async {
    _binding.attachRootComponent(component);
    await pump();
  }

  /// Renders one frame, optionally advancing the fake clock by [duration]
  /// first.
  Future<void> pump([Duration? duration]) async {
    if (duration != null) {
      clock.advance(duration);
    }
    await _binding.pump();
    _frames.add(lastFrameText);
  }

  /// Pumps frames until nothing is scheduled, advancing the fake clock by
  /// [step] per frame.
  Future<void> pumpAndSettle({
    Duration step = const Duration(milliseconds: 100),
    int maxIterations = 20,
  }) async {
    await pump();
    var iterations = 0;
    while (_binding.hasScheduledFrame) {
      if (iterations >= maxIterations) {
        throw StateError(
          'pumpAndSettle exceeded $maxIterations frames. '
          'The component tree may be continuously scheduling frames.',
        );
      }
      iterations++;
      await pump(step);
    }
  }

  /// The character the runtime attaches to a key that carries one
  /// (`KeyboardParser`): Enter sends `'\n'`, Tab `'\t'` and Space `' '`;
  /// arrows, Escape, Backspace and the rest carry none.
  static final Map<LogicalKey, String> _keyCharacters = {
    LogicalKey.enter: '\n',
    LogicalKey.tab: '\t',
    LogicalKey.space: ' ',
  };

  /// Delivers [text] as typed characters, exactly as the runtime does: one
  /// keyboard event per rune (a surrogate pair arrives as one character,
  /// never as two), each pumped before the next so a widget rebuilds between
  /// keys the way it does in a real terminal.
  Future<void> type(String text) async {
    for (final rune in text.runes) {
      final character = String.fromCharCode(rune);
      _binding.sendKeyboardEvent(
        KeyboardEvent(
          logicalKey:
              LogicalKey.fromCharacter(character) ??
              LogicalKey(rune, 'char($character)'),
          character: character,
        ),
      );
      await pump();
    }
  }

  /// Delivers one key press and renders the resulting frame.
  ///
  /// [key] is a [LogicalKey] or a case-insensitive key name (`'Enter'`,
  /// `'ArrowDown'`, `'Escape'`, ...).
  Future<void> press(Object key) async {
    final logicalKey = _resolveKey(key);
    _binding.sendKeyboardEvent(
      KeyboardEvent(
        logicalKey: logicalKey,
        character: _keyCharacters[logicalKey],
      ),
    );
    await pump();
  }

  LogicalKey _resolveKey(Object key) {
    if (key is LogicalKey) return key;
    if (key is String) {
      final resolved = _namedKeys[key.toLowerCase()];
      if (resolved != null) return resolved;
      throw ArgumentError.value(
        key,
        'key',
        'Unknown key name. Pass a LogicalKey or one of: '
            '${_namedKeys.keys.join(', ')}',
      );
    }
    throw ArgumentError.value(
      key,
      'key',
      'Expected a LogicalKey or a key name string',
    );
  }

  /// Resizes the virtual terminal and renders the tree at the new size.
  ///
  /// The mounted tree is kept: only constraints change, so state survives.
  Future<void> resize(int width, int height) async {
    _binding.resize(Size(width.toDouble(), height.toDouble()));
    await pump();
  }

  /// Tears the harness down. Always call this (e.g. through `addTearDown`):
  /// only one binding may be alive at a time.
  void dispose() {
    _binding.shutdown();
  }
}

/// Whether golden files should be rewritten instead of compared.
///
/// Update mode is on when `UPDATE_GOLDENS=1` is set in the environment.
bool get updateGoldens => Platform.environment['UPDATE_GOLDENS'] == '1';

/// Asserts the harness's last frame against `test/goldens/<name>.txt`.
///
/// The golden file holds the frame text plus one trailing newline, so the
/// comparison is byte-exact. With [update] (or `UPDATE_GOLDENS=1`) the file is
/// (re)written instead; [goldenDir] overrides the golden directory (used by
/// the harness's own tests).
Future<void> expectGolden(
  TuiHarness harness,
  String name, {
  String? goldenDir,
  bool? update,
}) async {
  final root = await findPackageRoot('zuraffa_tui');
  final dir = Directory(goldenDir ?? '$root/test/goldens');
  final file = File('${dir.path}/$name.txt');
  final actual = '${harness.lastFrameText}\n';

  if (update ?? updateGoldens) {
    dir.createSync(recursive: true);
    file.writeAsStringSync(actual);
    return;
  }

  if (!file.existsSync()) {
    fail(
      'Missing golden ${file.path}.\n'
      'Run `UPDATE_GOLDENS=1 dart test` to record it.',
    );
  }
  expect(
    actual,
    file.readAsStringSync(),
    reason: 'Frame differs from golden ${file.path}',
  );
}
