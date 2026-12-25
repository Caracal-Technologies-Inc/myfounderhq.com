import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const desktopBuild = int.fromEnvironment('DESKTOP_BUILD', defaultValue: 0);
const desktopAsset = String.fromEnvironment('DESKTOP_ASSET');
const _repo = 'Caracal-Technologies-Inc/myfounderhq.com';
const _marker = 'shopspace-desktop.marker';

class DesktopRelease {
  const DesktopRelease(this.build, this.url, this.digest, this.size);
  final int build;
  final Uri url;
  final String digest;
  final int size;
}

/// Accept only an explicitly versioned desktop release from the fixed repository.
DesktopRelease? selectDesktopRelease(List<dynamic> releases, int current, String assetName) {
  if (assetName.isEmpty) return null;
  DesktopRelease? best;
  for (final entry in releases.whereType<Map<String, dynamic>>()) {
    if (entry['draft'] != false || entry['prerelease'] != true) continue;
    final tag = entry['tag_name'];
    if (tag is! String) continue;
    final match = RegExp(r'^shopspace-v([0-9]+)$').firstMatch(tag);
    final build = match == null ? null : int.tryParse(match.group(1)!);
    if (build == null || build <= current || (best != null && build <= best.build)) continue;
    final assets = entry['assets'];
    if (assets is! List) continue;
    for (final asset in assets.whereType<Map<String, dynamic>>()) {
      if (asset['name'] != assetName) continue;
      final url = asset['browser_download_url'];
      final digest = asset['digest'];
      final size = asset['size'];
      if (url != 'https://github.com/$_repo/releases/download/$tag/$assetName' ||
          digest is! String || !RegExp(r'^sha256:[a-fA-F0-9]{64}$').hasMatch(digest) ||
          size is! int || size <= 0 || size > 1073741824) {
        continue;
      }
      best = DesktopRelease(build, Uri.parse(url as String), digest.substring(7).toLowerCase(), size);
    }
  }
  return best;
}

class DesktopUpdater {
  static const repoApi = 'https://api.github.com/repos/$_repo/releases?per_page=30';
  static const _hosts = {'api.github.com', 'github.com', 'release-assets.githubusercontent.com', 'objects.githubusercontent.com'};

  static bool get enabled => desktopBuild > 0 && desktopAsset.isNotEmpty &&
      (Platform.isWindows || Platform.isMacOS);

  static String get installationHint => Platform.isWindows
      ? r'Extract all application files into %LOCALAPPDATA%\ShopSpace\app.'
      : 'Move ShopSpace.app into your home Applications folder (~/Applications).';

  static Directory get installDirectory {
    final home = Platform.environment[Platform.isWindows ? 'LOCALAPPDATA' : 'HOME'];
    if (home == null || home.isEmpty) throw StateError('User application directory is unavailable.');
    return Directory(Platform.isWindows
        ? p.join(home, 'ShopSpace', 'app')
        : p.join(home, 'Applications', 'ShopSpace.app'));
  }

  static File get installedMarker => File(Platform.isWindows
      ? p.join(installDirectory.path, _marker)
      : p.join(installDirectory.path, 'Contents', 'Resources', _marker));

  static bool get installedInExpectedDirectory {
    if (!installedMarker.existsSync()) return false;
    final executableDir = p.dirname(Platform.resolvedExecutable);
    final actualRoot = Platform.isWindows
        ? executableDir : p.dirname(p.dirname(executableDir));
    try {
      if (installedMarker.readAsStringSync().trim() != 'ShopSpace.ai Desktop') return false;
      final actual = Directory(actualRoot).resolveSymbolicLinksSync();
      final expected = installDirectory.resolveSymbolicLinksSync();
      return Platform.isWindows ? actual.toLowerCase() == expected.toLowerCase() : actual == expected;
    } catch (_) {
      return false;
    }
  }

  static Future<HttpClientResponse> _get(HttpClient client, Uri uri) async {
    for (var i = 0; i < 5; i++) {
      if (uri.scheme != 'https' || !_hosts.contains(uri.host) || uri.userInfo.isNotEmpty) {
        throw StateError('Unapproved update server.');
      }
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'ShopSpace-Desktop-Updater');
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null) throw StateError('Invalid update redirect.');
        uri = uri.resolve(location);
        continue;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw StateError('Update server returned HTTP ${response.statusCode}.');
      }
      return response;
    }
    throw StateError('Too many update redirects.');
  }

  static Future<DesktopRelease?> check() async {
    if (!enabled) throw StateError('This build does not have a release channel.');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final response = await _get(client, Uri.parse(repoApi));
      final body = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 30));
      final data = jsonDecode(body);
      if (data is! List) throw StateError('Invalid release response.');
      return selectDesktopRelease(data, desktopBuild, desktopAsset);
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> downloadAndRestart(DesktopRelease release, void Function(double) onProgress) async {
    if (!installedInExpectedDirectory) throw StateError(installationHint);
    final work = await Directory.systemTemp.createTemp('shopspace-update-');
    final zip = File(p.join(work.path, 'update.zip'));
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    var helperStarted = false;
    try {
      final response = await _get(client, release.url);
      final output = zip.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.timeout(const Duration(seconds: 45))) {
          received += chunk.length;
          if (received > release.size) throw StateError('Update exceeds the advertised size.');
          output.add(chunk);
          onProgress(received / release.size);
        }
      } finally {
        await output.close();
      }
      if (received != release.size) throw StateError('Download is incomplete.');
      final checksum = (await sha256.bind(zip.openRead()).first).toString();
      if (checksum != release.digest) throw StateError('Update integrity check failed.');
      final helperName = Platform.isWindows ? 'shopspace_updater.exe' : 'ShopSpaceUpdater';
      final source = File(Platform.isWindows
        ? p.join(installDirectory.path, helperName)
        : p.join(installDirectory.path, 'Contents', 'Helpers', helperName));
      final helper = await source.copy(p.join(work.path, helperName));
      if (Platform.isMacOS) {
        final result = await Process.run('/bin/chmod', ['700', helper.path]);
        if (result.exitCode != 0) throw StateError('Could not prepare the updater.');
      }
      await Process.start(helper.path, [zip.path, release.digest, pid.toString()],
        mode: ProcessStartMode.detached, workingDirectory: work.path);
      helperStarted = true;
      exit(0);
    } finally {
      client.close(force: true);
      if (!helperStarted && await work.exists()) await work.delete(recursive: true);
    }
  }
}

