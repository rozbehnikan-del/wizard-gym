import 'dart:convert';
import 'dart:io';

import 'package:gymmane_server/src/auth_store.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('gymmane-auth-');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test(
    'issues 256-bit tokens and rotates refresh without changing session ID',
    () async {
      final store = AuthStore(dir.path, space: 'alice');
      await store.open();
      final first = await store.create(deviceName: 'test');
      expect(first.accessToken.length, greaterThanOrEqualTo(43));

      final second = await store.refresh(first.refreshToken);
      expect(second, isNotNull);
      expect(second!.refreshToken, isNot(first.refreshToken));
      expect(second.session.id, first.session.id);
      expect(store.sessions, hasLength(1));
      expect(store.sessions.single.revoked, isFalse);
      expect(store.access(second.accessToken), isNotNull);
    },
  );

  test('refresh replay revokes the complete session family', () async {
    final store = AuthStore(dir.path, space: 'alice');
    final first = await store.create(deviceName: 'test');
    final second = (await store.refresh(first.refreshToken))!;

    expect(await store.refresh(first.refreshToken), isNull);
    expect(store.access(first.accessToken), isNull);
    expect(store.access(second.accessToken), isNull);
    expect(store.sessions, hasLength(1));
    expect(store.sessions.single.revoked, isTrue);
  });

  test('concurrent refreshes cannot both consume a token', () async {
    final store = AuthStore(dir.path, space: 'alice');
    final first = await store.create(deviceName: 'test');

    final results = await Future.wait([
      store.refresh(first.refreshToken),
      store.refresh(first.refreshToken),
    ]);

    expect(results.whereType<NativeTokens>(), hasLength(1));
    expect(store.access(first.accessToken), isNull);
    expect(store.sessions.single.revoked, isTrue);
  });

  test('sessions and revocation survive restart', () async {
    final firstStore = AuthStore(dir.path, space: 'alice');
    final tokens = await firstStore.create(deviceName: 'test');

    final restored = AuthStore(dir.path, space: 'alice');
    await restored.open();
    expect(restored.access(tokens.accessToken), isNotNull);
    final rotated = await restored.refresh(tokens.refreshToken);
    expect(rotated, isNotNull);
    expect(rotated!.session.id, tokens.session.id);
    expect(await restored.revoke(tokens.session.id), isTrue);

    final after = AuthStore(dir.path, space: 'alice');
    await after.open();
    expect(after.access(tokens.accessToken), isNull);
    expect(after.access(rotated.accessToken), isNull);
  });

  test('refuses to partially restore a malformed session file', () async {
    final store = AuthStore(dir.path, space: 'alice');
    final token = await store.create(deviceName: 'test');
    final file = File(
      '${dir.path}${Platform.pathSeparator}native_sessions.json',
    );
    final existing = jsonDecode(await file.readAsString()) as List;
    await file.writeAsString(
      jsonEncode([
        ...existing,
        {'invalid': true},
      ]),
    );

    final restored = AuthStore(dir.path, space: 'alice');
    await expectLater(restored.open(), throwsFormatException);
    expect(restored.sessions, isEmpty);
    expect(token.session.space, 'alice');
  });

  test('refresh-token logout revokes the entire family', () async {
    final store = AuthStore(dir.path, space: 'alice');
    final first = await store.create(deviceName: 'test');
    final second = (await store.refresh(first.refreshToken))!;

    expect(await store.revokeByRefresh(second.refreshToken), isTrue);
    expect(store.access(second.accessToken), isNull);
    expect(store.sessions.single.revoked, isTrue);
  });

  test('failed persistence does not leave an in-memory session', () async {
    final blockingFile = File(
      '${dir.path}${Platform.pathSeparator}not-a-directory',
    )..writeAsStringSync('block');
    final store = AuthStore(
      '${blockingFile.path}${Platform.pathSeparator}child',
      space: 'alice',
    );

    await expectLater(
      store.create(deviceName: 'test'),
      throwsA(isA<FileSystemException>()),
    );
    expect(store.sessions, isEmpty);
  });
}
