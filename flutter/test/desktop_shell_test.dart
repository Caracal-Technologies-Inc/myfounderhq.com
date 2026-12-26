import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfounderhq_flutter/desktop_shell.dart';
import 'package:myfounderhq_flutter/workspace_store.dart';
import 'package:myfounderhq_flutter/workspace_widgets.dart';

void main() {
  void desktopSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1100, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> saveName(WidgetTester tester, String name, {String? body}) async {
    await tester.enterText(find.byType(TextFormField).first, name);
    if (body != null) {
      await tester.enterText(find.byType(TextFormField).at(1), body);
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
  }

  test('initial workspaces preserve the nine groups and 60 planned entries', () {
    final document = WorkspaceDocument.defaults();
    final maintain = document.workspace(WorkspaceDocument.maintainId);
    final build = document.workspace(WorkspaceDocument.buildId);
    expect(document.workspaces.map((workspace) => workspace.title), ['MAINTAIN', 'BUILD']);
    expect(build.categories.single.title, 'Employees');
    expect(build.categories.single.pages.single.title, 'Screenshotter');
    expect(maintain.categories.map((category) => category.title), [
      'Daily Objectives', 'Maintenance Areas', 'Biblical Commandments',
      'Commercial Commandments', 'Commercial Accounts', 'Commercial Outputs',
      'Task Organization Methods', 'Task Completion Methods', 'Product Launch Rules',
    ]);
    expect(maintain.categories.fold<int>(0, (sum, category) => sum + category.target!), 60);
    expect(maintain.categories.every((category) => category.pages.single.title == 'Overview'), isTrue);
  });

  test('workspace document persists nested data, IDs, names and notes outside the app', () {
    final directory = Directory.systemTemp.createTempSync('mfhq-workspace-test-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}${Platform.pathSeparator}workspaces.json');
    final firstStore = WorkspaceStore(file);
    final original = firstStore.load();
    final category = WorkspaceCategory(original.allocateId(), 'Custom', []);
    final page = WorkspacePage(original.allocateId(), 'Page A', []);
    final element = WorkspaceElement(original.allocateId(), 'Element', 'My notes', span: 6);
    page.elements.add(element);
    category.pages.add(page);
    original.workspace(WorkspaceDocument.maintainId).categories.add(category);
    firstStore.save(original);
    final nextStore = WorkspaceStore(file);
    final reopened = nextStore.load();
    final saved = reopened.category(category.id);
    expect(saved.title, 'Custom');
    expect(saved.pages.single.id, page.id);
    expect(saved.pages.single.elements.single.id, element.id);
    expect(saved.pages.single.elements.single.body, 'My notes');
    expect(saved.pages.single.elements.single.kind, 'content');
    expect(saved.pages.single.elements.single.span, 6);
    expect(reopened.allocateId(), isNot(element.id));
    saved.title = 'Renamed';
    nextStore.save(reopened);
    expect(firstStore.load().category(category.id).title, 'Renamed');
    expect(File('${file.path}.bak').existsSync(), isTrue);
  });

  test('schema 1 migrates every category and nested widget without changing IDs or allocator', () {
    final old = WorkspaceDocument.defaults().workspace(WorkspaceDocument.maintainId).categories;
    final custom = WorkspaceCategory('local-1', 'My category', [
      WorkspacePage('local-2', 'My page', [
        WorkspaceElement('local-3', 'My widget', 'Original notes', kind: 'content', span: 6),
      ]),
    ]);
    old.add(custom);
    final legacy = {
      'schema': 1, 'nextId': 4, 'categories': old.map((category) => category.toJson()).toList(),
    };
    final directory = Directory.systemTemp.createTempSync('mfhq-legacy-test-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}${Platform.pathSeparator}workspaces.json');
    file.writeAsStringSync(jsonEncode(legacy));
    final store = WorkspaceStore(file);
    final migrated = store.load();
    expect(migrated.workspace(WorkspaceDocument.maintainId).categories.map((item) => item.toJson()),
      legacy['categories']);
    expect(migrated.page('local-1', 'local-2').elements.single.toJson(),
      custom.pages.single.elements.single.toJson());
    expect(migrated.allocateId(), 'local-4');
    expect(migrated.workspace(WorkspaceDocument.buildId).categories.single.pages.single.title,
      'Screenshotter');
    store.save(migrated);
    expect(jsonDecode(File('${file.path}.bak').readAsStringSync())['schema'], 1);
    final reopened = store.load();
    expect(reopened.toJson(), migrated.toJson());
    expect(reopened.workspaces.length, 2);
  });

  test('unreadable workspace data is rejected rather than silently replaced', () {
    final directory = Directory.systemTemp.createTempSync('mfhq-corrupt-test-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}${Platform.pathSeparator}workspaces.json');
    file.writeAsStringSync('not JSON');
    expect(() => WorkspaceStore(file).load(), throwsFormatException);
    expect(file.readAsStringSync(), 'not JSON');
  });

  testWidgets('desktop shell retains hide, update, account, and voice controls', (tester) async {
    desktopSize(tester);
    await tester.pumpWidget(const MyFounderHqDesktop());
    expect(find.byTooltip('Check for updates'), findsOneWidget);
    expect(find.byTooltip('Voice assistant'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Check for updates'), findsNothing);
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add workspace'), findsOneWidget);
    await tester.tap(find.text('MAINTAIN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily Objectives'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('Daily Objectives · 0 / 3 planned elements in this category'), findsOneWidget);
    await tester.tap(find.byTooltip('Account menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Your account is not connected yet.'), findsOneWidget);
    await tester.tap(find.byTooltip('Voice assistant'));
    await tester.pumpAndSettle();
    expect(find.text('HQ voice assistant'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('BUILD opens the first employee and categories can move between workspaces', (tester) async {
    desktopSize(tester);
    final store = WorkspaceStore.memory();
    await tester.pumpWidget(MyFounderHqDesktop(store: store));
    expect(find.text('MAINTAIN'), findsOneWidget);
    expect(find.text('BUILD'), findsOneWidget);
    expect(find.text('Employees'), findsOneWidget);
    await tester.tap(find.text('Screenshotter'));
    await tester.pumpAndSettle();
    expect(find.text('BUILD / Employees / Screenshotter'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage Employees'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move category'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SimpleDialogOption, 'MAINTAIN'));
    await tester.pumpAndSettle();
    expect(store.load().workspaceForCategory(WorkspaceDocument.employeesId).title, 'MAINTAIN');
    expect(find.text('MAINTAIN / Employees / Screenshotter'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HQ discovers MAGIC and ShopSpace in Connected Apps without modifying workspaces', (tester) async {
    desktopSize(tester);
    final store = WorkspaceStore.memory();
    final before = store.load().toJson();
    await tester.pumpWidget(MyFounderHqDesktop(store: store));
    await tester.tap(find.text('Connected Apps'));
    await tester.pumpAndSettle();
    expect(find.text('MAGIC Business Suite'), findsOneWidget);
    expect(find.text('ShopSpace.ai'), findsOneWidget);
    expect(find.text('Get desktop build'), findsNWidgets(2));
    expect(store.load().toJson(), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add and rename category, add page, edit element, and reopen saved workspace', (tester) async {
    desktopSize(tester);
    final store = WorkspaceStore.memory();
    await tester.pumpWidget(MyFounderHqDesktop(store: store));
    await tester.tap(find.byTooltip('Add workspace'));
    await tester.pumpAndSettle();
    await saveName(tester, 'OPERATE');
    expect(find.text('OPERATE'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage OPERATE'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Add category'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Custom category');
    expect(find.text('OPERATE / Custom category / Overview'), findsOneWidget);
    final manage = find.byTooltip('Manage Custom category');
    await tester.scrollUntilVisible(manage, 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(manage);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename category'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Personal systems');
    expect(find.text('OPERATE / Personal systems / Overview'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage Personal systems'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add page'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Inventory');
    expect(find.text('OPERATE / Personal systems / Inventory'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage page'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename page'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Home inventory');
    await tester.tap(find.widgetWithText(FilledButton, 'Add widget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Content'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Cables', body: 'Check the storage bin');
    expect(find.text('Cables'), findsOneWidget);
    expect(find.text('Check the storage bin'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage widget Cables'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit widget'));
    await tester.pumpAndSettle();
    await saveName(tester, 'USB cables', body: 'Count every cable');
    expect(find.text('USB cables'), findsOneWidget);
    expect(find.text('Count every cable'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MyFounderHqDesktop(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OPERATE'));
    await tester.pumpAndSettle();
    final reopened = find.text('Personal systems');
    await tester.scrollUntilVisible(reopened, 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(reopened);
    await tester.pumpAndSettle();
    final page = find.text('Home inventory');
    await tester.scrollUntilVisible(page, 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(page);
    await tester.pumpAndSettle();
    expect(find.text('USB cables'), findsOneWidget);
    expect(find.text('Count every cable'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage widget USB cables'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete widget'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('USB cables'), findsNothing);
    expect(store.load().workspaces.last.categories.single.pages.last.elements, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('old Build 6 data loads as full-width content and sizing adapts to small windows', () {
    final legacy = WorkspaceElement.fromJson({'id': 'old', 'title': 'Existing', 'body': 'Notes'});
    expect(legacy.kind, 'content');
    expect(legacy.span, 12);
    expect(WorkspaceWidgetRegistry.find(legacy.kind)?.name, 'Content');
    expect(WorkspaceWidgetCanvas.cardWidth(300, 6), 300);
    expect(WorkspaceWidgetCanvas.cardWidth(800, 6), 394);
    expect(WorkspaceWidgetCanvas.cardWidth(800, 4), closeTo(258.67, 0.01));
  });

  testWidgets('widgets resize side by side, reorder and persist', (tester) async {
    desktopSize(tester);
    final store = WorkspaceStore.memory();
    final document = store.load();
    final page = document.categories.first.pages.first;
    final first = WorkspaceElement(document.allocateId(), 'Widget A', 'First');
    final second = WorkspaceElement(document.allocateId(), 'Widget B', 'Second');
    page.elements.addAll([first, second]);
    store.save(document);
    await tester.pumpWidget(MyFounderHqDesktop(store: store));
    await tester.tap(find.text('MAINTAIN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily Objectives'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();

    final a = find.byKey(ValueKey('widget-${first.id}'));
    final b = find.byKey(ValueKey('widget-${second.id}'));
    expect(tester.getTopLeft(b).dy, greaterThan(tester.getTopLeft(a).dy));

    for (final label in ['Widget A', 'Widget B']) {
      await tester.tap(find.byTooltip('Manage widget $label'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Half width'));
      await tester.pumpAndSettle();
    }
    expect(tester.getTopLeft(b).dy, closeTo(tester.getTopLeft(a).dy, 0.1));
    expect(tester.getTopLeft(b).dx, greaterThan(tester.getTopLeft(a).dx));
    expect(store.load().categories.first.pages.first.elements.map((item) => item.span), [6, 6]);

    await tester.tap(find.byTooltip('Manage widget Widget B'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move earlier'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(b).dx, lessThan(tester.getTopLeft(a).dx));
    expect(store.load().categories.first.pages.first.elements.map((item) => item.id), [second.id, first.id]);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(MyFounderHqDesktop(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MAINTAIN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily Objectives'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(b).dx, lessThan(tester.getTopLeft(a).dx));
    expect(tester.getTopLeft(b).dy, closeTo(tester.getTopLeft(a).dy, 0.1));

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(a).dy, greaterThan(tester.getTopLeft(b).dy));
    expect(tester.getTopLeft(a).dx, closeTo(tester.getTopLeft(b).dx, 0.1));
    expect(store.load().categories.first.pages.first.elements.map((item) => item.span), [6, 6]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact layout opens sidebar and navigates to a page', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyFounderHqDesktop());
    expect(find.byTooltip('Check for updates'), findsNothing);
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add workspace'), findsOneWidget);
    await tester.tap(find.text('MAINTAIN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily Objectives'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add workspace'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Add widget'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

