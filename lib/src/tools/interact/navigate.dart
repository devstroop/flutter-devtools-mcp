import 'dart:convert';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';

final _log = Logger('Navigate');

/// Generic Navigator expression — walks deep into the element tree
/// (depth >= 5) to ensure we are inside a Navigator, then uses
/// Navigator.of(). Works in any app with a Navigator regardless of
/// whether it uses Scaffold.
const _navExprPop = '''
(){ Element? _d(Element e, int n) {
  if (n >= 5) return e;
  Element? f; e.visitChildElements((c) { f ??= _d(c, n + 1); }); return f;
}
final el = _d(WidgetsBinding.instance.rootElement!, 0);
if (el == null) return "err:no_deep_element";
final nav = Navigator.of(el as BuildContext, rootNavigator: true);
if (nav.canPop()) { nav.pop(); return "popped"; }
return "no_route";
}()
''';

String _navExprPush(String route, String argsExpr) => '''
(){ Element? _d(Element e, int n) {
  if (n >= 5) return e;
  Element? f; e.visitChildElements((c) { f ??= _d(c, n + 1); }); return f;
}
final el = _d(WidgetsBinding.instance.rootElement!, 0);
if (el == null) return "err:no_deep_element";
final nav = Navigator.of(el as BuildContext, rootNavigator: true);
nav.pushNamed('$route', arguments: $argsExpr);
return "navigated";
}()
''';

/// GoRouter navigation expression (uses globalRouter from main.dart).
/// Only evaluated when the probe confirms globalRouter exists.
const _navRouterExprPop = '''
(){ if (globalRouter == null) return "err:no_router";
if (globalRouter.canPop()) { globalRouter.pop(); return "popped"; }
return "no_route";
}()
''';

String _navRouterExprPush(String route) => '''
(){ if (globalRouter == null) return "err:no_router";
globalRouter.goNamed('$route');
return "navigated";
}()
''';

/// Probe expression — succeeds if `globalRouter` is defined in the scope.
const _routerProbe = '(){ return globalRouter != null ? "yes" : "no"; }()';

Future<bool> _hasGlobalRouter(FlutterConnection connection) async {
  try {
    final r = await connection.evaluate(_routerProbe);
    return r.valueAsString == 'yes';
  } catch (_) {
    return false;
  }
}

Future<Map<String, Object?>> navigateImpl(
  FlutterConnection connection, {
  String? route,
  String action = 'push',
  Map<String, Object?>? arguments,
}) async {
  try {
    // Probe for GoRouter's globalRouter once.
    final hasRouter = await _hasGlobalRouter(connection);

    if (action == 'pop') {
      final expr = hasRouter ? _navRouterExprPop : _navExprPop;
      final result = await connection.evaluate(expr);
      final value = result.valueAsString ?? 'err:null';
      _log.info('Navigate pop: $value');
      return {
        'status': value == 'popped'
            ? 'success'
            : value.startsWith('err:')
                ? 'error'
                : 'info',
        'action': 'pop',
        'value': value,
      };
    }

    if (route == null || route.isEmpty) {
      return {'status': 'error', 'error': 'route is required for push action'};
    }

    // For push, use generic Navigator when arguments are present
    // (GoRouter.goNamed doesn't support arguments) or when no router.
    final useGeneric =
        !hasRouter || (arguments != null && arguments.isNotEmpty);

    final argsExpr = arguments != null
        ? 'UnmodifiableListView<MapEntry<String, dynamic>>'
            '.from(${json.encode(arguments)}.entries'
            '.map((e) => MapEntry(e.key, e.value)))'
        : 'null';

    final expr = useGeneric
        ? _navExprPush(escapeDartString(route), argsExpr)
        : _navRouterExprPush(escapeDartString(route));

    final result = await connection.evaluate(expr);
    final value = result.valueAsString;
    _log.info('Navigate to $route: $value');
    return {
      'status': value == 'navigated' ? 'success' : 'error',
      'action': 'push',
      'route': route,
      'value': value,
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
