/// Leveled file logging for a Zuraffa TUI.
///
/// A TUI owns the alternate screen: anything written to stdout/stderr is
/// overwritten on the next frame and lost. [TuiLog] therefore writes only to a
/// file, never to the terminal, and rotates that file by size so a long
/// session cannot fill the disk.
///
/// ```dart
/// final log = TuiLog(filePath: TuiConfigAccess.defaultLogFilePath);
/// log.info('session started');
/// log.close();
/// ```
library;

import 'dart:convert';
import 'dart:io';

/// Severity of a log line, from most to least verbose.
enum TuiLogLevel {
  /// Diagnostic detail, usually only useful while developing.
  debug,

  /// Normal lifecycle events.
  info,

  /// Something unexpected that the app recovered from.
  warn,

  /// Something failed.
  error;

  /// Upper-case label written between the timestamp and the message.
  String get label => name.toUpperCase();

  /// Parses a level name (`debug`, `info`, `warn`, `error`), case-insensitive.
  ///
  /// Throws a [FormatException] for an unknown name.
  static TuiLogLevel parse(String value) {
    final normalized = value.trim().toLowerCase();
    for (final level in values) {
      if (level.name == normalized) return level;
    }
    throw FormatException(
      'Unknown log level "$value" (expected debug, info, warn or error)',
    );
  }
}

/// A leveled logger that appends to a single file and rotates it by size.
///
/// * Lines below [level] are dropped.
/// * When the next line would push the active file past [maxBytes], the file
///   is rotated: `app.log` → `app.log.1` → `app.log.2` → … and the oldest
///   archive past [maxFiles] total files is deleted. The newest [maxFiles]
///   files therefore always survive.
/// * Nothing is ever written to stdout or stderr.
class TuiLog {
  TuiLog({
    required this.filePath,
    this.level = TuiLogLevel.info,
    this.maxBytes = 1024 * 1024,
    this.maxFiles = 5,
  }) : assert(maxBytes > 0, 'maxBytes must be positive'),
       assert(maxFiles >= 1, 'maxFiles must be at least 1');

  /// Path of the active log file. Parent directories are created on demand.
  final String filePath;

  /// Minimum level a line must have to be written.
  final TuiLogLevel level;

  /// Maximum size of the active file before it rotates.
  final int maxBytes;

  /// Total number of files kept (the active file plus its archives).
  final int maxFiles;

  bool _closed = false;

  /// Whether [close] has run; a closed logger drops every further line.
  bool get isClosed => _closed;

  /// Writes a [TuiLogLevel.debug] line.
  void debug(Object? message) => log(TuiLogLevel.debug, message);

  /// Writes a [TuiLogLevel.info] line.
  void info(Object? message) => log(TuiLogLevel.info, message);

  /// Writes a [TuiLogLevel.warn] line.
  void warn(Object? message) => log(TuiLogLevel.warn, message);

  /// Writes a [TuiLogLevel.error] line.
  void error(Object? message) => log(TuiLogLevel.error, message);

  /// Writes [message] at [lineLevel] when it is at or above [level].
  void log(TuiLogLevel lineLevel, Object? message) {
    if (_closed || lineLevel.index < level.index) return;
    try {
      final timestamp = DateTime.now().toUtc().toIso8601String();
      final line = '$timestamp [${lineLevel.label}] $message\n';
      final file = File(filePath);
      file.parent.createSync(recursive: true);
      if (file.existsSync() &&
          file.lengthSync() + utf8.encode(line).length > maxBytes) {
        _rotate(file);
      }
      file.writeAsStringSync(line, mode: FileMode.append, flush: true);
    } on FileSystemException {
      // Logging is a diagnostic facility: a failed write (disk full,
      // read-only home, a rotation race with another instance) must never
      // take down the TUI it was meant to help debug.
    }
  }

  /// Closes the logger; writes after this are dropped.
  void close() => _closed = true;

  void _rotate(File active) {
    if (maxFiles <= 1) {
      active.deleteSync();
      return;
    }
    final oldest = File('$filePath.${maxFiles - 1}');
    if (oldest.existsSync()) oldest.deleteSync();
    for (var index = maxFiles - 2; index >= 1; index--) {
      final source = File('$filePath.$index');
      if (source.existsSync()) source.renameSync('$filePath.${index + 1}');
    }
    active.renameSync('$filePath.1');
  }
}
