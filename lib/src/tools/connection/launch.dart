import '../../current_connection.dart';
import '../../managed_run.dart';
import '../../mcp_transport.dart';

Future<Map<String, Object?>> launchImpl({
  required String workingDirectory,
  required String platform,
  Duration timeout = const Duration(seconds: 120),
}) async {
  ManagedFlutterRun.onUnexpectedExit = (code) {
    CurrentConnection.disconnect();
  };

  try {
    final conn = await ManagedFlutterRun.start(
      workingDirectory: workingDirectory,
      platform: platform,
      timeout: timeout,
    );
    await CurrentConnection.set(conn);

    return {
      'status': 'success',
      'message': 'Flutter app launched and connected',
      'url': conn.vmServiceUrl,
    };
  } catch (e) {
    return {
      'status': 'error',
      'error': e.toString(),
    };
  }
}

ToolDef createLaunchTool() {
  return ToolDef(
    name: 'launch',
    description: 'Start a Flutter debug app and connect to it. '
        'Runs `flutter run --debug` in the given project directory, '
        'captures the VM Service URL, and sets up the connection. '
        'Use this when you need to start the app from scratch. '
        'If the app is already running, use attach() instead.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'workingDirectory': {
          'type': 'string',
          'description': 'Path to the Flutter project directory, '
              'e.g. /Users/me/projects/my_app',
        },
        'platform': {
          'type': 'string',
          'description': 'Target device/platform for flutter run, '
              'e.g. macos, ios, android, chrome, web',
        },
        'timeout': {
          'type': 'number',
          'description':
              'Timeout in seconds for app startup (default 120)',
        },
      },
      'required': ['workingDirectory', 'platform'],
    },
    handler: (args) async {
      return launchImpl(
        workingDirectory: args['workingDirectory'] as String,
        platform: args['platform'] as String,
        timeout: Duration(
          seconds: (args['timeout'] as num?)?.toInt() ?? 120,
        ),
      );
    },
  );
}
