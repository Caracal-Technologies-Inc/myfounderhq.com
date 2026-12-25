import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'suite_link.dart';

/// A fixed suite catalog: a product has its own release tag, install path,
/// marker and executable. No arbitrary commands or remote-supplied paths.
enum CoreProduct {
  headquarters(
    'MyFounderHQ',
    'Manage',
    'MyFounderHQ',
    'myfounderhq_flutter.exe',
    'mfhq-desktop.marker',
    'MyFounderHQUpdater',
    'desktop-v',
    'MyFounderHQ',
  ),
  magic(
    'MAGIC Business Suite',
    'Produce',
    'MagicBusinessSuite',
    'magic_business_suite.exe',
    'magic-desktop.marker',
    'MagicBusinessSuiteUpdater',
    'magic-v',
    'MagicBusinessSuite',
  ),
  shopspace(
    'ShopSpace.ai',
    'Sell',
    'ShopSpace',
    'shopspace.exe',
    'shopspace-desktop.marker',
    'ShopSpaceUpdater',
    'shopspace-v',
    'ShopSpace',
  );

  const CoreProduct(
    this.title,
    this.role,
    this.directory,
    this.windowsExe,
    this.marker,
    this.macHelper,
    this.tagPrefix,
    this.assetPrefix,
  );
  final String title,
      role,
      directory,
      windowsExe,
      marker,
      macHelper,
      tagPrefix,
      assetPrefix;
  static const repository = 'Caracal-Technologies-Inc/myfounderhq.com';

  Directory? installDirectory({String? home, bool? windows}) {
    final win = windows ?? Platform.isWindows;
    if (windows == null && !Platform.isWindows && !Platform.isMacOS)
      return null;
    home ??= Platform.environment[win ? 'LOCALAPPDATA' : 'HOME'];
    if (home == null || home.isEmpty) return null;
    return Directory(
      win
          ? p.join(home, directory, 'app')
          : p.join(home, 'Applications', '$directory.app'),
    );
  }

  Directory? installedDirectory({String? home, bool? windows}) {
    final root = installDirectory(home: home, windows: windows);
    if (root == null) return null;
    final win = windows ?? Platform.isWindows;
    final roots = [
      root,
      if (home == null && windows == null && Platform.isMacOS)
        Directory(p.join('/Applications', '$directory.app')),
    ];
    for (final candidate in roots) {
      try {
        final markerFile = File(
          win
              ? p.join(candidate.path, marker)
              : p.join(candidate.path, 'Contents', 'Resources', marker),
        );
        if (!markerFile.existsSync()) continue;
        final expected = '$title Desktop';
        if (markerFile.readAsStringSync().trim().split('\n').first.trim() !=
            expected) continue;
        final valid = win
            ? File(p.join(candidate.path, windowsExe)).existsSync() &&
                File(
                  p.join(
                      candidate.path,
                      switch (this) {
                        CoreProduct.headquarters => 'myfounderhq_updater.exe',
                        CoreProduct.magic => 'magic_business_suite_updater.exe',
                        CoreProduct.shopspace => 'shopspace_updater.exe',
                      }),
                ).existsSync()
            : File(
                  p.join(candidate.path, 'Contents', 'Info.plist'),
                ).existsSync() &&
                File(
                  p.join(candidate.path, 'Contents', 'Helpers', macHelper),
                ).existsSync();
        if (valid) return candidate;
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }

  bool isInstalled({String? home, bool? windows}) =>
      installedDirectory(home: home, windows: windows) != null;

  String? get platformAsset {
    if (Platform.isWindows) return '$assetPrefix-Windows-x64.zip';
    if (!Platform.isMacOS) return null;
    // A release's own build asset records its architecture. The caller's
    // architecture is selected by the same CI dart-define as its updater.
    const own = String.fromEnvironment('DESKTOP_ASSET');
    if (own.endsWith('-macOS-Intel.zip')) return '$assetPrefix-macOS-Intel.zip';
    if (own.endsWith('-macOS-AppleSilicon.zip'))
      return '$assetPrefix-macOS-AppleSilicon.zip';
    return null;
  }

  Future<void> launch() async {
    final root = installedDirectory();
    if (root == null)
      throw StateError(
        'Application is not installed in its expected location.',
      );
    if (Platform.isWindows) {
      await Process.start(
        p.join(root.path, windowsExe),
        [],
        workingDirectory: root.path,
        mode: ProcessStartMode.detached,
      );
    } else {
      final result = await Process.run('/usr/bin/open', [root.path]);
      if (result.exitCode != 0) throw StateError('Could not launch $title.');
    }
  }

  Future<void> openDownload() async {
    final asset = platformAsset;
    if (asset == null)
      throw StateError(
        'Open a packaged desktop build to select the matching download.',
      );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(
        Uri.https('api.github.com', '/repos/$repository/releases', {
          'per_page': '100',
        }),
      );
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'Caracal-Core-Desktop');
      final response = await request.close().timeout(
            const Duration(seconds: 20),
          );
      if (response.statusCode != 200)
        throw StateError(
          'Release lookup returned HTTP ${response.statusCode}.',
        );
      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 20));
      final releases = jsonDecode(body);
      if (releases is! List) throw StateError('Invalid release catalog.');
      final url = selectDownload(releases, asset);
      if (url == null)
        throw StateError(
          'No verified build for this platform is published yet.',
        );
      // Open the verified release asset in the user's normal browser.
      if (Platform.isWindows) {
        await Process.start(
            'rundll32.exe',
            [
              'url.dll,FileProtocolHandler',
              url.toString(),
            ],
            mode: ProcessStartMode.detached);
      } else {
        final result = await Process.run('/usr/bin/open', [url.toString()]);
        if (result.exitCode != 0)
          throw StateError('Could not open the download.');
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
        final url =
            'https://github.com/$repository/releases/download/$tag/$assetName';
        final digest = asset['digest'];
        final size = asset['size'];
        if (asset['browser_download_url'] != url ||
            digest is! String ||
            !RegExp(r'^sha256:[a-fA-F0-9]{64}$').hasMatch(digest) ||
            size is! int ||
            size <= 0 ||
            size > 1073741824) continue;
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
  late final SuiteLinkStore _linkStore = SuiteLinkStore(widget.current.name);
  final _linkApi = SuiteLinkApi();
  SuiteLinkProof? _proof;
  SuiteLinkStatus? _account;
  bool _savedProof = false;
  bool _accountBusy = false;
  String? _accountError;
  Timer? _poller;

  @override
  void initState() {
    super.initState();
    _restoreLink();
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  Future<void> _restoreLink() async {
    try {
      final proof = await _linkStore.read();
      if (!mounted || proof == null) return;
      setState(() {
        _proof = proof;
        _savedProof = true;
      });
      await _refreshAccount();
      _schedulePolling();
    } catch (_) {
      if (mounted)
        setState(
          () => _accountError = 'Could not read the saved account connection.',
        );
    }
  }

  void _schedulePolling() {
    _poller?.cancel();
    if (!mounted || _proof == null) return;
    _poller = Timer.periodic(
      Duration(seconds: _account?.linked == true ? 15 : 4),
      (_) {
        _refreshAccount();
      },
    );
  }

  Future<void> _refreshAccount() async {
    final proof = _proof;
    if (!mounted || proof == null || _accountBusy) return;
    setState(() {
      _accountBusy = true;
      _accountError = null;
    });
    try {
      final status = await _linkApi.status(widget.current.name, proof);
      if (!mounted || _proof != proof) return;
      if (status.linked && !_savedProof) {
        await _linkStore.save(proof);
        if (!mounted) return;
        _savedProof = true;
      }
      if (!status.linked && !status.pending) {
        await _linkStore.clear();
        if (!mounted) return;
        _poller?.cancel();
        setState(() {
          _proof = null;
          _account = null;
          _savedProof = false;
          _accountError =
              'Connection ended. Connect again to authorize this app.';
        });
      } else {
        final changed = _account?.linked != status.linked;
        setState(() => _account = status);
        if (changed) _schedulePolling();
      }
    } catch (_) {
      if (mounted)
        setState(
          () => _accountError =
              'Could not verify the account connection. Retry when online.',
        );
    } finally {
      if (mounted) setState(() => _accountBusy = false);
    }
  }

  Future<void> _connectAccount() async {
    if (_accountBusy || _proof != null) return;
    setState(() {
      _accountBusy = true;
      _accountError = null;
    });
    final proof = SuiteLinkProof.generate();
    try {
      await _linkApi.begin(widget.current.name, proof);
      await _linkStore.save(proof);
      if (!mounted) return;
      setState(() {
        _proof = proof;
        _account = null;
        _savedProof = true;
      });
      await openSuiteApproval(proof.approvalUri(widget.current.name));
      _schedulePolling();
    } catch (_) {
      if (mounted)
        setState(
          () => _accountError =
              'Could not open the account connection. Try again.',
        );
    } finally {
      if (mounted) setState(() => _accountBusy = false);
    }
  }

  Future<void> _disconnectAccount() async {
    final proof = _proof;
    if (proof == null || _accountBusy) return;
    if (_account?.linked == true) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Disconnect this installation?'),
          content: const Text('Other app connections will remain active.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Disconnect'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      _accountBusy = true;
      _accountError = null;
    });
    try {
      await _linkApi.revoke(widget.current.name, proof);
      await _linkStore.clear();
      if (!mounted) return;
      _poller?.cancel();
      setState(() {
        _proof = null;
        _account = null;
        _savedProof = false;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => _accountError = 'Could not revoke this connection. Try again.',
        );
    } finally {
      if (mounted) setState(() => _accountBusy = false);
    }
  }

  Widget _accountCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final linked = _account?.linked == true;
    final pending = _proof != null && !linked;
    return Card(
      elevation: 0,
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  linked && _accountError == null
                      ? Icons.verified_user_outlined
                      : Icons.manage_accounts_outlined,
                  color: linked && _accountError == null
                      ? Colors.green.shade700
                      : scheme.primary,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Caracal account',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              linked
                  ? (_accountError == null
                      ? 'Connected as ${_account!.email}'
                      : 'Last verified account: ${_account!.email}')
                  : pending
                      ? 'Finish authorization in your browser.'
                      : 'Your account is not connected yet.',
            ),
            if (pending && _proof != null) ...[
              const SizedBox(height: 8),
              Text(
                'Verification code: ${_proof!.verificationCode}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
            ],
            if (_accountError != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _accountError!,
                  style: TextStyle(color: scheme.error),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_proof == null)
                  FilledButton.icon(
                    onPressed: _accountBusy ? null : _connectAccount,
                    icon: const Icon(Icons.link),
                    label: const Text('Connect MyFounderHQ account'),
                  )
                else ...[
                  if (pending)
                    OutlinedButton.icon(
                      onPressed: _accountBusy
                          ? null
                          : () => _run(() async {
                                await openSuiteApproval(
                                  _proof!.approvalUri(widget.current.name),
                                );
                                _schedulePolling();
                              }, 'Browser opened.'),
                      icon: const Icon(Icons.open_in_browser),
                      label: const Text('Open authorization'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _accountBusy ? null : _refreshAccount,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Check connection'),
                  ),
                  TextButton(
                    onPressed: _accountBusy ? null : _disconnectAccount,
                    child: Text(linked ? 'Disconnect' : 'Cancel'),
                  ),
                ],
              ],
            ),
            if (_accountBusy)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await action();
      if (mounted) setState(() => _status = success);
    } catch (error) {
      if (mounted)
        setState(
          () => _status = error.toString().replaceFirst('Bad state: ', ''),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final peers = CoreProduct.values.where(
      (product) => product != widget.current,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Core applications',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh installed apps and account connections',
                    onPressed: _busy || _accountBusy
                        ? null
                        : () {
                            setState(() => _status = null);
                            _refreshAccount();
                          },
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Manage the account and desktop connections across your core applications.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              _accountCard(context),
              const SizedBox(height: 16),
              for (final product in peers) ...[
                Builder(
                  builder: (context) {
                    final installed = product.isInstalled();
                    return Card(
                      elevation: 0,
                      color: scheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: scheme.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                      switch (product) {
                                        CoreProduct.headquarters =>
                                          Icons.space_dashboard_outlined,
                                        CoreProduct.magic => Icons.auto_awesome,
                                        CoreProduct.shopspace =>
                                          Icons.storefront_outlined,
                                      },
                                      color: scheme.onPrimaryContainer),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        product.title,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        product.role,
                                        style: TextStyle(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Icon(
                                  installed
                                      ? Icons.check_circle
                                      : Icons.info_outline,
                                  size: 18,
                                  color: installed
                                      ? Colors.green.shade700
                                      : scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    installed
                                        ? 'Installed · ready to open'
                                        : 'Not installed in the standard location',
                                  ),
                                ),
                              ],
                            ),
                            if (_account?.linked == true &&
                                _accountError == null) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    _account!.products.contains(product.name)
                                        ? Icons.link
                                        : Icons.link_off,
                                    size: 18,
                                    color: _account!.products.contains(
                                      product.name,
                                    )
                                        ? Colors.green.shade700
                                        : scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _account!.products.contains(product.name)
                                          ? 'Connected to your Caracal account'
                                          : 'Not linked to your Caracal account yet',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (installed)
                                  FilledButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _run(
                                              product.launch,
                                              '${product.title} launched.',
                                            ),
                                    icon: const Icon(Icons.open_in_new),
                                    label: const Text('Open app'),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(
                                            product.openDownload,
                                            'Download opened in browser.',
                                          ),
                                  icon: const Icon(Icons.download),
                                  label: const Text('Get desktop build'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
              if (_busy) const LinearProgressIndicator(),
              if (_status != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_status!),
                ),
              const SizedBox(height: 14),
              Text(
                'Installation and account connection are separate. Account linking does not yet synchronize workspace data.',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
