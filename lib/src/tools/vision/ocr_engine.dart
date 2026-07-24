import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';

import '../../connection.dart';

final _log = Logger('OcrEngine');

class OcrLine {
  final String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final List<OcrWord> words;

  OcrLine({
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.words,
  });

  factory OcrLine.fromJson(Map<String, dynamic> json) => OcrLine(
        text: json['text'] as String,
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
        words: (json['words'] as List)
            .map((w) => OcrWord.fromJson(w as Map<String, dynamic>))
            .toList(),
      );
}

class OcrWord {
  final String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final double cx;
  final double cy;

  OcrWord({
    required this.text,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.cx,
    required this.cy,
  });

  factory OcrWord.fromJson(Map<String, dynamic> json) => OcrWord(
        text: json['text'] as String,
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
        cx: (json['cx'] as num).toDouble(),
        cy: (json['cy'] as num).toDouble(),
      );
}

class OcrResult {
  final String text;
  final List<OcrLine> lines;
  final int screenWidth;
  final int screenHeight;

  OcrResult({
    required this.text,
    required this.lines,
    required this.screenWidth,
    required this.screenHeight,
  });

  factory OcrResult.fromJson(Map<String, dynamic> json) => OcrResult(
        text: json['text'] as String,
        lines: (json['lines'] as List)
            .map((l) => OcrLine.fromJson(l as Map<String, dynamic>))
            .toList(),
        screenWidth: json['screen_width'] as int,
        screenHeight: json['screen_height'] as int,
      );

  List<OcrWord> findText(String query) {
    final lower = query.toLowerCase();
    return lines
        .expand((l) => l.words)
        .where((w) => w.text.toLowerCase().contains(lower))
        .toList();
  }
}

String _findVisionBinary() {
  final envOverride = Platform.environment['FDTOOLS_OCR_BINARY'];
  if (envOverride != null && envOverride.isNotEmpty) {
    final f = File(envOverride);
    if (f.existsSync()) return f.absolute.path;
  }

  final exeSuffix = Platform.isWindows ? '.exe' : '';
  final scriptDir = File(Platform.script.toFilePath()).parent;
  final candidates = [
    '${scriptDir.parent.path}/vision/target/release/vision_ocr$exeSuffix',
    'vision/target/release/vision_ocr$exeSuffix',
    'vision_ocr$exeSuffix',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) return file.absolute.path;
  }
  throw StateError(
    'vision_ocr binary not found. Build it with: cd vision && cargo build --release\n'
    'Or set FDTOOLS_OCR_BINARY environment variable to the binary path.\n'
    'Looked in: ${candidates.join(", ")}',
  );
}

bool checkOcrBinary() {
  try {
    _findVisionBinary();
    return true;
  } catch (e) {
    _log.warning('OCR binary not available: $e');
    return false;
  }
}

const _ocrTimeout = Duration(seconds: 120);

Future<OcrResult> runOcr(String pngPath) async {
  final binary = _findVisionBinary();
  _log.fine('Running OCR on $pngPath using $binary');

  final process = await Process.start(binary, [pngPath]);

  final stdoutFuture = process.stdout.transform(utf8.decoder).join();
  final stderrFuture = process.stderr.transform(utf8.decoder).join();

  String stdout;
  String stderr;
  try {
    final exitCode = await process.exitCode.timeout(_ocrTimeout);
    stdout = await stdoutFuture;
    stderr = await stderrFuture;
    if (exitCode != 0) {
      throw StateError('OCR failed (exit $exitCode): $stderr');
    }
  } on TimeoutException {
    process.kill();
    const drainTimeout = Duration(seconds: 5);
    String? partialStdout;
    String? partialStderr;
    try {
      partialStdout = await stdoutFuture.timeout(drainTimeout);
    } catch (_) {}
    try {
      partialStderr = await stderrFuture.timeout(drainTimeout);
    } catch (_) {}
    _log.warning(
        'OCR timed out after ${_ocrTimeout.inSeconds}s. '
        'Stdout: ${partialStdout?.length ?? 0} chars, '
        'Stderr: ${partialStderr != null && partialStderr.length > 300 ? partialStderr.substring(0, 300) : partialStderr}');
    throw TimeoutException(
      'OCR process timed out after ${_ocrTimeout.inSeconds}s.\n'
      'Partial stderr: $partialStderr',
    );
  }

  return OcrResult.fromJson(
    json.decode(stdout) as Map<String, dynamic>,
  );
}

/// Shared helper: capture screenshot, run OCR, return results + DPR.
Future<({OcrResult ocr, double dpr})> captureAndOcr(
  FlutterConnection connection,
) async {
  final tmpDir = Directory.systemTemp.createTempSync('fdtools-ocr-');
  try {
    final pngPath = '${tmpDir.path}/screenshot.png';

    // Strategy 1: VM Service screenshot extension
    try {
      final response = await connection.screenshot();
      final pngBase64 = response.json?['snapshot'] as String?;
      if (pngBase64 != null && pngBase64.isNotEmpty) {
        final pngBytes = base64Decode(pngBase64);
        await File(pngPath).writeAsBytes(pngBytes);
        final ocr = await runOcr(pngPath);
        final dpr = await getDevicePixelRatio(connection);
        return (ocr: ocr, dpr: dpr);
      }
    } catch (e) {
      _log.fine('VM Service screenshot failed, trying native fallback: $e');
    }

    // Strategy 2: Native platform screenshot
    if (Platform.isMacOS) {
      _log.info('Taking native macOS screenshot via screencapture...');
      final result = await Process.run('screencapture', ['-x', pngPath]);
      if (result.exitCode != 0) {
        throw StateError(
            'Native screenshot failed (exit ${result.exitCode}): ${result.stderr}');
      }
    } else if (Platform.isLinux) {
      _log.info('Taking native Linux screenshot via import...');
      final result = await Process.run('import', ['-window', 'root', pngPath]);
      if (result.exitCode != 0) {
        throw StateError(
            'Native screenshot failed (exit ${result.exitCode}): ${result.stderr}');
      }
    } else {
      throw StateError(
        'Screenshot not available on this platform. '
        'The _flutter.screenshot extension is unavailable on desktop Flutter '
        'and no native screenshot tool was found. '
        'Use widget_tree and inspect for UI inspection instead.',
      );
    }

    if (!await File(pngPath).exists()) {
      throw StateError('Native screenshot tool ran but produced no output file.');
    }

    final ocr = await runOcr(pngPath);
    final dpr = await getDevicePixelRatio(connection);
    return (ocr: ocr, dpr: dpr);
  } finally {
    await tmpDir.delete(recursive: true);
  }
}

Future<double> getDevicePixelRatio(FlutterConnection connection) async {
  try {
    final dprResult = await connection.evaluate(
      '(WidgetsBinding.instance.platformDispatcher.implicitView?.devicePixelRatio ?? 1.0).toString()',
    );
    final dpr = double.tryParse(dprResult.valueAsString ?? '1.0') ?? 1.0;
    if (dpr <= 0 || dpr > 10) {
      _log.warning('Unexpected devicePixelRatio: $dpr, falling back to 1.0');
      return 1.0;
    }
    return dpr;
  } catch (e) {
    _log.warning('Failed to get devicePixelRatio: $e, assuming 1.0');
    return 1.0;
  }
}
