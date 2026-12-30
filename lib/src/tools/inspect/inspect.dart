import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../selectors.dart';

final _log = Logger('Inspect');
int _inspectGroupCounter = 0;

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

  final objectGroup =
      'mcp-inspect-${DateTime.now().microsecondsSinceEpoch}-${++_inspectGroupCounter}';

  try {
    final detail = await connection.callInspector(
      'getDetailsSubtree',
      {'objectGroup': objectGroup, 'arg': resolvedId, 'subtreeDepth': '2'},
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
                'value': (prop['value'] ?? _unquote(prop['description']))
                    ?.toString(),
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
  } finally {
    try {
      await connection.callInspector('releaseObjectGroup', {
        'objectGroup': objectGroup,
      });
    } catch (e) {
      _log.fine('Failed to release object group $objectGroup: $e');
    }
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
    description: 'Get detailed properties of a single widget node. '
        'Provide nodeId (from widget_tree full=true) or selector. '
        'Optionally provide property to return a single property value.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'nodeId': {
          'type': 'string',
          'description':
              'Node ID from widget_tree(full: true) (alternative to selector)',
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
