import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_list_app/core/sync/sync_providers.dart';
import 'package:shop_list_app/core/utils/app_logger.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_simple.dart';
import 'shared/app_router.dart';

/// How often to poll for family-sync changes while the app is in the
/// foreground. Deliberately coarse (no FCM/APNs push, no background task
/// scheduler yet) — "within a few hours or next app open" is the agreed
/// acceptable latency for this feature.
const _syncInterval = Duration(hours: 3);

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTimer = Timer.periodic(_syncInterval, (_) => _runSync());
    // Also sync shortly after launch, in case the user has been away long
    // enough that useful changes are waiting.
    WidgetsBinding.instance.addPostFrameCallback((_) => _runSync());
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _runSync();
    }
  }

  void _runSync() {
    ref
        .read(shoppingListSyncRunnerProvider)()
        .catchError((Object e, StackTrace s) {
      AppLogger.instance.error('[Sync] periodic shopping list sync failed',
          error: e, stackTrace: s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeType = ref.watch(appThemeProvider);
    final selectedTheme = AppTheme.of(themeType);

    // Determine theme mode based on selected theme
    ThemeMode themeMode;
    if (themeType == AppThemeType.light) {
      themeMode = ThemeMode.light;
    } else {
      // For dark and green themes, use dark mode
      themeMode = ThemeMode.dark;
    }

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: themeType == AppThemeType.light ? AppTheme.light : selectedTheme,
      darkTheme: selectedTheme,
      themeMode: themeMode,
      routerConfig: appRouter,
    );
  }
}
