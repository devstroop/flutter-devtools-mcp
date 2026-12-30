import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

import '../../connection.dart';
import '../../current_connection.dart';
import '../../mcp_transport.dart';
import '../../transform.dart';

final _log = Logger('Diagnose');

int _nextDiagId() {
  _diagCounter++;
  return DateTime.now().microsecondsSinceEpoch + _diagCounter;
}

int _diagCounter = 0;

class _DiagnosticCheck {
  final String title;
  final String? detail;
  final _Severity severity;

  _DiagnosticCheck(this.title, this.detail, this.severity);

  Map<String, Object?> toJson() => {
        'title': title,
        if (detail != null) 'detail': detail,
        'severity': severity.name,
      };
}

enum _Severity { ok, warning, error }

Future<Map<String, Object?>> diagnoseImpl(
  FlutterConnection connection, {
  bool clearErrors = false,
}) async {
  final checks = <_DiagnosticCheck>[];
  final objectGroup = 'mcp-diagnose-${_nextDiagId()}';
  final capturedErrors = List<Map<String, Object?>>.from(
    connection.recentErrors,
  );

  if (capturedErrors.isNotEmpty) {
    final summaries = capturedErrors
        .map((e) => e['summary']?.toString() ?? 'Flutter.Error')
        .toList();
    checks.add(_DiagnosticCheck(
      'Flutter runtime errors (${capturedErrors.length})',
      summaries.take(5).join('; '),
      _Severity.error,
    ));
  } else {
    checks.add(_DiagnosticCheck(
      'Flutter runtime errors',
      'No Flutter.Error events captured since attach',
      _Severity.ok,
    ));
  }

  try {
    // ── 1. Widget tree health ──────────────────────────────────────
    try {
      final treeRaw = await connection.callInspector(
        'getRootWidgetSummaryTree',
        {'objectGroup': objectGroup},
      );

      if (treeRaw.isEmpty) {
        checks.add(_DiagnosticCheck(
          'Widget tree',
          'Widget tree returned empty data. The app may not be rendering.',
          _Severity.error,
        ));
      } else {
        final tree = transformTree(treeRaw);
        final type = tree['type'] as String? ?? 'unknown';
        checks.add(_DiagnosticCheck(
          'Widget tree root',
          'Root widget: $type',
          _Severity.ok,
        ));

        final errorIndicators = findErrorIndicators(tree);
        if (errorIndicators.isNotEmpty) {
          checks.add(_DiagnosticCheck(
            'ErrorWidget in tree',
            errorIndicators.join('; '),
            _Severity.error,
          ));
        }

        final blankIndicators = findBlankScreenPatterns(tree);
        if (blankIndicators.isNotEmpty) {
          checks.add(_DiagnosticCheck(
            'Potential blank screen',
            blankIndicators.join('; '),
            _Severity.warning,
          ));
        }
      }
    } catch (e) {
      _log.warning('Widget tree inspection failed: $e');
      checks.add(_DiagnosticCheck(
        'Widget tree inspection',
        'Failed to inspect widget tree: $e',
        _Severity.error,
      ));
    }

    // ── 2. App lifecycle / frame health ───────────────────────────
    try {
      final frameInfo = await connection.evaluate(
        "(() {"
        "  final b = WidgetsBinding.instance;"
        '  final phase = b.lifecycleState?.toString() ?? "unknown";'
        '  return "phase:\$phase";'
        "})()",
      );
      if (frameInfo.valueAsString != null) {
        checks.add(_DiagnosticCheck(
          'App lifecycle',
          frameInfo.valueAsString!,
          _Severity.ok,
        ));
      }
    } catch (e) {
      _log.warning('App lifecycle check failed: $e');
      checks.add(_DiagnosticCheck(
        'App lifecycle',
        'Could not read lifecycle state: $e',
        _Severity.warning,
      ));
    }

    // ── 3. Screen metrics ────────────────────────────────────────
    try {
      final screenResult = await connection.evaluate(
        "(() {"
        "  final v = WidgetsBinding.instance.platformDispatcher.implicitView;"
        '  if (v == null) return "no-view";'
        r'''  return "${v.physicalSize.width.toInt()}x${v.physicalSize.height.toInt()} dpr=${v.devicePixelRatio}";'''
        "})()",
      );
      if (screenResult.valueAsString != null &&
          screenResult.valueAsString != 'no-view') {
        checks.add(_DiagnosticCheck(
          'Screen',
          screenResult.valueAsString!,
          _Severity.ok,
        ));
      }
    } catch (e) {
      _log.warning('Screen metrics check failed: $e');
    }
  } finally {
    try {
      await connection.callInspector('disposeGroup', {
        'objectGroup': objectGroup,
      });
    } catch (e) {
      _log.warning('Failed to release object group: $e');
    }
  }

  if (clearErrors) {
    connection.clearErrorsCount(capturedErrors.length);
  }

  final hasErrors = checks.any((c) => c.severity == _Severity.error);
  final hasWarnings = checks.any((c) => c.severity == _Severity.warning);

  return {
    'status': 'success',
    'healthy': !hasErrors,
    'overall': hasErrors
        ? 'unhealthy'
        : hasWarnings
            ? 'degraded'
            : 'healthy',
    'errorCount': capturedErrors.length,
    'errors': capturedErrors,
    'checks': checks.map((c) => c.toJson()).toList(),
  };
}

@visibleForTesting
List<String> findErrorIndicators(Map<String, Object?> node) {
  final results = <String>[];
  final type = node['type'] as String? ?? '';

  if (type.contains('ErrorWidget') || type.contains('_ErrorWidget')) {
    results.add('ErrorWidget detected (type: $type)');
  }
  if (type == 'Scaffold' &&
      node['text']?.toString().contains('error') == true) {
    results.add('Scaffold with error text');
  }

  final children = node['children'] as List<Object?>?;
  if (children != null) {
    for (final child in children) {
      if (child is Map<String, Object?>) {
        results.addAll(findErrorIndicators(child));
      }
    }
  }
  return results;
}

@visibleForTesting
List<String> findBlankScreenPatterns(Map<String, Object?> node) {
  final results = <String>[];
  final type = node['type'] as String? ?? '';

  if (type == 'Scaffold') {
    final children = node['children'] as List<Object?>?;
    if (children == null || children.isEmpty) {
      results.add('Scaffold has no children (blank screen)');
    }
  }

  final children = node['children'] as List<Object?>?;
  if (children != null) {
    for (final child in children) {
      if (child is Map<String, Object?>) {
        results.addAll(findBlankScreenPatterns(child));
      }
    }
  }
  return results;
}

ToolDef createDiagnoseTool() {
  return ToolDef(
    name: 'diagnose',
    description:
        'Check the running Flutter app for real runtime errors (Flutter.Error, '
        'RenderFlex overflows, uncaught framework exceptions), ErrorWidgets in '
        'the tree, blank Scaffolds, lifecycle state, and screen metrics.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'clearErrors': {
          'type': 'boolean',
          'description':
              'If true, clears the captured Flutter.Error buffer after reading it.',
        },
      },
    },
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return diagnoseImpl(
        conn,
        clearErrors: args['clearErrors'] as bool? ?? false,
      );
    },
  );
}
