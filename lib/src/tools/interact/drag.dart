import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../selectors.dart';
import '../../actions.dart';

final _log = Logger('Drag');

Future<Map<String, Object?>> dragImpl(
  FlutterConnection connection,
  Selector selector, {
  double? dx,
  double? dy,
  String? targetSelector,
}) async {
  try {
    final node = await resolveSelector(connection, selector);
    final bounds = await getBounds(connection, node);
    final startX = bounds.centerX;
    final startY = bounds.centerY;

    double endX;
    double endY;

    if (targetSelector != null) {
      final target = await resolveSelector(
        connection,
        Selector.parse(targetSelector),
      );
      final targetBounds = await getBounds(connection, target);
      endX = targetBounds.centerX;
      endY = targetBounds.centerY;
    } else if (dx != null || dy != null) {
      endX = startX + (dx ?? 0);
      endY = startY + (dy ?? 0);
    } else {
      return {
        'status': 'error',
        'error':
            'No destination specified — provide targetSelector or dx/dy offset.',
      };
    }

    final steps = 10;
    final stepX = (endX - startX) / steps;
    final stepY = (endY - startY) / steps;

    await connection.evaluate(
      '() { '
      'final binding = WidgetsBinding.instance; '
      'var pos = Offset($startX, $startY); '
      'binding.handlePointerEvent(PointerDownEvent(position: pos)); '
      'for (var i = 0; i < $steps; i++) { '
      '  pos = pos + Offset($stepX, $stepY); '
      '  binding.handlePointerEvent(PointerMoveEvent(position: pos)); '
      '} '
      'binding.handlePointerEvent(PointerUpEvent(position: pos)); '
      'return "ok"; '
      '}()',
    );

    _log.info('Dragged from ($startX, $startY) to ($endX, $endY)');
    return {
      'status': 'success',
      'from': {'x': startX, 'y': startY},
      'to': {'x': endX, 'y': endY},
    };
  } catch (e) {
    _log.warning('Drag failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createDragTool() {
  return ToolDef(
    name: 'drag',
    description: 'Drag from a widget to a target position or another widget. '
        'Supports drag-and-drop, swipe-to-dismiss, and slider adjustments. '
        'Specify targetSelector to drag onto another widget, or dx/dy for offset.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'selector': {
          'type': 'string',
          'description': 'Source widget selector to start the drag from',
        },
        'targetSelector': {
          'type': 'string',
          'description':
              'Target widget selector to drop onto (alternative to dx/dy)',
        },
        'dx': {
          'type': 'number',
          'description':
              'Horizontal drag offset in logical pixels (alternative to targetSelector)',
        },
        'dy': {
          'type': 'number',
          'description':
              'Vertical drag offset in logical pixels (alternative to targetSelector)',
        },
      },
      'required': ['selector'],
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      final selector = Selector.parse(args['selector'] as String);
      final dx = (args['dx'] as num?)?.toDouble();
      final dy = (args['dy'] as num?)?.toDouble();
      final targetSelector = args['targetSelector'] as String?;
      return dragImpl(conn, selector,
          dx: dx, dy: dy, targetSelector: targetSelector);
    },
  );
}
