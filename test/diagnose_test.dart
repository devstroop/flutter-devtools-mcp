import 'package:test/test.dart';
import 'package:fdtools/src/connection.dart';
import 'package:fdtools/src/tools/diagnose/diagnose.dart';

void main() {
  group('findErrorIndicators', () {
    test('detects ErrorWidget type', () {
      final result = findErrorIndicators({
        'type': '_ErrorWidget',
        'id': 'v1',
      });
      expect(result, hasLength(1));
      expect(result[0], contains('ErrorWidget'));
    });

    test('detects ErrorWidget in children', () {
      final result = findErrorIndicators({
        'type': 'Column',
        'children': [
          {'type': '_ErrorWidget', 'id': 'v2'},
        ],
      });
      expect(result, hasLength(1));
      expect(result[0], contains('ErrorWidget'));
    });

    test('detects Scaffold with error text', () {
      final result = findErrorIndicators({
        'type': 'Scaffold',
        'text': 'An error occurred',
        'children': [],
      });
      expect(result, hasLength(1));
      expect(result[0], contains('Scaffold'));
      expect(result[0], contains('error'));
    });

    test('Scaffold without error text is not flagged', () {
      final result = findErrorIndicators({
        'type': 'Scaffold',
        'text': 'Normal content',
        'children': [],
      });
      expect(result, isEmpty);
    });

    test('returns empty for healthy tree', () {
      final result = findErrorIndicators({
        'type': 'MaterialApp',
        'children': [
          {'type': 'Scaffold', 'children': []},
        ],
      });
      expect(result, isEmpty);
    });

    test('handles node without type', () {
      final result = findErrorIndicators({'id': 'v1'});
      expect(result, isEmpty);
    });

    test('detects multiple error indicators', () {
      final result = findErrorIndicators({
        'type': 'Column',
        'children': [
          {'type': '_ErrorWidget', 'id': 'v1'},
          {'type': 'Scaffold', 'text': 'an error occurred', 'children': []},
        ],
      });
      expect(result, hasLength(2));
    });
  });

  group('findBlankScreenPatterns', () {
    test('detects Scaffold with no children', () {
      final result = findBlankScreenPatterns({
        'type': 'Scaffold',
        'children': [],
      });
      expect(result, hasLength(1));
      expect(result[0], contains('Scaffold'));
      expect(result[0], contains('no children'));
    });

    test('Scaffold with children is not flagged', () {
      final result = findBlankScreenPatterns({
        'type': 'Scaffold',
        'children': [
          {'type': 'Column', 'children': []},
        ],
      });
      expect(result, isEmpty);
    });

    test('does NOT flag ProviderScope or UncontrolledProviderScope', () {
      final result = findBlankScreenPatterns({
        'type': 'ProviderScope',
        'children': [
          {
            'type': 'UncontrolledProviderScope',
            'children': [
              {
                'type': 'MaterialApp',
                'children': [
                  {
                    'type': 'Scaffold',
                    'children': [
                      {'type': 'Text', 'text': 'Hello'},
                    ],
                  },
                ],
              },
            ],
          },
        ],
      });
      expect(result, isEmpty);
    });

    test('returns empty for normal app tree', () {
      final result = findBlankScreenPatterns({
        'type': 'MaterialApp',
        'children': [
          {
            'type': 'Scaffold',
            'children': [
              {'type': 'Column', 'children': []},
            ],
          },
        ],
      });
      expect(result, isEmpty);
    });

    test('handles node without type', () {
      final result = findBlankScreenPatterns({'id': 'v1'});
      expect(result, isEmpty);
    });

    test('handles null children on Scaffold', () {
      final result = findBlankScreenPatterns({'type': 'Scaffold'});
      expect(result, hasLength(1));
      expect(result[0], contains('no children'));
    });
  });

  group('FlutterConnection error ring buffer', () {
    test('caps recentErrors at maxRecentErrors and supports clearErrors', () {
      final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:12345/ws');
      for (var i = 0; i < FlutterConnection.maxRecentErrors + 10; i++) {
        conn.recordError({'summary': 'Error #$i'});
      }
      expect(conn.recentErrors, hasLength(FlutterConnection.maxRecentErrors));
      expect(conn.recentErrors.first['summary'], 'Error #10');
      expect(conn.recentErrors.last['summary'], 'Error #59');

      conn.clearErrors();
      expect(conn.recentErrors, isEmpty);
    });
  });
}
