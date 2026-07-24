import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

final _log = Logger('HotRestart');

Future<Map<String, Object?>> hotRestartImpl(
  FlutterConnection connection,
) async {
  try {
    await connection.service.callServiceExtension(
      'ext.flutter.reassemble',
      isolateId: connection.isolateId,
    );
    await connection.refreshIsolate();
    _log.info('Hot restart complete');
    return {'status': 'success', 'message': 'Hot restart completed.'};
  } catch (e) {
    _log.warning('Hot restart failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createHotRestartTool() {
  return ToolDef(
    name: 'hot_restart',
    description: 'Full restart of the running Flutter app. '
        'Resets app state to initial. Faster than a full rebuild.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return hotRestartImpl(conn);
    },
  );
}
