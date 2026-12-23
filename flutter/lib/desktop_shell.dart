import 'package:flutter/material.dart';
import 'desktop_update.dart';

void main() {
  runApp(const MyFounderHqDesktop());
}

class MyFounderHqDesktop extends StatelessWidget {
  const MyFounderHqDesktop({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyFounderHQ',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7963CE),
          brightness: Brightness.dark,
          surface: const Color(0xFF15151A),
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF15151A),
      ),
      home: const DesktopHome(),
    );
  }
}

class DesktopHome extends StatefulWidget {
  const DesktopHome({super.key});
  @override
  State<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends State<DesktopHome> {
  bool _busy = false;
  double? _progress;
  String? _status;

  Future<void> _check() async {
    if (_busy) return;
    setState(() { _busy = true; _status = 'Checking for updates…'; });
    try {
      final release = await DesktopUpdater.check();
      if (!mounted) return;
      if (release == null) {
        setState(() => _status = 'No newer verified build is available.');
        return;
      }
      if (!DesktopUpdater.installedInExpectedDirectory) {
        setState(() => _status = DesktopUpdater.installationHint);
        return;
      }
      setState(() => _status = 'Build ${release.build} is available.');
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Install update?'),
          content: Text('Build ${release.build} will be downloaded and verified. The app will close briefly and reopen after installation.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Update and restart')),
          ],
        ),
      );
      if (!mounted || proceed != true) return;
      setState(() { _status = 'Downloading update…'; _progress = 0; });
      await DesktopUpdater.downloadAndRestart(release, (progress) {
        if (mounted) setState(() => _progress = progress);
      });
    } catch (error) {
      if (mounted) setState(() => _status = 'Update unavailable: $error');
    } finally {
      if (mounted) setState(() { _busy = false; _progress = null; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: const BoxDecoration(
                color: Color(0xFF1D1D24),
                border: Border(bottom: BorderSide(color: Color(0xFF32323B))),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.dashboard_outlined, color: Color(0xFFB8A6FF), size: 26),
                      SizedBox(width: 12),
                      Text('MyFounderHQ™', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Build $desktopBuild', style: TextStyle(color: Color(0xFFB1B1BC))),
                      const SizedBox(width: 16),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _check,
                        icon: const Icon(Icons.system_update_alt, size: 18),
                        label: const Text('Check for updates'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_progress != null) LinearProgressIndicator(value: _progress),
            if (_status != null)
              Padding(padding: const EdgeInsets.all(16), child: Text(_status!, textAlign: TextAlign.center)),
            const Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.desktop_windows_outlined, size: 44, color: Color(0xFFB8A6FF)),
                    SizedBox(height: 18),
                    Text('MyFounderHQ', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
