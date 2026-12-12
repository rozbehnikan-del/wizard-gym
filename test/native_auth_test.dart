import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/auth/native_auth.dart';
import 'package:gymmane/services/server/transport.dart';

class _FakeSecureStore extends SecureCredentialStore {
  final Map<String, String> values = {};

  @override
  Future<bool> write(String key, String value) async {
    values[key] = value;
    return true;
  }

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<bool> delete(String key) async {
    values.remove(key);
    return true;
  }
}

class _FakeTransport implements SyncTransport {
  int refreshCount = 0;
  String? bearer;

  @override
  bool get available => true;

  @override
  Future<void> close() async {}

  @override
  Future<TransportReply> send(
    String method,
    String path, {
    Uint8List? body,
    Map<String, String> headers = const {},
  }) async {
    bearer = headers['authorization'];
    if (path.endsWith('/api/auth/native/login')) {
      return _json(200, {
        'access_token': 'access-1',
        'refresh_token': 'refresh-1',
        'expires_in': 900,
        'refresh_expires_in': 2592000,
        'session_id': 'session-1',
        'device_id': 'device-1',
        'space': 'ana',
      });
    }
    if (path.endsWith('/api/auth/native/refresh')) {
      refreshCount++;
      final request = jsonDecode(utf8.decode(body!));
      if (request['refresh_token'] != 'refresh-1') {
        return const TransportReply.failed(TransportFailure.unauthorized);
      }
      return _json(200, {
        'access_token': 'access-2',
        'refresh_token': 'refresh-2',
        'expires_in': 900,
        'refresh_expires_in': 2592000,
        'session_id': 'session-1',
        'device_id': 'device-1',
        'space': 'ana',
      });
    }
    if (path.endsWith('/api/auth/native/logout')) {
      return const TransportReply(204, null, {});
    }
    return const TransportReply.failed(TransportFailure.rejected);
  }

  TransportReply _json(int status, Map<String, Object?> value) =>
      TransportReply(status, Uint8List.fromList(utf8.encode(jsonEncode(value))), {});
}

void main() {
  test('native login, restore and rotation keep refresh credential in secure store', () async {
    final transport = _FakeTransport();
    final store = _FakeSecureStore();
    final session = NativeAuthSession(transport: transport, credentials: store);

    final login = await session.login(
      serverUri: 'https://aion.example',
      password: 'secret',
      personSpace: 'ana',
    );
    expect(login.ok, isTrue);
    expect(session.accessToken, 'access-1');
    expect(store.values['gymmane_native_refresh_token'], 'refresh-1');

    final restored = NativeAuthSession(transport: transport, credentials: store);
    expect(await restored.restore(), isTrue);
    restored.personSpace = 'ana';
    expect(await restored.refresh(), isTrue);
    expect(transport.refreshCount, 1);
    expect(restored.accessToken, 'access-2');
    expect(store.values['gymmane_native_refresh_token'], 'refresh-2');
  });

  test('concurrent refresh calls share one rotation', () async {
    final transport = _FakeTransport();
    final store = _FakeSecureStore();
    final session = NativeAuthSession(transport: transport, credentials: store);
    await session.login(serverUri: 'https://aion.example', password: 'secret', personSpace: 'ana');
    final first = session.refresh();
    final second = session.refresh();
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(transport.refreshCount, 1);
  });

  test('logout clears memory and secure refresh credential', () async {
    final transport = _FakeTransport();
    final store = _FakeSecureStore();
    final session = NativeAuthSession(transport: transport, credentials: store);
    await session.login(serverUri: 'https://aion.example', password: 'secret', personSpace: 'ana');

    expect(await session.logout(), isTrue);
    expect(session.accessToken, isNull);
    expect(session.refreshToken, isNull);
    expect(store.values, isEmpty);
  });
}
