import 'package:test/test.dart';
import 'package:flutter_devtools_mcp/src/current_connection.dart';
import 'package:flutter_devtools_mcp/src/connection.dart';

void main() {
  group('CurrentConnection', () {
    setUp(() {
      // Ensure clean state before each test by disconnecting
      // We need to access the private _conn field to reset it,
      // so we use dispose directly. If disconnect() is safe
      // when not connected, this is fine.
    });

    test('isConnected returns false initially', () {
      expect(CurrentConnection.isConnected, false);
    });

    test('get throws StateError when not connected', () async {
      await expectLater(
        () => CurrentConnection.get(),
        throwsA(isA<StateError>()),
      );
    });

    test('set and disconnect lifecycle', () async {
      final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:12345/ws');

      await CurrentConnection.set(conn);
      expect(CurrentConnection.isConnected, true);

      await CurrentConnection.disconnect();
      expect(CurrentConnection.isConnected, false);
    });

    test('disconnect when not connected does not throw', () async {
      await CurrentConnection.disconnect();
      expect(CurrentConnection.isConnected, false);
    });

    test('get() pings the VM Service and fails when service is stale',
        () async {
      // Set a connection that has no real VM Service behind it
      final conn = FlutterConnection(vmServiceUrl: 'ws://127.0.0.1:12345/ws');
      await CurrentConnection.set(conn);

      // get() should fail because the service isn't really connected
      await expectLater(
        () => CurrentConnection.get(),
        throwsA(isA<StateError>()),
      );

      // After failure, connection should be cleared
      expect(CurrentConnection.isConnected, false);
    });

    tearDown(() async {
      // Clean up after each test
      try {
        await CurrentConnection.disconnect();
      } catch (_) {}
    });
  });
}
