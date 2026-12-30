import 'package:test/test.dart';
import 'package:fdtools/src/selectors.dart';

void main() {
  group('Selector.parse', () {
    test('parses semantics selector', () {
      final s = Selector.parse('semantics:Submit');
      expect(s.tier, SelectorTier.semantics);
      expect(s.value, 'Submit');
      expect(s.index, isNull);
    });

    test('parses key selector', () {
      final s = Selector.parse('key:submit_btn');
      expect(s.tier, SelectorTier.key);
      expect(s.value, 'submit_btn');
    });

    test('parses text selector', () {
      final s = Selector.parse('text:Hello World');
      expect(s.tier, SelectorTier.text);
      expect(s.value, 'Hello World');
    });

    test('parses index selector', () {
      final s = Selector.parse('index:ElevatedButton:3');
      expect(s.tier, SelectorTier.byIndex);
      expect(s.value, 'ElevatedButton');
      expect(s.index, 3);
    });

    test('treats bare string as text selector', () {
      final s = Selector.parse('Submit');
      expect(s.tier, SelectorTier.text);
      expect(s.value, 'Submit');
    });

    test('treats unknown prefix as text selector', () {
      final s = Selector.parse('widget:MyWidget');
      expect(s.tier, SelectorTier.text);
      expect(s.value, 'widget:MyWidget');
    });

    test('rejects malformed index selector', () {
      expect(
        () => Selector.parse('index:Button'),
        throwsA(isA<FormatException>()),
      );
    });

    test('toString round-trips', () {
      expect(Selector.parse('semantics:Submit').toString(), 'semantics:Submit');
      expect(Selector.parse('key:btn').toString(), 'key:btn');
      expect(Selector.parse('index:Button:2').toString(), 'index:Button:2');
    });
  });

  group('SelectorError', () {
    test('includes index hints in error message', () {
      final error = SelectorError(
        'Ambiguous: 2 nodes match "text:Connect".',
        matchCount: 2,
        matches: [
          ResolvedNode(
            id: 'node-1',
            type: 'Text',
            text: 'Connect',
            matchedVia: SelectorTier.text,
          ),
          ResolvedNode(
            id: 'node-2',
            type: 'Text',
            text: 'Connect',
            matchedVia: SelectorTier.text,
          ),
        ],
      );
      final msg = error.toString();
      expect(msg, contains('index:Text:0'));
      expect(msg, contains('index:Text:1'));
      expect(msg, contains('[0] Text'));
      expect(msg, contains('[1] Text'));
    });

    test('empty matches still shows count', () {
      final error = SelectorError('No match', matchCount: 0);
      final msg = error.toString();
      expect(msg, contains('No match'));
      expect(msg, contains('0'));
    });
  });

  group('collectNodes', () {
    test('flattens simple tree', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'v1',
        'description': 'ElevatedButton',
        'children': <Object?>[],
      }, nodes);
      expect(nodes, hasLength(1));
      expect(nodes[0].valueId, 'v1');
      expect(nodes[0].widgetType, 'ElevatedButton');
    });

    test('recurses into children', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'v1',
        'description': 'Column',
        'children': <Object?>[
          {'valueId': 'v2', 'description': 'Text'},
          {'valueId': 'v3', 'description': 'Button'},
        ],
      }, nodes);
      expect(nodes, hasLength(3));
      expect(nodes.map((n) => n.valueId), ['v1', 'v2', 'v3']);
    });

    test('skips nodes without valueId but recurses children', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'description': 'SkipMe',
        'children': <Object?>[
          {'valueId': 'v1', 'description': 'Child'},
        ],
      }, nodes);
      expect(nodes, hasLength(1));
      expect(nodes[0].valueId, 'v1');
    });

    test('handles null children', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'v1',
        'description': 'Leaf',
      }, nodes);
      expect(nodes, hasLength(1));
    });

    test(
        'uses description fallback for widgetType when widgetRuntimeType missing',
        () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'v1',
        'description': 'MyWidget',
        'children': <Object?>[],
      }, nodes);
      expect(nodes[0].widgetType, 'MyWidget');
    });

    test('prefers widgetRuntimeType over description', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'v1',
        'description': 'SomeDescription',
        'widgetRuntimeType': 'ActualType',
        'children': <Object?>[],
      }, nodes);
      expect(nodes[0].widgetType, 'ActualType');
    });

    test('captures first child id and type', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'parent',
        'description': 'Semantics',
        'children': <Object?>[
          {
            'valueId': 'child1',
            'description': 'Text',
            'widgetRuntimeType': 'Text'
          },
          {'valueId': 'child2', 'description': 'Button'},
        ],
      }, nodes);
      expect(nodes[0].firstChildId, 'child1');
      expect(nodes[0].firstChildType, 'Text');
    });

    test('firstChildId is null when children list is empty', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'v1',
        'description': 'Container',
        'children': <Object?>[],
      }, nodes);
      expect(nodes[0].firstChildId, isNull);
      expect(nodes[0].firstChildType, isNull);
    });

    test('skips non-map children', () {
      final nodes = <FlatNode>[];
      collectNodes({
        'valueId': 'v1',
        'description': 'Column',
        'children': <Object?>[
          'not a map',
          42,
          null,
          {'valueId': 'v2', 'description': 'Text'},
        ],
      }, nodes);
      expect(nodes, hasLength(2));
      expect(nodes[1].valueId, 'v2');
    });
  });

  group('extractKeyFromDescription', () {
    test('extracts quoted key', () {
      expect(
        extractKeyFromDescription("ElevatedButton-[<'increment_btn'>]"),
        'increment_btn',
      );
    });

    test('extracts unquoted key', () {
      expect(
        extractKeyFromDescription('Container-[<my_key>]'),
        'my_key',
      );
    });

    test('returns null when no key pattern found', () {
      expect(extractKeyFromDescription('Text("Hello")'), isNull);
    });

    test('returns null for empty string', () {
      expect(extractKeyFromDescription(''), isNull);
    });

    test('handles description with no brackets', () {
      expect(extractKeyFromDescription('ElevatedButton'), isNull);
    });
  });

  group('unquote', () {
    test('strips double quotes from string', () {
      expect(unquote('"Hello World"'), 'Hello World');
    });

    test('returns non-string values unchanged', () {
      expect(unquote(42), 42);
      expect(unquote(null), null);
      expect(unquote(3.14), 3.14);
      expect(unquote(true), true);
    });

    test('returns strings without wrapping quotes unchanged', () {
      expect(unquote('Hello'), 'Hello');
    });

    test('returns single-character quoted string', () {
      expect(unquote('"A"'), 'A');
    });

    test('does not strip single quotes', () {
      expect(unquote("'hello'"), "'hello'");
    });
  });
}
