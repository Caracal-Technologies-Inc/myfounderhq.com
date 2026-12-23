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
    await tester.tap(find.text('Employees'));
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('This workspace is not connected to data yet.'), findsOneWidget);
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
