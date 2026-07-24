import 'package:logging/logging.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import 'ocr_engine.dart';

final _log = Logger('ReadScreen');

Future<Map<String, Object?>> readScreenImpl(
  FlutterConnection connection,
) async {
  try {
    final captured = await captureAndOcr(connection);
    final dpr = captured.dpr;

    return {
      'status': 'success',
      'text': captured.ocr.text,
      'devicePixelRatio': dpr,
      'lines': captured.ocr.lines
          .map((l) => {
                'text': l.text,
                'x': l.x / dpr,
                'y': l.y / dpr,
                'width': l.width / dpr,
                'height': l.height / dpr,
                'words': l.words
                    .map((w) => {
                          'text': w.text,
                          'x': w.x / dpr,
                          'y': w.y / dpr,
                          'width': w.width / dpr,
                          'height': w.height / dpr,
                          'cx': w.cx / dpr,
                          'cy': w.cy / dpr,
                        })
                    .toList(),
              })
          .toList(),
      'screenWidth': captured.ocr.screenWidth / dpr,
      'screenHeight': captured.ocr.screenHeight / dpr,
    };
  } catch (e) {
    _log.warning('Read screen failed: $e');
    return {'status': 'error', 'error': e.toString()};
  }
}

ToolDef createReadScreenTool() {
  return ToolDef(
    name: 'read_screen',
    description: 'Capture screenshot and extract all visible text using OCR. '
        'Returns structured text with bounding boxes and click coordinates. '
        'All coordinates are in Flutter logical pixels.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return readScreenImpl(conn);
    },
  );
}
