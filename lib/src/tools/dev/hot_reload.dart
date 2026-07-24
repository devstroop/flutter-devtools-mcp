import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

final _log = Logger('HotReload');

Future<Map<String, Object?>> hotReloadImpl(
  FlutterConnection connection,
) async {
  try {
    final report = await connection.hotReload();
    await connection.refreshIsolate();
    final ok = report.success ?? false;
    _log.info('Hot reload complete (success: $ok)');
    return {
      'status': 'success',
      'success': ok,
      'message': ok
          ? 'Hot reload completed.'
          : 'Hot reload completed with issues.',
    };
  } catch (e) {
    _log.warning('Hot reload failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createHotReloadTool() {
  return ToolDef(
    name: 'hot_reload',
    description: 'Apply code changes to the running Flutter app without restarting. '
        'Preserves app state.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return hotReloadImpl(conn);
    },
  );
}
