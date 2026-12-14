import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klean_cors/app/providers.dart';
import 'package:klean_cors/data/local/local_store.dart';
import 'package:klean_cors/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    Size surfaceSize = const Size(412, 915),
    Map<String, Object> initialPrefs = const {},
  }) async {
    tester.view.physicalSize = surfaceSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues(initialPrefs);
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          localStoreProvider.overrideWithValue(
            WebLocalStore(prefsProvider: () async => prefs),
          ),
        ],
        child: const KleanCorsApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('fresh launch displays intentional empty state with zero fake tasks',
      (WidgetTester tester) async {
    await pumpApp(tester);

    expect(find.text('Your slate is clear'), findsOneWidget);
    expect(find.text('0 / 0 done'), findsOneWidget);
    expect(find.text('Capture Now'), findsOneWidget);

    // Check Tasks tab also shows empty state rather than seeded demo tasks.
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.text('Create First Task'), findsOneWidget);
  });

  testWidgets(
      'end-to-end journey: capture -> review -> save -> toggle complete -> planner -> assistant -> settings theme',
      (WidgetTester tester) async {
    await pumpApp(tester);

    // 1. Navigate to Capture and enter a realistic task due today.
    await tester.tap(find.text('Capture Information'));
    await tester.pumpAndSettle();
    expect(find.text('Capture Information'), findsWidgets);

    final textField = find.byType(TextFormField).first;
    await tester.enterText(
      textField,
      'Submit database assignment today for 45 mins',
    );
    await tester.pump();

    await tester.tap(find.text('Extract Tasks'));
    await tester.pumpAndSettle();

    // 2. Verify ExtractionReviewSheet opened with extracted draft and save it.
    expect(find.text('Review Extracted Tasks'), findsOneWidget);
    expect(find.text('Save 1 Task'), findsOneWidget);
    await tester.tap(find.text('Save 1 Task'));
    await tester.pumpAndSettle();

    expect(find.text('Saved to your tasks and captures.'), findsOneWidget);

    // 3. Verify Dashboard shows the saved task and 0 / 1 progress.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 1 done'), findsOneWidget);
    expect(find.text('Submit database assignment'), findsWidgets);

    // 4. Navigate to Tasks screen, verify saved task, and toggle completion.
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Submit database assignment'), findsOneWidget);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();

    // Switch to Completed chip to verify completion persisted.
    await tester.ensureVisible(find.text('Completed'));
    await tester.tap(find.text('Completed'));
    await tester.pumpAndSettle();
    expect(find.text('Submit database assignment'), findsOneWidget);

    // Toggle back to pending so Planner & Assistant have an active task to plan.
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();

    // Dashboard should reflect 0 / 1 done again, and marking done updates to 1 / 1.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('0 / 1 done'), findsOneWidget);
    await tester.tap(find.text('Mark Done'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 1 done'), findsOneWidget);

    // Create a second active task via Tasks -> New Task for Planner & Assistant.
    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Task'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(TextFormField),
          )
          .first,
      'Prepare operating systems viva',
    );
    await tester.tap(find.text('Create Task'));
    await tester.pumpAndSettle();

    // 5. Planner: switch to Tomorrow (clock-safe) and generate schedule blocks.
    await tester.tap(find.text('Planner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomorrow'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Generate Plan').first);
    await tester.pumpAndSettle();

    expect(find.text('1 focus block'), findsOneWidget);
    expect(find.text('Prepare operating systems viva'), findsOneWidget);

    // 6. Assistant: ask grounded question and verify response cites real task.
    await tester.tap(find.text('Assistant'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('What should I complete today?'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Prepare operating systems viva'), findsWidgets);

    // 7. Settings: toggle Light and Dark themes without layout exceptions.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Theme Mode'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Settings'))).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Settings'))).brightness,
      Brightness.light,
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('renders wide-screen NavigationRail layout in dark mode without overflow',
      (WidgetTester tester) async {
    await pumpApp(
      tester,
      surfaceSize: const Size(1100, 800),
      initialPrefs: {
        'klean_cors_user_preferences':
            '{"displayName":"Taylor","themePreference":"dark"}',
      },
    );

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.textContaining('Taylor'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(NavigationRail))).brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);
  });
}
