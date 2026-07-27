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
        // Version-adaptive settlement check:
        // - Pre-3.41: SchedulerBinding has persistentCallbackCount
        // - 3.41+:   persistentCallbackCount removed, use postFrameCallbackCount
        // We also check hasScheduledFrame (no pending frame) and
        // transientCallbackCount (no pending transient callbacks).
        final result = await connection.evaluate(
          '(() {'
          'final sb = SchedulerBinding.instance;'
          'var ok = !sb.hasScheduledFrame && sb.transientCallbackCount == 0;'
          'if (ok) {'
          '  var checked = false;'
          '  try { ok = (sb as dynamic).persistentCallbackCount == 0; checked = true; }'
          '  on NoSuchMethodError {'
          '    try { ok = (sb as dynamic).postFrameCallbackCount == 0; checked = true; }'
          '    on NoSuchMethodError {}'
          '  }'
          '  if (!checked) ok = false;  // unknown API — assume unsettled'
          '}'
          'return ok;'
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
    description:
        'Wait for all pending animations and frame callbacks to complete. '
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
