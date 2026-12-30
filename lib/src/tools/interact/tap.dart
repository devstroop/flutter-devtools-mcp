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
  String? selectorStr, {
  double? x,
  double? y,
  int duration = 0,
}) async {
  final hasSelector = selectorStr != null && selectorStr.trim().isNotEmpty;
  final hasCoords = x != null || y != null;

  if (hasSelector && hasCoords) {
    return {
      'status': 'error',
      'error': 'Provide either selector or (x, y) coordinates, not both.',
    };
  }
  if (!hasSelector && !hasCoords) {
    return {
      'status': 'error',
      'error': 'Provide either selector or both x and y logical coordinates.',
    };
  }
  if (hasCoords && (x == null || y == null || !x.isFinite || !y.isFinite)) {
    return {
      'status': 'error',
      'error': 'Both x and y must be finite logical coordinates.',
    };
  }
  if (duration < 0) {
    return {
      'status': 'error',
      'error': 'duration must be >= 0 milliseconds.',
    };
  }

  try {
    if (hasCoords) {
      await actions.tapAt(connection, x!, y!, duration: duration);
      _log.info('Tapped at ($x, $y)');
      return {
        'status': 'success',
        'position': {'x': x, 'y': y},
      };
    }

    final selector = Selector.parse(selectorStr!.trim());

    final isTextOrIndex = selector.tier == SelectorTier.text ||
        selector.tier == SelectorTier.byIndex;
    final config = isTextOrIndex
        ? const RetryConfig(timeout: Duration(seconds: 8))
        : const RetryConfig();

    final result = await withRetry(() async {
      final node = await resolveSelector(connection, selector);
      final bounds = await actions.getBounds(connection, node);
      await actions.tapAt(
        connection,
        bounds.centerX,
        bounds.centerY,
        duration: duration,
      );
      return (node: node, bounds: bounds);
    }, description: 'tap($selectorStr)', config: config);

    _log.info('Tapped $selectorStr → ${result.node.type}');
    return {
      'status': 'success',
      'node': result.node.toJson(),
      'bounds': result.bounds.toJson(),
    };
  } catch (e) {
    _log.warning('Tap failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createTapTool() {
  return ToolDef(
    name: 'tap',
    description: 'Tap or long-press a widget by selector OR logical screen '
        'coordinates (x, y). Use duration (ms) for long press: 0 = tap, '
        '500+ = long press.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'selector': {
          'type': 'string',
          'description':
              'Widget selector (e.g. semantics:Increment, key:save_btn, text:Submit)',
        },
        'x': {
          'type': 'number',
          'description':
              'Logical X coordinate to tap (use with y when selector is ambiguous)',
        },
        'y': {
          'type': 'number',
          'description':
              'Logical Y coordinate to tap (use with x when selector is ambiguous)',
        },
        'duration': {
          'type': 'number',
          'description':
              'Press duration in ms. 0 (default) = tap, 500+ = long press',
        },
      },
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return tapImpl(
        conn,
        args['selector'] as String?,
        x: (args['x'] as num?)?.toDouble(),
        y: (args['y'] as num?)?.toDouble(),
        duration: (args['duration'] as num?)?.toInt() ?? 0,
      );
    },
  );
}
