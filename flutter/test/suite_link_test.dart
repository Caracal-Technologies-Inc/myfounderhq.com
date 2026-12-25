import 'dart:io';

import 'package:core_desktop/suite_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('proof is random, and approval URL exposes only its hash', () {
    final a = SuiteLinkProof.generate();
    final b = SuiteLinkProof.generate();
    expect(a.secret, isNot(b.secret));
    expect(a.secret.length, 43);
    expect(a.hash.length, 64);
    expect(a.verificationCode, a.hash.substring(0, 8).toUpperCase());
    expect(SuiteLinkProof.parse(a.secret)?.hash, a.hash);
    expect(SuiteLinkProof.parse('invalid'), isNull);
    final url = a.approvalUri('magic');
    expect(url.host, 'myfounderhq.com');
    expect(url.queryParameters, {'app': 'magic', 'request': a.hash});
    expect(url.toString(), isNot(contains(a.secret)));
    expect(() => a.approvalUri('other'), throwsArgumentError);
  });

  test('only validated linked response carries an account', () {
    final pending =
        SuiteLinkStatus.fromJson({'state': 'pending', 'email': 'untrusted'});
    expect(pending.pending, isTrue);
    expect(pending.email, isNull);
    final linked = SuiteLinkStatus.fromJson({
      'state': 'linked',
      'email': 'account@example.com',
      'products': ['magic', 'headquarters', 'magic'],
    });
    expect(linked.linked, isTrue);
    expect(linked.products, {'magic', 'headquarters'});
    expect(
        () => SuiteLinkStatus.fromJson({
              'state': 'linked',
              'email': 'account@example.com',
              'products': ['unknown'],
            }),
        throwsFormatException);
  });

  test('dedicated link proof persists independently of program binaries',
      () async {
    final directory = await Directory.systemTemp.createTemp('suite-link-test-');
    addTearDown(() => directory.delete(recursive: true));
    final store = SuiteLinkStore('shopspace', directory: directory);
    final proof = SuiteLinkProof.generate();
    expect(await store.read(), isNull);
    await store.save(proof);
    expect((await store.read())?.hash, proof.hash);
    await store.clear();
    expect(await store.read(), isNull);
  });
}
