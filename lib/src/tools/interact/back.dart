import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../actions.dart' as actions;

final _log = Logger('Back');

Future<Map<String, Object?>> backImpl(FlutterConnection connection) async {
  try {
    final popped = await actions.pressBack(connection);
    _log.info('Back navigation: popped=$popped');
    return {
      'status': 'success',
      'popped': popped,
    };
  } catch (e) {
    _log.warning('Back navigation failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createBackTool() {
  return ToolDef(
    name: 'back',
    description:
        'Pop the current route or dialog on the active Flutter Navigator '
        '(equivalent to pressing the system back button).',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return backImpl(conn);
    },
  );
}
