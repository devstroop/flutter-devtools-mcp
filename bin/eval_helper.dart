import 'dart:io';
import 'package:vm_service/vm_service_io.dart';

/// Quick helper to evaluate a Dart expression in a running Flutter app.
/// Usage: dart run eval_helper.dart <VM_SERVICE_URL> <EXPRESSION>
Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln('Usage: dart run eval_helper.dart <vm_url> <expression>');
    exit(1);
  }

  final vmUrl = args[0];
  final expression = args[1];

  final wsUrl =
      vmUrl.replaceFirst('http:', 'ws:').replaceFirst('https:', 'wss:');
  final finalUrl = wsUrl.endsWith('/ws') ? wsUrl : '$wsUrl/ws';

  final vmService = await vmServiceConnectUri(finalUrl);
  final isolateRef = (await vmService.getVM()).isolates!.first;
  final isolateId = isolateRef.id!;

  // Find root library
  final isolate = await vmService.getIsolate(isolateId);
  final rootLibId = isolate.rootLib?.id;
  if (rootLibId == null) {
    stderr.writeln('No root library found');
    exit(1);
  }

  final result = await vmService.evaluate(isolateId, rootLibId, expression);
  final json = result.json;
  final value = json?['valueAsString'] ?? json.toString();
  print(value);
  await vmService.dispose();
}
