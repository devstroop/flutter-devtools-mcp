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
const _compactCollectorExpr = r'''
(() {
  final root = WidgetsBinding.instance.rootElement;
  if (root == null) return '{"elements":[]}';

  String esc(String s) => s
      .replaceAll('\\', '\\\\')
      .replaceAll('"', '\\"')
      .replaceAll('\n', '\\n')
      .replaceAll('\r', '')
      .replaceAll('\t', ' ');

  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  final dpr = view?.devicePixelRatio ?? 1.0;
  final screenW = view != null ? (view.physicalSize.width / dpr) : 0.0;
  final screenH = view != null ? (view.physicalSize.height / dpr) : 0.0;

  final items = <String>[];
  const maxItems = 250;

  void visit(Element el) {
    if (items.length >= maxItems) return;
    final w = el.widget;
    final typeName = w.runtimeType.toString();

    String? text;
    String? label;
    String? keyStr;
    bool interactive = false;

    if (w.key is ValueKey) {
      keyStr = (w.key as ValueKey).value?.toString();
    }

    if (w is Text) {
      text = w.data ?? w.textSpan?.toPlainText();
    } else if (w is EditableText) {
      text = w.controller.text;
      interactive = true;
    } else if (w is Semantics) {
      label = w.properties.label;
      if (w.properties.button == true || w.properties.textField == true) {
        interactive = true;
      }
    } else if (typeName == 'Tooltip') {
      final msg = (w as dynamic).message;
      if (msg is String) label = msg;
    } else if (w is GestureDetector ||
        typeName == 'InkWell' ||
        typeName == 'InkResponse' ||
        typeName.contains('Button') ||
        typeName == 'TextField' ||
        typeName == 'TextFormField' ||
        typeName == 'Checkbox' ||
        typeName == 'Switch' ||
        typeName == 'Radio' ||
        typeName == 'Slider' ||
        typeName == 'ListTile' ||
        typeName == 'Tab' ||
        typeName == 'Chip' ||
        typeName == 'ActionChip' ||
        typeName == 'FilterChip' ||
        typeName == 'ChoiceChip' ||
        typeName == 'InputChip' ||
        typeName == 'DropdownButton' ||
        typeName == 'PopupMenuButton' ||
        typeName == 'NavigationDestination') {
      interactive = true;
    }

    final hasInfo = interactive ||
        (text != null && text.trim().isNotEmpty) ||
        (label != null && label.trim().isNotEmpty) ||
        (keyStr != null && keyStr.isNotEmpty);

    if (hasInfo) {
      final ro = el.findRenderObject();
      if (ro is RenderBox && ro.hasSize && ro.attached) {
        final size = ro.size;
        if (size.width > 0 && size.height > 0) {
          final offset = ro.localToGlobal(Offset.zero);
          final onScreen = (screenW == 0 && screenH == 0) ||
              (offset.dx + size.width > 0 &&
                  offset.dy + size.height > 0 &&
                  offset.dx < screenW &&
                  offset.dy < screenH);
          if (onScreen) {
            final fields = <String>[
              '"type":"${esc(typeName)}"',
              if (text != null && text.trim().isNotEmpty)
                '"text":"${esc(text.trim())}"',
              if (label != null && label.trim().isNotEmpty)
                '"label":"${esc(label.trim())}"',
              if (keyStr != null && keyStr.isNotEmpty)
                '"key":"${esc(keyStr)}"',
              if (interactive) '"interactive":true',
              '"bounds":[${offset.dx.toStringAsFixed(1)},${offset.dy.toStringAsFixed(1)},${size.width.toStringAsFixed(1)},${size.height.toStringAsFixed(1)}]',
            ];
            items.add('{${fields.join(",")}}');
          }
        }
      }
    }

    el.visitChildren(visit);
  }

  visit(root);
  return '{"screen":{"w":${screenW.toStringAsFixed(1)},"h":${screenH.toStringAsFixed(1)},"dpr":$dpr},"count":${items.length},"elements":[${items.join(",")}]}';
})()
''';

Future<Map<String, Object?>> widgetTreeImpl(
  FlutterConnection connection, {
  bool full = false,
}) async {
  if (!full) {
    try {
      final raw = await connection.evaluateString(_compactCollectorExpr);
      if (raw != null && raw.startsWith('{')) {
        final parsed = json.decode(raw) as Map<String, dynamic>;
        return {
          'status': 'success',
          'mode': 'compact',
          ...parsed,
        };
      }
    } catch (e) {
      _log.fine('Compact widget_tree collector fell back to summary tree: $e');
    }
  }

  try {
    await connection.callInspector('releaseObjectGroup', {
      'objectGroup': _latestTreeObjectGroup,
    });
  } catch (e) {
    _log.fine('Failed to release previous object group: $e');
  }

  final tree = await connection.callInspector(
    'getRootWidgetSummaryTree',
    {'objectGroup': _latestTreeObjectGroup},
  );
  return {
    'status': 'success',
    'mode': 'full',
    'tree': transformTree(tree),
  };
}

ToolDef createWidgetTreeTool() {
  return ToolDef(
    name: 'widget_tree',
    description:
        'Inspect the current UI hierarchy. By default (full=false), returns a '
        'compact list of visible interactive and text widgets with global '
        'logical bounds [x, y, w, h] suitable for tap(x, y) or selectors. '
        'Set full=true for the complete simplified widget tree with node IDs.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'full': {
          'type': 'boolean',
          'description':
              'If true, return the full simplified widget tree with inspector node IDs. '
                  'Defaults to false (compact visible elements with [x, y, w, h] bounds).',
        },
      },
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return widgetTreeImpl(
        conn,
        full: args['full'] as bool? ?? false,
      );
    },
  );
}
