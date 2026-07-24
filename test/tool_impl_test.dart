import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';
import 'package:flutter_devtools_mcp/src/connection.dart';
import 'package:flutter_devtools_mcp/src/actions.dart' as actions;
import 'package:flutter_devtools_mcp/src/selectors.dart';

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

    test('falls back to getDetailsSubtree when evaluate returns error', () async {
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

      await actions.tap(conn, actions.NodeBounds(
        x: 100, y: 200, width: 50, height: 30,
      ));
      expect(evaluateCalled, true);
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

  group('pressBack', () {
    test('calls evaluate with navigator pop code', () async {
      var evaluateCalled = false;
      final conn = _MockConnection(
        evaluateResult: 'popped',
        evaluateCallback: (_) {
          evaluateCalled = true;
        },
      );

      await actions.pressBack(conn);
      expect(evaluateCalled, true);
    });
  });
}

/// A mock [FlutterConnection] for unit testing action functions.
///
/// Overrides [evaluate] and [callInspector] to return controlled values.
/// The [service] and [isolateId] getters throw [UnimplementedError] by
/// default — they are not needed by most action functions.
class _MockConnection extends FlutterConnection {
  final String? _evaluateResult;
  final void Function(String)? _evaluateCallback;
  final Map<String, Object?>? _getDetailsSubtreeResult;

  _MockConnection({
    String? evaluateResult,
    void Function(String)? evaluateCallback,
    Map<String, Object?>? getDetailsSubtreeResult,
  })  : _evaluateResult = evaluateResult,
        _evaluateCallback = evaluateCallback,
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
    return _getDetailsSubtreeResult ?? {};
  }
}
