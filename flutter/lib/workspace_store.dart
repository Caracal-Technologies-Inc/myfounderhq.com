import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class WorkspaceElement {
  WorkspaceElement(this.id, this.title, this.body, {this.kind = 'content', this.span = 12});
  final String id;
  String title;
  String body;
  final String kind;
  int span;

  factory WorkspaceElement.fromJson(Map<String, dynamic> json) =>
      WorkspaceElement(
        json['id'] as String, json['title'] as String, json['body'] as String,
        kind: json['kind'] as String? ?? 'content',
        span: const [4, 6, 12].contains(json['span']) ? json['span'] as int : 12,
      );

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'body': body, 'kind': kind, 'span': span,
  };
}

class WorkspacePage {
  WorkspacePage(this.id, this.title, this.elements);
  final String id;
  String title;
  final List<WorkspaceElement> elements;

  factory WorkspacePage.fromJson(Map<String, dynamic> json) => WorkspacePage(
        json['id'] as String,
        json['title'] as String,
        (json['elements'] as List<dynamic>)
            .map((value) => WorkspaceElement.fromJson(value as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'elements': elements.map((element) => element.toJson()).toList(),
      };
}

class WorkspaceCategory {
  WorkspaceCategory(this.id, this.title, this.pages, {this.target});
  final String id;
  String title;
  final List<WorkspacePage> pages;
  final int? target;

  factory WorkspaceCategory.fromJson(Map<String, dynamic> json) => WorkspaceCategory(
        json['id'] as String,
        json['title'] as String,
        (json['pages'] as List<dynamic>)
            .map((value) => WorkspacePage.fromJson(value as Map<String, dynamic>))
            .toList(),
        target: json['target'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'target': target,
        'pages': pages.map((page) => page.toJson()).toList(),
      };
}

class WorkspaceGroup {
  WorkspaceGroup(this.id, this.title, this.categories);
  final String id;
  String title;
  final List<WorkspaceCategory> categories;

  factory WorkspaceGroup.fromJson(Map<String, dynamic> json) => WorkspaceGroup(
    json['id'] as String,
    json['title'] as String,
    (json['categories'] as List<dynamic>)
        .map((value) => WorkspaceCategory.fromJson(value as Map<String, dynamic>))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'categories': categories.map((category) => category.toJson()).toList(),
  };
}

class WorkspaceDocument {
  WorkspaceDocument(this.workspaces, {this.nextId = 1});
  final List<WorkspaceGroup> workspaces;
  int nextId;

  static const maintainId = 'seed-workspace-maintain';
  static const buildId = 'seed-workspace-build';
  static const employeesId = 'seed-category-employees';
  static const screenshotterId = 'seed-page-screenshotter';

  Iterable<WorkspaceCategory> get categories =>
      workspaces.expand((workspace) => workspace.categories);

  static List<WorkspaceGroup> _initialWorkspaces(List<WorkspaceCategory> existing) => [
    WorkspaceGroup(maintainId, 'MAINTAIN', existing),
    WorkspaceGroup(buildId, 'BUILD', [
      WorkspaceCategory(employeesId, 'Employees', [
        WorkspacePage(screenshotterId, 'Screenshotter', []),
      ]),
    ]),
  ];

  factory WorkspaceDocument.defaults() {
    const defaults = <String, int>{
      'Daily Objectives': 3,
      'Maintenance Areas': 8,
      'Biblical Commandments': 10,
      'Commercial Commandments': 10,
      'Commercial Accounts': 8,
      'Commercial Outputs': 8,
      'Task Organization Methods': 5,
      'Task Completion Methods': 5,
      'Product Launch Rules': 3,
    };
    return WorkspaceDocument(_initialWorkspaces([
      for (final (index, entry) in defaults.entries.indexed)
        WorkspaceCategory('seed-category-$index', entry.key,
            [WorkspacePage('seed-page-$index', 'Overview', [])], target: entry.value),
    ]));
  }

  factory WorkspaceDocument.fromJson(Map<String, dynamic> json) {
    final schema = json['schema'];
    if (schema != 1 && schema != 2) throw const FormatException('Unsupported workspace data version.');
    // Schema 1 had no workspace level. Preserve every existing category,
    // including custom categories, page IDs, and widget data, under MAINTAIN.
    final groups = schema == 1
        ? _initialWorkspaces((json['categories'] as List<dynamic>)
            .map((value) => WorkspaceCategory.fromJson(value as Map<String, dynamic>))
            .toList())
        : (json['workspaces'] as List<dynamic>)
            .map((value) => WorkspaceGroup.fromJson(value as Map<String, dynamic>))
            .toList();
    final document = WorkspaceDocument(groups, nextId: json['nextId'] as int);
    if (document.nextId < 1) throw const FormatException('Invalid workspace data.');
    final ids = <String>{};
    void validate(String id) {
      if (!ids.add(id)) throw const FormatException('Duplicate workspace ID.');
    }
    for (final workspace in document.workspaces) {
      validate(workspace.id);
      for (final category in workspace.categories) {
        validate(category.id);
        for (final page in category.pages) {
          validate(page.id);
          for (final element in page.elements) {
            validate(element.id);
          }
        }
      }
    }
    return document;
  }

  Map<String, dynamic> toJson() => {
        'schema': 2,
        'nextId': nextId,
        'workspaces': workspaces.map((workspace) => workspace.toJson()).toList(),
      };

  WorkspaceDocument copy() => WorkspaceDocument.fromJson(toJson());
  WorkspaceGroup workspace(String id) => workspaces.firstWhere((item) => item.id == id);
  WorkspaceGroup workspaceForCategory(String id) =>
      workspaces.firstWhere((item) => item.categories.any((category) => category.id == id));
  WorkspaceCategory category(String id) => categories.firstWhere((item) => item.id == id);
  WorkspacePage page(String categoryId, String pageId) =>
      category(categoryId).pages.firstWhere((item) => item.id == pageId);

  String allocateId() => 'local-${nextId++}';
}

/// The data directory is deliberately outside the versioned application install.
/// The application can be updated or rolled back without replacing the workspaces.
class WorkspaceStore {
  WorkspaceStore(this.file);
  WorkspaceStore.memory() : file = null;
  final File? file;
  WorkspaceDocument? _memory;

  static WorkspaceStore forCurrentUser() {
    final home = Platform.environment[Platform.isWindows ? 'LOCALAPPDATA' : 'HOME'];
    if (home == null || home.isEmpty) throw StateError('User data directory is unavailable.');
    final directory = Platform.isWindows
        ? p.join(home, 'MyFounderHQ', 'data')
        : Platform.isMacOS
            ? p.join(home, 'Library', 'Application Support', 'MyFounderHQ')
            : p.join(home, '.local', 'share', 'MyFounderHQ');
    return WorkspaceStore(File(p.join(directory, 'workspaces.json')));
  }

  WorkspaceDocument load() {
    final target = file;
    if (target == null) return _memory?.copy() ?? WorkspaceDocument.defaults();
    final backup = File('${target.path}.bak');
    final source = target.existsSync() ? target : backup;
    if (!source.existsSync()) return WorkspaceDocument.defaults();
    return WorkspaceDocument.fromJson(jsonDecode(source.readAsStringSync()) as Map<String, dynamic>);
  }

  void save(WorkspaceDocument document) {
    final target = file;
    if (target == null) {
      _memory = document.copy();
      return;
    }
    target.parent.createSync(recursive: true);
    final temporary = File('${target.path}.tmp');
    temporary.writeAsStringSync(jsonEncode(document.toJson()), flush: true);
    // Keep the last saved version in case an interrupted replacement leaves no primary file.
    if (target.existsSync()) target.copySync('${target.path}.bak');
    temporary.renameSync(target.path);
  }
}
