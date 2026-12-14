import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/providers.dart';
import 'app/router.dart';
import 'core/theme/app_theme.dart';
import 'domain/models/user_preferences.dart';
import 'services/device/share_intent_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const KleanCorsApp(),
    ),
  );
}

/// Root application widget for Klean Cors.
class KleanCorsApp extends ConsumerStatefulWidget {
  const KleanCorsApp({super.key});

  @override
  ConsumerState<KleanCorsApp> createState() => _KleanCorsAppState();
}

class _KleanCorsAppState extends ConsumerState<KleanCorsApp> {
  StreamSubscription<SharedPayload>? _shareSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeDeviceBridges();
    });
  }

  Future<void> _initializeDeviceBridges() async {
    final notifications = ref.read(notificationServiceProvider);
    await notifications.initialize(
      onNotificationTap: (payload) {
        if (payload != null && payload.trim().isNotEmpty) {
          ref.read(tasksFilterProvider.notifier).setTab(TaskFilterTab.today);
          ref.read(goRouterProvider).go(AppRoutes.tasks);
        }
      },
    );

    final shareService = ref.read(shareIntentServiceProvider);
    shareService.startListening();
    _shareSubscription = shareService.onSharedContent.listen((payload) {
      if (!mounted) return;
      ref.read(pendingShareProvider.notifier).setPendingShare(payload);
    });

    final initialShare = await shareService.getInitialSharedContent();
    if (mounted && initialShare != null && !initialShare.isEmpty) {
      ref.read(pendingShareProvider.notifier).setPendingShare(initialShare);
    }
  }

  @override
  void dispose() {
    _shareSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(goRouterProvider);
    final prefsAsync = ref.watch(preferencesProvider);
    final themePref =
        prefsAsync.value?.themePreference ?? AppThemePreference.system;

    final themeMode = switch (themePref) {
      AppThemePreference.system => ThemeMode.system,
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
    };

    return MaterialApp.router(
      title: 'Klean Cors',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
