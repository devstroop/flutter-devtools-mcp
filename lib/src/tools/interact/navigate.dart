import 'dart:convert';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

final _log = Logger('Navigate');

Future<Map<String, Object?>> navigateImpl(
  FlutterConnection connection, {
  String? route,
  String action = 'push',
  Map<String, Object?>? arguments,
}) async {
  try {
    if (action == 'pop') {
      final result = await connection.evaluate(
        '() { '
        'final nav = Navigator.of(WidgetsBinding.instance.renderViewElement!.context, rootNavigator: true); '
        'if (nav.canPop()) { nav.pop(); return "popped"; } '
        'return "no_route"; '
        '}()',
      );
      _log.info('Navigated back');
      return {
        'status': 'success',
        'action': 'pop',
        'value': result.valueAsString,
      };
    }

    if (route == null || route.isEmpty) {
      return {'status': 'error', 'error': 'route is required for push action'};
    }

    final argsExpr = arguments != null
        ? 'UnmodifiableListView<MapEntry<String, dynamic>>'
            '.from(${json.encode(arguments)}.entries'
            '.map((e) => MapEntry(e.key, e.value)))'
        : 'null';

    final result = await connection.evaluate(
      '() { '
      "final nav = Navigator.of(WidgetsBinding.instance.renderViewElement!.context, "
      'rootNavigator: true); '
      "nav.pushNamed('${escapeDartString(route)}', arguments: $argsExpr); "
      "return 'ok'; "
      '}()',
    );

    _log.info('Navigated to $route');
    return {
      'status': 'success',
      'action': 'push',
      'route': route,
      'value': result.valueAsString,
    };
  } catch (e) {
    _log.warning('Navigate failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

@visibleForTesting
String escapeDartString(String s) {
  return s
      .replaceAll(r'\', r'\\')
      .replaceAll(r"'", r"\'")
      .replaceAll('\n', r'\n');
}

ToolDef createNavigateTool() {
  return ToolDef(
    name: 'navigate',
    description: 'Push a named route or pop the current route. '
        'Use action "push" (default) with a route name, '
        'or action "pop" to go back (replaces press_back tool).',
    inputSchema: {
      'type': 'object',
      'properties': {
        'route': {
          'type': 'string',
          'description': 'Named route to push (required for push action)',
        },
        'action': {
          'type': 'string',
          'description': '"push" (default) or "pop"',
          'enum': ['push', 'pop'],
        },
        'arguments': {
          'type': 'object',
          'description': 'Optional arguments for the route',
        },
      },
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return navigateImpl(
        conn,
        route: args['route'] as String?,
        action: args['action'] as String? ?? 'push',
        arguments: args['arguments'] as Map<String, Object?>?,
      );
    },
  );
}
