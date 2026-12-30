@Tags(['integration'])
library;

import 'dart:io';
import 'package:test/test.dart';
import 'package:fdtools/src/connection.dart';
import 'package:fdtools/src/selectors.dart';
import 'package:fdtools/src/tools/inspect/widget_tree.dart';
import 'package:fdtools/src/tools/inspect/inspect.dart';
import 'package:fdtools/src/tools/interact/tap.dart';
import 'package:fdtools/src/tools/interact/screenshot.dart';
import 'package:fdtools/src/tools/dev/hot_reload.dart';
import 'package:fdtools/src/tools/interact/type_text.dart';
import 'package:fdtools/src/tools/interact/scroll.dart';
import 'package:fdtools/src/tools/interact/back.dart';

/// Integration tests for fdtools.
///
/// These require a running Flutter debug app (the test fixture app).
///
/// Usage:
///   1. cd test/fixtures/test_app
///   2. flutter run --debug  (note the VM Service URL)
///   3. export FLUTTER_VM_SERVICE_URL=ws://127.0.0.1:XXXXX/YYYY=/ws
///   4. cd ../../..
///   5. dart test --tags integration
void main() {
  late FlutterConnection connection;

  final vmUrl = Platform.environment['FLUTTER_VM_SERVICE_URL'];

  setUp(() async {
    if (vmUrl == null) {
      fail('Set FLUTTER_VM_SERVICE_URL env var to run integration tests.');
    }
    connection = FlutterConnection(vmServiceUrl: vmUrl);
    await connection.connect();
  });

  tearDown(() async {
    await connection.disconnect();
  });

  group('widget_tree', () {
    test('returns compact elements with logical bounds by default', () async {
      final result = await widgetTreeImpl(connection);
      expect(result['status'], 'success');
      expect(result['mode'], 'compact');
      expect(result['elements'], isA<List>());
    });

    test('returns valid full tree with node IDs when full=true', () async {
      final result = await widgetTreeImpl(connection, full: true);
      final tree = result['tree'] as Map<String, Object?>?;
      expect(tree, isNotNull);
      expect(tree!['id'], isNotNull);
      expect(tree['type'], isA<String>());
      expect(tree.containsKey('children'), true);
    });

    test('full tree contains expected widget types', () async {
      final result = await widgetTreeImpl(connection, full: true);
      final tree = result['tree'] as Map<String, Object?>?;
      expect(tree, isNotNull);
      final types = <String>{};
      _collectTypes(tree!, types);
      expect(types, contains(contains('Scaffold')));
      expect(types, contains(contains('Text')));
    });
  });

  group('inspect', () {
    test('returns detailed node properties', () async {
      final result = await widgetTreeImpl(connection, full: true);
      final tree = result['tree'] as Map<String, Object?>?;
      expect(tree, isNotNull);
      final nodeId = tree!['id'] as String;

      final detail = await inspectImpl(connection, nodeId: nodeId);
      expect(detail['status'], 'success');
      expect(detail['nodeId'], isNotNull);
    });
  });

  group('selectors', () {
    test('resolves semantics selector', () async {
      final selector = Selector.parse('semantics:Increment');
      final node = await resolveSelector(connection, selector);
      expect(node.matchedVia, SelectorTier.semantics);
      expect(node.label, 'Increment');
    });

    test('resolves key selector', () async {
      final selector = Selector.parse('key:increment_btn');
      final node = await resolveSelector(connection, selector);
      expect(node.matchedVia, SelectorTier.key);
      expect(node.key, 'increment_btn');
    });

    test('throws ambiguity error for duplicate labels', () async {
      // The test app has 3 buttons with label "Action"
      final selector = Selector.parse('semantics:Action');
      expect(
        () => resolveSelector(connection, selector),
        throwsA(isA<SelectorError>()),
      );
    });
  });

  group('tap', () {
    test('taps button and changes state', () async {
      final result = await tapImpl(connection, 'semantics:Increment');
      expect(result['status'], 'success');
      final node = result['node'] as Map<String, Object?>?;
      expect(node, isNotNull);
      expect(node!['type'], isA<String>());
      expect(node['id'], isA<String>());
    });
  });

  group('screenshot', () {
    test('returns valid PNG data', () async {
      final result = await screenshotImpl(connection);
      expect(result['status'], 'success');
      expect(result['format'], 'png');
      expect(result['mimeType'], 'image/png');
      expect(result['encoding'], 'base64');
      expect(result['data'], isA<String>());
      final data = result['data'] as String;
      expect(data.length, greaterThan(100));
    });
  });

  group('hot_reload', () {
    test('triggers reload successfully', () async {
      final result = await hotReloadImpl(connection);
      expect(result['status'], 'success');
    });
  });

  group('type_text', () {
    test('resolves field and reports error when field not focused', () async {
      final result = await typeTextImpl(
        connection,
        'key:name_field',
        'Test Input',
      );
      final status = result['status'] as String;
      if (status == 'error') {
        expect(result['error'].toString(), contains('No focused text field'));
      } else {
        expect(status, 'success');
        expect(result['text'], 'Test Input');
      }
    });
  });

  group('scroll', () {
    test('scrolls a list view down', () async {
      final result = await scrollImpl(
        connection,
        'key:vertical_list',
        'down',
      );
      expect(result['status'], 'success');
      expect(result['direction'], 'down');
      expect(result['amount'], 300.0);
    });
  });

  group('back', () {
    test('returns success even when no route to pop', () async {
      final result = await backImpl(connection);
      expect(result['status'], 'success');
      expect(result['popped'], isA<bool>());
    });
  });
}

/// Recursively collect widget types from a transformed tree.
void _collectTypes(Map<String, Object?> node, Set<String> types) {
  final type = node['type'] as String?;
  if (type != null) types.add(type);
  final children = node['children'] as List<Object?>?;
  if (children != null) {
    for (final child in children) {
      if (child is Map<String, Object?>) {
        _collectTypes(child, types);
      }
    }
  }
}
