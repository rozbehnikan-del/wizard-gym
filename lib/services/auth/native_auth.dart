import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:gymmane/services/server/transport.dart';

class SecureCredentialStore {
  SecureCredentialStore({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('gymmane/secure');

  final MethodChannel _channel;

  Future<bool> write(String key, String value) async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('write', {'key': key, 'value': value}) == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<String?> read(String key) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('read', {'key': key});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<bool> delete(String key) async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('delete', {'key': key}) == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

class NativeAuthSession {
  NativeAuthSession({required SyncTransport transport, SecureCredentialStore? credentials})
    : _transport = transport,
      _credentials = credentials ?? SecureCredentialStore();

  static const _refreshKey = 'gymmane_native_refresh_token';

  final SyncTransport _transport;
  final SecureCredentialStore _credentials;
  String? accessToken;
  String? refreshToken;
  String? personSpace;
  String? sessionId;
  String? deviceId;
  DateTime? accessExpiresAt;
  DateTime? refreshExpiresAt;
  Future<bool>? _refreshing;

  Future<bool> restore() async {
    refreshToken = await _credentials.read(_refreshKey);
    return refreshToken?.isNotEmpty == true;
  }

  Future<TransportReply> login({
    required String serverUri,
    required String password,
    required String personSpace,
    String deviceName = 'AION GYM',
  }) async {
    if (!_validServerUri(serverUri)) return const TransportReply.failed(TransportFailure.rejected);
    final response = await _transport.send(
      'POST',
      '${_personPath(personSpace)}api/auth/native/login',
      body: _jsonBytes({'password': password, 'device_name': deviceName}),
    );
    if (response.ok) await _apply(response.bytes);
    return response;
  }

  Future<bool> _apply(Uint8List? bytes) async {
    if (bytes == null) return false;
    try {
      final value = jsonDecode(utf8.decode(bytes));
      if (value is! Map) return false;
      final nextAccess = value['access_token'];
      final nextRefresh = value['refresh_token'];
      final expiresIn = value['expires_in'];
      final refreshExpiresIn = value['refresh_expires_in'];
      final space = value['space'];
      final session = value['session_id'];
      final device = value['device_id'];
      if (nextAccess is! String ||
          nextRefresh is! String ||
          expiresIn is! num ||
          refreshExpiresIn is! num ||
          space is! String ||
          session is! String ||
          device is! String) {
        return false;
      }
      if (!await _credentials.write(_refreshKey, nextRefresh)) return false;
      accessToken = nextAccess;
      refreshToken = nextRefresh;
      personSpace = space;
      sessionId = session;
      deviceId = device;
      accessExpiresAt = DateTime.now().add(Duration(seconds: expiresIn.toInt()));
      refreshExpiresAt = DateTime.now().add(Duration(seconds: refreshExpiresIn.toInt()));
      return true;
    } on FormatException {
      return false;
    }
  }

  Future<bool> refresh() {
    final existing = _refreshing;
    if (existing != null) return existing;
    final future = _refreshOnce();
    _refreshing = future;
    return future.whenComplete(() => _refreshing = null);
  }

  Future<bool> _refreshOnce() async {
    final token = refreshToken ?? await _credentials.read(_refreshKey);
    if (token == null || personSpace == null) return false;
    final response = await _transport.send(
      'POST',
      '${_personPath(personSpace)}api/auth/native/refresh',
      body: _jsonBytes({'refresh_token': token}),
    );
    if (!response.ok) return false;
    return _apply(response.bytes);
  }

  Future<bool> logout() async {
    if (accessToken != null && personSpace != null) {
      await _transport.send(
        'POST',
        '${_personPath(personSpace)}api/auth/native/logout',
        headers: {'authorization': 'Bearer $accessToken'},
      );
    }
    accessToken = null;
    refreshToken = null;
    personSpace = null;
    sessionId = null;
    deviceId = null;
    accessExpiresAt = null;
    refreshExpiresAt = null;
    return _credentials.delete(_refreshKey);
  }

  Map<String, String>? authorizationHeaders() {
    final token = accessToken;
    return token == null ? null : {'authorization': 'Bearer $token'};
  }

  static bool _validServerUri(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return false;
    return uri.scheme == 'https' ||
        ((uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1') && uri.scheme == 'http');
  }

  static String _personPath(String? space) =>
      space == null || space.isEmpty ? '/' : '/${Uri.encodeComponent(space)}/';

  static Uint8List _jsonBytes(Map<String, dynamic> value) =>
      Uint8List.fromList(utf8.encode(jsonEncode(value)));
}
