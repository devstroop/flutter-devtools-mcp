import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../selectors.dart';
import '../../actions.dart' as actions;
import '../../retry.dart';

final _log = Logger('TypeText');

Future<Map<String, Object?>> typeTextImpl(
  FlutterConnection connection,
  String? selectorStr,
  String text, {
  double? x,
  double? y,
  bool clear = true,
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

  try {
    if (hasCoords) {
      await actions.tapAt(connection, x!, y!);
    } else {
      final selector = Selector.parse(selectorStr!.trim());
      await withRetry(() async {
        final node = await resolveSelector(connection, selector);
        final bounds = await actions.getBounds(connection, node);
        await actions.tap(connection, bounds);
        return true;
      }, description: 'type_text tap($selectorStr)');
    }

    // Allow Flutter's FocusManager a brief frame to attach the tapped EditableText.
    await Future.delayed(const Duration(milliseconds: 120));

    // Now enter text
    await actions.enterText(connection, text, clear: clear);

    _log.info('Typed text into ${hasCoords ? '($x, $y)' : selectorStr}');
    return {
      'status': 'success',
      if (hasCoords) 'position': {'x': x, 'y': y} else 'selector': selectorStr,
      'text': text,
      'clear': clear,
    };
  } catch (e) {
    _log.warning('Type text failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createTypeTextTool() {
  return ToolDef(
    name: 'type_text',
    description:
        'Focus a text field by selector OR logical (x, y) coordinates, then enter text into it.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'selector': {
          'type': 'string',
          'description': 'Widget selector for the text field.',
        },
        'x': {
          'type': 'number',
          'description': 'Logical X coordinate of the text field.',
        },
        'y': {
          'type': 'number',
          'description': 'Logical Y coordinate of the text field.',
        },
        'text': {
          'type': 'string',
          'description': 'Text to enter.',
        },
        'clear': {
          'type': 'boolean',
          'description':
              'If true (default), replace existing text; if false, append to it.',
        },
      },
      'required': ['text'],
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return typeTextImpl(
        conn,
        args['selector'] as String?,
        args['text'] as String,
        x: (args['x'] as num?)?.toDouble(),
        y: (args['y'] as num?)?.toDouble(),
        clear: args['clear'] as bool? ?? true,
      );
    },
  );
}
