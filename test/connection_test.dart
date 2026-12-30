import 'package:test/test.dart';
import 'package:fdtools/src/connection.dart';

void main() {
  group('FlutterConnection', () {
    group('constructor', () {
      test('accepts localhost URL', () {
        final conn = FlutterConnection(vmServiceUrl: 'ws://localhost:12345/ws');
        expect(conn.vmServiceUrl, 'ws://localhost:12345/ws');
      });

      test('accepts 127.0.0.1 URL', () {
        final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:54321/ws');
        expect(conn.vmServiceUrl, 'ws://127.0.0.1:54321/ws');
      });

      test('accepts ::1 URL', () {
        final conn = FlutterConnection(vmServiceUrl: 'ws://[::1]:12345/ws');
        expect(conn.vmServiceUrl, 'ws://[::1]:12345/ws');
      });

      test('rejects remote URL', () {
        expect(
          () => FlutterConnection(vmServiceUrl: 'ws://10.0.0.1:1234/ws'),
          throwsA(isA<ArgumentError>()),
        );
      });

      test('rejects hostname URL', () {
        expect(
          () => FlutterConnection(vmServiceUrl: 'ws://example.com:1234/ws'),
          throwsA(isA<ArgumentError>()),
        );
      });

      test('rejects malformed URL', () {
        expect(
          () => FlutterConnection(vmServiceUrl: 'not a url at all'),
          throwsA(isA<ArgumentError>()),
        );
      });
    });

    group('URL normalization', () {
      test('converts http:// to ws:// and appends /ws', () {
        final conn = FlutterConnection(vmServiceUrl: 'http://127.0.0.1:12345/');
        expect(conn.vmServiceUrl, 'ws://127.0.0.1:12345/ws');
      });

      test('converts https:// to wss://', () {
        final conn =
            FlutterConnection(vmServiceUrl: 'https://127.0.0.1:12345/');
        expect(conn.vmServiceUrl, 'wss://127.0.0.1:12345/ws');
      });

      test('preserves existing ws:// scheme', () {
        final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:54321/ws');
        expect(conn.vmServiceUrl, 'ws://127.0.0.1:54321/ws');
      });

      test('preserves auth token path segment', () {
        final conn = FlutterConnection(
          vmServiceUrl: 'ws://127.0.0.1:54321/abc123=/ws',
        );
        expect(conn.vmServiceUrl, 'ws://127.0.0.1:54321/abc123=/ws');
      });

      test('normalizes http URL with auth token', () {
        final conn = FlutterConnection(
          vmServiceUrl: 'http://127.0.0.1:54321/Ex97WPNegP0=/',
        );
        expect(
          conn.vmServiceUrl,
          'ws://127.0.0.1:54321/Ex97WPNegP0=/ws',
        );
      });
    });

    group('maskUrlToken', () {
      test('masks auth token in http URL', () {
        expect(
          FlutterConnection.maskUrlToken('ws://127.0.0.1:54321/abc123=/ws'),
          'ws://127.0.0.1:54321/***/ws',
        );
      });

      test('masks long auth token', () {
        expect(
          FlutterConnection.maskUrlToken(
              'ws://127.0.0.1:54321/Ex97WPNegP0=/ws'),
          'ws://127.0.0.1:54321/***/ws',
        );
      });

      test('masks single-segment relative URI', () {
        // Uri.tryParse treats bare text as a relative URI with one path segment
        expect(
          FlutterConnection.maskUrlToken('not a url'),
          '***',
        );
      });

      test('returns URL unchanged with no path segments', () {
        expect(
          FlutterConnection.maskUrlToken('ws://127.0.0.1:54321'),
          'ws://127.0.0.1:54321',
        );
      });

      test('masks first segment in multi-segment path', () {
        expect(
          FlutterConnection.maskUrlToken(
              'ws://127.0.0.1:54321/token123/extra/end'),
          'ws://127.0.0.1:54321/***/extra/end',
        );
      });
    });

    group('pre-connect access', () {
      late FlutterConnection conn;

      setUp(() {
        conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:12345/ws');
      });

      test('service throws StateError before connect', () {
        expect(() => conn.service, throwsA(isA<StateError>()));
      });

      test('isolateId throws StateError before connect', () {
        expect(() => conn.isolateId, throwsA(isA<StateError>()));
      });

      test('rootLibraryId throws StateError before connect', () {
        expect(() => conn.rootLibraryId, throwsA(isA<StateError>()));
      });
    });

    group('disconnect', () {
      test('disconnect on unconnected instance does not throw', () async {
        final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:12345/ws');
        // Should not throw even when not connected
        await conn.disconnect();
        expect(() => conn.service, throwsA(isA<StateError>()));
      });
    });

    group('cancel', () {
      test('cancel before connect eagerly completes', () {
        final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:12345/ws');
        // Should not throw
        conn.cancel();
      });

      test('double cancel is safe', () {
        final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:12345/ws');
        conn.cancel();
        conn.cancel(); // Should not throw
      });
    });
  });
}
