import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../selectors.dart';

final _log = Logger('Inspect');

Future<Map<String, Object?>> inspectImpl(
  FlutterConnection connection, {
  String? nodeId,
  String? selector,
  String? property,
}) async {
  if (nodeId != null && selector != null) {
    return {
      'status': 'error',
      'error': 'Provide either nodeId or selector, not both',
    };
  }
  String resolvedId;
  if (selector != null) {
    final sel = Selector.parse(selector);
    final node = await resolveSelector(connection, sel);
    resolvedId = node.id;
  } else if (nodeId != null) {
    resolvedId = nodeId;
  } else {
    return {
      'status': 'error',
      'error': 'Either nodeId or selector is required',
    };
  }

  try {
    final detail = await connection.callInspector(
      'getDetailsSubtree',
      {'objectGroup': 'mcp-inspect', 'arg': resolvedId, 'subtreeDepth': '2'},
    );

    if (property != null) {
      final properties = detail['properties'] as List<Object?>?;
      if (properties != null) {
        for (final prop in properties) {
          if (prop is Map<String, Object?>) {
            final name = prop['name'] as String?;
            if (name == property) {
              return {
                'status': 'success',
                'nodeId': resolvedId,
                'property': property,
                'value':
                    (prop['value'] ?? _unquote(prop['description']))?.toString(),
              };
            }
          }
        }
      }
      return {
        'status': 'success',
        'nodeId': resolvedId,
        'property': property,
        'value': '<not found>',
      };
    }

    return {
      'status': 'success',
      'nodeId': resolvedId,
      'properties': detail['properties'] ?? [],
      if (detail['children'] != null) 'children': detail['children'],
    };
  } catch (e) {
    _log.warning('Inspect failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

Object? _unquote(Object? value) {
  if (value is String &&
      value.length >= 2 &&
      value.startsWith('"') &&
      value.endsWith('"')) {
    return value.substring(1, value.length - 1);
  }
  return value;
}

ToolDef createInspectTool() {
  return ToolDef(
    name: 'inspect',
    description: 'Get deep properties of a widget node. '
        'Provide nodeId (from widget_tree) or selector (auto-resolves). '
        'Optionally provide property name to return a single value '
        '(replaces get_text and get_property).',
    inputSchema: {
      'type': 'object',
      'properties': {
        // nodeId and selector are mutually exclusive; handler validates
        // that at least one is provided.
        'nodeId': {
          'type': 'string',
          'description':
              'Node ID from widget_tree (alternative to selector)',
        },
        'selector': {
          'type': 'string',
          'description':
              'Widget selector — semantics:Label, key:value, text:Content, index:Type:N',
        },
        'property': {
          'type': 'string',
          'description':
              'Optional: return only this property value (e.g. text, enabled, value)',
        },
      },
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return inspectImpl(
        conn,
        nodeId: args['nodeId'] as String?,
        selector: args['selector'] as String?,
        property: args['property'] as String?,
      );
    },
  );
}
