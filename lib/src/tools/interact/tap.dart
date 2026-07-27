import 'dart:async';
import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../selectors.dart';
import '../../actions.dart' as actions;
import '../../retry.dart';

final _log = Logger('Tap');

Future<Map<String, Object?>> tapImpl(
  FlutterConnection connection,
  String selectorStr, {
  int duration = 0,
}) async {
  try {
    final selector = Selector.parse(selectorStr);

    final isTextOrIndex = selector.tier == SelectorTier.text ||
        selector.tier == SelectorTier.byIndex;
    final config = isTextOrIndex
        ? const RetryConfig(timeout: Duration(seconds: 8))
        : const RetryConfig();

    final result = await withRetry(() async {
      final node = await resolveSelector(connection, selector);
      final bounds = await actions.getBounds(connection, node);
      if (duration > 0) {
        await connection.evaluate(
          '() { '
          'final binding = WidgetsBinding.instance; '
          'final pos = Offset(${bounds.centerX}, ${bounds.centerY}); '
          'binding.handlePointerEvent(PointerDownEvent('
          '  position: pos, pointer: 1, timeStamp: Duration.zero)); '
          'return "ok"; '
          '}()',
        );
        await Future.delayed(Duration(milliseconds: duration));
        await connection.evaluate(
          '() { '
          'final binding = WidgetsBinding.instance; '
          'final pos = Offset(${bounds.centerX}, ${bounds.centerY}); '
          'binding.handlePointerEvent(PointerUpEvent('
          '  position: pos, pointer: 1, timeStamp: Duration.zero)); '
          'return "ok"; '
          '}()',
        );
      } else {
        await actions.tap(connection, bounds);
      }
      return (node: node, bounds: bounds);
    }, description: 'tap($selectorStr)', config: config);

    _log.info('Tapped $selectorStr → ${result.node.type}');
    return {'status': 'success', 'node': result.node.toJson()};
  } catch (e) {
    _log.warning('Tap $selectorStr failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createTapTool() {
  return ToolDef(
    name: 'tap',
    description: 'Tap or long-press a widget identified by selector. '
        'Use duration (ms) for long press: 0 = tap, 500+ = long press '
        '(replaces the long_press tool).',
    inputSchema: {
      'type': 'object',
      'properties': {
        'selector': {
          'type': 'string',
          'description':
              'Widget selector (e.g. semantics:Increment, text:Submit)',
        },
        'duration': {
          'type': 'number',
          'description':
              'Press duration in ms. 0 (default) = tap, 500+ = long press',
        },
      },
      'required': ['selector'],
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return tapImpl(
        conn,
        args['selector'] as String,
        duration: (args['duration'] as num?)?.toInt() ?? 0,
      );
    },
  );
}
