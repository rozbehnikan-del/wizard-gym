import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/server/server_link.dart';
import 'package:gymmane/services/server/transport.dart';
import 'package:shared_preferences/shared_preferences.dart';

TransportReply _state(String? text, int revision) => text == null
    ? TransportReply(204, null, {'x-gymmane-rev': '$revision'})
    : TransportReply(200, Uint8List.fromList(utf8.encode(text)), {
        'x-gymmane-rev': '$revision',
        'content-type': 'application/json',
      });

TransportReply _accepted(int revision) =>
    TransportReply(200, Uint8List.fromList(utf8.encode('{"rev":$revision}')), {'x-gymmane-rev': '$revision'});

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 100; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('Condition was not reached.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('409 retains local and remote snapshots without applying remote state', () async {
    const initial = '{"workouts":["before"]}';
    const local = '{"workouts":["local"]}';
    const remote = '{"workouts":["remote"]}';
    SharedPreferences.setMockInitialValues({'gymmane_v1': initial});
    final prefs = await SharedPreferences.getInstance();
    var stateReads = 0;
    final conflictSeen = Completer<void>();
    final link = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') {
          stateReads++;
          return stateReads == 1 ? _state(initial, 1) : _state(remote, 2);
        }
        if (method == 'PUT' && path == 'api/state') {
          expect(utf8.decode(body!), local);
          expect(headers!['x-gymmane-base-rev'], '1');
          expect(prefs.getString('gymmane_v1'), local);
          expect(prefs.getString('gymmane_sync_outbox_v1'), isNotNull);
          return TransportReply(409, Uint8List.fromList(utf8.encode('{"rev":2}')), {
            'x-gymmane-rev': '2',
          }, failure: TransportFailure.conflict);
        }
        fail('Unexpected request: $method $path');
      },
    );
    link.onRemote = (text, {required conflict, required fromPhone}) {
      expect(conflict, isTrue);
      expect(text, remote);
      if (!conflictSeen.isCompleted) conflictSeen.complete();
      return false;
    };

    await link.connect();
    await link.push(local);
    await conflictSeen.future.timeout(const Duration(seconds: 2));

    expect(link.conflict?.localText, local);
    expect(link.conflict?.remoteText, remote);
    expect(link.pendingText, local);
    expect(prefs.getString('gymmane_v1'), local);
    expect(prefs.getString('gymmane_sync_outbox_v1'), isNotNull);
    final savedConflict = jsonDecode(prefs.getString('gymmane_sync_conflict_v1')!) as Map;
    expect(savedConflict['remoteText'], remote);
    await _waitFor(() => !link.busy);

    link.dispose();

    final restored = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') return _state(remote, 2);
        fail('Unexpected request after restart: $method $path');
      },
    );
    await restored.connect();
    expect(restored.conflict?.localText, local);
    expect(restored.conflict?.remoteText, remote);
    expect(restored.pendingText, local);
    restored.dispose();
  });

  test('pending local state is restored and retried after reconnect', () async {
    const local = '{"workouts":["offline"]}';
    const remote = '{"workouts":["server"]}';
    SharedPreferences.setMockInitialValues({
      'gymmane_v1': local,
      'gymmane_sync_revision_v1': '4',
      'gymmane_sync_outbox_v1': '{"version":1,"baseRevision":4,"queuedAt":"2026-01-01T00:00:00.000"}',
    });
    final prefs = await SharedPreferences.getInstance();
    final puts = <Map<String, String>>[];
    final link = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') return _state(remote, 4);
        if (method == 'PUT' && path == 'api/state') {
          puts.add(headers!);
          expect(utf8.decode(body!), local);
          return _accepted(5);
        }
        fail('Unexpected request: $method $path');
      },
    );

    await link.connect();
    expect(link.pendingText, local);
    expect(link.conflict, isNull);
    link.start();
    await _waitFor(() => !link.busy);

    expect(puts, hasLength(1));
    expect(puts.single['x-gymmane-base-rev'], '4');
    expect(prefs.getString('gymmane_v1'), local);
    expect(prefs.getString('gymmane_sync_outbox_v1'), isNull);
    expect(prefs.getString('gymmane_sync_revision_v1'), '5');

    link.dispose();
  });

  test('using the server explicitly replaces the local snapshot only after fetch', () async {
    const local = '{"workouts":["local"]}';
    const oldRemote = '{"workouts":["old server"]}';
    const latestRemote = '{"workouts":["latest server"]}';
    final conflict = SyncConflict(
      localText: local,
      remoteText: oldRemote,
      baseRevision: 7,
      remoteRevision: 8,
      detectedAt: DateTime.utc(2026),
    );
    SharedPreferences.setMockInitialValues({
      'gymmane_v1': local,
      'gymmane_sync_conflict_v1': jsonEncode(conflict.toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    var stateReads = 0;
    final link = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') {
          stateReads++;
          return stateReads == 1 ? _state(latestRemote, 9) : _state(latestRemote, 9);
        }
        fail('Unexpected request: $method $path');
      },
    );

    await link.connect();
    expect(link.conflict?.localText, local);
    expect(prefs.getString('gymmane_v1'), local);
    final chosen = await link.useServer();

    expect(chosen, latestRemote);
    expect(link.conflict, isNull);
    expect(link.pendingText, isNull);
    expect(prefs.getString('gymmane_v1'), latestRemote);
    expect(prefs.getString('gymmane_sync_conflict_v1'), isNull);

    link.dispose();
  });

  test('keeping local retries from the latest server revision', () async {
    const local = '{"workouts":["local"]}';
    const remote = '{"workouts":["server"]}';
    final conflict = SyncConflict(
      localText: local,
      remoteText: remote,
      baseRevision: 7,
      remoteRevision: 8,
      detectedAt: DateTime.utc(2026),
    );
    SharedPreferences.setMockInitialValues({
      'gymmane_v1': local,
      'gymmane_sync_conflict_v1': jsonEncode(conflict.toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    var puts = 0;
    final link = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') return _state(remote, 9);
        if (method == 'PUT' && path == 'api/state') {
          puts++;
          expect(utf8.decode(body!), local);
          expect(headers!['x-gymmane-base-rev'], '9');
          expect(prefs.getString('gymmane_sync_outbox_v1'), isNotNull);
          return _accepted(10);
        }
        fail('Unexpected request: $method $path');
      },
    );

    await link.connect();
    await link.keepLocal();
    await _waitFor(() => !link.busy);

    expect(puts, 1);
    expect(link.conflict, isNull);
    expect(prefs.getString('gymmane_v1'), local);
    expect(prefs.getString('gymmane_sync_outbox_v1'), isNull);
    expect(prefs.getString('gymmane_sync_conflict_v1'), isNull);
    expect(prefs.getString('gymmane_sync_revision_v1'), '10');
    link.dispose();
  });

  test('corrupt outbox prevents sending and leaves the saved local snapshot intact', () async {
    const local = '{"workouts":["keep"]}';
    SharedPreferences.setMockInitialValues({'gymmane_v1': local, 'gymmane_sync_outbox_v1': '{"version":99}'});
    final prefs = await SharedPreferences.getInstance();
    var requests = 0;
    final link = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        requests++;
        fail('Corrupt outbox must not send requests.');
      },
    );

    await link.connect();
    expect(requests, 0);
    expect(link.available, isFalse);
    expect(prefs.getString('gymmane_v1'), local);
    expect(prefs.getString('gymmane_sync_outbox_v1'), '{"version":99}');
    expect(link.syncError, contains('retained'));
    link.dispose();
  });

  test('outbox persistence failure blocks the request and recovers local data after restart', () async {
    const remote = '{"workouts":["server"]}';
    const local = '{"workouts":["local"]}';
    SharedPreferences.setMockInitialValues({'gymmane_v1': remote});
    final prefs = await SharedPreferences.getInstance();
    var puts = 0;
    final link = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') return _state(remote, 1);
        if (method == 'PUT' && path == 'api/state') {
          puts++;
          return _accepted(2);
        }
        fail('Unexpected request: $method $path');
      },
      writePreference: (key, value) async {
        if (key == 'gymmane_sync_outbox_v1') return false;
        return prefs.setString(key, value);
      },
    );

    await link.connect();
    await expectLater(link.push(local), throwsStateError);

    expect(puts, 0);
    expect(prefs.getString('gymmane_v1'), local);
    expect(prefs.getString('gymmane_sync_outbox_v1'), isNull);
    expect(link.syncError, contains('retained'));
    link.dispose();

    final restored = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') return _state(remote, 1);
        fail('Unexpected request after storage failure: $method $path');
      },
    );
    await restored.connect();
    expect(restored.conflict?.localText, local);
    expect(restored.conflict?.remoteText, remote);
    expect(prefs.getString('gymmane_v1'), local);
    restored.dispose();
  });

  test('a remote update refused by the active app becomes a retained conflict', () async {
    const local = '{"workouts":["active device"]}';
    const remote = '{"workouts":["other device"]}';
    SharedPreferences.setMockInitialValues({'gymmane_v1': local});
    final prefs = await SharedPreferences.getInstance();
    var stateReads = 0;
    final link = ServerLink.forTest(
      send: (method, path, {body, headers = const {}}) async {
        if (method == 'GET' && path == 'api/state') {
          stateReads++;
          return stateReads == 1 ? _state(local, 1) : _state(remote, 2);
        }
        if (method == 'GET' && path == 'api/rev') {
          return TransportReply(200, Uint8List.fromList(utf8.encode('{"rev":2}')), {});
        }
        fail('Unexpected request: $method $path');
      },
    );
    link.onRemote = (text, {required conflict, required fromPhone}) {
      expect(text, remote);
      return false;
    };

    await link.connect();
    await link.check();

    expect(link.conflict?.localText, local);
    expect(link.conflict?.remoteText, remote);
    expect(link.pendingText, local);
    expect(prefs.getString('gymmane_v1'), local);
    expect(prefs.getString('gymmane_sync_conflict_v1'), isNotNull);
    link.dispose();
  });
}
