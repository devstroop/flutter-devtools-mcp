import 'dart:async';

import 'connection.dart';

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
        'Call attach() first with a VM Service URL from flutter run:\n'
        '  attach(vmServiceUrl: "http://127.0.0.1:PORT/TOKEN=/")',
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
        'Call attach() with the VM Service URL to reconnect.',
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
      await c.disconnect();
    }
  }
}
