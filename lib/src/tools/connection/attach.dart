import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

/// Attach to a running Flutter debug app via its VM Service URL.
Future<Map<String, Object?>> attachImpl(String? vmServiceUrl) async {
  final url = vmServiceUrl?.trim();
  if (url == null || url.isEmpty) {
    return {
      'status': 'error',
      'error': 'vmServiceUrl is required. Copy the Dart VM Service URL '
          'printed by `flutter run` and pass it as vmServiceUrl.',
    };
  }

  try {
    final conn = FlutterConnection(vmServiceUrl: url);
    await conn.connect();
    await CurrentConnection.set(conn);
    return {
      'status': 'connected',
      'url': conn.vmServiceUrl,
    };
  } catch (e) {
    return {
      'status': 'error',
      'error': e.toString(),
    };
  }
}

ToolDef createAttachTool() {
  return ToolDef(
    name: 'attach',
    description:
        'Connect to a running Flutter debug app via its VM Service URL. '
        'Pass the full VM Service URL printed by `flutter run` '
        '(with auth token). Automatically normalizes HTTP/HTTPS URLs to '
        'WebSocket and appends /ws.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'vmServiceUrl': {
          'type': 'string',
          'description':
              'The full VM Service URL from flutter run output (http or ws scheme).',
        },
      },
      'required': ['vmServiceUrl'],
    },
    handler: (args) => attachImpl(args['vmServiceUrl'] as String?),
  );
}
