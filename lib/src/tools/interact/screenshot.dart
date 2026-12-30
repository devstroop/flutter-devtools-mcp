import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

final _log = Logger('Screenshot');

Future<Map<String, Object?>> screenshotImpl(
  FlutterConnection connection,
) async {
  try {
    final response = await connection.screenshot();
    final data = response.json?['snapshot'] as String?;
    if (data == null) {
      return {
        'status': 'error',
        'error':
            'Screenshot returned no data. Ensure the Flutter app is in debug mode.',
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
