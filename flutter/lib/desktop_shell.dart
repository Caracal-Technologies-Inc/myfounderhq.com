import 'package:flutter/material.dart';
import 'desktop_update.dart';

const _accent = Color(0xFF6253B5);
const _ink = Color(0xFF252638);
const _muted = Color(0xFF6D7184);
const _rail = Color(0xFFF5F6FA);
const _line = Color(0xFFE4E6EF);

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
          seedColor: _accent,
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.white,
        dividerColor: _line,
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: _ink,
          displayColor: _ink,
        ),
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
  bool _wideSidebar = true;
  bool _compactSidebar = false;
  bool _busy = false;
  double? _progress;
  String? _status;
  String _section = 'Home';
  final Set<String> _expanded = {};
  static const _groups = <String, (IconData, int)>{
    'Daily Objectives': (Icons.task_alt, 3),
    'Maintenance Areas': (Icons.home_repair_service_outlined, 8),
    'Biblical Commandments': (Icons.menu_book_outlined, 10),
    'Commercial Commandments': (Icons.rule_outlined, 10),
    'Commercial Accounts': (Icons.account_balance_wallet_outlined, 8),
    'Commercial Outputs': (Icons.inventory_2_outlined, 8),
    'Task Organization Methods': (Icons.view_list_outlined, 5),
    'Task Completion Methods': (Icons.checklist_outlined, 5),
    'Product Launch Rules': (Icons.rocket_launch_outlined, 3),
  };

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

  void _openSection(String section) {
    setState(() {
      _section = section;
      _compactSidebar = false;
    });
  }

  void _openVoice() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.graphic_eq_rounded, color: _accent),
        title: const Text('HQ voice assistant'),
        content: const Text('The voice assistant entry point is ready. A voice service has not been connected yet.'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _navRow({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool selected = false,
    Widget? trailing,
    bool nested = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(left: nested ? 30 : 9, right: 9, top: 2, bottom: 2),
      child: Material(
        color: selected ? const Color(0xFFE7E4FA) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
            child: Row(
              children: [
                Icon(icon, size: nested ? 16 : 20, color: selected ? _accent : _muted),
                const SizedBox(width: 11),
                Expanded(child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? _accent : _ink,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 14,
                  ),
                )),
                if (trailing != null) trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidebar({required bool compact}) {
    return Material(
      color: _rail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 9, 17),
            child: Row(
              children: [
                Container(
                  width: 35,
                  height: 35,
                  decoration: BoxDecoration(color: _accent, borderRadius: BorderRadius.circular(9)),
                  alignment: Alignment.center,
                  child: const Text('HQ', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 10),
                const Expanded(child: Text(
                  'MyFounderHQ™',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -0.6),
                )),
                if (compact)
                  IconButton(
                    tooltip: 'Close navigation',
                    onPressed: () => setState(() => _compactSidebar = false),
                    icon: const Icon(Icons.close, size: 21),
                  ),
              ],
            ),
          ),
          _navRow(
            icon: Icons.space_dashboard_outlined,
            label: 'Home',
            selected: _section == 'Home',
            onTap: () => _openSection('Home'),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 22, 20, 5),
            child: Text('WORKSPACES', style: TextStyle(color: _muted, letterSpacing: 1.1, fontSize: 10, fontWeight: FontWeight.w700)),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 10),
              children: [
                for (final group in _groups.entries) ...[
                  _navRow(
                    icon: group.value.$1,
                    label: group.key,
                    selected: _section == group.key,
                    onTap: () => setState(() {
                      if (!_expanded.add(group.key)) {
                        _expanded.remove(group.key);
                      }
                    }),
                    trailing: Icon(
                      _expanded.contains(group.key) ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
                      size: 19,
                      color: _muted,
                    ),
                  ),
                  if (_expanded.contains(group.key))
                    _navRow(
                      icon: Icons.subdirectory_arrow_right,
                      label: 'Overview (${group.value.$2})',
                      nested: true,
                      selected: _section == group.key,
                      onTap: () => _openSection(group.key),
                    ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 10, 9, 12),
            child: Row(
              children: [
                Expanded(
                  child: PopupMenuButton<String>(
                    tooltip: 'Account menu',
                    position: PopupMenuPosition.over,
                    offset: const Offset(0, -8),
                    onSelected: _openSection,
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'Profile', child: ListTile(
                        dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.person_outline), title: Text('Profile'))),
                      PopupMenuItem(value: 'Settings', child: ListTile(
                        dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.settings_outlined), title: Text('Settings'))),
                      PopupMenuItem(value: 'About', child: ListTile(
                        dense: true, contentPadding: EdgeInsets.zero, leading: Icon(Icons.info_outline), title: Text('About MyFounderHQ'))),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 7, horizontal: 5),
                      child: Row(
                        children: [
                          CircleAvatar(radius: 15, backgroundColor: Color(0xFFE3E0F5), child: Icon(Icons.person_outline, size: 18, color: _accent)),
                          SizedBox(width: 8),
                          Expanded(child: Text('Account', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Check for updates',
                  onPressed: _busy ? null : _check,
                  icon: const Icon(Icons.system_update_alt_rounded, color: _accent, size: 22),
                ),
                IconButton(
                  tooltip: 'Voice assistant',
                  onPressed: _openVoice,
                  icon: const Icon(Icons.graphic_eq_rounded, color: _accent, size: 23),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _workspace({required bool wide}) {
    final navigationOpen = wide ? _wideSidebar : _compactSidebar;
    final group = _groups[_section];
    final bodyText = group != null
        ? '${group.$2} of 60 principles • Individual elements not connected yet.'
        : switch (_section) {
      'Home' => null,
      'Profile' => 'Your account is not connected yet.',
      'About' => 'MyFounderHQ desktop • Build $desktopBuild',
      _ => 'This workspace is not connected to data yet.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              IconButton(
                tooltip: navigationOpen ? 'Hide navigation' : 'Show navigation',
                icon: Icon(navigationOpen ? Icons.menu_open_rounded : Icons.menu_rounded, color: _ink),
                onPressed: () => setState(() {
                  if (wide) {
                    _wideSidebar = !_wideSidebar;
                  } else {
                    _compactSidebar = !_compactSidebar;
                  }
                }),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(
                _section,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              )),
              Text('Build $desktopBuild', style: const TextStyle(color: _muted, fontSize: 12)),
            ],
          ),
        ),
        if (_progress != null) LinearProgressIndicator(value: _progress),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFF1EFFB),
                border: Border.all(color: const Color(0xFFDED9F7)),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_status!, style: const TextStyle(color: _ink), textAlign: TextAlign.center),
              ),
            ),
          ),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(color: const Color(0xFFF0EDFA), borderRadius: BorderRadius.circular(20)),
                    alignment: Alignment.center,
                    child: Icon(_groups[_section]?.$1 ?? Icons.space_dashboard_outlined, size: 32, color: _accent),
                  ),
                  const SizedBox(height: 18),
                  Text(_section == 'Home' ? 'MyFounderHQ' : _section,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -0.8)),
                  if (bodyText != null) ...[
                    const SizedBox(height: 9),
                    Text(bodyText, style: const TextStyle(color: _muted), textAlign: TextAlign.center),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            if (wide) {
              return Row(
                children: [
                  if (_wideSidebar) ...[
                    SizedBox(width: 260, child: _sidebar(compact: false)),
                    const VerticalDivider(width: 1, thickness: 1, color: _line),
                  ],
                  Expanded(child: _workspace(wide: true)),
                ],
              );
            }
            return Stack(
              children: [
                Positioned.fill(child: _workspace(wide: false)),
                if (_compactSidebar) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => setState(() => _compactSidebar = false),
                      child: const ColoredBox(color: Color(0x550D1024)),
                    ),
                  ),
                  Positioned(
                    left: 0, top: 0, bottom: 0,
                    width: constraints.maxWidth < 290 ? constraints.maxWidth : 286,
                    child: _sidebar(compact: true),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
