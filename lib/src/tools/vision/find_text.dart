import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import 'ocr_engine.dart';

final _log = Logger('FindText');

Future<Map<String, Object?>> findTextImpl(
  FlutterConnection connection,
  String query,
) async {
  try {
    final captured = await captureAndOcr(connection);
    final matches = captured.ocr.findText(query);

    return {
      'status': 'success',
      'query': query,
      'devicePixelRatio': captured.dpr,
      'matchCount': matches.length,
      'matches': matches
          .map((w) => {
                'text': w.text,
                'x': w.x / captured.dpr,
                'y': w.y / captured.dpr,
                'width': w.width / captured.dpr,
                'height': w.height / captured.dpr,
                'cx': w.cx / captured.dpr,
                'cy': w.cy / captured.dpr,
              })
          .toList(),
    };
  } catch (e) {
    _log.warning('Find text failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

Future<Map<String, Object?>> clickTextImpl(
  FlutterConnection connection,
  String query,
) async {
  try {
    final captured = await captureAndOcr(connection);
    final matches = captured.ocr.findText(query);

    if (matches.isEmpty) {
      return {
        'status': 'error',
        'error': 'Text "$query" not found on screen.',
      };
    }

    final target = matches.first;
    final logicalCx = target.cx / captured.dpr;
    final logicalCy = target.cy / captured.dpr;

    final result = await connection.evaluate(
      '() { '
      'try { '
      '  final binding = WidgetsBinding.instance; '
      '  final pos = Offset($logicalCx, $logicalCy); '
      '  binding.handlePointerEvent(PointerDownEvent('
      '    position: pos, pointer: 1, timeStamp: Duration.zero, device: 0)); '
      '  binding.handlePointerEvent(PointerUpEvent('
      '    position: pos, pointer: 1, '
      '    timeStamp: const Duration(milliseconds: 50), '
      '    device: 0)); '
      '  return "ok"; '
      '} catch (e) { '
      '  return "error:\$e"; '
      '} '
      '}()',
    );
    if (result.valueAsString == null || result.valueAsString != 'ok') {
      return {
        'status': 'error',
        'error': 'Tap at ($logicalCx, $logicalCy) failed: ${result.valueAsString}',
      };
    }

    return {
      'status': 'success',
      'query': query,
      'devicePixelRatio': captured.dpr,
      'matchCount': matches.length,
      'tapped': {
        'text': target.text,
        'cx': logicalCx,
        'cy': logicalCy,
      },
    };
  } catch (e) {
    _log.warning('Click text failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createFindTextTool() {
  return ToolDef(
    name: 'find_text',
    description: 'Find text on screen using OCR and return clickable coordinates. '
        'Useful for locating text that has no semantics label or widget key.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Text to search for (case-insensitive substring match)',
        },
      },
      'required': ['query'],
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      final query = args['query'];
      if (query is! String || query.trim().isEmpty) {
        return {'status': 'error', 'error': 'query must be a non-empty string.'};
      }
      return findTextImpl(conn, query.trim());
    },
  );
}

ToolDef createClickTextTool() {
  return ToolDef(
    name: 'click_text',
    description: 'Find text on screen using OCR and tap on it. '
        'Compound operation: screenshot -> OCR -> find text -> tap. '
        'Useful fallback when widget selectors fail.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Text to find and tap (case-insensitive substring match)',
        },
      },
      'required': ['query'],
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      final query = args['query'];
      if (query is! String || query.trim().isEmpty) {
        return {'status': 'error', 'error': 'query must be a non-empty string.'};
      }
      return clickTextImpl(conn, query.trim());
    },
  );
}
