import 'dart:io';
import 'package:core_desktop/suite_link.dart';

void check(bool result, String invariant) {
  if (!result) throw StateError(invariant);
}

Future<void> main() async {
  final a = SuiteLinkProof.generate();
  final b = SuiteLinkProof.generate();
  check(a.secret.length == 43 && a.secret != b.secret, 'random proof');
  check(a.approvalUri('headquarters').queryParameters['request'] == a.hash &&
    !a.approvalUri('headquarters').toString().contains(a.secret), 'only hash in browser');
  check(SuiteLinkProof.parse(a.secret)?.hash == a.hash, 'proof validation');
  final connected = SuiteLinkStatus.fromJson({'state': 'linked',
    'email': 'test@example.com', 'products': ['magic', 'headquarters']});
  check(connected.linked && connected.products.contains('magic'), 'linked response');
  check(SuiteLinkStatus.fromJson({'state': 'pending'}).email == null, 'pending response');
  final directory = await Directory.systemTemp.createTemp('suite-smoke-');
  try {
    final store = SuiteLinkStore('shopspace', directory: directory);
    check(await store.read() == null, 'empty store');
    await store.save(a);
    check((await store.read())?.hash == a.hash, 'persistent proof');
    await store.clear();
    check(await store.read() == null, 'revoked local store');
  } finally {
    await directory.delete(recursive: true);
  }
  stdout.writeln('All suite-link smoke checks passed.');
}
