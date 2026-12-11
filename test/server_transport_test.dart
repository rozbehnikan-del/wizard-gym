import 'package:flutter_test/flutter_test.dart';
import 'package:gymmane/services/server/transport.dart';

void main() {
  test('canonical transport reply classifies status and revisions', () {
    const ok = Reply(200, null, {'x-gymmane-rev': '0'});
    expect(ok.ok, isTrue);
    expect(ok.revision, 0);
    expect(ok.failure, TransportFailure.none);
    const conflict = Reply(409, null, {}, failure: TransportFailure.conflict);
    expect(conflict.ok, isFalse);
    expect(conflict.conflict, isTrue);
  });

  test('failed replies never look successful', () {
    for (final failure in TransportFailure.values.where((f) => f != TransportFailure.none)) {
      final reply = Reply.failed(failure);
      expect(reply.ok, isFalse);
      expect(reply.status, 0);
    }
  });

  test('malformed and negative revisions are not accepted', () {
    expect(const Reply(200, null, {'x-gymmane-rev': 'nope'}).revision, isNull);
    expect(const Reply(200, null, {'x-gymmane-rev': '-1'}).revision, isNull);
  });
}
