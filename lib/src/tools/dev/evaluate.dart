import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

final _log = Logger('Evaluate');

/// Evaluate an arbitrary Dart expression in the connected Flutter app.
///
/// The expression runs in the root library scope, which has access to all
/// imports in `main.dart` (including `go_router`, `riverpod`, etc.).
/// Use this as a universal escape hatch when gesture injection or widget
/// selectors are insufficient.
Future<Map<String, Object?>> evaluateImpl(
  FlutterConnection connection,
  String expression,
) async {
  try {
    final result = await connection.evaluate(expression);
    return {
      'status': 'success',
      'expression': expression,
      'value': result.valueAsString,
      'type': result.kind,
    };
  } catch (e) {
    _log.warning('Evaluate failed: $e');
    return {'status': 'error', 'expression': expression, 'error': e.toString()};
  }
}

ToolDef createEvaluateTool() {
  return ToolDef(
    name: 'evaluate',
    description:
        'Run an arbitrary Dart expression in the Flutter app\'s isolate.\n'
        'The expression runs in the root library scope (same scope as main.dart),\n'
        'so it has access to all imported packages (go_router, riverpod, etc.).\n'
        'Returns the string representation and runtime type of the result.\n\n'
        'Use this as an escape hatch when gesture injection or widget selectors\n'
        'are insufficient — e.g. to read state, set form fields, or call methods\n'
        'that are hard to reach via UI interaction.\n\n'
        '⚠️ SECURITY: This tool executes arbitrary Dart code in the running app.\n'
        'Only use with trusted inputs. Do not route user-supplied expressions\n'
        'through this tool without validation.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'expression': {
          'type': 'string',
          'description':
              'Dart expression to evaluate (single-line, no braces ambiguity)',
        },
      },
      'required': ['expression'],
    },
    handler: (args) async {
      FlutterConnection? conn;
      try {
        conn = await CurrentConnection.get();
      } catch (e) {
        return {
          'status': 'error',
          'error':
              'Not connected to any Flutter app. Use launch or attach first.',
        };
      }
      final expression = args['expression'] as String;
      return evaluateImpl(conn, expression);
    },
  );
}
