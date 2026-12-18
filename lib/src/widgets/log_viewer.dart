import 'dart:async';

import 'package:nocterm_plus/nocterm.dart' as nocterm;

import 'package:zuraffa_tui/src/widgets/mouse_target.dart';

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

class _LogViewerState extends nocterm.State<LogViewer> {
  static const nocterm.TextStyle _defaultMatchStyle = nocterm.TextStyle(
    backgroundColor: nocterm.Colors.yellow,
    color: nocterm.Colors.black,
  );

  static const nocterm.TextStyle _defaultCurrentMatchStyle = nocterm.TextStyle(
    reverse: true,
  );

  static const nocterm.TextStyle _dimStyle = nocterm.TextStyle(
    color: nocterm.Colors.grey,
  );

  late LogBuffer _buffer;
  late nocterm.ScrollController _scroll;
  late bool _ownsScroll;
  StreamSubscription<String>? _subscription;
  int _nextIndex = 0;
  bool _follow = true;
  bool _searching = false;
  String _query = '';
  String _needle = '';
  final List<int> _matches = <int>[]; // buffer indices, oldest first
  int _matchIndex = -1;

  LogLine? get _currentMatch {
    if (_matches.isEmpty || _matchIndex < 0) return null;
    return _buffer[_matches[_matchIndex.clamp(0, _matches.length - 1)]];
  }

  @override
  void initState() {
    super.initState();
    _buffer = LogBuffer(maxLines: component.maxLines);
    _follow = component.follow;
    for (final raw in component.initialLines) {
      final dropped = _buffer.add(component.parser(raw, _nextIndex++));
      assert(dropped == null || _buffer.droppedCount > 0);
    }
    _ownsScroll = component.scrollController == null;
    _scroll = component.scrollController ?? nocterm.ScrollController();
    _subscribe();
    if (_follow) _scheduleScrollToEnd();
  }

  @override
  void didUpdateComponent(LogViewer old) {
    super.didUpdateComponent(old);
    if (component.stream != old.stream) {
      _subscription?.cancel();
      _subscription = null;
      _subscribe();
    }
    if (component.maxLines != old.maxLines) {
      final rebuilt = LogBuffer(maxLines: component.maxLines);
      for (var i = 0; i < _buffer.length; i++) {
        rebuilt.add(_buffer[i]);
      }
      _buffer = rebuilt;
      _rebuildMatches();
    }
    if (component.scrollController != old.scrollController) {
      if (_ownsScroll) _scroll.dispose();
      _ownsScroll = component.scrollController == null;
      _scroll = component.scrollController ?? nocterm.ScrollController();
    }
  }

  void _subscribe() {
    _subscription = component.stream?.listen(_onLine, onError: _onError);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    if (_ownsScroll) _scroll.dispose();
    super.dispose();
  }

  void _onLine(String raw) {
    if (!mounted) return;
    _append(component.parser(raw, _nextIndex++));
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (!mounted) return;
    _append(
      LogLine(
        'stream error: $error',
        number: _nextIndex++ + 1,
        severity: LogSeverity.error,
      ),
    );
  }

  void _append(LogLine line) {
    final dropped = _buffer.add(line);
    if (dropped != null) {
      // Every held match moved down one slot; the oldest may have just left.
      for (var i = 0; i < _matches.length; i++) {
        _matches[i]--;
      }
      if (_matches.isNotEmpty && _matches.first < 0) {
        _matches.removeAt(0);
        if (_matches.isEmpty) {
          _matchIndex = -1;
        } else if (_matchIndex > 0) {
          _matchIndex--;
        }
      }
      if (_matchIndex >= _matches.length) _matchIndex = _matches.length - 1;
    }
    if (_lineMatches(line)) {
      _matches.add(_buffer.length - 1);
      if (_matchIndex < 0) _matchIndex = 0;
    }
    setState(() {});
    if (_follow) _scheduleScrollToEnd();
  }

  bool _lineMatches(LogLine line) =>
      _needle.isNotEmpty && line.lowerText.contains(_needle);

  void _rebuildMatches() {
    _matches.clear();
    _matchIndex = -1;
    if (_needle.isEmpty) return;
    for (var i = 0; i < _buffer.length; i++) {
      if (_lineMatches(_buffer[i])) _matches.add(i);
    }
    if (_matches.isNotEmpty) _matchIndex = 0;
  }

  void _scheduleScrollToEnd() {
    nocterm.SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scroll.jumpTo(_scroll.maxScrollExtent);
    });
  }

  void _resumeFollow() {
    if (!_follow) setState(() => _follow = true);
    _scheduleScrollToEnd();
  }

  void _pauseFollow() {
    if (_follow) setState(() => _follow = false);
  }

  void _scrollToLine(int index) {
    _pauseFollow();
    _scroll.jumpTo(index.toDouble());
  }

  void _setQuery(String query) {
    setState(() {
      _query = query;
      _needle = query.toLowerCase();
      _rebuildMatches();
    });
    if (_matches.isNotEmpty) _scrollToLine(_matches[_matchIndex]);
  }

  void _startSearch() {
    setState(() {
      _searching = true;
      _query = '';
      _needle = '';
      _matches.clear();
      _matchIndex = -1;
    });
  }

  void _cancelSearch() {
    setState(() {
      _searching = false;
      _query = '';
      _needle = '';
      _matches.clear();
      _matchIndex = -1;
    });
  }

  void _commitSearch() {
    setState(() => _searching = false);
  }

  void _stepMatch(int delta) {
    if (_matches.isEmpty) return;
    setState(() {
      _matchIndex = (_matchIndex + delta + _matches.length) % _matches.length;
    });
    _scrollToLine(_matches[_matchIndex]);
  }

  bool _onKey(nocterm.KeyboardEvent event) {
    final key = event.logicalKey;
    final character = event.character;

    if (_searching) {
      if (key == nocterm.LogicalKey.escape) {
        _cancelSearch();
        return true;
      }
      if (key == nocterm.LogicalKey.enter) {
        _commitSearch();
        return true;
      }
      if (key == nocterm.LogicalKey.backspace) {
        if (_query.isNotEmpty) {
          _setQuery(_query.substring(0, _query.length - 1));
        }
        return true;
      }
      if (character != null &&
          character.isNotEmpty &&
          character.codeUnitAt(0) >= 0x20) {
        _setQuery('$_query$character');
        return true;
      }
      return true;
    }

    if (character == '/') {
      _startSearch();
      return true;
    }
    if (character == 'n' && _query.isNotEmpty) {
      _stepMatch(1);
      return true;
    }
    if (character == 'N' && _query.isNotEmpty) {
      _stepMatch(-1);
      return true;
    }
    if (character == 'G' || key == nocterm.LogicalKey.end) {
      _resumeFollow();
      return true;
    }
    if (key == nocterm.LogicalKey.arrowUp) {
      _pauseFollow();
      _scroll.scrollUp();
      return true;
    }
    if (key == nocterm.LogicalKey.arrowDown) {
      _scroll.scrollDown();
      return true;
    }
    if (key == nocterm.LogicalKey.pageUp) {
      _pauseFollow();
      _scroll.pageUp();
      return true;
    }
    if (key == nocterm.LogicalKey.pageDown) {
      _scroll.pageDown();
      return true;
    }
    if (key == nocterm.LogicalKey.home) {
      _pauseFollow();
      _scroll.scrollToStart();
      return true;
    }
    return false;
  }

  void _onWheel(WheelDirection direction) {
    if (direction == WheelDirection.up) {
      _pauseFollow();
      _scroll.scrollUp(3);
    } else {
      _scroll.scrollDown(3);
    }
  }

  String get _statusText {
    final parts = <String>[_follow ? '[following]' : '[paused]'];
    if (_buffer.droppedCount > 0) {
      parts.add('dropped ${_buffer.droppedCount}');
    }
    if (_searching) {
      parts.add('/$_query▏');
    } else if (_query.isNotEmpty) {
      parts.add(
        _matches.isEmpty
            ? '/$_query no matches'
            : '/$_query ${_matchIndex + 1}/${_matches.length}',
      );
    }
    return parts.join('  ');
  }

  String _formatTimestamp(DateTime timestamp) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(timestamp.hour)}:${two(timestamp.minute)}:'
        '${two(timestamp.second)}.${timestamp.millisecond.toString().padLeft(3, '0')}';
  }

  nocterm.Component _buildLineText(LogLine line) {
    final baseStyle = nocterm.TextStyle(color: line.severity.color);
    if (_needle.isEmpty) {
      return nocterm.Text(line.text, style: baseStyle, maxLines: 1);
    }

    final lower = line.lowerText;
    final current = _currentMatch;
    final isCurrent = identical(line, current);
    final matchStyle = component.matchStyle ?? _defaultMatchStyle;
    final currentStyle =
        component.currentMatchStyle ?? _defaultCurrentMatchStyle;

    final spans = <nocterm.TextSpan>[];
    var start = 0;
    while (true) {
      final index = lower.indexOf(_needle, start);
      if (index < 0) break;
      if (index > start) {
        spans.add(
          nocterm.TextSpan(
            text: line.text.substring(start, index),
            style: baseStyle,
          ),
        );
      }
      spans.add(
        nocterm.TextSpan(
          text: line.text.substring(index, index + _needle.length),
          style: baseStyle.merge(isCurrent ? currentStyle : matchStyle),
        ),
      );
      start = index + _needle.length;
    }
    if (start < line.text.length) {
      spans.add(
        nocterm.TextSpan(text: line.text.substring(start), style: baseStyle),
      );
    }
    if (spans.isEmpty) {
      return nocterm.Text(line.text, style: baseStyle, maxLines: 1);
    }
    return nocterm.RichText(
      text: nocterm.TextSpan(children: spans),
      softWrap: false,
      overflow: nocterm.TextOverflow.clip,
      maxLines: 1,
    );
  }

  nocterm.Component _buildRow(int index) {
    final line = _buffer[index];
    final prefix = <nocterm.Component>[];
    if (component.showLineNumbers) {
      final gutter = '${_buffer.last?.number ?? _buffer.length}'.length;
      prefix.add(
        nocterm.Text(
          '${(line.number ?? index + 1).toString().padLeft(gutter)} ',
          style: _dimStyle,
        ),
      );
    }
    if (component.showTimestamps && line.timestamp != null) {
      prefix.add(
        nocterm.Text('${_formatTimestamp(line.timestamp!)} ', style: _dimStyle),
      );
    }
    final text = _buildLineText(line);
    if (prefix.isEmpty) return text;
    return nocterm.Row(
      children: [
        ...prefix,
        nocterm.Expanded(child: text),
      ],
    );
  }

  @override
  nocterm.Component build(nocterm.BuildContext context) {
    final list = nocterm.ListView.builder(
      controller: _scroll,
      itemExtent: 1,
      lazy: true,
      itemCount: _buffer.length,
      itemBuilder: (context, index) => _buildRow(index),
    );

    return nocterm.Focusable(
      focused: component.focused,
      onKeyEvent: _onKey,
      child: nocterm.Column(
        children: [
          nocterm.Expanded(
            child: MouseTarget(onScroll: _onWheel, child: list),
          ),
          nocterm.Text(_statusText, style: _dimStyle),
        ],
      ),
    );
  }
}
