import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../transform.dart';
import 'ocr_engine.dart';

final _log = Logger('InspectScreen');

int _nextGroupId() {
  _groupCounter++;
  return DateTime.now().microsecondsSinceEpoch + _groupCounter;
}
int _groupCounter = 0;

@visibleForTesting
List<Map<String, Object?>> flattenWidgets(
  Map<String, Object?> tree,
) {
  final nodes = <Map<String, Object?>>[];
  void walk(Map<String, Object?> node) {
    final flat = <String, Object?>{};
    flat['id'] = node['id'];
    flat['type'] = node['type'];
    if (node['text'] case final t?) flat['text'] = t;
    if (node['label'] case final l?) flat['label'] = l;
    if (node['key'] case final k?) flat['key'] = k;
    if (node['bounds'] case final b?) flat['bounds'] = b;
    if (node['enabled'] case final e?) flat['enabled'] = e;
    if (node['visible'] case final v?) flat['visible'] = v;
    nodes.add(flat);
    if (node['children'] case final List<Object?> children) {
      for (final child in children) {
        if (child is Map<String, Object?>) walk(child);
      }
    }
  }
  walk(tree);
  return nodes;
}

@visibleForTesting
int matchScore(String lineText, String target) {
  final tokens = target
      .split(RegExp("[\\s,;:.!?()\\[\\]{}'\"-]+"))
      .where((t) => t.length > 1)
      .toSet();
  var score = 0;
  for (final token in tokens) {
    if (lineText.contains(token)) score++;
  }
  return score;
}

/// Cross-reference widgets with OCR lines using score-ranked assignment.
///
/// Matching is purely text-based — token overlap between widget text/label
/// and OCR line text. Spatial proximity is not used because the widget
/// tree summary provides bounds in local (not screen) coordinates, making
/// direct position comparison with OCR (screen) coordinates unreliable.
///
/// Computes all widget↔line match scores, then assigns best matches
/// first (highest score) to avoid greedy ordering bias. Each widget
/// and each OCR line is matched at most once.
@visibleForTesting
List<Map<String, Object?>> crossReference(
  List<Map<String, Object?>> widgets,
  OcrResult ocr,
  double dpr,
) {
  final matchedWidgets = <int>{};
  final matchedLines = <int>{};
  final elements = <Map<String, Object?>>[];

  // Compute all match scores (text-only — see doc comment for rationale)
  final scores = <_Match>[];
  for (var wi = 0; wi < widgets.length; wi++) {
    final w = widgets[wi];
    final target =
        '${w['text'] ?? ''} ${w['label'] ?? ''}'.toLowerCase().trim();
    if (target.isEmpty) continue;
    for (var li = 0; li < ocr.lines.length; li++) {
      final score =
          matchScore(ocr.lines[li].text.toLowerCase(), target);
      if (score > 0) {
        scores.add(_Match(wi, li, score, w, ocr.lines[li]));
      }
    }
  }

  // Sort by score descending, then by widget index for determinism
  scores.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    if (cmp != 0) return cmp;
    return a.widgetIndex.compareTo(b.widgetIndex);
  });

  // Assign best matches first
  for (final m in scores) {
    if (matchedWidgets.contains(m.widgetIndex)) continue;
    if (matchedLines.contains(m.lineIndex)) continue;
    matchedWidgets.add(m.widgetIndex);
    matchedLines.add(m.lineIndex);
    elements.add({
      'source': 'both',
      'type': m.widget['type'],
      'text': (m.widget['text'] as String?)?.isNotEmpty == true
          ? m.widget['text'] as String
          : m.line.text,
      if (m.widget['label'] case final l?) 'label': l,
      if (m.widget['id'] case final id?) 'id': id,
      if (m.widget['key'] case final k?) 'key': k,
      'bounds': {
        'x': m.line.x / dpr,
        'y': m.line.y / dpr,
        'w': m.line.width / dpr,
        'h': m.line.height / dpr,
      },
      'center': {
        'cx': (m.line.x + m.line.width / 2) / dpr,
        'cy': (m.line.y + m.line.height / 2) / dpr,
      },
      'ocrVerified': true,
      if (m.widget['enabled'] case final e?) 'enabled': e,
    });
  }

  // Add unmatched widgets (bounds are in widget-local coordinates, not screen-absolute)
  for (var wi = 0; wi < widgets.length; wi++) {
    if (matchedWidgets.contains(wi)) continue;
    final w = widgets[wi];
    final rawBounds = w['bounds'];
    final normalizedBounds = normalizeBounds(rawBounds);
    elements.add({
      'source': 'widget',
      'type': w['type'],
      if (w['text'] case final t?) 'text': t,
      if (w['label'] case final l?) 'label': l,
      if (w['id'] case final id?) 'id': id,
      'coordinateSpace': 'widget-local',
      if (normalizedBounds != null)
        'bounds': normalizedBounds
      else if (rawBounds is Map)
        'bounds': rawBounds,
      if (w['enabled'] case final e?) 'enabled': e,
      'ocrVerified': false,
    });
  }

  // Add unmatched OCR lines
  for (var li = 0; li < ocr.lines.length; li++) {
    if (matchedLines.contains(li)) continue;
    final line = ocr.lines[li];
    if (line.words.isEmpty) continue;
    elements.add({
      'source': 'ocr',
      'text': line.text,
      'bounds': {
        'x': line.x / dpr,
        'y': line.y / dpr,
        'w': line.width / dpr,
        'h': line.height / dpr,
      },
      'center': {
        'cx': (line.x + line.width / 2) / dpr,
        'cy': (line.y + line.height / 2) / dpr,
      },
    });
  }

  elements.sort((a, b) {
    final aBounds = normalizeBounds(a['bounds']);
    final bBounds = normalizeBounds(b['bounds']);
    // Elements without valid bounds sort to the end
    if (aBounds == null && bBounds == null) return 0;
    if (aBounds == null) return 1;
    if (bBounds == null) return -1;
    final ay = (aBounds['y'] as num?)?.toDouble() ?? 0;
    final by = (bBounds['y'] as num?)?.toDouble() ?? 0;
    final cmp = ay.compareTo(by);
    if (cmp != 0) return cmp;
    final ax = (aBounds['x'] as num?)?.toDouble() ?? 0;
    final bx = (bBounds['x'] as num?)?.toDouble() ?? 0;
    return ax.compareTo(bx);
  });

  return elements;
}

class _Match {
  final int widgetIndex;
  final int lineIndex;
  final int score;
  final Map<String, Object?> widget;
  final OcrLine line;
  _Match(this.widgetIndex, this.lineIndex, this.score, this.widget, this.line);
}

/// Normalize bounds to {x, y, w, h} regardless of input format.
@visibleForTesting
Map<String, Object?>? normalizeBounds(Object? raw) {
  if (raw is! Map) return null;
  final m = raw;

  num? x = m['x'] is num ? (m['x'] as num) : (m['left'] is num ? (m['left'] as num) : null);
  num? y = m['y'] is num ? (m['y'] as num) : (m['top'] is num ? (m['top'] as num) : null);
  num? w = m['w'] is num ? (m['w'] as num) : (m['width'] is num ? (m['width'] as num) : null);
  num? h = m['h'] is num ? (m['h'] as num) : (m['height'] is num ? (m['height'] as num) : null);

  // Compute from right/bottom when width/height are missing
  if (w == null) {
    final right = m['right'];
    if (right is num && x != null) w = right - x;
  }
  if (h == null) {
    final bottom = m['bottom'];
    if (bottom is num && y != null) h = bottom - y;
  }

  if (w == null || h == null) return null;
  if (w <= 0 || h <= 0) return null;
  if (x == null || y == null) return null;
  return {
    'x': x.toDouble(),
    'y': y.toDouble(),
    'w': w.toDouble(),
    'h': h.toDouble(),
  };
}

Future<Map<String, Object?>> inspectScreenImpl(
  FlutterConnection connection,
) async {
  final objectGroup = 'mcp-inspect-screen-${_nextGroupId()}';
  Directory? tmpDir;
  try {
    final response = await connection.screenshot();
    final pngBase64 = response.json?['snapshot'] as String?;
    if (pngBase64 == null) {
      return {'status': 'error', 'error': 'Screenshot returned no data.'};
    }

    tmpDir = Directory.systemTemp.createTempSync('fdtools-inspect-');
    final pngBytes = base64Decode(pngBase64);
    final pngPath = '${tmpDir.path}/screen.png';
    await File(pngPath).writeAsBytes(pngBytes);

    final ocrResult = await runOcr(pngPath);
    final dpr = await getDevicePixelRatio(connection);

    final treeData = await connection.callInspector(
      'getRootWidgetSummaryTree',
      {'objectGroup': objectGroup},
    );
    if (treeData.isEmpty ||
        (!treeData.containsKey('valueId') &&
            !treeData.containsKey('description'))) {
      return {
        'status': 'error',
        'error':
            'Widget tree returned empty or invalid data. The app may not be in debug mode.',
      };
    }
    final tree = transformTree(treeData);
    final     widgets = flattenWidgets(tree);
    final elements = crossReference(widgets, ocrResult, dpr);

    return {
      'status': 'success',
      'screenshot': pngBase64,
      'text': ocrResult.text,
      'devicePixelRatio': dpr,
      'screenWidth': ocrResult.screenWidth / dpr,
      'screenHeight': ocrResult.screenHeight / dpr,
      'elementCount': elements.length,
      'widgetCount': widgets.length,
      'elements': elements,
    };
  } catch (e) {
    _log.warning('Inspect screen failed: $e');
    return {'status': 'error', 'error': e.toString()};
  } finally {
    try {
      await connection.callInspector('releaseObjectGroup', {
        'objectGroup': objectGroup,
      });
    } catch (_) {}
    try {
      await tmpDir?.delete(recursive: true);
    } catch (_) {}
  }
}

ToolDef createInspectScreenTool() {
  return ToolDef(
    name: 'inspect_screen',
    description: 'Full-screen immersive inspection: captures screenshot, '
        'extracts all visible text via OCR, gets the widget tree, and '
        'cross-references everything into a unified element list. '
        'Each element includes type, text, bounds, click-ready center '
        'coordinates (cx/cy), and whether OCR verified it\'s actually '
        'rendered. OCR-only elements (not in widget tree) are surfaced '
        'separately. Returns everything in one call.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return inspectScreenImpl(conn);
    },
  );
}
