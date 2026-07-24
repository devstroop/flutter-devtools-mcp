import 'dart:convert';
import 'dart:io';

import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../managed_run.dart';

Future<Map<String, dynamic>> _runHandler(Map<String, dynamic> args) async {
  final platform = args['platform'] as String?;
  if (platform == null || platform.isEmpty) {
    return {
      'isError': true,
      'content': [
        {
          'type': 'text',
          'text':
              'platform is required (macos, ios, android, linux, windows, web).',
        },
      ],
    };
  }

  final workingDir =
      args['workingDirectory'] as String? ?? Directory.current.path;

  ManagedFlutterRun.onUnexpectedExit = (exitCode) {
    CurrentConnection.disconnect();
  };

  try {
    final conn = await ManagedFlutterRun.start(
      workingDirectory: workingDir,
      platform: platform,
    );
    await CurrentConnection.set(conn);
    return {
      'content': [
        {
          'type': 'text',
          'text': json.encode({
            'status': 'connected',
            'url': conn.vmServiceUrl,
            'platform': platform,
            'project': workingDir,
          }),
        },
      ],
    };
  } catch (e) {
    return {
      'isError': true,
      'content': [
        {
          'type': 'text',
          'text': 'Failed to start flutter run: $e',
        },
      ],
    };
  }
}

ToolDef createLaunchTool() {
  return ToolDef(
    name: 'launch',
    description: 'Start a Flutter app in debug mode and auto-connect. '
        'Runs `flutter run --debug` for the given platform, captures the '
        'VM Service URL automatically, and connects.',
    inputSchema: _inputSchema(),
    handler: _runHandler,
  );
}

ToolDef createRunTool() {
  return ToolDef(
    name: 'run',
    description: 'Deprecated alias for launch — start a Flutter app in '
        'debug mode and auto-connect.',
    inputSchema: _inputSchema(),
    handler: _runHandler,
  );
}

ToolDef createFlutterRunTool() {
  return ToolDef(
    name: 'flutter_run',
    description: 'Deprecated alias for launch — start a Flutter app in '
        'debug mode and auto-connect.',
    inputSchema: _inputSchema(),
    handler: _runHandler,
  );
}

ToolDef createLaunchAppTool() {
  return ToolDef(
    name: 'launch_app',
    description: 'Deprecated alias for launch — start a Flutter app in '
        'debug mode and auto-connect.',
    inputSchema: _inputSchema(),
    handler: _runHandler,
  );
}

ToolDef createStartAppTool() {
  return ToolDef(
    name: 'start_app',
    description: 'Deprecated alias for launch — start a Flutter app in '
        'debug mode and auto-connect.',
    inputSchema: _inputSchema(),
    handler: _runHandler,
  );
}

Map<String, Object?> _inputSchema() => {
      'type': 'object',
      'properties': {
        'platform': {
          'type': 'string',
          'description':
              'Target platform: macos, ios, android, linux, windows, web.',
          'enum': ['macos', 'ios', 'android', 'linux', 'windows', 'web'],
        },
        'workingDirectory': {
          'type': 'string',
          'description':
              'Path to the Flutter project root. Defaults to the current '
                  'working directory.',
        },
      },
      'required': ['platform'],
    };
