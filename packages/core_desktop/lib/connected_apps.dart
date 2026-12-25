import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

/// A fixed suite catalog: a product has its own release tag, install path,
/// marker and executable. No arbitrary commands or remote-supplied paths.
enum CoreProduct {
  headquarters('MyFounderHQ', 'Manage', 'MyFounderHQ', 'myfounderhq_flutter.exe',
      'mfhq-desktop.marker', 'MyFounderHQUpdater', 'desktop-v', 'MyFounderHQ'),
  magic('MAGIC Business Suite', 'Produce', 'MagicBusinessSuite', 'magic_business_suite.exe',
      'magic-desktop.marker', 'MagicBusinessSuiteUpdater', 'magic-v', 'MagicBusinessSuite'),
  shopspace('ShopSpace.ai', 'Sell', 'ShopSpace', 'shopspace.exe',
      'shopspace-desktop.marker', 'ShopSpaceUpdater', 'shopspace-v', 'ShopSpace');

  const CoreProduct(this.title, this.role, this.directory, this.windowsExe,
      this.marker, this.macHelper, this.tagPrefix, this.assetPrefix);
  final String title, role, directory, windowsExe, marker, macHelper, tagPrefix, assetPrefix;
  static const repository = 'Caracal-Technologies-Inc/myfounderhq.com';

  Directory? installDirectory({String? home, bool? windows}) {
    final win = windows ?? Platform.isWindows;
    if (windows == null && !Platform.isWindows && !Platform.isMacOS) return null;
    home ??= Platform.environment[win ? 'LOCALAPPDATA' : 'HOME'];
    if (home == null || home.isEmpty) return null;
    return Directory(win ? p.join(home, directory, 'app') : p.join(home, 'Applications', '$directory.app'));
  }

  bool isInstalled({String? home, bool? windows}) {
    final root = installDirectory(home: home, windows: windows);
    if (root == null) return false;
    final win = windows ?? Platform.isWindows;
    try {
      final markerFile = File(win ? p.join(root.path, marker) : p.join(root.path, 'Contents', 'Resources', marker));
      if (!markerFile.existsSync()) return false;
      final expected = '$title Desktop';
      if (markerFile.readAsStringSync().trim().split('\n').first.trim() != expected) return false;
      return win
          ? File(p.join(root.path, windowsExe)).existsSync() &&
            File(p.join(root.path, switch (this) { CoreProduct.headquarters => 'myfounderhq_updater.exe', CoreProduct.magic => 'magic_business_suite_updater.exe', CoreProduct.shopspace => 'shopspace_updater.exe' })).existsSync()
          : File(p.join(root.path, 'Contents', 'Info.plist')).existsSync() &&
            File(p.join(root.path, 'Contents', 'Helpers', macHelper)).existsSync();
    } on FileSystemException {
      return false;
    }
  }

  String? get platformAsset {
    if (Platform.isWindows) return '$assetPrefix-Windows-x64.zip';
    if (!Platform.isMacOS) return null;
    // A release's own build asset records its architecture. The caller's
    // architecture is selected by the same CI dart-define as its updater.
    const own = String.fromEnvironment('DESKTOP_ASSET');
    if (own.endsWith('-macOS-Intel.zip')) return '$assetPrefix-macOS-Intel.zip';
    if (own.endsWith('-macOS-AppleSilicon.zip')) return '$assetPrefix-macOS-AppleSilicon.zip';
    return null;
  }

  Future<void> launch() async {
    final root = installDirectory();
    if (root == null || !isInstalled()) throw StateError('Application is not installed in its expected location.');
    if (Platform.isWindows) {
      await Process.start(p.join(root.path, windowsExe), [],
        workingDirectory: root.path, mode: ProcessStartMode.detached);
    } else {
      final result = await Process.run('/usr/bin/open', [root.path]);
      if (result.exitCode != 0) throw StateError('Could not launch $title.');
    }
  }

  Future<void> openDownload() async {
    final asset = platformAsset;
    if (asset == null) throw StateError('Open a packaged desktop build to select the matching download.');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(Uri.https('api.github.com', '/repos/$repository/releases', {'per_page': '100'}));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'Caracal-Core-Desktop');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw StateError('Release lookup returned HTTP ${response.statusCode}.');
      final body = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 20));
      final releases = jsonDecode(body);
      if (releases is! List) throw StateError('Invalid release catalog.');
      final url = selectDownload(releases, asset);
      if (url == null) throw StateError('No verified build for this platform is published yet.');
      // Open the verified release asset in the user's normal browser.
      if (Platform.isWindows) {
        await Process.start('rundll32.exe', ['url.dll,FileProtocolHandler', url.toString()], mode: ProcessStartMode.detached);
      } else {
        final result = await Process.run('/usr/bin/open', [url.toString()]);
        if (result.exitCode != 0) throw StateError('Could not open the download.');
      }
    } finally {
      client.close(force: true);
    }
  }

  /// Use only a matching prerelease, fixed tag prefix and exact asset URL.
  Uri? selectDownload(List<dynamic> releases, String assetName) {
    Uri? best;
    var version = 0;
    for (final release in releases.whereType<Map<String, dynamic>>()) {
      if (release['draft'] != false || release['prerelease'] != true) continue;
      final tag = release['tag_name'];
      if (tag is! String || !tag.startsWith(tagPrefix)) continue;
      final suffix = tag.substring(tagPrefix.length);
      if (!RegExp(r'^[0-9]+$').hasMatch(suffix)) continue;
      final build = int.tryParse(suffix);
      if (build == null || build <= version) continue;
      final assets = release['assets'];
      if (assets is! List) continue;
      for (final asset in assets.whereType<Map<String, dynamic>>()) {
        if (asset['name'] != assetName) continue;
        final url = 'https://github.com/$repository/releases/download/$tag/$assetName';
        final digest = asset['digest'];
        final size = asset['size'];
        if (asset['browser_download_url'] != url || digest is! String ||
            !RegExp(r'^sha256:[a-fA-F0-9]{64}$').hasMatch(digest) ||
            size is! int || size <= 0 || size > 1073741824) continue;
        version = build;
        best = Uri.parse(url);
      }
    }
    return best;
  }
}

class ConnectedAppsPanel extends StatefulWidget {
  const ConnectedAppsPanel({super.key, required this.current});
  final CoreProduct current;
  @override
  State<ConnectedAppsPanel> createState() => _ConnectedAppsPanelState();
}

class _ConnectedAppsPanelState extends State<ConnectedAppsPanel> {
  bool _busy = false;
  String? _status;
  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() { _busy = true; _status = null; });
    try {
      await action();
      if (mounted) setState(() => _status = success);
    } catch (error) {
      if (mounted) setState(() => _status = error.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final peers = CoreProduct.values.where((product) => product != widget.current);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(child: Text('Core applications', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700))),
              IconButton(tooltip: 'Refresh installed apps', onPressed: _busy ? null : () => setState(() => _status = null), icon: const Icon(Icons.refresh)),
            ]),
            const SizedBox(height: 8),
            Text('Open the other core applications on this device, or download their desktop builds.', style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            for (final product in peers) ...[
              Builder(builder: (context) {
                final installed = product.isInstalled();
                return Card(
                  elevation: 0,
                  color: scheme.surface,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: scheme.outlineVariant)),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(width: 48, height: 48,
                          decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(12)),
                          child: Icon(switch (product) {CoreProduct.headquarters => Icons.space_dashboard_outlined, CoreProduct.magic => Icons.auto_awesome, CoreProduct.shopspace => Icons.storefront_outlined}, color: scheme.onPrimaryContainer)),
                        const SizedBox(width: 14),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(product.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          Text(product.role, style: TextStyle(color: scheme.onSurfaceVariant)),
                        ])),
                      ]),
                      const SizedBox(height: 16),
                      Row(children: [
                        Icon(installed ? Icons.check_circle : Icons.info_outline, size: 18, color: installed ? Colors.green.shade700 : scheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(child: Text(installed ? 'Installed · ready to open' : 'Not installed in the standard location')),
                      ]),
                      const SizedBox(height: 14),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        if (installed) FilledButton.icon(onPressed: _busy ? null : () => _run(product.launch, '${product.title} launched.'), icon: const Icon(Icons.open_in_new), label: const Text('Open app')),
                        OutlinedButton.icon(onPressed: _busy ? null : () => _run(product.openDownload, 'Download opened in browser.'), icon: const Icon(Icons.download), label: const Text('Get desktop build')),
                      ]),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 12),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_status != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_status!)),
            const SizedBox(height: 14),
            Text('The apps currently share launch and release discovery only. Workspace data remains separate on this device.', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

