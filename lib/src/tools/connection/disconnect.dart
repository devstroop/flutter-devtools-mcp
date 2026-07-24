import '../../current_connection.dart';
import '../../mcp_transport.dart';

Future<Map<String, Object?>> disconnectImpl() async {
  await CurrentConnection.disconnect();
  return {'status': 'success', 'message': 'Disconnected.'};
}

ToolDef createDisconnectTool() {
  return ToolDef(
    name: 'disconnect',
    description: 'Close the active VM Service connection and kill the '
        'managed flutter run process if one was started by launch.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async => disconnectImpl(),
  );
}
