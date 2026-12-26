part of '../log_viewer.dart';

// Public surface of the log viewer: the severity model, the line model
// and its ready-made parsers, the ring buffer, and the [LogViewer]
// component. The private implementation lives in log_state.dart.

/// Severity of a log line, used for coloring.
enum LogSeverity {
  /// Finest-grained diagnostic detail.
  trace,

  /// Diagnostic detail.
  debug,

  /// Normal lifecycle event.
  info,

  /// Something unexpected the app recovered from.
  warning,

  /// Something failed.
  error,

  /// Something failed unrecoverably.
  fatal;

  /// The terminal color this severity is rendered with.
  nocterm.Color get color => switch (this) {
    LogSeverity.trace => nocterm.Colors.grey,
    LogSeverity.debug => nocterm.Colors.brightBlack,
    LogSeverity.info => nocterm.Colors.white,
    LogSeverity.warning => nocterm.Colors.yellow,
    LogSeverity.error => nocterm.Colors.red,
    LogSeverity.fatal => nocterm.Colors.brightRed,
  };
}

/// One parsed log line.
class LogLine {
  /// Creates a log line.
  LogLine(
    this.text, {
    this.number,
    this.timestamp,
    this.severity = LogSeverity.info,
  }) : lowerText = text.toLowerCase();

  /// The line's message text.
  final String text;

  /// [text] folded to lower case once, for case-insensitive search.
  final String lowerText;

  /// One-based line number in the stream, when known.
  final int? number;

  /// When the line was produced, when known.
  final DateTime? timestamp;

  /// The line's severity.
  final LogSeverity severity;
}

/// Parses a raw stream line into a [LogLine].
///
/// [index] is the zero-based position of the line in the stream, so a parser
/// can derive a one-based [LogLine.number] even after old lines were dropped.
typedef LogLineParser = LogLine Function(String raw, int index);

/// Ready-made [LogLineParser]s.
abstract final class LogLineParsers {
  static final RegExp _timestampPrefix = RegExp(
    r'^(\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)\s+',
  );

  static final RegExp _severityToken = RegExp(
    r'\b(TRACE|DEBUG|INFO|WARN|WARNING|ERROR|FATAL)\b',
    caseSensitive: false,
  );

  /// Plain text: no timestamp, [LogSeverity.info], numbered from 1.
  static LogLine plain(String raw, int index) =>
      LogLine(raw, number: index + 1);

  /// Understands the common `2026-12-15T10:46:00Z [ERROR] message` shape.
  ///
  /// A leading ISO-8601 timestamp is stripped into [LogLine.timestamp]; a
  /// severity word (`TRACE`, `DEBUG`, `INFO`, `WARN`, `ERROR`, `FATAL`) sets
  /// [LogLine.severity]. Anything absent falls back to [plain].
  static LogLine standard(String raw, int index) {
    var text = raw;
    DateTime? timestamp;

    final timestampMatch = _timestampPrefix.firstMatch(text);
    if (timestampMatch != null) {
      final parsed = DateTime.tryParse(timestampMatch.group(1)!);
      if (parsed != null) {
        timestamp = parsed;
        text = text.substring(timestampMatch.end);
      }
    }

    var severity = LogSeverity.info;
    final severityMatch = _severityToken.firstMatch(text);
    if (severityMatch != null) {
      severity = switch (severityMatch.group(1)!.toUpperCase()) {
        'TRACE' => LogSeverity.trace,
        'DEBUG' => LogSeverity.debug,
        'INFO' => LogSeverity.info,
        'WARN' || 'WARNING' => LogSeverity.warning,
        'ERROR' => LogSeverity.error,
        _ => LogSeverity.fatal,
      };
    }

    return LogLine(
      text,
      number: index + 1,
      timestamp: timestamp,
      severity: severity,
    );
  }
}

/// A fixed-capacity ring buffer of [LogLine]s.
///
/// Appending is O(1): once [maxLines] lines are held, each new line
/// overwrites the oldest one and increments [droppedCount]. Memory is
/// therefore bounded by [maxLines] no matter how long the stream runs.
class LogBuffer {
  /// Creates a buffer holding at most [maxLines] lines.
  LogBuffer({this.maxLines = 100000})
    : assert(maxLines > 0, 'maxLines must be positive'),
      _ring = List<LogLine?>.filled(maxLines, null);

  /// The maximum number of lines held; the bound on memory.
  final int maxLines;

  final List<LogLine?> _ring;
  int _start = 0;
  int _length = 0;
  int _dropped = 0;

  /// How many lines are currently held.
  int get length => _length;

  /// Whether no lines are held.
  bool get isEmpty => _length == 0;

  /// How many lines have been dropped because the buffer was full.
  int get droppedCount => _dropped;

  /// The line at [index], oldest first.
  LogLine operator [](int index) {
    if (index < 0 || index >= _length) {
      throw RangeError.index(index, this, 'index', null, _length);
    }
    return _ring[(_start + index) % maxLines]!;
  }

  /// The newest line, or `null` when the buffer is empty.
  LogLine? get last => _length == 0 ? null : this[_length - 1];

  /// Appends [line], returning the line it displaced when the buffer was full.
  LogLine? add(LogLine line) {
    if (_length == maxLines) {
      final dropped = _ring[_start];
      _ring[_start] = line;
      _start = (_start + 1) % maxLines;
      _dropped++;
      return dropped;
    }
    _ring[(_start + _length) % maxLines] = line;
    _length++;
    return null;
  }

  /// Removes every line.
  void clear() {
    for (var i = 0; i < _length; i++) {
      _ring[(_start + i) % maxLines] = null;
    }
    _start = 0;
    _length = 0;
    _dropped = 0;
  }
}

/// A streaming log viewer for Zuraffa TUIs (issue #12).
///
/// [LogViewer] appends lines from a [Stream] (or a bounded ring buffer fed by
/// one) into a [LogBuffer] and renders only the visible rows through a lazy
/// `ListView`, so a line arriving never rebuilds the whole buffer.
///
/// Keys, when [focused]:
///
/// * `↑`/`↓`, `PgUp`/`PgDn`, `Home`/`End` — scroll; scrolling up pauses follow.
/// * `G` / `End` — resume follow.
/// * `/` — start an incremental, case-insensitive search; `Enter` commits,
///   `Escape` cancels, `Backspace` edits.
/// * `n` / `N` — jump to the next / previous match.
///
/// Past [maxLines] the oldest lines are dropped and the footer reports how
/// many, so memory stays bounded however long the stream runs.
class LogViewer extends nocterm.StatefulComponent {
  /// Creates a log viewer.
  const LogViewer({
    super.key,
    this.stream,
    this.initialLines = const <String>[],
    this.maxLines = 100000,
    this.follow = true,
    this.focused = true,
    this.showLineNumbers = false,
    this.showTimestamps = false,
    this.parser = LogLineParsers.plain,
    this.matchStyle,
    this.currentMatchStyle,
    this.scrollController,
  }) : assert(maxLines > 0, 'maxLines must be positive');

  /// The line stream to append from, when any.
  final Stream<String>? stream;

  /// Lines present before [stream] starts, oldest first.
  final List<String> initialLines;

  /// Maximum number of lines held in memory.
  final int maxLines;

  /// Whether the view starts pinned to the newest line.
  final bool follow;

  /// Whether the viewer receives keyboard input.
  final bool focused;

  /// Whether each row is prefixed with its one-based line number.
  final bool showLineNumbers;

  /// Whether each row is prefixed with its timestamp, when the parser sets one.
  final bool showTimestamps;

  /// Turns a raw stream line into a [LogLine].
  final LogLineParser parser;

  /// Style of a search match; defaults to a yellow background.
  final nocterm.TextStyle? matchStyle;

  /// Style of the match `n`/`N` is currently on; defaults to reversed video.
  final nocterm.TextStyle? currentMatchStyle;

  /// Optional external scroll controller.
  final nocterm.ScrollController? scrollController;

  @override
  nocterm.State<LogViewer> createState() => _LogViewerState();
}
