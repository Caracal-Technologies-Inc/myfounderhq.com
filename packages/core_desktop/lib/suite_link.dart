import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const suiteProducts = {'headquarters', 'magic', 'shopspace'};

/// This is a dedicated link credential, NOT a Supabase login/access/refresh
/// token. Its only server-side capability is inspecting or revoking this link.
class SuiteLinkProof {
  SuiteLinkProof._(this.secret);
  final String secret;

  static SuiteLinkProof generate() {
    final random = Random.secure();
    return SuiteLinkProof._(
      base64Url
          .encode(List.generate(32, (_) => random.nextInt(256)))
          .replaceAll('=', ''),
    );
  }

  static SuiteLinkProof? parse(String value) =>
      RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value)
      ? SuiteLinkProof._(value)
      : null;

  String get hash => sha256.convert(utf8.encode(secret)).toString();
  String get verificationCode => hash.substring(0, 8).toUpperCase();

  Uri approvalUri(String product) {
    if (!suiteProducts.contains(product)) throw ArgumentError('Unknown app.');
    return Uri.https('myfounderhq.com', '/connect', {
      'app': product,
      'request': hash,
    });
  }
}

class SuiteLinkStatus {
  SuiteLinkStatus._(this.state, this.email, this.products);
  final String state;
  final String? email;
  final Set<String> products;

  bool get linked => state == 'linked';
  bool get pending => state == 'pending';

  factory SuiteLinkStatus.fromJson(Map<String, dynamic> json) {
    final state = json['state'];
    if (state != 'pending' && state != 'linked' && state != 'disconnected') {
      throw const FormatException('Unexpected connection state.');
    }
    if (state != 'linked') return SuiteLinkStatus._(state as String, null, {});
    final email = json['email'];
    final products = json['products'];
    if (email is! String ||
        email.isEmpty ||
        products is! List ||
        products.any((product) => !suiteProducts.contains(product))) {
      throw const FormatException('Invalid connected account.');
    }
    return SuiteLinkStatus._('linked', email, products.cast<String>().toSet());
  }
}

class SuiteLinkApi {
  Future<Map<String, dynamic>> _call(
    String action,
    String product,
    SuiteLinkProof proof,
  ) async {
    if (!suiteProducts.contains(product)) throw ArgumentError('Unknown app.');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.postUrl(
        Uri.https('myfounderhq.com', '/api/suite-link'),
      );
      // Never follow redirects with a credential-bearing request.
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({'action': action, 'app': product, 'proof': proof.secret}),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != 200) {
        throw StateError(
          'Account connection service is unavailable (HTTP ${response.statusCode}).',
        );
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        bytes.addAll(chunk);
        if (bytes.length > 8192)
          throw const FormatException('Unexpected response.');
      }
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map<String, dynamic>)
        throw const FormatException('Invalid response.');
      return data;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> begin(String product, SuiteLinkProof proof) async {
    final response = await _call('begin', product, proof);
    if (response['state'] != 'pending')
      throw StateError('Could not start connection.');
  }

  Future<SuiteLinkStatus> status(String product, SuiteLinkProof proof) async =>
      SuiteLinkStatus.fromJson(await _call('status', product, proof));

  Future<void> revoke(String product, SuiteLinkProof proof) async {
    final response = await _call('revoke', product, proof);
    if (response['state'] != 'disconnected')
      throw StateError('Could not disconnect.');
  }
}

/// Scoped credentials reside outside the app bundle so updates preserve them.
/// No browser passwords or Supabase session tokens are stored here.
class SuiteLinkStore {
  SuiteLinkStore(this.product, {Directory? directory})
    : _directory = directory {
    if (!suiteProducts.contains(product)) throw ArgumentError('Unknown app.');
  }
  final String product;
  final Directory? _directory;
  Directory get directory {
    if (_directory != null) return _directory;
    final home =
        Platform.environment[Platform.isWindows ? 'LOCALAPPDATA' : 'HOME'];
    if (home == null || home.isEmpty)
      throw StateError('User storage unavailable.');
    return Directory(
      Platform.isWindows
          ? p.join(home, 'Caracal', 'SuiteConnections', product)
          : p.join(
              home,
              'Library',
              'Application Support',
              'Caracal',
              'SuiteConnections',
              product,
            ),
    );
  }

  File get _file => File(p.join(directory.path, 'link-proof'));

  Future<SuiteLinkProof?> read() async {
    if (!await _file.exists()) return null;
    if (await FileSystemEntity.type(_file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw StateError('Unexpected connection storage.');
    }
    return SuiteLinkProof.parse((await _file.readAsString()).trim());
  }

  Future<void> save(SuiteLinkProof proof) async {
    await directory.create(recursive: true);
    if (await FileSystemEntity.type(directory.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw StateError('Unexpected connection storage.');
    }
    if (Platform.isMacOS) {
      final result = await Process.run('/bin/chmod', ['700', directory.path]);
      if (result.exitCode != 0)
        throw StateError('Could not protect connection storage.');
    }
    final temporary = File(
      p.join(directory.path, '.link-${proof.hash.substring(0, 16)}'),
    );
    await temporary.create(exclusive: true);
    try {
      if (Platform.isMacOS) {
        final result = await Process.run('/bin/chmod', ['600', temporary.path]);
        if (result.exitCode != 0)
          throw StateError('Could not protect link credential.');
      }
      await temporary.writeAsString(proof.secret, flush: true);
      await temporary.rename(_file.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  Future<void> clear() async {
    if (await _file.exists()) await _file.delete();
  }
}

Future<void> openSuiteApproval(Uri uri) async {
  if (uri.scheme != 'https' ||
      uri.host != 'myfounderhq.com' ||
      uri.path != '/connect') {
    throw ArgumentError('Unrecognized connection destination.');
  }
  if (Platform.isWindows) {
    await Process.start('rundll32.exe', [
      'url.dll,FileProtocolHandler',
      uri.toString(),
    ], mode: ProcessStartMode.detached);
  } else if (Platform.isMacOS) {
    final result = await Process.run('/usr/bin/open', [uri.toString()]);
    if (result.exitCode != 0) throw StateError('Could not open browser.');
  } else {
    throw StateError('Account connection is supported on macOS and Windows.');
  }
}
