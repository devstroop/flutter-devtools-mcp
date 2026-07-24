import 'dart:async';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../retry.dart';

Future<Map<String, Object?>> waitUntilSettlementImpl(
  FlutterConnection connection, {
  int timeout = 15,
}) async {
  final stopwatch = Stopwatch()..start();

  try {
    await withRetry(
      () async {
        final result = await connection.evaluate(
          '(() {'
          'final b = WidgetsBinding.instance;'
          'return b.transientCallbackCount == 0 && '
          'b.persistentCallbackCount == 0;'
          '})()',
        );
        return result.valueAsString == 'true';
      },
      config: RetryConfig(
        timeout: Duration(seconds: timeout),
        pollInterval: const Duration(milliseconds: 200),
      ),
      description: 'wait for frame settlement',
    );

    return {
      'status': 'success',
      'elapsedMs': stopwatch.elapsedMilliseconds,
    };
  } catch (e) {
    return {
      'status': 'timeout',
      'elapsedMs': stopwatch.elapsedMilliseconds,
      'error': e.toString(),
    };
  }
}

ToolDef createWaitUntilSettlementTool() {
  return ToolDef(
    name: 'wait_until_settlement',
    description: 'Wait for all pending animations and frame callbacks to complete. '
        'Useful after navigation, scrolls, or state changes.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'timeout': {
          'type': 'number',
          'description': 'Maximum wait time in seconds (default 15)',
        },
      },
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      final timeout = (args['timeout'] as num?)?.toInt() ?? 15;
      return waitUntilSettlementImpl(conn, timeout: timeout);
    },
  );
}
