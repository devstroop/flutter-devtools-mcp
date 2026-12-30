import 'package:test/test.dart';
import 'package:fdtools/src/actions.dart';

void main() {
  group('NodeBounds', () {
    test('centerX and centerY calculate correctly', () {
      final bounds = NodeBounds(x: 100, y: 200, width: 50, height: 30);
      expect(bounds.centerX, 125.0);
      expect(bounds.centerY, 215.0);
    });

    test('toJson produces correct map', () {
      final bounds = NodeBounds(x: 10, y: 20, width: 30, height: 40);
      expect(bounds.toJson(), {'x': 10.0, 'y': 20.0, 'w': 30.0, 'h': 40.0});
    });

    test('centerX and centerY with zero dimensions', () {
      final bounds = NodeBounds(x: 0, y: 0, width: 0, height: 0);
      expect(bounds.centerX, 0.0);
      expect(bounds.centerY, 0.0);
    });

    test('centerX and centerY with negative dimensions', () {
      final bounds = NodeBounds(x: 100, y: 200, width: -50, height: -30);
      expect(bounds.centerX, 75.0);
      expect(bounds.centerY, 185.0);
    });
  });

  group('extractBoundsFromProperties', () {
    test('extracts from size + offset', () {
      final result = extractBoundsFromProperties([
        {'name': 'size', 'description': 'Size(200.0, 48.0)'},
        {'name': 'offset', 'description': 'Offset(10.0, 20.0)'},
      ]);
      expect(result, isNotNull);
      expect(result!.x, 10.0);
      expect(result.y, 20.0);
      expect(result.width, 200.0);
      expect(result.height, 48.0);
    });

    test('extracts from size + paintOffset', () {
      final result = extractBoundsFromProperties([
        {'name': 'size', 'description': 'Size(100.0, 24.0)'},
        {'name': 'paintOffset', 'description': 'Offset(5.0, 8.0)'},
      ]);
      expect(result, isNotNull);
      expect(result!.x, 5.0);
      expect(result.y, 8.0);
      expect(result.width, 100.0);
      expect(result.height, 24.0);
    });

    test('extracts from paintBounds rect', () {
      final result = extractBoundsFromProperties([
        {
          'name': 'paintBounds',
          'description': 'Rect.fromLTWH(15.0, 25.0, 120.0, 36.0)'
        },
      ]);
      expect(result, isNotNull);
      expect(result!.x, 15.0);
      expect(result.y, 25.0);
      expect(result.width, 120.0);
      expect(result.height, 36.0);
    });

    test('extracts from semanticBounds rect', () {
      final result = extractBoundsFromProperties([
        {
          'name': 'semanticBounds',
          'description': 'Rect.fromLTWH(0.0, 0.0, 375.0, 812.0)'
        },
      ]);
      expect(result, isNotNull);
      expect(result!.x, 0.0);
      expect(result.y, 0.0);
      expect(result.width, 375.0);
      expect(result.height, 812.0);
    });

    test('rect fills in missing offset when only size is present', () {
      // rect uses ??= so it fills in values not already set by size/offset
      final result = extractBoundsFromProperties([
        {'name': 'size', 'description': 'Size(200.0, 48.0)'},
        {
          'name': 'paintBounds',
          'description': 'Rect.fromLTWH(99.0, 88.0, 100.0, 25.0)'
        },
      ]);
      expect(result, isNotNull);
      expect(result!.x, 99.0);
      expect(result.y, 88.0);
      // size still provides width/height (not overridden by rect since
      // size sets them first, then rect's ??= has no effect)
      expect(result.width, 200.0);
      expect(result.height, 48.0);
    });

    test('offset takes precedence over rect when both set x/y', () {
      // offset sets x/y first, rect's ??= won't override
      final result = extractBoundsFromProperties([
        {'name': 'size', 'description': 'Size(200.0, 48.0)'},
        {'name': 'offset', 'description': 'Offset(10.0, 20.0)'},
        {
          'name': 'paintBounds',
          'description': 'Rect.fromLTWH(99.0, 88.0, 1.0, 2.0)'
        },
      ]);
      expect(result, isNotNull);
      expect(result!.x, 10.0); // offset wins, rect's ??= is no-op
      expect(result.y, 20.0);
    });

    test('returns null when no size property found', () {
      final result = extractBoundsFromProperties([
        {'name': 'offset', 'description': 'Offset(10.0, 20.0)'},
      ]);
      expect(result, isNull);
    });

    test('returns null with empty list', () {
      final result = extractBoundsFromProperties([]);
      expect(result, isNull);
    });

    test('handles non-map entries gracefully', () {
      final result = extractBoundsFromProperties([
        'not a map',
        42,
        null,
        {'name': 'size', 'description': 'Size(100.0, 50.0)'},
      ]);
      expect(result, isNotNull);
      expect(result!.width, 100.0);
      expect(result.height, 50.0);
    });

    test('extracts decimal coordinate values', () {
      final result = extractBoundsFromProperties([
        {'name': 'size', 'description': 'Size(100.5, 48.25)'},
        {'name': 'offset', 'description': 'Offset(10.125, 20.75)'},
      ]);
      expect(result, isNotNull);
      expect(result!.x, 10.125);
      expect(result.y, 20.75);
      expect(result.width, 100.5);
      expect(result.height, 48.25);
    });

    test('paintOffset fills x/y, rect fills width/height', () {
      final result = extractBoundsFromProperties([
        {'name': 'paintOffset', 'description': 'Offset(1.0, 2.0)'},
        {
          'name': 'paintBounds',
          'description': 'Rect.fromLTWH(50.0, 60.0, 300.0, 200.0)'
        },
      ]);
      expect(result, isNotNull);
      expect(result!.x, 1.0); // paintOffset sets x, rect ??= is no-op
      expect(result.y, 2.0);
      expect(result.width, 300.0);
      expect(result.height, 200.0);
    });

    test('handles null description gracefully', () {
      final result = extractBoundsFromProperties([
        {'name': 'size', 'description': null},
      ]);
      expect(result, isNull);
    });
  });
}
