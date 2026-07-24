import 'package:test/test.dart';
import 'package:flutter_devtools_mcp/src/actions.dart';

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
  });
}
