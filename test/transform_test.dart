import 'package:test/test.dart';
import 'package:flutter_devtools_mcp/src/transform.dart';

void main() {
  group('transformTree', () {
    test('extracts id and type from raw node', () {
      final result = transformTree({
        'valueId': 'inspector-0x123',
        'description': 'ElevatedButton',
        'children': <Object?>[],
      });
      expect(result['id'], 'inspector-0x123');
      expect(result['type'], 'ElevatedButton');
    });

    test('falls back to objectId when valueId missing', () {
      final result = transformTree({
        'objectId': 'objects/42',
        'description': 'Text',
      });
      expect(result['id'], 'objects/42');
    });

    test('extracts key from properties', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Container',
        'properties': <Object?>[
          <String, Object?>{'name': 'key', 'description': 'my_key'},
        ],
      });
      expect(result['key'], 'my_key');
    });

    test('extracts label from properties', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Semantics',
        'properties': <Object?>[
          <String, Object?>{'name': 'label', 'description': 'Submit'},
        ],
      });
      expect(result['label'], 'Submit');
    });

    test('extracts text data from properties', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Text',
        'properties': <Object?>[
          <String, Object?>{'name': 'data', 'description': 'Hello'},
        ],
      });
      expect(result['text'], 'Hello');
    });

    test('detects disabled state from onPressed=null', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'ElevatedButton',
        'properties': <Object?>[
          <String, Object?>{'name': 'onPressed', 'description': 'null'},
        ],
      });
      expect(result['enabled'], false);
    });

    test('enabled is absent when onPressed is not null', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'ElevatedButton',
        'properties': <Object?>[
          <String, Object?>{'name': 'onPressed', 'description': '() {}'},
        ],
      });
      // Only null callbacks set enabled=false; non-null means no entry
      expect(result.containsKey('enabled'), false);
    });

    test('enabled is false when onTap is null', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'GestureDetector',
        'properties': <Object?>[
          <String, Object?>{'name': 'onTap', 'description': 'null'},
        ],
      });
      expect(result['enabled'], false);
    });

    test('enabled is false from name=enabled with false', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Checkbox',
        'properties': <Object?>[
          <String, Object?>{'name': 'enabled', 'description': 'false'},
        ],
      });
      expect(result['enabled'], false);
    });

    test('enabled not set from name=enabled with true', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Checkbox',
        'properties': <Object?>[
          <String, Object?>{'name': 'enabled', 'description': 'true'},
        ],
      });
      // Only 'false' triggers enabled=false; 'true' does not set enabled
      expect(result.containsKey('enabled'), false);
    });

    test('ignores non-map properties', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Text',
        'properties': <Object?>[
          'not a map',
          42,
          null,
        ],
      });
      expect(result['id'], 'v1');
    });

    test('handles null properties gracefully', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Container',
      });
      expect(result['id'], 'v1');
    });

    test('empty children list omits children key', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Column',
        'children': <Object?>[],
      });
      // transformTree skips adding children when list is empty
      expect(result.containsKey('children'), false);
    });

    test('recurses children', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Column',
        'children': <Object?>[
          <String, Object?>{
            'valueId': 'v2',
            'description': 'Text',
            'properties': <Object?>[
              <String, Object?>{'name': 'data', 'description': 'Hello'},
            ],
          },
        ],
      });
      final children = result['children'] as List;
      expect(children, hasLength(1));
      expect((children[0] as Map)['type'], 'Text');
    });

    test('marks inScrollable for ListView children', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'ListView',
        'children': <Object?>[
          <String, Object?>{
            'valueId': 'v2',
            'description': 'ListTile',
          },
        ],
      });
      expect(result['inScrollable'], true);
      final children = result['children'] as List;
      expect((children[0] as Map)['inScrollable'], true);
    });

    test('extracts bounds from renderObject', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Container',
        'renderObject': <String, Object?>{
          'properties': <Object?>[
            <String, Object?>{
              'name': 'size',
              'description': 'Size(200.0, 48.0)',
            },
            <String, Object?>{
              'name': 'paintBounds',
              'description': 'Rect.fromLTWH(10.0, 20.0, 200.0, 48.0)',
            },
          ],
        },
      });
      expect(result['bounds'], isNotNull);
      final bounds = result['bounds'] as Map<String, Object?>;
      expect(bounds['w'], 200.0);
      expect(bounds['h'], 48.0);
      expect(result['visible'], true);
    });

    test('visible is absent when render object has no size properties', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Offstage',
        'renderObject': <String, Object?>{
          'properties': <Object?>[],
        },
      });
      // Without Size/paintBounds properties, bounds are not extracted,
      // so 'visible' is not set at all
      expect(result.containsKey('visible'), false);
    });

    test('type uses description field directly', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Text("Hello World")',
      });
      // type comes from description, not from widgetRuntimeType
      expect(result['type'], 'Text("Hello World")');
    });

    test('handles singleChildScrollView as scrollable', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'SingleChildScrollView',
        'children': <Object?>[
          <String, Object?>{'valueId': 'v2', 'description': 'Column'},
        ],
      });
      expect(result['inScrollable'], true);
      final children = result['children'] as List;
      expect((children[0] as Map)['inScrollable'], true);
    });

    test('child with null valueId gets null id', () {
      final result = transformTree({
        'valueId': 'v1',
        'description': 'Column',
        'children': <Object?>[
          <String, Object?>{'description': 'NoValueId'},
        ],
      });
      final children = result['children'] as List;
      expect(children, hasLength(1));
      expect((children[0] as Map)['id'], isNull);
      expect((children[0] as Map)['type'], 'NoValueId');
    });
  });

  group('flattenTree', () {
    test('flattens nested tree depth-first', () {
      final tree = transformTree({
        'valueId': 'v1',
        'description': 'Column',
        'children': <Object?>[
          <String, Object?>{'valueId': 'v2', 'description': 'Text'},
          <String, Object?>{'valueId': 'v3', 'description': 'Button'},
        ],
      });
      final flat = flattenTree(tree);
      expect(flat, hasLength(3));
      expect(flat[0]['type'], 'Column');
      expect(flat[1]['type'], 'Text');
      expect(flat[2]['type'], 'Button');
      // Flattened nodes should not have children key
      expect(flat[0].containsKey('children'), false);
    });

    test('flattens empty tree', () {
      final tree = transformTree({
        'valueId': 'v1',
        'description': 'Container',
      });
      final flat = flattenTree(tree);
      expect(flat, hasLength(1));
      expect(flat[0]['type'], 'Container');
    });

    test('flattens deep nesting', () {
      final tree = transformTree({
        'valueId': 'v1',
        'description': 'Column',
        'children': <Object?>[
          <String, Object?>{
            'valueId': 'v2',
            'description': 'Row',
            'children': <Object?>[
              <String, Object?>{'valueId': 'v3', 'description': 'Text'},
              <String, Object?>{'valueId': 'v4', 'description': 'Icon'},
            ],
          },
        ],
      });
      final flat = flattenTree(tree);
      expect(flat, hasLength(4));
      expect(flat[2]['type'], 'Text');
      expect(flat[3]['type'], 'Icon');
    });
  });
}
