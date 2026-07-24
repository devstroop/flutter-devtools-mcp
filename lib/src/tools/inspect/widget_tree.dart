import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../transform.dart';

Future<Map<String, Object?>> snapshotImpl(
  FlutterConnection connection,
) async {
  final tree = await connection.callInspector(
    'getRootWidgetSummaryTree',
    {'objectGroup': 'mcp-snapshot'},
  );

  return {
    'status': 'success',
    'tree': transformTree(tree),
  };
}

ToolDef createSnapshotTool() {
  return ToolDef(
    name: 'widget_tree',
    description: 'Get the full widget tree as simplified JSON. '
        'Each node includes type, label, key, text, bounds, and children.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return snapshotImpl(conn);
    },
  );
}
