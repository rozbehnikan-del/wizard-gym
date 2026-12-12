import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'transport.dart';

class NativeHttpTransport implements SyncTransport {
  NativeHttpTransport(this.baseUri);

  final Uri baseUri;
  final HttpClient _client = HttpClient();

  @override
  bool get available =>
      baseUri.scheme == 'https' || baseUri.host == 'localhost' || baseUri.host == '127.0.0.1';

  @override
  Future<TransportReply> send(
    String method,
    String path, {
    Uint8List? body,
    Map<String, String> headers = const {},
  }) async {
    if (!available) return const TransportReply.failed(TransportFailure.rejected);
    try {
      final uri = baseUri.resolve(path.startsWith('/') ? path.substring(1) : path);
      final request = await _client.openUrl(method, uri).timeout(const Duration(seconds: 20));
      headers.forEach(request.headers.set);
      if (body != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        request.add(body);
      }
      final response = await request.close().timeout(const Duration(seconds: 20));
      final bytes = await response.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
      final resultHeaders = <String, String>{
        'x-gymmane-rev': response.headers.value('x-gymmane-rev') ?? '',
        'x-gymmane-source': response.headers.value('x-gymmane-source') ?? '',
        'content-type': response.headers.contentType?.mimeType ?? '',
      };
      final status = response.statusCode;
      final failure = status == 401
          ? TransportFailure.unauthorized
          : status == 403
          ? TransportFailure.forbidden
          : status == 409
          ? TransportFailure.conflict
          : status >= 400 && status < 500
          ? TransportFailure.rejected
          : status >= 500
          ? TransportFailure.server
          : TransportFailure.none;
      return TransportReply(status, Uint8List.fromList(bytes), resultHeaders, failure: failure);
    } on TimeoutException {
      return const TransportReply.failed(TransportFailure.timeout);
    } on SocketException {
      return const TransportReply.failed(TransportFailure.network);
    } catch (_) {
      return const TransportReply.failed(TransportFailure.network);
    }
  }

  @override
  Future<void> close() async => _client.close(force: true);
}
