import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:klean_cors/app/providers.dart';
import 'package:klean_cors/data/local/local_store.dart';
import 'package:klean_cors/domain/models/task_item.dart';
import 'package:klean_cors/domain/models/user_preferences.dart';
import 'package:klean_cors/main.dart';
import 'package:klean_cors/services/device/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoopNotificationService implements NotificationService {
  @override
  bool get isInitialized => false;

  @override
  bool get isSupportedPlatform => false;

  @override
  Future<bool> initialize({void Function(String? payload)? onNotificationTap}) async =>
      false;

  @override
  Future<bool> requestPermissions() async => false;

  @override
  Future<bool> scheduleTaskReminder(TaskItem task, int minutesBefore) async =>
      false;

  @override
  Future<void> cancelTaskReminder(String taskId) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> rescheduleAll(List<TaskItem> tasks, UserPreferences prefs) async {}
}

void main() {
  testWidgets('KleanCorsApp boots cleanly with empty workspace',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          localStoreProvider.overrideWithValue(
            WebLocalStore(prefsProvider: () async => prefs),
          ),
          notificationServiceProvider.overrideWithValue(
            _NoopNotificationService(),
          ),
        ],
        child: const KleanCorsApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your slate is clear'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
