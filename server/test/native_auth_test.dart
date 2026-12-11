import 'dart:io';

import 'package:test/test.dart';
import '../lib/src/auth_store.dart';

void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('gymmane-auth-'); });
  tearDown(() async { if (await dir.exists()) await dir.delete(recursive: true); });

  test('issues 256-bit tokens, rotates refresh, and rejects replay', () async {
    final store = AuthStore(dir.path, space: 'alice');
    await store.open();
    final first = await store.create(deviceName: 'test');
    expect(first.accessToken.length, greaterThanOrEqualTo(42));
    final second = await store.refresh(first.refreshToken);
    expect(second, isNotNull);
    expect(second!.refreshToken, isNot(first.refreshToken));
    expect(await store.refresh(first.refreshToken), isNull);
    expect(store.access(second.accessToken), isNotNull);
  });

  test('sessions survive restart and revocation survives restart', () async {
    final firstStore = AuthStore(dir.path, space: 'alice');
    final tokens = await firstStore.create(deviceName: 'test');
    final restored = AuthStore(dir.path, space: 'alice');
    await restored.open();
    expect(restored.access(tokens.accessToken), isNotNull);
    await restored.revoke(tokens.session.id);
    final after = AuthStore(dir.path, space: 'alice');
    await after.open();
    expect(after.access(tokens.accessToken), isNull);
  });
}
