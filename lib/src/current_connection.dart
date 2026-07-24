import 'dart:async';
import 'dart:io';

import 'connection.dart';
import 'managed_run.dart';

/// Holds the single active [FlutterConnection] for this MCP server.
class CurrentConnection {
  static FlutterConnection? _conn;

  static bool get isConnected => _conn != null;

  /// Get the current connection with a quick health check.
  ///
  /// Pings the VM Service to verify the WebSocket and isolate are still alive.
  /// If stale, clears the connection and throws a clear reconnect error.
  /// No transparent reconnect — fail fast so the agent knows to re-attach.
  static Future<FlutterConnection> get() async {
    final c = _conn;
    if (c == null) {
      throw StateError(
        'Not connected to any Flutter app. '
        'Use the connect tool first with a VM Service URL:\n'
        '  attach(vmServiceUrl: "http://127.0.0.1:PORT/TOKEN=/")\n'
        'The URL appears in your flutter run output.',
      );
    }

    try {
      await c.service.getVM();
      // Verify the cached isolate still exists
      await c.service.getIsolate(c.isolateId);
      return c;
    } catch (_) {
      _conn = null;
      throw StateError(
        'Connection to the Flutter app was lost. '
        'Use attach() to reconnect or launch() to start a new session.',
      );
    }
  }

  static Future<void> set(FlutterConnection connection) async {
    final oldConn = _conn;
    if (oldConn != null) {
      _conn = null;
      try {
        await oldConn.disconnect();
      } catch (_) {}
    }
    _conn = connection;
  }

  static Future<void> disconnect() async {
    final c = _conn;
    _conn = null;

    if (c != null) {
      try {
        await c.disconnect();
      } finally {
        await _killManagedProcess();
      }
    } else {
      await _killManagedProcess();
    }
  }

  static Future<void> _killManagedProcess() async {
    try {
      await ManagedFlutterRun.kill();
    } catch (e) {
      stderr.writeln(
        '[current_connection] Failed to kill flutter run: $e',
      );
    }
  }
}
