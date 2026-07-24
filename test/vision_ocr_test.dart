import 'package:test/test.dart';
import 'package:flutter_devtools_mcp/src/tools/vision/ocr_engine.dart';

void main() {
  group('OcrWord.fromJson', () {
    test('parses all fields correctly', () {
      final word = OcrWord.fromJson({
        'text': 'Hello',
        'x': 10.0,
        'y': 20.0,
        'width': 50.0,
        'height': 12.0,
        'cx': 35.0,
        'cy': 26.0,
      });
      expect(word.text, 'Hello');
      expect(word.x, 10.0);
      expect(word.y, 20.0);
      expect(word.width, 50.0);
      expect(word.height, 12.0);
      expect(word.cx, 35.0);
      expect(word.cy, 26.0);
    });

    test('parses integer values as doubles', () {
      final word = OcrWord.fromJson({
        'text': 'Test',
        'x': 1,
        'y': 2,
        'width': 3,
        'height': 4,
        'cx': 5,
        'cy': 6,
      });
      expect(word.x, 1.0);
      expect(word.y, 2.0);
      expect(word.width, 3.0);
      expect(word.height, 4.0);
      expect(word.cx, 5.0);
      expect(word.cy, 6.0);
    });
  });

  group('OcrLine.fromJson', () {
    test('parses with empty words list', () {
      final line = OcrLine.fromJson({
        'text': 'Hello World',
        'x': 0.0,
        'y': 0.0,
        'width': 200.0,
        'height': 20.0,
        'words': [],
      });
      expect(line.text, 'Hello World');
      expect(line.words, isEmpty);
    });

    test('parses with multiple words', () {
      final line = OcrLine.fromJson({
        'text': 'Hello World',
        'x': 0.0,
        'y': 0.0,
        'width': 100.0,
        'height': 20.0,
        'words': [
          {'text': 'Hello', 'x': 0.0, 'y': 0.0, 'width': 40.0, 'height': 20.0, 'cx': 20.0, 'cy': 10.0},
          {'text': 'World', 'x': 45.0, 'y': 0.0, 'width': 45.0, 'height': 20.0, 'cx': 67.5, 'cy': 10.0},
        ],
      });
      expect(line.text, 'Hello World');
      expect(line.words, hasLength(2));
      expect(line.words[0].text, 'Hello');
      expect(line.words[1].text, 'World');
    });
  });

  group('OcrResult.fromJson', () {
    test('parses with lines and screen dimensions', () {
      final result = OcrResult.fromJson({
        'text': 'Hello\nWorld',
        'lines': [
          {
            'text': 'Hello',
            'x': 0.0, 'y': 0.0, 'width': 50.0, 'height': 20.0,
            'words': [
              {'text': 'Hello', 'x': 0.0, 'y': 0.0, 'width': 50.0, 'height': 20.0, 'cx': 25.0, 'cy': 10.0},
            ],
          },
          {
            'text': 'World',
            'x': 0.0, 'y': 25.0, 'width': 50.0, 'height': 20.0,
            'words': [
              {'text': 'World', 'x': 0.0, 'y': 25.0, 'width': 50.0, 'height': 20.0, 'cx': 25.0, 'cy': 35.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      expect(result.text, 'Hello\nWorld');
      expect(result.lines, hasLength(2));
      expect(result.screenWidth, 375);
      expect(result.screenHeight, 812);
    });

    test('screenWidth and screenHeight from int values', () {
      final result = OcrResult.fromJson({
        'text': '',
        'lines': [],
        'screen_width': 414,
        'screen_height': 896,
      });
      expect(result.screenWidth, 414);
      expect(result.screenHeight, 896);
    });
  });

  group('OcrResult.findText', () {
    test('finds matching word case-insensitively', () {
      final result = OcrResult.fromJson({
        'text': 'Submit Form',
        'lines': [
          {
            'text': 'Submit Form',
            'x': 0.0, 'y': 0.0, 'width': 100.0, 'height': 20.0,
            'words': [
              {'text': 'Submit', 'x': 0.0, 'y': 0.0, 'width': 50.0, 'height': 20.0, 'cx': 25.0, 'cy': 10.0},
              {'text': 'Form', 'x': 55.0, 'y': 0.0, 'width': 40.0, 'height': 20.0, 'cx': 75.0, 'cy': 10.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      final matches = result.findText('submit');
      expect(matches, hasLength(1));
      expect(matches[0].text, 'Submit');
    });

    test('returns empty list when text not found', () {
      final result = OcrResult.fromJson({
        'text': 'Hello',
        'lines': [
          {
            'text': 'Hello',
            'x': 0.0, 'y': 0.0, 'width': 50.0, 'height': 20.0,
            'words': [
              {'text': 'Hello', 'x': 0.0, 'y': 0.0, 'width': 50.0, 'height': 20.0, 'cx': 25.0, 'cy': 10.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      expect(result.findText('Goodbye'), isEmpty);
    });

    test('matches substring within word', () {
      final result = OcrResult.fromJson({
        'text': 'Testing',
        'lines': [
          {
            'text': 'Testing',
            'x': 0.0, 'y': 0.0, 'width': 60.0, 'height': 20.0,
            'words': [
              {'text': 'Testing', 'x': 0.0, 'y': 0.0, 'width': 60.0, 'height': 20.0, 'cx': 30.0, 'cy': 10.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      expect(result.findText('test'), hasLength(1));
      expect(result.findText('ting'), hasLength(1));
    });

    test('returns multiple matches', () {
      final result = OcrResult.fromJson({
        'text': 'Item 1 Item 2',
        'lines': [
          {
            'text': 'Item 1',
            'x': 0.0, 'y': 0.0, 'width': 50.0, 'height': 20.0,
            'words': [
              {'text': 'Item', 'x': 0.0, 'y': 0.0, 'width': 30.0, 'height': 20.0, 'cx': 15.0, 'cy': 10.0},
              {'text': '1', 'x': 35.0, 'y': 0.0, 'width': 10.0, 'height': 20.0, 'cx': 40.0, 'cy': 10.0},
            ],
          },
          {
            'text': 'Item 2',
            'x': 0.0, 'y': 25.0, 'width': 50.0, 'height': 20.0,
            'words': [
              {'text': 'Item', 'x': 0.0, 'y': 25.0, 'width': 30.0, 'height': 20.0, 'cx': 15.0, 'cy': 35.0},
              {'text': '2', 'x': 35.0, 'y': 25.0, 'width': 10.0, 'height': 20.0, 'cx': 40.0, 'cy': 35.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      expect(result.findText('Item'), hasLength(2));
    });

    test('returns empty for empty lines', () {
      final result = OcrResult.fromJson({
        'text': '',
        'lines': [],
        'screen_width': 375,
        'screen_height': 812,
      });
      expect(result.findText('anything'), isEmpty);
    });
  });
}
