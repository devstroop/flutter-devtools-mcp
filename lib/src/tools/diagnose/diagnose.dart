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
  FlutterConnection connection,
) async {
  final checks = <_DiagnosticCheck>[];
  final objectGroup = 'mcp-diagnose-${_nextDiagId()}';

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
            'Error indicators detected',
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

    // ── 3. Evaluate / Dart VM health ─────────────────────────────
    try {
      final vmResult = await connection.evaluate('1 + 1');
      if (vmResult.valueAsString == '2') {
        checks.add(_DiagnosticCheck(
          'Dart VM',
          'Evaluate functional',
          _Severity.ok,
        ));
      }
    } catch (e) {
      _log.warning('Dart VM check failed: $e');
      checks.add(_DiagnosticCheck(
        'Dart VM',
        'Evaluate failed: $e',
        _Severity.error,
      ));
    }

    // ── 4. Screen metrics ────────────────────────────────────────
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
      await connection.callInspector('releaseObjectGroup', {
        'objectGroup': objectGroup,
      });
    } catch (e) {
      _log.warning('Failed to release object group: $e');
    }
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

  if (type == 'ProviderScope' || type == 'UncontrolledProviderScope') {
    results.add('App root is a ProviderScope/UncontrolledProviderScope '
        '(may indicate a non-rendering shell state)');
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
    description: 'Run comprehensive diagnostics on the running Flutter app. '
        'Checks widget tree health, app lifecycle, screen metrics, '
        'blank/stuck screen detection, and evaluate functionality.',
    inputSchema: {'type': 'object', 'properties': {}},
    handler: (args) async {
      final conn = await CurrentConnection.get();
      return diagnoseImpl(conn);
    },
  );
}
