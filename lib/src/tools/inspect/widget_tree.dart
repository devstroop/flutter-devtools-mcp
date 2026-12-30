import 'dart:convert';
import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../transform.dart';

final _log = Logger('WidgetTree');
const _latestTreeObjectGroup = 'mcp-tree-latest';

/// Compact interactive & text element collector with global logical bounds.
///
/// Runs a single read-only tree walk inside the Flutter isolate so the agent
/// gets visible buttons, text fields, labels, keys, and `[x, y, w, h]` logical
/// coordinates in one round-trip without leaking inspector object groups.
const _compactCollectorExpr = '(() {'
    'final root = WidgetsBinding.instance.rootElement;'
    'if (root == null) return \'{"elements":[]}\';'
    'String esc(String s) => s'
    '.replaceAll(\'\\\\\', \'\\\\\\\\\')'
    '.replaceAll(\'"\', \'\\\\"\')'
    '.replaceAll(\'\\n\', \'\\\\n\')'
    '.replaceAll(\'\\r\', \'\')'
    '.replaceAll(\'\\t\', \' \');'
    'final view = WidgetsBinding.instance.platformDispatcher.implicitView;'
    'final dpr = view?.devicePixelRatio ?? 1.0;'
    'final screenW = view != null ? (view.physicalSize.width / dpr) : 0.0;'
    'final screenH = view != null ? (view.physicalSize.height / dpr) : 0.0;'
    'final items = <String>[];'
    'const maxItems = 250;'
    'void visit(Element el) {'
    '  if (items.length >= maxItems) return;'
    '  final w = el.widget;'
    '  if (w is Offstage && w.offstage) return;'
    '  if (w is Visibility && !w.visible) return;'
    '  final typeName = w.runtimeType.toString();'
    '  String? text;'
    '  String? label;'
    '  String? keyStr;'
    '  var interactive = false;'
    '  if (w.key is ValueKey) {'
    '    keyStr = (w.key as ValueKey).value?.toString();'
    '  }'
    '  if (w is Text) {'
    '    text = w.data ?? w.textSpan?.toPlainText();'
    '  } else if (w is EditableText) {'
    '    text = w.obscureText ? \'••••\' : w.controller.text;'
    '    interactive = true;'
    '  } else if (w is Semantics) {'
    '    label = w.properties.label;'
    '    if (w.properties.button == true || w.properties.textField == true) {'
    '      interactive = true;'
    '    }'
    '  } else if (typeName == \'Tooltip\') {'
    '    final msg = (w as dynamic).message;'
    '    if (msg is String) label = msg;'
    '  } else if (w is GestureDetector ||'
    '      typeName == \'InkWell\' ||'
    '      typeName == \'InkResponse\' ||'
    '      typeName.contains(\'Button\') ||'
    '      typeName == \'TextField\' ||'
    '      typeName == \'TextFormField\' ||'
    '      typeName == \'Checkbox\' ||'
    '      typeName == \'Switch\' ||'
    '      typeName == \'Radio\' ||'
    '      typeName == \'Slider\' ||'
    '      typeName == \'ListTile\' ||'
    '      typeName == \'Tab\' ||'
    '      typeName == \'Chip\' ||'
    '      typeName == \'ActionChip\' ||'
    '      typeName == \'FilterChip\' ||'
    '      typeName == \'ChoiceChip\' ||'
    '      typeName == \'InputChip\' ||'
    '      typeName == \'DropdownButton\' ||'
    '      typeName == \'PopupMenuButton\' ||'
    '      typeName == \'NavigationDestination\') {'
    '    interactive = true;'
    '  }'
    '  final hasInfo = interactive ||'
    '      (text != null && text.trim().isNotEmpty) ||'
    '      (label != null && label.trim().isNotEmpty) ||'
    '      (keyStr != null && keyStr.isNotEmpty);'
    '  if (hasInfo) {'
    '    final ro = el.findRenderObject();'
    '    if (ro is RenderBox && ro.hasSize && ro.attached) {'
    '      final size = ro.size;'
    '      if (size.width > 0 && size.height > 0) {'
    '        final offset = ro.localToGlobal(Offset.zero);'
    '        final onScreen = (screenW == 0 && screenH == 0) ||'
    '            (offset.dx + size.width > 0 &&'
    '                offset.dy + size.height > 0 &&'
    '                offset.dx < screenW &&'
    '                offset.dy < screenH);'
    '        if (onScreen) {'
    '          final fields = <String>['
    '            \'"type":"\${esc(typeName)}"\','
    '            if (text != null && text.trim().isNotEmpty)'
    '              \'"text":"\${esc(text.trim())}"\','
    '            if (label != null && label.trim().isNotEmpty)'
    '              \'"label":"\${esc(label.trim())}"\','
    '            if (keyStr != null && keyStr.isNotEmpty)'
    '              \'"key":"\${esc(keyStr)}"\','
    '            if (interactive) \'"interactive":true\','
    '            \'"bounds":[\${offset.dx.toStringAsFixed(1)},\${offset.dy.toStringAsFixed(1)},\${size.width.toStringAsFixed(1)},\${size.height.toStringAsFixed(1)}]\','
    '          ];'
    '          items.add(\'{\${fields.join(",")}}\');'
    '        }'
    '      }'
    '    }'
    '  }'
    '  el.visitChildren(visit);'
    '}'
    'visit(root);'
    'return \'{"screen":{"w":\${screenW.toStringAsFixed(1)},"h":\${screenH.toStringAsFixed(1)},"dpr":\$dpr},"count":\${items.length},"elements":[\${items.join(",")}]}\';'
    '})()';

Future<Map<String, Object?>> widgetTreeImpl(
  FlutterConnection connection, {
  bool full = false,
  int? maxDepth,
  String? filter,
}) async {
  final normalizedFilter = filter?.trim().toLowerCase();
  String? compactFallbackReason;

  if (!full) {
    try {
      final raw = await connection.evaluateString(_compactCollectorExpr);
      if (raw != null && raw.startsWith('{')) {
        final parsed = json.decode(raw) as Map<String, dynamic>;
        if (normalizedFilter != null && normalizedFilter.isNotEmpty) {
          final rawElements = parsed['elements'] as List<dynamic>? ?? const [];
          final filtered = rawElements.where((el) {
            if (el is! Map) return false;
            final type = (el['type'] ?? '').toString().toLowerCase();
            final text = (el['text'] ?? '').toString().toLowerCase();
            final label = (el['label'] ?? '').toString().toLowerCase();
            final key = (el['key'] ?? '').toString().toLowerCase();
            return type.contains(normalizedFilter) ||
                text.contains(normalizedFilter) ||
                label.contains(normalizedFilter) ||
                key.contains(normalizedFilter);
          }).toList();
          parsed['elements'] = filtered;
          parsed['count'] = filtered.length;
        }
        return {
          'status': 'success',
          'mode': 'compact',
          ...parsed,
        };
      }
      compactFallbackReason = 'Unexpected collector output: ${raw ?? 'null'}';
    } catch (e) {
      compactFallbackReason = e.toString();
      _log.fine('Compact widget_tree collector fell back to summary tree: $e');
    }
  }

  try {
    await connection.callInspector('disposeGroup', {
      'objectGroup': _latestTreeObjectGroup,
    });
  } catch (e) {
    _log.fine('Failed to release previous object group: $e');
  }

  final tree = await connection.callInspector(
    'getRootWidgetSummaryTree',
    {'objectGroup': _latestTreeObjectGroup},
  );
  var transformed = transformTree(tree, maxDepth: maxDepth);
  if (normalizedFilter != null && normalizedFilter.isNotEmpty) {
    transformed = _filterTransformedTree(transformed, normalizedFilter) ??
        {'id': transformed['id'], 'type': transformed['type'], 'children': []};
  }
  return {
    'status': 'success',
    'mode': 'full',
    if (compactFallbackReason != null)
      'compactFallbackReason': compactFallbackReason,
    'tree': transformed,
  };
}

Map<String, Object?>? _filterTransformedTree(
  Map<String, Object?> node,
  String query,
) {
  final type = (node['type'] ?? '').toString().toLowerCase();
  final text = (node['text'] ?? '').toString().toLowerCase();
  final label = (node['label'] ?? '').toString().toLowerCase();
  final key = (node['key'] ?? '').toString().toLowerCase();
  final selfMatches = type.contains(query) ||
      text.contains(query) ||
      label.contains(query) ||
      key.contains(query);

  final rawChildren = node['children'] as List<Object?>?;
  final matchingChildren = <Map<String, Object?>>[];
  if (rawChildren != null) {
    for (final c in rawChildren) {
      if (c is Map<String, Object?>) {
        final filtered = _filterTransformedTree(c, query);
        if (filtered != null) matchingChildren.add(filtered);
      }
    }
  }

  if (!selfMatches && matchingChildren.isEmpty) return null;
  return {
    ...node,
    if (rawChildren != null) 'children': matchingChildren,
  };
}

ToolDef createWidgetTreeTool() {
  return ToolDef(
    name: 'widget_tree',
    description:
        'Inspect the current UI hierarchy. By default (full=false), returns a '
        'compact list of visible interactive and text widgets with global '
        'logical bounds [x, y, w, h] suitable for tap(x, y) or selectors. '
        'Set full=true for the simplified widget tree with inspector node IDs.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'full': {
          'type': 'boolean',
          'description':
              'If true, return the simplified widget tree with inspector node IDs. '
                  'Defaults to false (compact visible elements with [x, y, w, h] bounds).',
        },
        'maxDepth': {
          'type': 'integer',
          'description':
              'Optional maximum tree depth when full=true (reduces large trees).',
        },
        'filter': {
          'type': 'string',
          'description':
              'Optional case-insensitive substring filter on widget type, text, label, or key.',
        },
      },
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return widgetTreeImpl(
        conn,
        full: args['full'] as bool? ?? false,
        maxDepth: (args['maxDepth'] as num?)?.toInt(),
        filter: args['filter'] as String?,
      );
    },
  );
}
