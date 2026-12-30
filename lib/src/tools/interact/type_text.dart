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
  String selectorStr,
  String text,
) async {
  try {
    final selector = Selector.parse(selectorStr);

    await withRetry(() async {
      // Tap to focus first
      final node = await resolveSelector(connection, selector);
      final bounds = await actions.getBounds(connection, node);
      await actions.tap(connection, bounds);
      return true;
    }, description: 'type_text tap($selectorStr)');

    // Allow Flutter's FocusManager a brief frame to attach the tapped EditableText.
    await Future.delayed(const Duration(milliseconds: 120));

    // Now enter text
    await actions.enterText(connection, text);

    _log.info('Typed text into $selectorStr');
    return {'status': 'success', 'selector': selectorStr, 'text': text};
  } catch (e) {
    _log.warning('Type text $selectorStr failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createTypeTextTool() {
  return ToolDef(
    name: 'type_text',
    description: 'Focus a text field by selector, then enter text into it.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'selector': {
          'type': 'string',
          'description': 'Widget selector for the text field.',
        },
        'text': {
          'type': 'string',
          'description': 'Text to enter.',
        },
      },
      'required': ['selector', 'text'],
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return typeTextImpl(
        conn,
        args['selector'] as String,
        args['text'] as String,
      );
    },
  );
}
