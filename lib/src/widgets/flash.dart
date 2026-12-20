/// Transient one-line messages (flash / toast) with severity (issue #11).
///
/// Every operator action needs a one-line verdict: `lane kimi: maxConcurrent
/// = 4`, `could not focus pane X - no herdr tab`, `dependency still open:
/// #859`. [FlashController] holds those messages, [FlashHost] renders the
/// current one at the bottom of the screen.
///
/// ```dart
/// final flash = FlashController();
/// Column(
///   children: [
///     Expanded(child: body),
///     FlashHost(controller: flash),
///     keyBar,
///   ],
/// );
/// flash.show('lane kimi: maxConcurrent = 4');
/// ```
library;

import 'package:meta/meta.dart';
import 'package:nocterm_plus/nocterm.dart' as nocterm;

import '../terminal/capabilities.dart';
import '../terminal/glyphs.dart';
import '../theme/theme.dart';

/// The severity of a [FlashMessage].
///
/// Each severity maps to one theme status color token and to one glyph, so a
/// message stays distinguishable on a terminal without color (`NO_COLOR`).
enum FlashSeverity {
  /// Neutral information.
  info,

  /// An action succeeded.
  success,

  /// Something needs attention but did not fail.
  warning,

  /// An action failed.
  error;

  /// The theme status color token this severity paints.
  TuiColor color(ZuraffaTuiTheme theme) => switch (this) {
    FlashSeverity.info => theme.status.info,
    FlashSeverity.success => theme.status.success,
    FlashSeverity.warning => theme.status.warning,
    FlashSeverity.error => theme.status.error,
  };

  /// The glyph this severity prefixes its message with.
  ///
  /// Follows the terminal's glyph vocabulary ([TuiGlyphs]): the rich set on a
  /// Unicode terminal, the ASCII fallback (`OK`, `!`, `X`, `i`) on one that
  /// cannot render it.
  String glyph(TuiGlyphs glyphs) => switch (this) {
    FlashSeverity.info => glyphs.info,
    FlashSeverity.success => glyphs.check,
    FlashSeverity.warning => glyphs.warning,
    FlashSeverity.error => glyphs.cross,
  };
}

/// One transient message: its text and [severity].
@immutable
class FlashMessage {
  const FlashMessage(this.message, {this.severity = FlashSeverity.info});

  /// The one-line message.
  final String message;

  /// How it is painted and prefixed.
  final FlashSeverity severity;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FlashMessage &&
          runtimeType == other.runtimeType &&
          message == other.message &&
          severity == other.severity;

  @override
  int get hashCode => Object.hash(message, severity);

  @override
  String toString() => 'FlashMessage(${severity.name}: $message)';
}

/// The queue and display clock behind a [FlashHost] (issue #11).
///
/// Messages stack: [show] puts the newest on top and it is the one displayed
/// ([current]) immediately, so two quick actions never overwrite each other —
/// the older message returns to the display when the newest is dismissed.
/// Each displayed message gets a fresh [timeout]; the host advances the clock
/// through [advance] (one frame at a time), and the message auto-dismisses
/// when the timeout elapses.
///
/// ```dart
/// final flash = FlashController();
/// flash.show('saved', severity: FlashSeverity.success);
/// ```
class FlashController extends nocterm.ChangeNotifier {
  /// Creates a controller whose displayed message lives for [timeout].
  FlashController({this.timeout = const Duration(seconds: 3)}) {
    if (timeout <= Duration.zero) {
      throw ArgumentError.value(timeout, 'timeout', 'must be positive');
    }
  }

  /// How long one message stays displayed before it auto-dismisses.
  final Duration timeout;

  final List<FlashMessage> _pending = <FlashMessage>[];
  Duration _elapsed = Duration.zero;

  /// The message currently displayed, or `null` when nothing is queued.
  FlashMessage? get current => _pending.isEmpty ? null : _pending.last;

  /// How many messages are queued (the displayed one included).
  int get pendingCount => _pending.length;

  /// Whether anything is displayed.
  bool get isVisible => _pending.isNotEmpty;

  /// How long the displayed message has been shown.
  Duration get elapsed => _elapsed;

  /// Queues [message] and displays it immediately.
  void show(String message, {FlashSeverity severity = FlashSeverity.info}) {
    _pending.add(FlashMessage(message, severity: severity));
    _elapsed = Duration.zero;
    notifyListeners();
  }

  /// Dismisses the displayed message; the next one in the queue is shown.
  void dismiss() {
    if (_pending.isEmpty) return;
    _pending.removeLast();
    _elapsed = Duration.zero;
    notifyListeners();
  }

  /// Dismisses every queued message.
  void clear() {
    if (_pending.isEmpty) return;
    _pending.clear();
    _elapsed = Duration.zero;
    notifyListeners();
  }

  /// Advances the displayed message's clock by [delta].
  ///
  /// Returns `true` when the timeout elapsed and the message auto-dismissed.
  /// The [FlashHost] calls this once per frame; tests drive it directly.
  bool advance(Duration delta) {
    if (_pending.isEmpty || delta <= Duration.zero) return false;
    _elapsed += delta;
    if (_elapsed < timeout) return false;
    _pending.removeLast();
    _elapsed = Duration.zero;
    notifyListeners();
    return true;
  }
}

/// Renders the current [FlashController] message as one line (issue #11).
///
/// Place it at the bottom of the screen, above the key bar:
///
/// ```dart
/// Column(
///   children: [
///     Expanded(child: body),
///     FlashHost(controller: flash),
///     keyBar,
///   ],
/// );
/// ```
///
/// The line is prefixed with the severity glyph and painted with the theme's
/// status color, degraded to the terminal's capabilities: without color the
/// glyph and the emphasis still carry the severity. While a message is
/// visible the host answers `Escape` (dismiss early) through a
/// [nocterm.Focusable]; it handles no other key, never wraps the tree in a
/// blocking scope and never changes another widget's focus, so the app keeps
/// receiving every key it received before.
///
/// **Escape is order-dependent.** nocterm dispatches a key depth-first in tree
/// order, so the first focusable that handles it wins. The host claims
/// `Escape` only while it is reached before another focusable: placed
/// *before* the body (as the tests do) it dismisses the flash early, but in the
/// layout above (`Expanded(body)` first) a focused widget in the body consumes
/// `Escape` first and the flash never sees it. Put the host ahead of the body
/// when early dismissal matters; the timeout still dismisses it either way.
class FlashHost extends nocterm.StatefulComponent {
  const FlashHost({
    super.key,
    required this.controller,
    this.theme,
    this.capabilities,
  });

  /// The queue this host displays.
  final FlashController controller;

  /// The theme whose status tokens paint the message; the default theme when
  /// omitted.
  final ZuraffaTuiTheme? theme;

  /// The terminal capabilities to render for; detected when omitted.
  final TuiCapabilities? capabilities;

  @override
  nocterm.State<FlashHost> createState() => _FlashHostState();
}

class _FlashHostState extends nocterm.State<FlashHost>
    with nocterm.SingleTickerProviderStateMixin<FlashHost> {
  late final nocterm.Ticker _ticker;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    component.controller.addListener(_onControllerChanged);
    _syncTicker();
  }

  @override
  void didUpdateComponent(FlashHost oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (oldComponent.controller != component.controller) {
      oldComponent.controller.removeListener(_onControllerChanged);
      component.controller.addListener(_onControllerChanged);
      _syncTicker();
    }
  }

  @override
  void dispose() {
    component.controller.removeListener(_onControllerChanged);
    _ticker.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    setState(() {});
    _syncTicker();
  }

  /// Runs the frame ticker exactly while a message is displayed: its elapsed
  /// time is the message's display clock.
  void _syncTicker() {
    if (component.controller.isVisible) {
      if (!_ticker.isActive) {
        _lastTick = Duration.zero;
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    final delta = elapsed - _lastTick;
    _lastTick = elapsed;
    if (delta > Duration.zero) component.controller.advance(delta);
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    if (event.logicalKey != nocterm.LogicalKey.escape) return false;
    component.controller.dismiss();
    return true;
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final message = component.controller.current;
    if (message == null) return const nocterm.SizedBox(height: 0);

    final capabilities = component.capabilities ?? TuiCapabilities.current;
    final theme = (component.theme ?? ZuraffaTuiThemeDefaults.defaultTheme())
        .degrade(capabilities);
    final glyphs = TuiGlyphs.forCapabilities(capabilities);
    final text = '${message.severity.glyph(glyphs)} ${message.message}';

    return nocterm.Focusable(
      focused: true,
      onKeyEvent: _onKey,
      child: nocterm.Text(
        text,
        style: _textStyle(message.severity.color(theme)),
        maxLines: 1,
        overflow: nocterm.TextOverflow.ellipsis,
      ),
    );
  }
}

/// Paints a theme token as a nocterm text style.
///
/// The token's foreground and background hex become the text colors (each
/// dropped when the token carries none, e.g. after [ZuraffaTuiTheme.degrade]
/// without color) and its emphasis flags become the matching text attributes.
nocterm.TextStyle _textStyle(TuiColor token) {
  return nocterm.TextStyle(
    color: _colorOf(token.fg),
    backgroundColor: _colorOf(token.bg),
    fontWeight: token.bold
        ? nocterm.FontWeight.bold
        : token.dim
        ? nocterm.FontWeight.dim
        : null,
    fontStyle: token.italic ? nocterm.FontStyle.italic : null,
    reverse: token.reverse,
  );
}

/// A hex color as a nocterm color, or `null` when empty or invalid.
nocterm.Color? _colorOf(String hex) {
  final rgb = TuiColorBehavior.rgbOf(hex);
  return rgb == null ? null : nocterm.Color(rgb);
}
