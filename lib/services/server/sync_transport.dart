import 'dart:typed_data';

enum TransportFailure {
  none,
  unavailable,
  network,
  timeout,
  cancelled,
  unauthorized,
  forbidden,
  conflict,
  malformed,
  rejected,
  server,
}

class TransportReply {
  const TransportReply(this.status, this.bytes, this.headers, {this.failure = TransportFailure.none});

  const TransportReply.failed(TransportFailure failure)
      : status = 0,
        bytes = null,
        headers = const {},
        failure = failure;

  final int status;
  final Uint8List? bytes;
  final Map<String, String> headers;
  final TransportFailure failure;

  bool get ok => failure == TransportFailure.none && status >= 200 && status < 300;
  bool get conflict => status == 409 || failure == TransportFailure.conflict;
  int? get revision {
    final value = int.tryParse(headers['x-gymmane-rev'] ?? '');
    return value == null || value < 0 ? null : value;
  }
}

abstract interface class SyncTransport {
  bool get available;
  Future<TransportReply> send(String method, String path, {Uint8List? body, Map<String, String> headers});
  Future<void> close();
}
