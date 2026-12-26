import 'package:flutter/material.dart';
import 'package:core_desktop/connected_apps.dart';
import 'desktop_update.dart';
import 'workspace_store.dart';
import 'workspace_widgets.dart';

const _accent = Color(0xFF6253B5);
const _ink = Color(0xFF252638);
const _muted = Color(0xFF6D7184);
const _rail = Color(0xFFF5F6FA);
const _line = Color(0xFFE4E6EF);

void main() {
  runApp(const MyFounderHqDesktop(persistent: true));
}

class MyFounderHqDesktop extends StatelessWidget {
  const MyFounderHqDesktop({super.key, this.store, this.persistent = false});
  final WorkspaceStore? store;
  final bool persistent;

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
      home: DesktopHome(store: store, persistent: persistent),
    );
  }
}

class DesktopHome extends StatefulWidget {
  const DesktopHome({super.key, this.store, this.persistent = false});
  final WorkspaceStore? store;
  final bool persistent;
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
  final Set<String> _expanded = {WorkspaceDocument.buildId, WorkspaceDocument.employeesId};
  WorkspaceDocument _document = WorkspaceDocument.defaults();
  late final WorkspaceStore _store;
  String? _categoryId;
  String? _pageId;
  String? _storageError;

  static const _seedIcons = [
    Icons.task_alt, Icons.home_repair_service_outlined, Icons.menu_book_outlined,
    Icons.rule_outlined, Icons.account_balance_wallet_outlined, Icons.inventory_2_outlined,
    Icons.view_list_outlined, Icons.checklist_outlined, Icons.rocket_launch_outlined,
  ];

  @override
  void initState() {
    super.initState();
    try {
      _store = widget.store ??
          (widget.persistent ? WorkspaceStore.forCurrentUser() : WorkspaceStore.memory());
      _document = _store.load();
    } catch (_) {
      _storageError = 'Workspace data could not be opened. Editing is disabled to protect your saved data.';
    }
  }

  IconData _categoryIcon(WorkspaceCategory category) {
    if (category.id == WorkspaceDocument.employeesId) return Icons.groups_outlined;
    final index = int.tryParse(category.id.replaceFirst('seed-category-', ''));
    return index != null && index >= 0 && index < _seedIcons.length
        ? _seedIcons[index] : Icons.folder_outlined;
  }

  bool _commit(void Function(WorkspaceDocument) change) {
    if (_storageError != null) return false;
    try {
      final draft = _document.copy();
      change(draft);
      _store.save(draft);
      setState(() => _document = draft);
      return true;
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not save workspace changes. Your previous data was kept.'),
      ));
      return false;
    }
  }

  WorkspaceCategory? get _selectedCategory {
    if (_categoryId == null) return null;
    for (final category in _document.categories) {
      if (category.id == _categoryId) return category;
    }
    return null;
  }

  WorkspacePage? get _selectedPage {
    final category = _selectedCategory;
    if (category == null) return null;
    for (final page in category.pages) {
      if (page.id == _pageId) return page;
    }
    return null;
  }

  void _openPage(String categoryId, String pageId) {
    setState(() {
      _categoryId = categoryId;
      _pageId = pageId;
      _section = 'Workspace';
      _expanded.add(_document.workspaceForCategory(categoryId).id);
      _expanded.add(categoryId);
      _compactSidebar = false;
    });
  }

  Future<(String, String)?> _edit({
    required String heading,
    String initialTitle = '',
    String initialBody = '',
    bool withBody = false,
    Iterable<String> reserved = const [],
  }) async {
    if (_storageError != null) return null;
    return showDialog<(String, String)>(
      context: context,
      builder: (context) => _WorkspaceEditorDialog(
        heading: heading, initialTitle: initialTitle, initialBody: initialBody,
        withBody: withBody, reserved: reserved,
      ),
    );
  }

  Future<bool> _confirmDelete(String title, String explanation) async {
    if (_storageError != null) return false;
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $title?'),
        content: Text(explanation),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    ) ?? false;
  }

  Future<void> _addWorkspace() async {
    final result = await _edit(heading: 'Add workspace',
      reserved: _document.workspaces.map((item) => item.title));
    if (!mounted || result == null) return;
    late String workspaceId;
    if (_commit((draft) {
      workspaceId = draft.allocateId();
      draft.workspaces.add(WorkspaceGroup(workspaceId, result.$1, []));
    })) {
      setState(() => _expanded.add(workspaceId));
    }
  }

  Future<void> _renameWorkspace(WorkspaceGroup workspace) async {
    final result = await _edit(heading: 'Rename workspace', initialTitle: workspace.title,
      reserved: _document.workspaces.where((item) => item.id != workspace.id).map((item) => item.title));
    if (!mounted || result == null) return;
    _commit((draft) => draft.workspace(workspace.id).title = result.$1);
  }

  Future<void> _deleteWorkspace(WorkspaceGroup workspace) async {
    final confirmed = await _confirmDelete(workspace.title,
      'This removes the workspace, its categories, pages and every widget inside them.');
    if (!mounted || !confirmed) return;
    final selected = workspace.categories.any((category) => category.id == _categoryId);
    if (_commit((draft) => draft.workspaces.removeWhere((item) => item.id == workspace.id))) {
      _expanded.remove(workspace.id);
      for (final category in workspace.categories) {
        _expanded.remove(category.id);
      }
      if (selected) _openSection('Home');
    }
  }

  Future<void> _addCategory(WorkspaceGroup workspace) async {
    final result = await _edit(heading: 'Add category',
      reserved: workspace.categories.map((item) => item.title));
    if (!mounted || result == null) return;
    late String categoryId;
    late String pageId;
    if (_commit((draft) {
      categoryId = draft.allocateId();
      pageId = draft.allocateId();
      draft.workspace(workspace.id).categories.add(WorkspaceCategory(categoryId, result.$1,
        [WorkspacePage(pageId, 'Overview', [])]));
    })) {
      _openPage(categoryId, pageId);
    }
  }

  Future<void> _renameCategory(WorkspaceCategory category) async {
    final result = await _edit(heading: 'Rename category', initialTitle: category.title,
      reserved: _document.workspaceForCategory(category.id).categories.where((item) => item.id != category.id).map((item) => item.title));
    if (!mounted || result == null) return;
    _commit((draft) => draft.category(category.id).title = result.$1);
  }

  Future<void> _addPage(WorkspaceCategory category) async {
    final result = await _edit(heading: 'Add page',
      reserved: category.pages.map((page) => page.title));
    if (!mounted || result == null) return;
    late String pageId;
    if (_commit((draft) {
      pageId = draft.allocateId();
      draft.category(category.id).pages.add(WorkspacePage(pageId, result.$1, []));
    })) {
      _openPage(category.id, pageId);
    }
  }

  Future<void> _deleteCategory(WorkspaceCategory category) async {
    final confirmed = await _confirmDelete(category.title, 'This removes the category, all of its pages and their elements.');
    if (!mounted || !confirmed) return;
    if (_commit((draft) => draft.workspaceForCategory(category.id).categories.removeWhere((item) => item.id == category.id))) {
      _expanded.remove(category.id);
      if (_categoryId == category.id) _openSection('Home');
    }
  }

  Future<void> _renamePage(WorkspaceCategory category, WorkspacePage page) async {
    final result = await _edit(heading: 'Rename page', initialTitle: page.title,
      reserved: category.pages.where((item) => item.id != page.id).map((item) => item.title));
    if (!mounted || result == null) return;
    _commit((draft) => draft.page(category.id, page.id).title = result.$1);
  }

  Future<void> _deletePage(WorkspaceCategory category, WorkspacePage page) async {
    final confirmed = await _confirmDelete(page.title, 'This removes the page and every element inside it.');
    if (!mounted || !confirmed) return;
    if (_commit((draft) => draft.category(category.id).pages.removeWhere((item) => item.id == page.id))) {
      if (_pageId == page.id) _openSection('Home');
    }
  }

  Future<void> _addWidget(WorkspaceCategory category, WorkspacePage page) async {
    if (_storageError != null) return;
    final kind = await showDialog<String>(
      context: context,
      builder: (context) => const WorkspaceWidgetPicker(),
    );
    if (!mounted || kind == null) return;
    await _editElement(category, page, kind: kind);
  }

  Future<void> _editElement(WorkspaceCategory category, WorkspacePage page, {
    WorkspaceElement? element, String kind = 'content',
  }) async {
    final type = WorkspaceWidgetRegistry.find(element?.kind ?? kind);
    final result = await _edit(
      heading: element == null ? 'Add ${type?.name ?? "content"} widget' : 'Edit widget',
      initialTitle: element?.title ?? '', initialBody: element?.body ?? '',
      withBody: true,
    );
    if (!mounted || result == null) return;
    _commit((draft) {
      final elements = draft.page(category.id, page.id).elements;
      if (element == null) {
        elements.add(WorkspaceElement(draft.allocateId(), result.$1, result.$2, kind: kind));
      } else {
        final edited = elements.firstWhere((item) => item.id == element.id);
        edited.title = result.$1;
        edited.body = result.$2;
      }
    });
  }

  void _resizeWidget(WorkspaceCategory category, WorkspacePage page, WorkspaceElement element, int span) {
    if (!(const [4, 6, 12]).contains(span)) return;
    _commit((draft) {
      draft.page(category.id, page.id).elements.firstWhere((item) => item.id == element.id).span = span;
    });
  }

  void _moveWidget(WorkspaceCategory category, WorkspacePage page, WorkspaceElement element, int delta) {
    _commit((draft) {
      final elements = draft.page(category.id, page.id).elements;
      final index = elements.indexWhere((item) => item.id == element.id);
      if (index < 0 || index + delta < 0 || index + delta >= elements.length) return;
      elements.insert(index + delta, elements.removeAt(index));
    });
  }

  Future<void> _deleteElement(WorkspaceCategory category, WorkspacePage page, WorkspaceElement element) async {
    final confirmed = await _confirmDelete(element.title, 'This removes the widget and its content.');
    if (!mounted || !confirmed) return;
    _commit((draft) => draft.page(category.id, page.id).elements.removeWhere((item) => item.id == element.id));
  }

  Future<void> _moveCategory(WorkspaceCategory category) async {
    final source = _document.workspaceForCategory(category.id);
    final destinations = _document.workspaces.where((workspace) =>
      workspace.id != source.id && !workspace.categories.any((item) =>
        item.title.trim().toLowerCase() == category.title.trim().toLowerCase())).toList();
    final destinationId = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Move category to workspace'),
        children: [
          if (destinations.isEmpty)
            const Padding(padding: EdgeInsets.all(18),
              child: Text('No other workspace can accept this category.')),
          for (final workspace in destinations)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, workspace.id),
              child: Text(workspace.title)),
          SimpleDialogOption(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ],
      ),
    );
    if (!mounted || destinationId == null) return;
    if (_commit((draft) {
      final item = draft.category(category.id);
      draft.workspace(source.id).categories.remove(item);
      draft.workspace(destinationId).categories.add(item);
    })) {
      setState(() => _expanded.add(destinationId));
    }
  }

  Widget _workspaceMenu(WorkspaceGroup workspace) => PopupMenuButton<String>(
    tooltip: 'Manage ${workspace.title}',
    enabled: _storageError == null,
    onSelected: (choice) {
      switch (choice) {
        case 'add': _addCategory(workspace);
        case 'rename': _renameWorkspace(workspace);
        case 'delete': _deleteWorkspace(workspace);
      }
    },
    itemBuilder: (context) => const [
      PopupMenuItem(value: 'add', child: Text('Add category')),
      PopupMenuItem(value: 'rename', child: Text('Rename workspace')),
      PopupMenuItem(value: 'delete', child: Text('Delete workspace')),
    ],
    child: const Padding(
      padding: EdgeInsets.all(5),
      child: Icon(Icons.more_horiz, size: 18, color: _muted),
    ),
  );

  Widget _categoryMenu(WorkspaceCategory category) => PopupMenuButton<String>(
    tooltip: 'Manage ${category.title}',
    enabled: _storageError == null,
    padding: EdgeInsets.zero,
    onSelected: (choice) {
      switch (choice) {
        case 'add': _addPage(category);
        case 'rename': _renameCategory(category);
        case 'move': _moveCategory(category);
        case 'delete': _deleteCategory(category);
      }
    },
    itemBuilder: (context) => const [
      PopupMenuItem(value: 'add', child: Text('Add page')),
      PopupMenuItem(value: 'rename', child: Text('Rename category')),
      PopupMenuItem(value: 'move', child: Text('Move category')),
      PopupMenuItem(value: 'delete', child: Text('Delete category')),
    ],
    child: const Padding(
      padding: EdgeInsets.all(5),
      child: Icon(Icons.more_horiz, size: 18, color: _muted),
    ),
  );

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
      _categoryId = null;
      _pageId = null;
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
    int depth = 0,
  }) {
    return Padding(
      padding: EdgeInsets.only(left: 9.0 + depth * 15, right: 9, top: 2, bottom: 2),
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
                Icon(icon, size: depth > 0 ? 16 : 20, color: selected ? _accent : _muted),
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
          _navRow(
            icon: Icons.apps_outlined,
            label: 'Connected Apps',
            selected: _section == 'Connected Apps',
            onTap: () => _openSection('Connected Apps'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 13, 10, 2),
            child: Row(
              children: [
                const Expanded(child: Text('WORKSPACES', style: TextStyle(color: _muted, letterSpacing: 1.1, fontSize: 10, fontWeight: FontWeight.w700))),
                IconButton(
                  tooltip: 'Add workspace',
                  visualDensity: VisualDensity.compact,
                  onPressed: _storageError == null ? _addWorkspace : null,
                  icon: const Icon(Icons.add, size: 20, color: _accent),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 10),
              children: [
                for (final workspace in _document.workspaces) ...[
                  _navRow(
                    icon: workspace.id == WorkspaceDocument.maintainId
                        ? Icons.home_repair_service_outlined
                        : workspace.id == WorkspaceDocument.buildId
                            ? Icons.construction_outlined : Icons.workspaces_outline,
                    label: workspace.title,
                    selected: _categoryId != null &&
                        workspace.categories.any((category) => category.id == _categoryId),
                    onTap: () => setState(() {
                      if (!_expanded.add(workspace.id)) _expanded.remove(workspace.id);
                    }),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_expanded.contains(workspace.id) ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
                          size: 17, color: _muted),
                        _workspaceMenu(workspace),
                      ],
                    ),
                  ),
                  if (_expanded.contains(workspace.id)) ...[
                    for (final category in workspace.categories) ...[
                      _navRow(
                        icon: _categoryIcon(category),
                        label: category.title,
                        depth: 1,
                        selected: _categoryId == category.id,
                        onTap: () => setState(() {
                          if (!_expanded.add(category.id)) _expanded.remove(category.id);
                        }),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_expanded.contains(category.id) ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_right,
                              size: 17, color: _muted),
                            _categoryMenu(category),
                          ],
                        ),
                      ),
                      if (_expanded.contains(category.id)) ...[
                        for (final page in category.pages)
                          _navRow(
                            icon: category.id == WorkspaceDocument.employeesId
                                ? Icons.person_outline : Icons.article_outlined,
                            label: page.title,
                            depth: 2,
                            selected: _pageId == page.id,
                            onTap: () => _openPage(category.id, page.id),
                          ),
                        if (category.pages.isEmpty)
                          _navRow(
                            icon: Icons.add,
                            label: 'Add page',
                            depth: 2,
                            onTap: () => _addPage(category),
                          ),
                      ],
                    ],
                    if (workspace.categories.isEmpty)
                      _navRow(
                        icon: Icons.add,
                        label: 'Add category',
                        depth: 1,
                        onTap: () => _addCategory(workspace),
                      ),
                  ],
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

  Widget _pageContent(WorkspaceCategory category, WorkspacePage page) {
    final total = category.pages.fold<int>(0, (sum, item) => sum + item.elements.length);
    return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(page.title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 5),
                          Text(
                            category.target == null
                              ? category.title
                              : '${category.title} · $total / ${category.target} planned elements in this category',
                            style: const TextStyle(color: _muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Manage page',
                      enabled: _storageError == null,
                      onSelected: (choice) {
                        switch (choice) {
                          case 'rename': _renamePage(category, page);
                          case 'delete': _deletePage(category, page);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename page')),
                        PopupMenuItem(value: 'delete', child: Text('Delete page')),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Text('Widgets (${page.elements.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                    FilledButton.icon(
                      onPressed: _storageError == null ? () => _addWidget(category, page) : null,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add widget'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (page.elements.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(26),
                    decoration: BoxDecoration(
                      color: _rail, border: Border.all(color: _line), borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text('No widgets yet. Add your first widget to build this page.',
                      textAlign: TextAlign.center, style: TextStyle(color: _muted)),
                  ),
                if (page.elements.isNotEmpty)
                  WorkspaceWidgetCanvas(
                    elements: page.elements,
                    editable: _storageError == null,
                    onEdit: (element) => _editElement(category, page, element: element),
                    onDelete: (element) => _deleteElement(category, page, element),
                    onResize: (element, span) => _resizeWidget(category, page, element, span),
                    onMove: (element, delta) => _moveWidget(category, page, element, delta),
                  ),
              ],
            ),
          ),
        ),
      );
  }

  Widget _workspace({required bool wide}) {
    final navigationOpen = wide ? _wideSidebar : _compactSidebar;
    final category = _selectedCategory;
    final page = _selectedPage;
    final title = category != null && page != null
        ? '${_document.workspaceForCategory(category.id).title} / ${category.title} / ${page.title}' : _section;
    final bodyText = switch (_section) {
      'Home' => null,
      'Profile' => null,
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
                title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              )),
              Text('Build $desktopBuild', style: const TextStyle(color: _muted, fontSize: 12)),
            ],
          ),
        ),
        if (_storageError != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_storageError!, style: const TextStyle(color: Colors.redAccent)),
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
          child: (_section == 'Connected Apps' || _section == 'Profile')
              ? const ConnectedAppsPanel(current: CoreProduct.headquarters)
              : category != null && page != null ? _pageContent(category, page) : Center(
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
                    child: Icon(Icons.space_dashboard_outlined, size: 32, color: _accent),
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

class _WorkspaceEditorDialog extends StatefulWidget {
  const _WorkspaceEditorDialog({
    required this.heading, required this.initialTitle, required this.initialBody,
    required this.withBody, required this.reserved,
  });
  final String heading;
  final String initialTitle;
  final String initialBody;
  final bool withBody;
  final Iterable<String> reserved;

  @override
  State<_WorkspaceEditorDialog> createState() => _WorkspaceEditorDialogState();
}

class _WorkspaceEditorDialogState extends State<_WorkspaceEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.initialTitle);
  late final _body = TextEditingController(text: widget.initialBody);

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.pop(context, (_title.text.trim(), _body.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.heading),
    content: SizedBox(
      width: 440,
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _title,
              autofocus: true,
              maxLength: 100,
              textInputAction: widget.withBody ? TextInputAction.next : TextInputAction.done,
              decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
              validator: (value) {
                final name = (value ?? '').trim();
                if (name.isEmpty) return 'Enter a name.';
                if (widget.reserved.any((item) => item.trim().toLowerCase() == name.toLowerCase())) {
                  return 'This name already exists.';
                }
                return null;
              },
              onFieldSubmitted: widget.withBody ? null : (_) => _submit(),
            ),
            if (widget.withBody) ...[
              const SizedBox(height: 10),
              TextFormField(
                controller: _body,
                minLines: 3,
                maxLines: 10,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(labelText: 'Notes / content (optional)', border: OutlineInputBorder()),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
  );
}

