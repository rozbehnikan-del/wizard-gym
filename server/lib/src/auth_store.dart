import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class NativeSession {
  NativeSession({
    required this.id,
    required this.recordId,
    required this.family,
    required this.space,
    required this.deviceId,
    required this.deviceName,
    required this.accessHash,
    required this.accessExpires,
    required this.refreshHash,
    required this.refreshExpires,
    required this.created,
    required this.issuedAt,
    required this.revoked,
  });

  final String id;
  final String recordId;
  final String family;
  final String space;
  final String deviceId;
  final String deviceName;
  final String accessHash;
  final String refreshHash;
  final DateTime accessExpires;
  final DateTime refreshExpires;
  final DateTime created;
  final DateTime issuedAt;
  bool revoked;

  Map<String, Object?> toJson() => {
    'id': id,
    'recordId': recordId,
    'family': family,
    'space': space,
    'deviceId': deviceId,
    'deviceName': deviceName,
    'accessHash': accessHash,
    'accessExpires': accessExpires.toIso8601String(),
    'refreshHash': refreshHash,
    'refreshExpires': refreshExpires.toIso8601String(),
    'created': created.toIso8601String(),
    'issuedAt': issuedAt.toIso8601String(),
    'revoked': revoked,
  };

  static NativeSession fromJson(Object? value) {
    if (value is! Map) {
      throw const FormatException('Native session record must be an object');
    }

    String requiredString(String key) {
      final item = value[key];
      if (item is! String || item.isEmpty) {
        throw FormatException('Invalid native session field: $key');
      }
      return item;
    }

    DateTime requiredDate(String key) {
      try {
        return DateTime.parse(requiredString(key)).toUtc();
      } on FormatException {
        rethrow;
      } catch (_) {
        throw FormatException('Invalid native session field: $key');
      }
    }

    final id = requiredString('id');
    final family = requiredString('family');
    final space = requiredString('space');
    final deviceId = requiredString('deviceId');
    final deviceName = value['deviceName'];
    final accessHash = requiredString('accessHash');
    final refreshHash = requiredString('refreshHash');
    final accessExpires = requiredDate('accessExpires');
    final refreshExpires = requiredDate('refreshExpires');
    final created = requiredDate('created');
    final issuedAt = value['issuedAt'] == null
        ? created
        : requiredDate('issuedAt');
    final revoked = value['revoked'];
    final recordId = value['recordId'] ?? id;

    if (recordId is! String ||
        recordId.isEmpty ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(family) ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(deviceId) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(accessHash) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(refreshHash) ||
        deviceName is! String ||
        deviceName.length > 100 ||
        revoked is! bool ||
        !accessExpires.isAfter(issuedAt) ||
        !refreshExpires.isAfter(created) ||
        issuedAt.isBefore(created) ||
        issuedAt.isAfter(refreshExpires)) {
      throw const FormatException('Invalid native session record');
    }

    return NativeSession(
      id: id,
      recordId: recordId,
      family: family,
      space: space,
      deviceId: deviceId,
      deviceName: deviceName,
      accessHash: accessHash,
      accessExpires: accessExpires,
      refreshHash: refreshHash,
      refreshExpires: refreshExpires,
      created: created,
      issuedAt: issuedAt,
      revoked: revoked,
    );
  }
}

class NativeTokens {
  NativeTokens(this.session, this.accessToken, this.refreshToken);

  final NativeSession session;
  final String accessToken;
  final String refreshToken;
}

class AuthStore {
  AuthStore(this.dir, {required this.space});

  final String dir;
  final String space;
  final Map<String, NativeSession> _sessions = {};
  Future<void> _queue = Future.value();
  File get _file => File('$dir/native_sessions.json');

  Future<void> open() async {
    final file = _file;
    if (!await file.exists()) return;

    final Object? decoded;
    try {
      decoded = jsonDecode(await file.readAsString());
    } on FormatException catch (error) {
      throw FormatException('Unable to decode native session store: $error');
    }
    if (decoded is! List) {
      throw const FormatException('Native session store must be a list');
    }

    final restored = <String, NativeSession>{};
    for (final item in decoded) {
      final session = NativeSession.fromJson(item);
      if (session.space != space) {
        throw const FormatException('Native session belongs to another space');
      }
      if (restored.containsKey(session.recordId)) {
        throw const FormatException('Duplicate native session record');
      }
      restored[session.recordId] = session;
    }
    _sessions
      ..clear()
      ..addAll(restored);
  }

  Future<T> serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return result;
  }

  Future<void> _save() async {
    await Directory(dir).create(recursive: true);
    final temp = File('$dir/native_sessions.json.${_random(8)}.tmp');
    await temp.writeAsString(
      jsonEncode(_sessions.values.map((session) => session.toJson()).toList()),
      flush: true,
    );
    await temp.rename(_file.path);
  }

  Future<NativeTokens> create({required String deviceName}) =>
      serialized(() async {
        final now = DateTime.now().toUtc();
        final access = _random(32);
        final refresh = _random(32);
        final id = _random(16);
        final session = NativeSession(
          id: id,
          recordId: _random(16),
          family: _random(16),
          space: space,
          deviceId: _random(16),
          deviceName: deviceName,
          accessHash: hash(access),
          accessExpires: now.add(const Duration(minutes: 15)),
          refreshHash: hash(refresh),
          refreshExpires: now.add(const Duration(days: 30)),
          created: now,
          issuedAt: now,
          revoked: false,
        );
        _sessions[session.recordId] = session;
        try {
          await _save();
        } catch (_) {
          _sessions.remove(session.recordId);
          rethrow;
        }
        return NativeTokens(session, access, refresh);
      });

  Future<NativeTokens?> refresh(String token) => serialized(() async {
    final hashValue = hash(token);
    NativeSession? found;
    for (final session in _sessions.values) {
      if (session.refreshHash == hashValue) {
        found = session;
        break;
      }
    }
    final session = found;
    if (session == null) return null;
    if (session.revoked ||
        !DateTime.now().toUtc().isBefore(session.refreshExpires)) {
      if (session.revoked) {
        final changed = _revokeFamily(session.family);
        try {
          await _save();
        } catch (_) {
          for (final item in changed) {
            item.revoked = false;
          }
          rethrow;
        }
      }
      return null;
    }

    session.revoked = true;
    final now = DateTime.now().toUtc();
    final access = _random(32);
    final refresh = _random(32);
    final next = NativeSession(
      id: session.id,
      recordId: _random(16),
      family: session.family,
      space: session.space,
      deviceId: session.deviceId,
      deviceName: session.deviceName,
      accessHash: hash(access),
      accessExpires: now.add(const Duration(minutes: 15)),
      refreshHash: hash(refresh),
      refreshExpires: session.refreshExpires,
      created: session.created,
      issuedAt: now,
      revoked: false,
    );
    _sessions[next.recordId] = next;
    try {
      await _save();
    } catch (_) {
      session.revoked = false;
      _sessions.remove(next.recordId);
      rethrow;
    }
    return NativeTokens(next, access, refresh);
  });

  NativeSession? access(String token) {
    final hashValue = hash(token);
    for (final session in _sessions.values) {
      if (!session.revoked &&
          session.accessHash == hashValue &&
          DateTime.now().toUtc().isBefore(session.accessExpires)) {
        return session;
      }
    }
    return null;
  }

  Future<bool> revoke(String id) => serialized(() async {
    NativeSession? session;
    for (final item in _sessions.values) {
      if (item.id == id) {
        session = item;
        break;
      }
    }
    if (session == null) return false;
    final changed = _revokeFamily(session.family);
    try {
      await _save();
    } catch (_) {
      for (final item in changed) {
        item.revoked = false;
      }
      rethrow;
    }
    return true;
  });

  Future<bool> revokeByRefresh(String token) => serialized(() async {
    final hashValue = hash(token);
    NativeSession? found;
    for (final session in _sessions.values) {
      if (session.refreshHash == hashValue) {
        found = session;
        break;
      }
    }
    if (found == null) return false;
    final changed = _revokeFamily(found.family);
    try {
      await _save();
    } catch (_) {
      for (final item in changed) {
        item.revoked = false;
      }
      rethrow;
    }
    return true;
  });

  List<NativeSession> get sessions {
    final latestByFamily = <String, NativeSession>{};
    for (final session in _sessions.values) {
      final current = latestByFamily[session.family];
      if (current == null || session.issuedAt.isAfter(current.issuedAt)) {
        latestByFamily[session.family] = session;
      }
    }
    return List.unmodifiable(latestByFamily.values);
  }

  List<NativeSession> _revokeFamily(String family) {
    final changed = <NativeSession>[];
    for (final session in _sessions.values) {
      if (session.family == family && !session.revoked) {
        session.revoked = true;
        changed.add(session);
      }
    }
    return changed;
  }

  static String hash(String token) =>
      sha256.convert(utf8.encode(token)).toString();

  static String _random(int bytes) {
    final random = Random.secure();
    return base64Url
        .encode(
          Uint8List.fromList(List.generate(bytes, (_) => random.nextInt(256))),
        )
        .replaceAll('=', '');
  }
}
