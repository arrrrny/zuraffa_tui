part of '../log_viewer.dart';

// Private implementation: the [_LogViewerState] controller — lifecycle,
// buffered appends with match maintenance, incremental search, scrolling,
// key/wheel handling, and row rendering. The public surface lives in
// log_api.dart.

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
