import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfounderhq_flutter/desktop_shell.dart';

void main() {
  testWidgets('desktop navigation, account menu and footer actions', (tester) async {
    tester.view.physicalSize = const Size(1100, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyFounderHqDesktop());
    expect(find.byTooltip('Check for updates'), findsOneWidget);
    expect(find.byTooltip('Voice assistant'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Check for updates'), findsNothing);
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Check for updates'), findsOneWidget);
    expect(find.text('Employees'), findsNothing);
    expect(find.text('Pinned'), findsNothing);
    await tester.tap(find.text('Daily Objectives'));
    await tester.pumpAndSettle();
    expect(find.text('Overview (3)'), findsOneWidget);
    await tester.tap(find.text('Overview (3)'));
    await tester.pumpAndSettle();
    expect(find.text('3 of 60 principles • Individual elements not connected yet.'), findsOneWidget);
    await tester.tap(find.byTooltip('Account menu'));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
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

  testWidgets('nine principle workspaces preserve all 60 slots and order', (tester) async {
    tester.view.physicalSize = const Size(1100, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyFounderHqDesktop());
    const groups = <String, int>{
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
    expect(groups.values.fold<int>(0, (sum, count) => sum + count), 60);
    for (final group in groups.entries) {
      final row = find.text(group.key).first;
      await tester.scrollUntilVisible(row, 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(row);
      await tester.pumpAndSettle();
      final overview = find.text('Overview (${group.value})');
      await tester.scrollUntilVisible(overview, 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(overview);
      await tester.pumpAndSettle();
      expect(find.text('${group.value} of 60 principles • Individual elements not connected yet.'), findsOneWidget);
      await tester.tap(find.text('Home').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(row, 100, scrollable: find.byType(Scrollable).first);
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact workspace has an overlay navigation drawer', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyFounderHqDesktop());
    expect(find.byTooltip('Check for updates'), findsNothing);
    await tester.tap(find.byTooltip('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Check for updates'), findsOneWidget);
    await tester.tap(find.byTooltip('Close navigation'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Check for updates'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
