import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

final _log = Logger('Screenshot');

Future<Map<String, Object?>> screenshotImpl(
  FlutterConnection connection,
) async {
  try {
    String? data;
    try {
      final response = await connection.screenshot();
      data = response.json?['snapshot'] as String?;
    } catch (firstErr) {
      _log.fine(
          'Primary _flutter.screenshot failed ($firstErr); trying forced frame + inspector fallback');
      data = await _captureWithFallback(connection);
    }

    if (data == null || data.isEmpty) {
      return {
        'status': 'error',
        'error':
            'Screenshot returned no data. Ensure the Flutter app is in debug mode and its screen is active.',
      };
    }
    _log.info('Screenshot captured (${data.length} bytes)');
    return {
      'status': 'success',
      'data': data,
      'format': 'png',
      'mimeType': 'image/png',
      'encoding': 'base64',
      '_mcp_content_type': 'image',
    };
  } catch (e) {
    _log.warning('Screenshot failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

Future<String?> _captureWithFallback(FlutterConnection connection) async {
  // 1. Nudge a forced frame in case the surface was idle, then retry _flutter.screenshot.
  try {
    await connection.evaluate(
      '(() { WidgetsBinding.instance.scheduleForcedFrame(); return true; })()',
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final retry = await connection.screenshot();
    final snap = retry.json?['snapshot'] as String?;
    if (snap != null && snap.isNotEmpty) return snap;
  } catch (_) {}

  // 2. Fallback to ext.flutter.inspector.screenshot on the root widget render object.
  const group = 'mcp-screenshot-fallback';
  try {
    final root = await connection.callInspector(
      'getRootWidgetSummaryTree',
      {'objectGroup': group},
    );
    final rootId = root['valueId'] as String?;
    if (rootId == null) return null;
    final res = await connection.callInspector('screenshot', {
      'id': rootId,
      'width': '1080',
      'height': '2400',
      'margin': '0.0',
      'maxPixelRatio': '2.0',
    });
    final img = res['result'] ?? res['snapshot'];
    return img is String && img.isNotEmpty ? img : null;
  } finally {
    try {
      await connection.callInspector('releaseObjectGroup', {
        'objectGroup': group,
      });
    } catch (_) {}
  }
}

ToolDef createScreenshotTool() {
  return ToolDef(
    name: 'screenshot',
    description: 'Capture the current app screen as a PNG image.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return screenshotImpl(conn);
    },
  );
}
