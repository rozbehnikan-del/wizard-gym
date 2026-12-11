import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class NativeSession {
  NativeSession({required this.id, required this.family, required this.space, required this.deviceId, required this.deviceName, required this.accessHash, required this.accessExpires, required this.refreshHash, required this.refreshExpires, required this.created, required this.revoked});
  final String id, family, space, deviceId, deviceName, accessHash, refreshHash;
  final DateTime accessExpires, refreshExpires, created;
  bool revoked;

  Map<String, Object?> toJson() => {'id': id, 'family': family, 'space': space, 'deviceId': deviceId, 'deviceName': deviceName, 'accessHash': accessHash, 'accessExpires': accessExpires.toIso8601String(), 'refreshHash': refreshHash, 'refreshExpires': refreshExpires.toIso8601String(), 'created': created.toIso8601String(), 'revoked': revoked};
  static NativeSession? fromJson(Object? value) {
    if (value is! Map) return null;
    try {
      return NativeSession(id: value['id'] as String, family: value['family'] as String, space: value['space'] as String, deviceId: value['deviceId'] as String, deviceName: (value['deviceName'] as String?) ?? '', accessHash: value['accessHash'] as String, accessExpires: DateTime.parse(value['accessExpires'] as String), refreshHash: value['refreshHash'] as String, refreshExpires: DateTime.parse(value['refreshExpires'] as String), created: DateTime.parse(value['created'] as String), revoked: value['revoked'] == true);
    } catch (_) { return null; }
  }
}

class NativeTokens {
  NativeTokens(this.session, this.accessToken, this.refreshToken);
  final NativeSession session;
  final String accessToken, refreshToken;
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
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is List) for (final item in decoded) { final s = NativeSession.fromJson(item); if (s != null && s.space == space) _sessions[s.id] = s; }
    } catch (_) {}
  }

  Future<T> serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (_, __) {});
    return result;
  }

  Future<void> _save() async {
    await Directory(dir).create(recursive: true);
    final temp = File('$dir/native_sessions.json.${_random(8)}.tmp');
    await temp.writeAsString(jsonEncode(_sessions.values.map((s) => s.toJson()).toList()), flush: true);
    await temp.rename(_file.path);
  }

  Future<NativeTokens> create({required String deviceName}) => serialized(() async {
    final now = DateTime.now().toUtc();
    final access = _random(32), refresh = _random(32), id = _random(16), family = _random(16), device = _random(16);
    final s = NativeSession(id: id, family: family, space: space, deviceId: device, deviceName: deviceName, accessHash: hash(access), accessExpires: now.add(const Duration(minutes: 15)), refreshHash: hash(refresh), refreshExpires: now.add(const Duration(days: 30)), created: now, revoked: false);
    _sessions[id] = s; await _save(); return NativeTokens(s, access, refresh);
  });

  Future<NativeTokens?> refresh(String token) => serialized(() async {
    final hashValue = hash(token); NativeSession? found;
    for (final s in _sessions.values) { if (s.refreshHash == hashValue) { found = s; break; } }
    final s = found; if (s == null) return null;
    if (s.revoked || DateTime.now().toUtc().isAfter(s.refreshExpires)) {
      if (s.revoked) { for (final item in _sessions.values) { if (item.family == s.family) item.revoked = true; } await _save(); }
      return null;
    }
    s.revoked = true; // rotation consumes this session; a new session in the same family is created below.
    final now = DateTime.now().toUtc(); final access = _random(32), refresh = _random(32);
    final next = NativeSession(id: _random(16), family: s.family, space: s.space, deviceId: s.deviceId, deviceName: s.deviceName, accessHash: hash(access), accessExpires: now.add(const Duration(minutes: 15)), refreshHash: hash(refresh), refreshExpires: s.refreshExpires, created: s.created, revoked: false);
    _sessions[next.id] = next; await _save(); return NativeTokens(next, access, refresh);
  });

  NativeSession? access(String token) { final h = hash(token); for (final s in _sessions.values) { if (!s.revoked && s.accessHash == h && DateTime.now().toUtc().isBefore(s.accessExpires)) return s; } return null; }
  Future<bool> revoke(String id) => serialized(() async { final s = _sessions[id]; if (s == null) return false; for (final item in _sessions.values) { if (item.family == s.family) item.revoked = true; } await _save(); return true; });
  Future<bool> revokeByRefresh(String token) => serialized(() async { final h = hash(token); for (final s in _sessions.values) { if (s.refreshHash == h) { s.revoked = true; await _save(); return true; } } return false; });
  List<NativeSession> get sessions => List.unmodifiable(_sessions.values);

  static String hash(String token) => sha256.convert(utf8.encode(token)).toString();
  static String _random(int bytes) { final r = Random.secure(); return base64Url.encode(Uint8List.fromList(List.generate(bytes, (_) => r.nextInt(256)))).replaceAll('=', ''); }
}
