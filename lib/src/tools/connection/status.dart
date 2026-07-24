import '../../current_connection.dart';
import '../../mcp_transport.dart';

Future<Map<String, Object?>> statusImpl() async {
  return {
    'connected': CurrentConnection.isConnected,
  };
}

ToolDef createStatusTool() {
  return ToolDef(
    name: 'status',
    description: 'Check if the server is currently connected to a Flutter app.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async => statusImpl(),
  );
}
