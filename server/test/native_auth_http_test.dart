import 'dart:convert';
import 'dart:io';

import 'package:gymmane_server/gymmane_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory tmp;
  late GymManeServer server;
  late HttpClient client;

  Future<GymManeServer> boot({
    String? password,
    String? people,
    bool hosted = false,
    Set<String> trustedProxies = const {},
  }) async {
    final web = Directory('${tmp.path}/web')..createSync(recursive: true);
    File('${web.path}/index.html').writeAsStringSync('<html></html>');
    final instance = GymManeServer(
      Config(
        port: 0,
        host: '127.0.0.1',
        dataDir: '${tmp.path}/data',
        webDir: web.path,
        syncDir: null,
        password: password,
        keepDays: 3,
        people: Config.parsePeople(people),
        hosted: hosted,
        trustedProxies: trustedProxies,
      ),
    );
    await instance.start();
    return instance;
  }

  Future<(int, String, HttpHeaders)> call(
    String method,
    String path, {
    String? body,
    Map<String, String> headers = const {},
  }) async {
    final request = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:${server.port}$path'),
    );
    headers.forEach(request.headers.set);
    if (body != null) request.write(body);
    final response = await request.close();
    return (
      response.statusCode,
      await utf8.decoder.bind(response).join(),
      response.headers,
    );
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('gymmane-native-auth-http-');
    client = HttpClient();
    server = await boot();
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
    tmp.deleteSync(recursive: true);
  });

  test('login, bearer auth, refresh replay and session listing', () async {
    await server.stop();
    server = await boot(password: 'pesas');
    const jsonHeaders = {'content-type': 'application/json'};
    final (loginStatus, loginBody, loginHeaders) = await call(
      'POST',
      '/api/auth/native/login',
      body: jsonEncode({'password': 'pesas', 'device_name': 'Android'}),
      headers: jsonHeaders,
    );
    expect(loginStatus, 200);
    expect(loginHeaders.value('cache-control'), 'no-store');
    final login = jsonDecode(loginBody) as Map<String, dynamic>;
    expect(login['token_type'], 'Bearer');
    expect(login['space'], 'default');

    final firstAuth = {'authorization': 'Bearer ${login['access_token']}'};
    expect((await call('GET', '/api/info', headers: firstAuth)).$1, 200);
    final (sessionsStatus, sessionsBody, _) = await call(
      'GET',
      '/api/auth/native/sessions',
      headers: firstAuth,
    );
    expect(sessionsStatus, 200);
    expect((jsonDecode(sessionsBody)['sessions'] as List), hasLength(1));

    final (refreshStatus, refreshBody, _) = await call(
      'POST',
      '/api/auth/native/refresh',
      body: jsonEncode({'refresh_token': login['refresh_token']}),
      headers: jsonHeaders,
    );
    expect(refreshStatus, 200);
    final refreshed = jsonDecode(refreshBody) as Map<String, dynamic>;
    expect(refreshed['session_id'], login['session_id']);

    final (replayStatus, _, _) = await call(
      'POST',
      '/api/auth/native/refresh',
      body: jsonEncode({'refresh_token': login['refresh_token']}),
      headers: jsonHeaders,
    );
    expect(replayStatus, 401);
    expect(
      (await call(
        'GET',
        '/api/info',
        headers: {'authorization': 'Bearer ${refreshed['access_token']}'},
      )).$1,
      401,
    );
  });

  test(
    'refresh-token logout revokes the family and device names are bounded',
    () async {
      await server.stop();
      server = await boot(password: 'pesas');
      const jsonHeaders = {'content-type': 'application/json'};
      final (badNameStatus, _, _) = await call(
        'POST',
        '/api/auth/native/login',
        body: jsonEncode({
          'password': 'pesas',
          'device_name': List.filled(101, 'x').join(),
        }),
        headers: jsonHeaders,
      );
      expect(badNameStatus, 400);

      final (loginStatus, loginBody, _) = await call(
        'POST',
        '/api/auth/native/login',
        body: jsonEncode({'password': 'pesas'}),
        headers: jsonHeaders,
      );
      expect(loginStatus, 200);
      final login = jsonDecode(loginBody) as Map<String, dynamic>;
      final (logoutStatus, _, _) = await call(
        'POST',
        '/api/auth/native/logout',
        body: jsonEncode({'refresh_token': login['refresh_token']}),
        headers: jsonHeaders,
      );
      expect(logoutStatus, 204);
      expect(
        (await call(
          'GET',
          '/api/info',
          headers: {'authorization': 'Bearer ${login['access_token']}'},
        )).$1,
        401,
      );
    },
  );

  test('native bearer tokens remain isolated between person spaces', () async {
    await server.stop();
    server = await boot(people: 'Ana:ana-pass, Pablo:pablo-pass');
    const jsonHeaders = {'content-type': 'application/json'};
    final (loginStatus, loginBody, _) = await call(
      'POST',
      '/ana/api/auth/native/login',
      body: jsonEncode({'password': 'ana-pass'}),
      headers: jsonHeaders,
    );
    expect(loginStatus, 200);
    final token =
        (jsonDecode(loginBody) as Map<String, dynamic>)['access_token'];

    expect(
      (await call(
        'GET',
        '/ana/api/info',
        headers: {'authorization': 'Bearer $token'},
      )).$1,
      200,
    );
    expect(
      (await call(
        'GET',
        '/pablo/api/info',
        headers: {'authorization': 'Bearer $token'},
      )).$1,
      401,
    );
  });

  test('hosted native login requires HTTPS from a trusted proxy', () async {
    await server.stop();
    server = await boot(password: 'pesas', hosted: true);
    expect(server.spaces.single.hosted, isTrue);
    expect(server.spaces.single.password, 'pesas');
    final (untrustedStatus, _, _) = await call(
      'POST',
      '/api/auth/native/login',
      body: jsonEncode({'password': 'pesas'}),
      headers: {
        'content-type': 'application/json',
        'x-forwarded-proto': 'https',
      },
    );
    expect(untrustedStatus, 426);

    await server.stop();
    server = await boot(
      password: 'pesas',
      hosted: true,
      trustedProxies: {'127.0.0.1'},
    );
    final (trustedStatus, _, _) = await call(
      'POST',
      '/api/auth/native/login',
      body: jsonEncode({'password': 'pesas'}),
      headers: {
        'content-type': 'application/json',
        'x-forwarded-proto': 'https',
      },
    );
    expect(trustedStatus, 200);
  });
}
