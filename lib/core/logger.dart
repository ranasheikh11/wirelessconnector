import 'package:flutter/foundation.dart';

enum LogLevel { info, warn, error }

class LogEntry {
  final DateTime time;
  final String message;
  final LogLevel level;
  LogEntry(this.time, this.message, this.level);

  String get clock {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  String get line => '$clock  ${level.name.toUpperCase().padRight(5)} $message';
}

/// In-memory activity log (never written to disk by itself, never sent
/// anywhere). The user can copy or save it to help debug a problem.
class AppLogger extends ChangeNotifier {
  static final AppLogger _instance = AppLogger._();
  AppLogger._();
  static AppLogger get instance => _instance;

  final List<LogEntry> entries = [];

  static void log(String message, {LogLevel level = LogLevel.info}) {
    _instance.entries.add(LogEntry(DateTime.now(), message, level));
    if (_instance.entries.length > 1000) _instance.entries.removeAt(0);
    Future.microtask(_instance.notifyListeners);
  }

  static void warn(String message) => log(message, level: LogLevel.warn);
  static void error(String message) => log(message, level: LogLevel.error);

  String export() => [
        'WirelessConnect log, ${DateTime.now().toIso8601String()}',
        ...entries.map((e) => e.line),
      ].join('\n');

  void clear() {
    entries.clear();
    notifyListeners();
  }
}
