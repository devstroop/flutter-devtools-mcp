import 'dart:async';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:vm_service/vm_service.dart';

import 'connection.dart';
import 'selectors.dart';

final _log = Logger('Actions');

class NodeBounds {
  final double x;
  final double y;
  final double width;
  final double height;

  NodeBounds(
      {required this.x,
      required this.y,
      required this.width,
      required this.height});

  double get centerX => x + width / 2;
  double get centerY => y + height / 2;

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'w': width, 'h': height};
}

Future<NodeBounds> getBounds(
    FlutterConnection connection, ResolvedNode node) async {
  _log.fine('Getting bounds for ${node.id}');

  final objectGroup = 'mcp-bounds';

  await connection.callInspector(
    'getDetailsSubtree',
    {'objectGroup': objectGroup, 'arg': node.id, 'subtreeDepth': '0'},
  );

  // Primary: evaluate-based path via WidgetInspectorService
  try {
    final expr = '(() { '
        'final obj = WidgetInspectorService.instance.toObject("${node.id}", "$objectGroup"); '
        'if (obj is! Element) return "err:not-element"; '
        'final ro = obj.findRenderObject(); '
        'if (ro is! RenderBox || !ro.hasSize) return "err:no-renderbox"; '
        'final offset = ro.localToGlobal(Offset.zero); '
        'return "\${offset.dx},\${offset.dy},\${ro.size.width},\${ro.size.height}"; '
        '})()';

    final result = await connection.evaluate(expr);
    final value = result.valueAsString;
    if (value != null && !value.startsWith('err:')) {
      final parts = value.split(',').map(double.parse).toList();
      if (parts.length != 4) {
        throw FormatException('Expected 4 coords, got ${parts.length}');
      }
      return NodeBounds(
          x: parts[0], y: parts[1], width: parts[2], height: parts[3]);
    }
    _log.fine('evaluate bounds returned: $value');
  } catch (e) {
    _log.fine('evaluate bounds failed: $e');
  }

  // Fallback: extract size from getDetailsSubtree render object properties
  try {
    final detail = await connection.callInspector(
      'getDetailsSubtree',
      {'objectGroup': 'mcp-bounds-fb', 'arg': node.id, 'subtreeDepth': '2'},
    );

    final ro = detail['renderObject'] as Map<String, Object?>?;
    if (ro != null) {
      final props = ro['properties'] as List<Object?>?;
      if (props != null) {
        final bounds = extractBoundsFromProperties(props);
        if (bounds != null) return bounds;
      }
    }

    // Also check top-level properties
    final props = detail['properties'] as List<Object?>?;
    if (props != null) {
      final bounds = extractBoundsFromProperties(props);
      if (bounds != null) return bounds;
    }
  } catch (e) {
    _log.fine('Fallback bounds failed: $e');
  }

  throw StateError(
    'Could not determine screen bounds for node ${node.id} (${node.type}). '
    'The widget may not have a RenderBox or may be offstage.',
  );
}

/// Extract bounds from render object properties returned by getDetailsSubtree.
@visibleForTesting
NodeBounds? extractBoundsFromProperties(List<Object?> properties) {
  double? width;
  double? height;
  double? x;
  double? y;

  for (final prop in properties) {
    if (prop is Map<String, Object?>) {
      final name = prop['name'] as String?;
      final desc = prop['description'] as String?;
      if (desc == null) continue;

      switch (name) {
        case 'size':
          final sizeMatch =
              RegExp(r'Size\(([\d.]+),\s*([\d.]+)\)').firstMatch(desc);
          if (sizeMatch != null) {
            width = double.tryParse(sizeMatch.group(1)!);
            height = double.tryParse(sizeMatch.group(2)!);
          }
        case 'offset':
        case 'paintOffset':
          final offsetMatch =
              RegExp(r'Offset\(([\d.]+),\s*([\d.]+)\)').firstMatch(desc);
          if (offsetMatch != null) {
            x = double.tryParse(offsetMatch.group(1)!);
            y = double.tryParse(offsetMatch.group(2)!);
          }
        case 'paintBounds':
        case 'semanticBounds':
          final rectMatch = RegExp(
            r'Rect\.fromLTWH\(([\d.]+),\s*([\d.]+),\s*([\d.]+),\s*([\d.]+)\)',
          ).firstMatch(desc);
          if (rectMatch != null) {
            x ??= double.tryParse(rectMatch.group(1)!);
            y ??= double.tryParse(rectMatch.group(2)!);
            width ??= double.tryParse(rectMatch.group(3)!);
            height ??= double.tryParse(rectMatch.group(4)!);
          }
      }
    }
  }

  if (width != null && height != null) {
    return NodeBounds(x: x ?? 0, y: y ?? 0, width: width, height: height);
  }
  return null;
}

Future<void> tap(FlutterConnection connection, NodeBounds bounds) async {
  await tapAt(connection, bounds.centerX, bounds.centerY);
}

Future<void> tapAt(
  FlutterConnection connection,
  double x,
  double y, {
  int duration = 0,
}) async {
  _log.info('Tap at ($x, $y)${duration > 0 ? ' for ${duration}ms' : ''}');

  if (duration > 0) {
    await connection.evaluate(
      '() { '
      'final binding = WidgetsBinding.instance; '
      'final pos = Offset($x, $y); '
      'binding.handlePointerEvent(PointerDownEvent('
      '  position: pos, pointer: 1, timeStamp: Duration.zero)); '
      'return "ok"; '
      '}()',
    );
    await Future.delayed(Duration(milliseconds: duration));
    await connection.evaluate(
      '() { '
      'final binding = WidgetsBinding.instance; '
      'final pos = Offset($x, $y); '
      'binding.handlePointerEvent(PointerUpEvent('
      '  position: pos, pointer: 1, '
      '  timeStamp: const Duration(milliseconds: $duration))); '
      'return "ok"; '
      '}()',
    );
    return;
  }

  await connection.evaluate(
    '() { '
    'final binding = WidgetsBinding.instance; '
    'final pos = Offset($x, $y); '
    'final down = PointerDownEvent('
    '  position: pos, pointer: 1, timeStamp: Duration.zero); '
    'final up = PointerUpEvent('
    '  position: pos, pointer: 1, '
    '  timeStamp: const Duration(milliseconds: 50)); '
    'binding.handlePointerEvent(down); '
    'binding.handlePointerEvent(up); '
    'return "ok"; '
    '}()',
  );
}

Future<void> enterText(
  FlutterConnection connection,
  String text, {
  bool clear = true,
}) async {
  _log.info(
      'Enter text: "${text.length > 20 ? '${text.substring(0, 20)}...' : text}"');

  final escaped = text
      .replaceAll(r'\', r'\\')
      .replaceAll(r'$', r'\$')
      .replaceAll('\r', r'\r')
      .replaceAll('\n', r'\n')
      .replaceAll("'", r"\'");

  final assignExpr = clear
      ? "controller.text = '$escaped';"
      : "controller.text = '\${controller.text}$escaped';";
  final etAssignExpr = clear
      ? "et.controller.text = '$escaped';"
      : "et.controller.text = '\${et.controller.text}$escaped';";

  late final InstanceRef result;
  try {
    result = await connection.evaluate(
      '() { '
      'final pw = primaryFocus?.context?.widget; '
      'if (pw is EditableText) { '
      '  final controller = pw.controller; '
      '  $assignExpr '
      '  controller.selection = TextSelection.collapsed(offset: controller.text.length); '
      "  return 'ok'; "
      '} '
      'Element? target; '
      'primaryFocus?.context?.visitAncestorElements((e) { '
      '  if (e.widget is EditableText) { target = e; return false; } '
      '  return true; '
      '}); '
      'if (target != null) { '
      '  final et = target!.widget as EditableText; '
      '  $etAssignExpr '
      '  et.controller.selection = TextSelection.collapsed(offset: et.controller.text.length); '
      "  return 'ok'; "
      '} '
      "return 'no-controller'; "
      '}()',
    );
  } catch (e) {
    throw StateError('No focused text field found. Tap a text field first.');
  }
  final val = result.valueAsString;
  if (val == null || val == 'null' || val == 'no-controller') {
    throw StateError('No focused text field found. Tap a text field first.');
  }
}

Future<void> scroll(
  FlutterConnection connection,
  NodeBounds bounds, {
  double dx = 0.0,
  double dy = -300.0,
  Duration duration = const Duration(milliseconds: 300),
}) async {
  _log.info('Scroll at (${bounds.centerX}, ${bounds.centerY}) by ($dx, $dy)');

  final steps = 10;
  final stepDx = dx / steps;
  final stepDy = dy / steps;

  await connection.evaluate(
    '() { '
    'final binding = WidgetsBinding.instance; '
    'var pos = Offset(${bounds.centerX}, ${bounds.centerY}); '
    'binding.handlePointerEvent(PointerDownEvent(position: pos)); '
    'for (var i = 0; i < $steps; i++) { '
    '  pos = pos + Offset($stepDx, $stepDy); '
    '  binding.handlePointerEvent(PointerMoveEvent(position: pos)); '
    '} '
    'binding.handlePointerEvent(PointerUpEvent(position: pos)); '
    'return "ok"; '
    '}()',
  );
}

/// Pop the top-most route that can be popped, returning true if a route popped.
Future<bool> pressBack(FlutterConnection connection) async {
  _log.info('Press back');

  final result = await connection.evaluate(
    '(() { '
    'final navigators = <(int, NavigatorState)>[]; '
    'void visit(Element el, int depth) { '
    '  final w = el.widget; '
    '  if (w is Offstage && w.offstage) return; '
    '  if (el is StatefulElement && el.state is NavigatorState) { '
    '    final enclosing = ModalRoute.of(el); '
    '    if (enclosing == null || enclosing.isCurrent) { '
    '      navigators.add((depth, el.state as NavigatorState)); '
    '    } '
    '  } '
    '  el.visitChildren((child) => visit(child, depth + 1)); '
    '} '
    'final root = WidgetsBinding.instance.rootElement; '
    'if (root != null) visit(root, 0); '
    'final ordered = navigators.reversed.toList() '
    '  ..sort((a, b) => b.\$1.compareTo(a.\$1)); '
    'for (final entry in ordered) { '
    '  if (entry.\$2.canPop()) { entry.\$2.maybePop(); return "popped"; } '
    '} '
    'return "no_route"; '
    '})()',
  );

  return result.valueAsString == 'popped';
}
