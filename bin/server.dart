import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';

import 'package:flutter_devtools_mcp/src/connection.dart';
import 'package:flutter_devtools_mcp/src/current_connection.dart';
import 'package:flutter_devtools_mcp/src/mcp_transport.dart';

import 'package:flutter_devtools_mcp/src/tools/connection/attach.dart';
import 'package:flutter_devtools_mcp/src/tools/connection/disconnect.dart';
import 'package:flutter_devtools_mcp/src/tools/connection/status.dart';
import 'package:flutter_devtools_mcp/src/tools/inspect/widget_tree.dart';
import 'package:flutter_devtools_mcp/src/tools/inspect/inspect.dart';
import 'package:flutter_devtools_mcp/src/tools/interact/tap.dart';
import 'package:flutter_devtools_mcp/src/tools/interact/type_text.dart';
import 'package:flutter_devtools_mcp/src/tools/interact/scroll.dart';
import 'package:flutter_devtools_mcp/src/tools/interact/drag.dart';
import 'package:flutter_devtools_mcp/src/tools/interact/navigate.dart';
import 'package:flutter_devtools_mcp/src/tools/interact/screenshot.dart';
import 'package:flutter_devtools_mcp/src/tools/wait/wait_for.dart';
import 'package:flutter_devtools_mcp/src/tools/wait/wait_until_settlement.dart';
import 'package:flutter_devtools_mcp/src/tools/dev/hot_reload.dart';
import 'package:flutter_devtools_mcp/src/tools/dev/hot_restart.dart';
import 'package:flutter_devtools_mcp/src/tools/dev/theme.dart';

import 'package:flutter_devtools_mcp/src/tools/vision/read_screen.dart';
import 'package:flutter_devtools_mcp/src/tools/vision/find_text.dart';
import 'package:flutter_devtools_mcp/src/tools/vision/inspect_screen.dart';
import 'package:flutter_devtools_mcp/src/tools/vision/ocr_engine.dart';

import 'package:flutter_devtools_mcp/src/tools/diagnose/diagnose.dart';

void main(List<String> args) async {
  Logger.root.onRecord.listen((r) {
    if (r.level >= Level.INFO) {
      stderr.writeln('[${r.loggerName}] ${r.level.name}: ${r.message}');
    }
  });

  void shutdown() async {
    try {
      await CurrentConnection.disconnect();
    } catch (_) {}
    exit(0);
  }

  ProcessSignal.sigint.watch().listen((_) => shutdown());
  if (Platform.isLinux || Platform.isMacOS) {
    ProcessSignal.sigterm.watch().listen((_) => shutdown());
  }

  String? parseVmServiceUrl(List<String> args) {
    const prefix = '--vm-service-url';
    for (var i = 0; i < args.length; i++) {
      if (args[i] == prefix && i + 1 < args.length) {
        return args[i + 1].trim();
      }
      if (args[i].startsWith('$prefix=')) {
        return args[i].substring(prefix.length + 1).trim();
      }
    }
    return null;
  }

  final vmServiceUrlArg = parseVmServiceUrl(args);

  Future<void> autoConnect() async {
    if (vmServiceUrlArg == null || vmServiceUrlArg.isEmpty) {
      stderr.writeln(
          '[flutter_devtools_mcp] No --vm-service-url provided. Use the attach tool to connect to a running Flutter app.');
      return;
    }

    FlutterConnection? conn;
    try {
      conn = FlutterConnection(vmServiceUrl: vmServiceUrlArg);
      var connectCompleted = false;
      final connectTimer = Timer(const Duration(seconds: 5), () {
        if (!connectCompleted) conn?.cancel();
      });
      try {
        await conn.connect();
        connectCompleted = true;
      } finally {
        connectTimer.cancel();
      }
      await CurrentConnection.set(conn);
      conn = null;
      stderr.writeln(
          '[flutter_devtools_mcp] Auto-connected: ${FlutterConnection.maskUrlToken(vmServiceUrlArg)}');
    } catch (e) {
      if (conn != null) {
        try {
          await conn.disconnect();
        } catch (_) {}
      }
      stderr.writeln(
          '[flutter_devtools_mcp] Auto-connect failed: ${FlutterConnection.maskUrlToken(vmServiceUrlArg)} — $e');
    }
  }

  // Check OCR binary availability at startup (non-fatal warning)
  checkOcrBinary();

  final server = McpServer(
    name: 'flutter_devtools_mcp',
    version: '1.0.6',
    tools: [
      // Connection
      createAttachTool(),
      createDisconnectTool(),
      createStatusTool(),
      // Inspection
      createSnapshotTool(),
      createInspectTool(),
      // Interaction
      createTapTool(),
      createTypeTextTool(),
      createScrollTool(),
      createDragTool(),
      createNavigateTool(),
      createScreenshotTool(),
      // Waiting
      createWaitForTool(),
      createWaitUntilSettlementTool(),
      // Development
      createHotReloadTool(),
      createHotRestartTool(),
      createToggleDarkModeTool(),
      // Vision / OCR
      createReadScreenTool(),
      createFindTextTool(),
      createClickTextTool(),
      createInspectScreenTool(),
      // Diagnostics
      createDiagnoseTool(),
    ],
  );

  try {
    await autoConnect();
  } catch (e) {
    stderr.writeln('[flutter_devtools_mcp] Auto-connect error: $e');
  }

  await server.run();
}
