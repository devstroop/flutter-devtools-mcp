import 'package:test/test.dart';
import 'package:flutter_devtools_mcp/src/tools/interact/navigate.dart';

void main() {
  group('escapeDartString', () {
    test('returns simple string unchanged', () {
      expect(escapeDartString('hello'), 'hello');
    });

    test('escapes backslash', () {
      expect(escapeDartString(r'path\to\file'), r'path\\to\\file');
    });

    test('escapes single quote', () {
      expect(escapeDartString("it's"), r"it\'s");
    });

    test('escapes newline', () {
      expect(escapeDartString('line1\nline2'), r'line1\nline2');
    });

    test('escapes all special characters', () {
      expect(
        escapeDartString(r"it's a\npath"),
        r"it\'s a\\npath",
      );
    });

    test('empty string returns empty', () {
      expect(escapeDartString(''), '');
    });
  });
}
