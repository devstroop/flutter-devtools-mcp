import 'dart:async';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../selectors.dart';
import '../../retry.dart';

Future<Map<String, Object?>> waitForImpl(
  FlutterConnection connection,
  Selector selector, {
  int timeout = 30,
  String condition = 'visible',
}) async {
  final stopwatch = Stopwatch()..start();

  try {
    await withRetry(
      () async {
        try {
          await resolveSelector(connection, selector);
          return condition == 'gone' ? false : true;
        } on SelectorError {
          return condition == 'gone' ? true : false;
        }
      },
      config: RetryConfig(
        timeout: Duration(seconds: timeout),
        pollInterval: const Duration(milliseconds: 300),
      ),
      description: 'wait_for $selector ($condition)',
    );

    return {
      'status': 'success',
      'selector': selector.toString(),
      'condition': condition,
      'elapsedMs': stopwatch.elapsedMilliseconds,
    };
  } catch (e) {
    return {
      'status': 'timeout',
      'selector': selector.toString(),
      'condition': condition,
      'elapsedMs': stopwatch.elapsedMilliseconds,
      'error': e.toString(),
    };
  }
}

ToolDef createWaitForTool() {
  return ToolDef(
    name: 'wait_for',
    description:
        'Wait for a widget to match a condition (visible, exists, gone). '
        'Polls the widget tree until the condition is met or timeout.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'selector': {
          'type': 'string',
          'description':
              'Widget selector (semantics:Label, key:value, text:Content, index:Type:N)',
        },
        'condition': {
          'type': 'string',
          'description': 'Condition to wait for',
          'enum': ['visible', 'exists', 'gone'],
        },
        'timeout': {
          'type': 'number',
          'description': 'Maximum wait time in seconds (default 30)',
        },
      },
      'required': ['selector'],
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      final selector = Selector.parse(args['selector'] as String);
      final timeout = (args['timeout'] as num?)?.toInt() ?? 30;
      final condition = args['condition'] as String? ?? 'visible';
      return waitForImpl(conn, selector,
          timeout: timeout, condition: condition);
    },
  );
}
