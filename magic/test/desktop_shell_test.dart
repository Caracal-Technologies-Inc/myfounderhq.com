import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic_business_suite/desktop_shell.dart';
import 'package:magic_business_suite/workspace_store.dart';
import 'package:magic_business_suite/workspace_widgets.dart';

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

  test('initial workspaces are MAGIC production modules, not HQ principles', () {
    final document = WorkspaceDocument.defaults();
    expect(document.categories.map((category) => category.title), ['Media Magic', 'POD Magic']);
    expect(document.categories.every((category) => category.target == null), isTrue);
    expect(document.categories.every((category) => category.pages.single.title == 'Overview'), isTrue);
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
    original.categories.add(category);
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

  test('unreadable workspace data is rejected rather than silently replaced', () {
    final directory = Directory.systemTemp.createTempSync('mfhq-corrupt-test-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}${Platform.pathSeparator}workspaces.json');
    file.writeAsStringSync('not JSON');
    expect(() => WorkspaceStore(file).load(), throwsFormatException);
    expect(file.readAsStringSync(), 'not JSON');
  });

  testWidgets('desktop shell retains hide, update, account, and connected apps controls', (tester) async {
    desktopSize(tester);
    await tester.pumpWidget(const MagicBusinessSuiteDesktop());
    expect(find.byTooltip('Check for updates'), findsOneWidget);
    expect(find.text('Connected Apps'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Check for updates'), findsNothing);
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add category'), findsOneWidget);
    await tester.tap(find.text('Media Magic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('Media Magic / Overview'), findsOneWidget);
    await tester.tap(find.byTooltip('Account menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Your account is not connected yet.'), findsOneWidget);
    await tester.tap(find.text('Connected Apps'));
    await tester.pumpAndSettle();
    expect(find.text('MyFounderHQ'), findsOneWidget);
    expect(find.text('ShopSpace.ai'), findsOneWidget);
    expect(find.text('Get desktop build'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('add and rename category, add page, edit element, and reopen saved workspace', (tester) async {
    desktopSize(tester);
    final store = WorkspaceStore.memory();
    await tester.pumpWidget(MagicBusinessSuiteDesktop(store: store));
    await tester.tap(find.byTooltip('Add category'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Custom workspace');
    expect(find.text('Custom workspace / Overview'), findsOneWidget);
    final manage = find.byTooltip('Manage Custom workspace');
    await tester.scrollUntilVisible(manage, 150, scrollable: find.byType(Scrollable).first);
    await tester.tap(manage);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename category'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Personal systems');
    expect(find.text('Personal systems / Overview'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage Personal systems'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add page'));
    await tester.pumpAndSettle();
    await saveName(tester, 'Inventory');
    expect(find.text('Personal systems / Inventory'), findsOneWidget);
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
    await tester.pumpWidget(MagicBusinessSuiteDesktop(store: store));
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
    expect(store.load().categories.last.pages.last.elements, isEmpty);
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
    await tester.pumpWidget(MagicBusinessSuiteDesktop(store: store));
    await tester.tap(find.text('Media Magic'));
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
    await tester.pumpWidget(MagicBusinessSuiteDesktop(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Media Magic'));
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
    await tester.pumpWidget(const MagicBusinessSuiteDesktop());
    expect(find.byTooltip('Check for updates'), findsNothing);
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add category'), findsOneWidget);
    await tester.tap(find.text('Media Magic'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Add category'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Add widget'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

