import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'transport_stub.dart' if (dart.library.js_interop) 'transport_web.dart' as net;
import 'transport.dart';

typedef ServerLinkSender =
    Future<TransportReply> Function(
      String method,
      String path, {
      Uint8List? body,
      Map<String, String>? headers,
    });

Future<TransportReply> _webSend(
  String method,
  String path, {
  Uint8List? body,
  Map<String, String>? headers,
}) => net.send(method, path, body: body, headers: headers ?? const {});

@immutable
class SyncConflict {
  const SyncConflict({
    required this.localText,
    required this.remoteText,
    required this.baseRevision,
    required this.remoteRevision,
    required this.detectedAt,
  });

  final String localText;
  final String? remoteText;
  final int? baseRevision;
  final int remoteRevision;
  final DateTime detectedAt;

  SyncConflict withLocalText(String text) => SyncConflict(
    localText: text,
    remoteText: remoteText,
    baseRevision: baseRevision,
    remoteRevision: remoteRevision,
    detectedAt: detectedAt,
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'remoteText': remoteText,
    'baseRevision': baseRevision,
    'remoteRevision': remoteRevision,
    'detectedAt': detectedAt.toIso8601String(),
  };

  static SyncConflict parse(String raw, {required String localText}) {
    final value = jsonDecode(raw);
    if (value is! Map ||
        value['version'] != 1 ||
        (value['remoteText'] != null && value['remoteText'] is! String) ||
        (value['baseRevision'] != null && value['baseRevision'] is! int) ||
        value['remoteRevision'] is! int ||
        value['remoteRevision'] < 0 ||
        value['detectedAt'] is! String) {
      throw const FormatException('Invalid saved synchronization conflict.');
    }
    final detectedAt = DateTime.tryParse(value['detectedAt'] as String);
    if (detectedAt == null) {
      throw const FormatException('Invalid saved synchronization conflict time.');
    }
    return SyncConflict(
      localText: localText,
      remoteText: value['remoteText'] as String?,
      baseRevision: value['baseRevision'] as int?,
      remoteRevision: value['remoteRevision'] as int,
      detectedAt: detectedAt,
    );
  }
}

class ServerLink extends ChangeNotifier {
  ServerLink._()
    : _send = _webSend,
      _transportAvailable = kIsWeb && net.transportAvailable,
      _writePreference = null;

  @visibleForTesting
  ServerLink.forTest({
    required ServerLinkSender send,
    Future<bool> Function(String key, String value)? writePreference,
  }) : _send = send,
       _transportAvailable = true,
       _writePreference = writePreference;

  static final ServerLink instance = ServerLink._();

  static const _stateKey = 'gymmane_v1';
  static const _outboxKey = 'gymmane_sync_outbox_v1';
  static const _conflictKey = 'gymmane_sync_conflict_v1';
  static const _revisionKey = 'gymmane_sync_revision_v1';

  final ServerLinkSender _send;
  final bool _transportAvailable;
  final Future<bool> Function(String key, String value)? _writePreference;

  SharedPreferences? _prefs;
  bool available = false;
  bool online = true;
  int rev = 0;
  String? remoteText;
  DateTime? savedAt;
  String? syncError;

  String? _pending;
  int? _pendingBaseRevision;
  SyncConflict? _conflict;
  bool _sending = false;
  Timer? _poll;
  bool _started = false;

  bool Function(String text, {required bool conflict, required bool fromPhone})? onRemote;
  void Function()? onPersistenceError;

  bool get busy => _sending || (_pending != null && _conflict == null);
  String? get pendingText => _pending;
  SyncConflict? get conflict => _conflict;

  static String? get person => kIsWeb ? net.personName : null;

  void signOut() => net.signOut();

  Future<void> connect() async {
    if (!_transportAvailable) return;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final savedConflict = _prefs!.getString(_conflictKey);
      final savedOutbox = _prefs!.getString(_outboxKey);

      if (savedConflict != null) {
        final local = _prefs!.getString(_stateKey);
        if (local == null) {
          throw const FormatException('A saved sync conflict has no local state snapshot.');
        }
        _conflict = SyncConflict.parse(savedConflict, localText: local);
        _pending = _conflict!.localText;
        _pendingBaseRevision = _conflict!.baseRevision ?? _conflict!.remoteRevision;
      } else if (savedOutbox != null) {
        _pendingBaseRevision = _parseOutbox(savedOutbox);
        _pending = _prefs!.getString(_stateKey);
        if (_pending == null) {
          throw const FormatException('A saved sync outbox has no local state snapshot.');
        }
      }

      final remote = await _fetchState();
      if (remote == null) return;
      available = true;
      rev = remote.revision;
      remoteText = remote.text;
      _setOnline(true);

      if (_conflict != null) {
        notifyListeners();
        return;
      }

      if (_pending != null) {
        if (_pending == remoteText) {
          await _clearOutbox();
          await _saveRevision(rev);
          return;
        }
        if (_pendingBaseRevision != rev) {
          await _recordConflict(remote);
          return;
        }
        notifyListeners();
        return;
      }

      final local = _prefs!.getString(_stateKey);
      if (local != null && local.isNotEmpty && local != '{}' && local != remoteText) {
        final lastRevision = int.tryParse(_prefs!.getString(_revisionKey) ?? '');
        _pending = local;
        _pendingBaseRevision = lastRevision;
        await _recordConflict(remote);
        return;
      }

      if (remoteText == null && local != null && local.isNotEmpty && local != '{}') {
        _pending = local;
        _pendingBaseRevision = rev;
        await _persistOutbox(rev);
      } else {
        await _saveRevision(rev);
      }
      notifyListeners();
    } on Object catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
    }
  }

  void start() {
    if (_started) return;
    if (!available) return;
    _started = true;
    if (_conflict != null) {
      onRemote?.call(_conflict!.remoteText ?? '', conflict: true, fromPhone: false);
    } else if (_pending != null) {
      unawaited(_drain());
    }
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => check());
    if (kIsWeb) net.onPageVisible(check);
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> push(String text) async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _setPreference(_stateKey, text);
      if (!available) return;

      if (_conflict != null) {
        _pending = text;
        _pendingBaseRevision = _conflict!.baseRevision ?? _conflict!.remoteRevision;
        _conflict = _conflict!.withLocalText(text);
        await _saveConflict(_conflict!);
        notifyListeners();
        return;
      }
      if (text == remoteText && _pending == null) return;

      _pending = text;
      _pendingBaseRevision ??= rev;
      await _persistOutbox(_pendingBaseRevision!);
      notifyListeners();
      if (!_sending) unawaited(_drain());
    } on Object catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
      rethrow;
    }
  }

  Future<void> keepLocal() async {
    final savedConflict = _conflict;
    if (!available || savedConflict == null) return;
    final latestRemote = await _fetchState();
    if (latestRemote == null) return;

    final local = _prefs?.getString(_stateKey) ?? savedConflict.localText;
    await _setPreference(_stateKey, local);
    await _persistOutbox(latestRemote.revision);
    await _removePreference(_conflictKey);

    rev = latestRemote.revision;
    remoteText = latestRemote.text;
    _pending = local;
    _pendingBaseRevision = rev;
    _conflict = null;
    syncError = null;
    notifyListeners();
    if (!_sending) unawaited(_drain());
  }

  Future<String?> useServer() async {
    final savedConflict = _conflict;
    if (!available || savedConflict == null) return null;
    final latestRemote = await _fetchState();
    if (latestRemote == null) return null;

    final text = latestRemote.text ?? '{}';
    await _setPreference(_stateKey, text);
    await _removePreference(_outboxKey);
    await _removePreference(_conflictKey);
    await _saveRevision(latestRemote.revision);

    rev = latestRemote.revision;
    remoteText = latestRemote.text;
    _pending = null;
    _pendingBaseRevision = null;
    _conflict = null;
    syncError = null;
    notifyListeners();
    return text;
  }

  void exportConflictCopies() {
    final savedConflict = _conflict;
    if (!kIsWeb || savedConflict == null) return;
    final suffix = savedConflict.detectedAt.millisecondsSinceEpoch;
    net.download(
      'aion-conflict-local-$suffix.json',
      Uint8List.fromList(utf8.encode(savedConflict.localText)),
      'application/json',
    );
    net.download(
      'aion-conflict-server-$suffix.json',
      Uint8List.fromList(utf8.encode(savedConflict.remoteText ?? '{}')),
      'application/json',
    );
  }

  void _setOnline(bool value) {
    if (online == value) return;
    online = value;
    notifyListeners();
  }

  Future<void> _drain() async {
    if (_sending || _conflict != null || _pending == null) return;
    _sending = true;
    var wait = 2;
    try {
      while (_pending != null && _conflict == null) {
        final text = _pending!;
        final baseRevision = _pendingBaseRevision ?? rev;
        final response = await _send(
          'PUT',
          'api/state',
          body: Uint8List.fromList(utf8.encode(text)),
          headers: {'content-type': 'application/json', 'x-gymmane-base-rev': '$baseRevision'},
        );
        if (response.ok) {
          final nextRevision = _responseRevision(response);
          if (nextRevision == null || response.bytes == null) {
            _setOnline(false);
            break;
          }
          _setOnline(true);
          wait = 2;
          rev = nextRevision;
          remoteText = text;
          savedAt = DateTime.now();
          await _saveRevision(nextRevision);

          if (_pending == text) {
            await _clearOutbox();
          } else {
            _pendingBaseRevision = nextRevision;
            await _persistOutbox(nextRevision);
          }
          notifyListeners();
          continue;
        }
        if (response.conflict) {
          _setOnline(true);
          final remote = await _fetchState();
          if (remote != null) await _recordConflict(remote);
          break;
        }
        _setOnline(false);
        await Future<void>.delayed(Duration(seconds: wait));
        wait = wait >= 30 ? 30 : wait * 2;
      }
    } on Object catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
    } finally {
      _sending = false;
      notifyListeners();
    }
  }

  Future<void> check() async {
    if (!available) return;
    if (_conflict != null) return;
    if (_pending != null) {
      if (!_sending) unawaited(_drain());
      return;
    }
    final response = await _send('GET', 'api/rev');
    if (!response.ok || response.bytes == null) {
      _setOnline(false);
      return;
    }
    try {
      final value = jsonDecode(utf8.decode(response.bytes!));
      if (value is! Map || value['rev'] is! num || (value['rev'] as num) < 0) {
        throw const FormatException('Invalid remote revision response.');
      }
      _setOnline(true);
      final remoteRevision = (value['rev'] as num).toInt();
      if (remoteRevision > rev) await _pull();
    } on FormatException catch (error, stackTrace) {
      _reportPersistenceError(error, stackTrace);
    }
  }

  Future<void> _pull() async {
    final remote = await _fetchState();
    if (remote == null) return;
    final localText = _prefs?.getString(_stateKey);
    remoteText = remote.text;
    final applied =
        remote.text != null &&
        (onRemote?.call(remote.text!, conflict: false, fromPhone: remote.fromPhone) ?? false);
    if (!applied && localText != null && localText != remote.text) {
      _pending = localText;
      _pendingBaseRevision ??= rev;
      await _recordConflict(remote);
      return;
    }
    rev = remote.revision;
    await _saveRevision(rev);
    notifyListeners();
  }

  Future<void> _recordConflict(_RemoteState remote) async {
    final local = _pending ?? _prefs?.getString(_stateKey);
    if (local == null) return;
    if (local == remote.text) {
      rev = remote.revision;
      remoteText = remote.text;
      await _saveRevision(rev);
      await _clearOutbox();
      return;
    }
    final conflict = SyncConflict(
      localText: local,
      remoteText: remote.text,
      baseRevision: _pendingBaseRevision,
      remoteRevision: remote.revision,
      detectedAt: DateTime.now(),
    );
    await _saveConflict(conflict);
    _conflict = conflict;
    _pending = local;
    remoteText = remote.text;
    rev = remote.revision;
    notifyListeners();
    onRemote?.call(remote.text ?? '', conflict: true, fromPhone: remote.fromPhone);
  }

  Future<_RemoteState?> _fetchState() async {
    final response = await _send('GET', 'api/state');
    if (response.status == 204) {
      return _RemoteState(
        text: null,
        revision: response.revision ?? 0,
        fromPhone: response.headers['x-gymmane-source'] == 'phone',
      );
    }
    if (!response.ok || response.bytes == null || response.revision == null) {
      _setOnline(false);
      return null;
    }
    try {
      final text = utf8.decode(response.bytes!);
      if (jsonDecode(text) is! Map) {
        _setOnline(false);
        return null;
      }
      return _RemoteState(
        text: text,
        revision: response.revision!,
        fromPhone: response.headers['x-gymmane-source'] == 'phone',
      );
    } on FormatException {
      _setOnline(false);
      return null;
    }
  }

  Future<void> _persistOutbox(int baseRevision) async {
    await _setPreference(
      _outboxKey,
      jsonEncode({'version': 1, 'baseRevision': baseRevision, 'queuedAt': DateTime.now().toIso8601String()}),
    );
    _pendingBaseRevision = baseRevision;
  }

  int _parseOutbox(String raw) {
    final value = jsonDecode(raw);
    if (value is! Map ||
        value['version'] != 1 ||
        value['baseRevision'] is! int ||
        value['baseRevision'] < 0) {
      throw const FormatException('Invalid saved synchronization outbox.');
    }
    return value['baseRevision'] as int;
  }

  Future<void> _saveConflict(SyncConflict conflict) =>
      _setPreference(_conflictKey, jsonEncode(conflict.toJson()));

  Future<void> _saveRevision(int revision) => _setPreference(_revisionKey, '$revision');

  Future<void> _clearOutbox() async {
    await _removePreference(_outboxKey);
    _pending = null;
    _pendingBaseRevision = null;
  }

  Future<void> _setPreference(String key, String value) async {
    final saved = await (_writePreference?.call(key, value) ?? _prefs!.setString(key, value));
    if (!saved) {
      throw StateError('Could not persist synchronization data.');
    }
  }

  Future<void> _removePreference(String key) async {
    if (!await _prefs!.remove(key)) {
      throw StateError('Could not clear synchronization metadata.');
    }
  }

  void _reportPersistenceError(Object error, StackTrace stackTrace) {
    syncError = 'Synchronization persistence failed; local data was retained.';
    _setOnline(false);
    debugPrint('ServerLink persistence error: $error');
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stackTrace, library: 'AION synchronization'),
    );
    onPersistenceError?.call();
  }

  int? _responseRevision(TransportReply response) {
    if (response.bytes == null) return null;
    try {
      final value = (jsonDecode(utf8.decode(response.bytes!)) as Map)['rev'];
      return value is num && value >= 0 ? value.toInt() : null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _json(String method, String path) async {
    final response = await _send(method, path);
    if (!response.ok || response.bytes == null) return null;
    try {
      final value = jsonDecode(utf8.decode(response.bytes!));
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }

  Future<Map<String, dynamic>?> info() => available ? _json('GET', 'api/info') : Future.value(null);

  Future<Map<String, dynamic>?> scanPhone() async {
    if (!available) return null;
    final result = await _json('POST', 'api/sync/scan');
    if (result?['imported'] == true) await check();
    return result;
  }

  Future<Map<String, dynamic>?> exportForPhone() =>
      available ? _json('POST', 'api/sync/export') : Future.value(null);

  String mediaUrl(String name) => net.mediaUrl(name);

  Future<bool> putMedia(String name, Uint8List bytes) async {
    if (!available) return false;
    final response = await _send(
      'PUT',
      'api/media/${Uri.encodeComponent(name)}',
      body: bytes,
      headers: {'content-type': 'application/octet-stream'},
    );
    return response.ok;
  }

  Future<Uint8List?> getMedia(String name) async {
    if (!available) return null;
    final response = await _send('GET', 'api/media/${Uri.encodeComponent(name)}');
    return response.ok ? response.bytes : null;
  }

  Future<Uint8List?> fetchBytes(String url) async {
    final response = await _send('GET', url);
    return response.ok ? response.bytes : null;
  }

  Future<void> deleteMedia(String name) async {
    if (!available) return;
    await _send('DELETE', 'api/media/${Uri.encodeComponent(name)}');
  }
}

class _RemoteState {
  const _RemoteState({required this.text, required this.revision, required this.fromPhone});

  final String? text;
  final int revision;
  final bool fromPhone;
}
