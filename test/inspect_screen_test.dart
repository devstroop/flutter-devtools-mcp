import 'package:test/test.dart';
import 'package:flutter_devtools_mcp/src/tools/vision/inspect_screen.dart';
import 'package:flutter_devtools_mcp/src/tools/vision/ocr_engine.dart';

void main() {
  group('normalizeBounds', () {
    test('normalizes {x, y, w, h} format', () {
      final result = normalizeBounds({'x': 10, 'y': 20, 'w': 100, 'h': 50});
      expect(result, isNotNull);
      expect(result!['x'], 10.0);
      expect(result['y'], 20.0);
      expect(result['w'], 100.0);
      expect(result['h'], 50.0);
    });

    test('normalizes {left, top, width, height} format', () {
      final result = normalizeBounds({'left': 10, 'top': 20, 'width': 100, 'height': 50});
      expect(result, isNotNull);
      expect(result!['x'], 10.0);
      expect(result['y'], 20.0);
      expect(result['w'], 100.0);
      expect(result['h'], 50.0);
    });

    test('computes w from right - left', () {
      final result = normalizeBounds({'x': 10, 'y': 20, 'right': 110, 'bottom': 70});
      expect(result, isNotNull);
      expect(result!['x'], 10.0);
      expect(result['y'], 20.0);
      expect(result['w'], 100.0);
      expect(result['h'], 50.0);
    });

    test('returns null for non-map input', () {
      expect(normalizeBounds(null), isNull);
      expect(normalizeBounds('string'), isNull);
      expect(normalizeBounds(42), isNull);
    });

    test('returns null for empty map', () {
      expect(normalizeBounds({}), isNull);
    });

    test('returns null when width/height missing and no right/bottom', () {
      expect(normalizeBounds({'x': 10, 'y': 20}), isNull);
    });

    test('returns null for zero or negative dimensions', () {
      expect(normalizeBounds({'x': 0, 'y': 0, 'w': 0, 'h': 100}), isNull);
      expect(normalizeBounds({'x': 0, 'y': 0, 'w': -10, 'h': 100}), isNull);
      expect(normalizeBounds({'x': 0, 'y': 0, 'w': 100, 'h': 0}), isNull);
      expect(normalizeBounds({'x': 0, 'y': 0, 'w': 100, 'h': -10}), isNull);
    });
  });

  group('matchScore', () {
    test('full token match scores for each token', () {
      expect(matchScore('hello world', 'hello world'), 2);
    });

    test('partial token match', () {
      expect(matchScore('hello world foo', 'hello'), 1);
    });

    test('no match returns 0', () {
      expect(matchScore('hello world', 'goodbye'), 0);
    });

    test('ignores single-character tokens in target', () {
      expect(matchScore('hello world', 'h'), 0);
    });

    test('splits on punctuation', () {
      expect(matchScore('hello, world!', 'hello'), 1);
      expect(matchScore('hello-world_test', 'hello'), 1);
      expect(matchScore('hello:world', 'hello'), 1);
    });

    test('multi-token matching', () {
      expect(matchScore('the quick brown fox', 'quick fox'), 2);
    });

    test('empty target returns 0', () {
      expect(matchScore('hello world', ''), 0);
    });

    test('empty line text returns 0', () {
      expect(matchScore('', 'hello'), 0);
    });
  });

  group('flattenWidgets', () {
    test('flattens single node without children', () {
      final result = flattenWidgets({
        'id': 'v1',
        'type': 'Container',
      });
      expect(result, hasLength(1));
      expect(result[0]['type'], 'Container');
    });

    test('flattens with children recursively', () {
      final result = flattenWidgets({
        'id': 'v1',
        'type': 'Column',
        'children': [
          {'id': 'v2', 'type': 'Text'},
          {'id': 'v3', 'type': 'Button'},
        ],
      });
      expect(result, hasLength(3));
    });

    test('includes text, label, key, bounds, enabled, visible if present', () {
      final result = flattenWidgets({
        'id': 'v1',
        'type': 'Text',
        'text': 'Hello',
        'label': 'hello_label',
        'key': 'hello_key',
        'bounds': {'x': 0, 'y': 0, 'w': 100, 'h': 20},
        'enabled': true,
        'visible': true,
      });
      expect(result[0]['text'], 'Hello');
      expect(result[0]['label'], 'hello_label');
      expect(result[0]['key'], 'hello_key');
      expect(result[0]['bounds'], isNotNull);
      expect(result[0]['enabled'], true);
      expect(result[0]['visible'], true);
    });

    test('omits optional fields when absent', () {
      final result = flattenWidgets({
        'id': 'v1',
        'type': 'Container',
      });
      expect(result[0].containsKey('text'), false);
      expect(result[0].containsKey('label'), false);
      expect(result[0].containsKey('key'), false);
      expect(result[0].containsKey('bounds'), false);
      expect(result[0].containsKey('enabled'), false);
      expect(result[0].containsKey('visible'), false);
    });

    test('handles null children', () {
      final result = flattenWidgets({'id': 'v1', 'type': 'Container'});
      expect(result, hasLength(1));
    });

    test('skips non-map children', () {
      final result = flattenWidgets({
        'id': 'v1',
        'type': 'Column',
        'children': ['string', 42, null, {'id': 'v2', 'type': 'Text'}],
      });
      expect(result, hasLength(2));
    });
  });

  group('crossReference', () {
    test('produces both entries for matched widget+line', () {
      final widgets = [
        {'type': 'Text', 'text': 'Hello', 'id': 'v1'},
      ];
      final ocr = OcrResult.fromJson({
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
      final elements = crossReference(widgets, ocr, 2.0);
      expect(elements, hasLength(1));
      expect(elements[0]['source'], 'both');
      expect(elements[0]['type'], 'Text');
      expect(elements[0]['text'], 'Hello');
      expect(elements[0]['ocrVerified'], true);
    });

    test('adds unmatched widgets as widget source', () {
      final widgets = [
        {'type': 'Text', 'text': 'Unmatched', 'id': 'v1'},
      ];
      final ocr = OcrResult.fromJson({
        'text': 'Other Text',
        'lines': [
          {
            'text': 'Other Text',
            'x': 0.0, 'y': 0.0, 'width': 80.0, 'height': 20.0,
            'words': [
              {'text': 'Other', 'x': 0.0, 'y': 0.0, 'width': 40.0, 'height': 20.0, 'cx': 20.0, 'cy': 10.0},
              {'text': 'Text', 'x': 45.0, 'y': 0.0, 'width': 35.0, 'height': 20.0, 'cx': 62.5, 'cy': 10.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      final elements = crossReference(widgets, ocr, 1.0);
      expect(elements, hasLength(2));
      final widgetSource = elements.firstWhere((e) => e['source'] == 'widget');
      expect(widgetSource['type'], 'Text');
      expect(widgetSource['text'], 'Unmatched');
      expect(widgetSource['ocrVerified'], false);
    });

    test('adds unmatched OCR lines as ocr source', () {
      final widgets = <Map<String, Object?>>[];
      final ocr = OcrResult.fromJson({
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
      final elements = crossReference(widgets, ocr, 1.0);
      expect(elements, hasLength(1));
      expect(elements[0]['source'], 'ocr');
      expect(elements[0]['text'], 'Hello');
    });

    test('sorts elements by y then x', () {
      final widgets = <Map<String, Object?>>[];
      final ocr = OcrResult.fromJson({
        'text': 'B\nA',
        'lines': [
          {
            'text': 'B',
            'x': 0.0, 'y': 50.0, 'width': 10.0, 'height': 10.0,
            'words': [
              {'text': 'B', 'x': 0.0, 'y': 50.0, 'width': 10.0, 'height': 10.0, 'cx': 5.0, 'cy': 55.0},
            ],
          },
          {
            'text': 'A',
            'x': 0.0, 'y': 0.0, 'width': 10.0, 'height': 10.0,
            'words': [
              {'text': 'A', 'x': 0.0, 'y': 0.0, 'width': 10.0, 'height': 10.0, 'cx': 5.0, 'cy': 5.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      final elements = crossReference(widgets, ocr, 1.0);
      expect(elements, hasLength(2));
      expect(elements[0]['text'], 'A');
      expect(elements[1]['text'], 'B');
    });

    test('skips OCR lines with empty words', () {
      final widgets = <Map<String, Object?>>[];
      final ocr = OcrResult.fromJson({
        'text': '',
        'lines': [
          {
            'text': 'Empty',
            'x': 0.0, 'y': 0.0, 'width': 10.0, 'height': 10.0,
            'words': [],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      final elements = crossReference(widgets, ocr, 1.0);
      expect(elements, isEmpty);
    });

    test('applies DPR scaling to bounds in both and ocr entries', () {
      final widgets = [
        {'type': 'Text', 'text': 'Hello', 'id': 'v1'},
      ];
      final ocr = OcrResult.fromJson({
        'text': 'Hello',
        'lines': [
          {
            'text': 'Hello',
            'x': 100.0, 'y': 200.0, 'width': 50.0, 'height': 20.0,
            'words': [
              {'text': 'Hello', 'x': 100.0, 'y': 200.0, 'width': 50.0, 'height': 20.0, 'cx': 125.0, 'cy': 210.0},
            ],
          },
        ],
        'screen_width': 750,
        'screen_height': 1624,
      });
      final elements = crossReference(widgets, ocr, 2.0);
      expect(elements, hasLength(1));
      final bounds = elements[0]['bounds'] as Map;
      expect(bounds['x'], 50.0);
      expect(bounds['y'], 100.0);
      expect(bounds['w'], 25.0);
      expect(bounds['h'], 10.0);
    });

    test('each widget matched at most once', () {
      // Two widgets, one OCR line — only the best match should pair
      final widgets = [
        {'type': 'Text', 'text': 'Foo', 'id': 'v1'},
        {'type': 'Text', 'text': 'Bar', 'id': 'v2'},
      ];
      final ocr = OcrResult.fromJson({
        'text': 'Foo',
        'lines': [
          {
            'text': 'Foo',
            'x': 0.0, 'y': 0.0, 'width': 30.0, 'height': 10.0,
            'words': [
              {'text': 'Foo', 'x': 0.0, 'y': 0.0, 'width': 30.0, 'height': 10.0, 'cx': 15.0, 'cy': 5.0},
            ],
          },
        ],
        'screen_width': 375,
        'screen_height': 812,
      });
      final elements = crossReference(widgets, ocr, 1.0);
      final bothSources = elements.where((e) => e['source'] == 'both').toList();
      expect(bothSources, hasLength(1));
      expect(bothSources[0]['text'], 'Foo');
    });
  });
}
