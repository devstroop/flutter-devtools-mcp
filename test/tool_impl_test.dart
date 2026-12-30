import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';
import 'package:fdtools/src/connection.dart';
import 'package:fdtools/src/actions.dart' as actions;
import 'package:fdtools/src/selectors.dart';
import 'package:fdtools/src/tools/connection/attach.dart';
import 'package:fdtools/src/tools/inspect/widget_tree.dart';
import 'package:fdtools/src/tools/interact/tap.dart';
import 'package:fdtools/src/tools/interact/back.dart';

void main() {
  group('getBounds', () {
    test('returns bounds from evaluate expression', () async {
      final conn = _MockConnection(
        evaluateResult: '100.0,200.0,50.0,30.0',
      );

      final node = ResolvedNode(
        id: 'test-node',
        type: 'ElevatedButton',
        matchedVia: SelectorTier.byIndex,
      );
      final bounds = await actions.getBounds(conn, node);
      expect(bounds.x, 100.0);
      expect(bounds.y, 200.0);
      expect(bounds.width, 50.0);
      expect(bounds.height, 30.0);
    });

    test('falls back to getDetailsSubtree when evaluate returns error',
        () async {
      final conn = _MockConnection(
        evaluateResult: 'err:not-element',
        getDetailsSubtreeResult: {
          'renderObject': {
            'properties': [
              {'name': 'size', 'description': 'Size(300.0, 200.0)'},
              {'name': 'offset', 'description': 'Offset(50.0, 60.0)'},
            ],
          },
        },
      );

      final node = ResolvedNode(
        id: 'test-node',
        type: 'Container',
        matchedVia: SelectorTier.byIndex,
      );
      final bounds = await actions.getBounds(conn, node);
      expect(bounds.x, 50.0);
      expect(bounds.y, 60.0);
      expect(bounds.width, 300.0);
      expect(bounds.height, 200.0);
    });

    test('throws StateError when both methods fail', () async {
      final conn = _MockConnection(
        evaluateResult: 'err:no-renderbox',
      );

      final node = ResolvedNode(
        id: 'test-node',
        type: 'Offstage',
        matchedVia: SelectorTier.byIndex,
      );
      await expectLater(
        () => actions.getBounds(conn, node),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('tap', () {
    test('calls evaluate with pointer events', () async {
      var evaluateCalled = false;
      final conn = _MockConnection(
        evaluateCallback: (_) {
          evaluateCalled = true;
        },
      );

      await actions.tap(
        conn,
        actions.NodeBounds(x: 100, y: 200, width: 50, height: 30),
      );
      expect(evaluateCalled, true);
    });

    test('tapImpl supports logical (x, y) coordinates', () async {
      String? lastExpr;
      final conn = _MockConnection(
        evaluateCallback: (expr) => lastExpr = expr,
      );

      final result = await tapImpl(conn, null, x: 120.5, y: 340.0);
      expect(result['status'], 'success');
      expect(result['position'], {'x': 120.5, 'y': 340.0});
      expect(lastExpr, contains('Offset(120.5, 340.0)'));
    });

    test('tapImpl validates mutually exclusive selector and coordinates',
        () async {
      final conn = _MockConnection();

      final both = await tapImpl(conn, 'text:Save', x: 10, y: 20);
      expect(both['status'], 'error');

      final neither = await tapImpl(conn, null);
      expect(neither['status'], 'error');

      final partial = await tapImpl(conn, null, x: 10);
      expect(partial['status'], 'error');
    });
  });

  group('enterText', () {
    test('calls evaluate with text controller code', () async {
      var evaluateCalled = false;
      String? lastExpr;
      final conn = _MockConnection(
        evaluateResult: 'ok',
        evaluateCallback: (expr) {
          evaluateCalled = true;
          lastExpr = expr;
        },
      );

      await actions.enterText(conn, 'test text');
      expect(evaluateCalled, true);
      expect(lastExpr, contains('controller.text'));
      expect(lastExpr, contains('test text'));
    });

    test('throws StateError when no text field found', () async {
      final conn = _MockConnection(
        evaluateResult: 'no-controller',
      );

      await expectLater(
        () => actions.enterText(conn, 'hello'),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('back / pressBack', () {
    test('returns popped: true when navigator pops', () async {
      final conn = _MockConnection(evaluateResult: 'popped');
      final result = await backImpl(conn);
      expect(result['status'], 'success');
      expect(result['popped'], true);
    });

    test('returns popped: false when no route can pop', () async {
      final conn = _MockConnection(evaluateResult: 'no_route');
      final result = await backImpl(conn);
      expect(result['status'], 'success');
      expect(result['popped'], false);
    });
  });

  group('attachImpl', () {
    test('returns plain error map without double-wrapped MCP content',
        () async {
      final result = await attachImpl('');
      expect(result['status'], 'error');
      expect(result.containsKey('content'), false);
      expect(result['error'], isA<String>());
    });
  });

  group('widgetTreeImpl', () {
    test('returns compact elements with bounds by default', () async {
      final conn = _MockConnection(
        evaluateResult:
            '{"screen":{"w":390.0,"h":844.0,"dpr":3.0},"count":1,"elements":[{"type":"ElevatedButton","text":"Save","interactive":true,"bounds":[16.0,700.0,358.0,48.0]}]}',
      );

      final result = await widgetTreeImpl(conn);
      expect(result['status'], 'success');
      expect(result['mode'], 'compact');
      expect(result['count'], 1);
      final elements = result['elements'] as List;
      expect(elements, hasLength(1));
      expect((elements.first as Map)['bounds'], [16.0, 700.0, 358.0, 48.0]);
    });

    test('releases object group when full=true', () async {
      final methods = <String>[];
      final conn = _MockConnection(
        inspectorCallback: (method, args) => methods.add(method),
        getDetailsSubtreeResult: {'description': 'MaterialApp', 'children': []},
      );

      final result = await widgetTreeImpl(conn, full: true);
      expect(result['status'], 'success');
      expect(result['mode'], 'full');
      expect(methods, contains('getRootWidgetSummaryTree'));
      expect(methods, contains('releaseObjectGroup'));
    });
  });
}

/// A mock [FlutterConnection] for unit testing action functions.
class _MockConnection extends FlutterConnection {
  final String? _evaluateResult;
  final void Function(String)? _evaluateCallback;
  final void Function(String, Map<String, Object?>)? _inspectorCallback;
  final Map<String, Object?>? _getDetailsSubtreeResult;

  _MockConnection({
    String? evaluateResult,
    void Function(String)? evaluateCallback,
    void Function(String, Map<String, Object?>)? inspectorCallback,
    Map<String, Object?>? getDetailsSubtreeResult,
  })  : _evaluateResult = evaluateResult,
        _evaluateCallback = evaluateCallback,
        _inspectorCallback = inspectorCallback,
        _getDetailsSubtreeResult = getDetailsSubtreeResult,
        super(vmServiceUrl: 'ws://127.0.0.1:12345/ws');

  @override
  Future<InstanceRef> evaluate(String expression) async {
    _evaluateCallback?.call(expression);
    return InstanceRef(
      id: 'mock-instance',
      valueAsString: _evaluateResult ?? 'ok',
    );
  }

  @override
  Future<Map<String, Object?>> callInspector(
    String method,
    Map<String, Object?> args,
  ) async {
    _inspectorCallback?.call(method, args);
    return _getDetailsSubtreeResult ?? {};
  }
}
