import 'package:flutter/foundation.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers/cloud_provider.dart';
import 'core/providers/fit_providers.dart';
import 'core/services/auth_service.dart';
import 'core/services/cloud_config.dart';
import 'core/services/legacy_cleanup.dart';
import 'core/services/notification_service.dart';
import 'core/storage/fit_storage.dart';
import 'core/theme/app_motion.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/restoring_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  if (kDebugMode) {
    Animate.restartOnHotReload = true;
  }
  await FitStorage.init();
  // Cloud backup only when the build has Supabase keys; offline otherwise.
  try {
    await AuthService.initialize();
  } catch (_) {}
  runApp(const ProviderScope(child: FitOneApp()));
}

class FitOneApp extends ConsumerStatefulWidget {
  const FitOneApp({super.key});

  @override
  ConsumerState<FitOneApp> createState() => _FitOneAppState();
}

class _FitOneAppState extends ConsumerState<FitOneApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.instance.init();
      LegacyCleanup.run();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notificationCoordinatorProvider);
    final themeMode = ref.watch(themeModeProvider);
    final onboardingComplete = ref.watch(
      userProfileProvider.select((p) => p.onboardingComplete),
    );
    final cloud = ref.watch(cloudProvider);
    ref.listen(cloudProvider.select((c) => c.passwordRecovery), (was, now) {
      final ctx = _navigator.currentContext;
      if (now && ctx != null) showNewPasswordDialog(ctx, ref);
    });
    // New install with cloud backup: sign in (or choose not to) first.
    // People already using the app are never stopped here.
    final Widget home;
    if (onboardingComplete) {
      home = const AppShell(key: ValueKey('app_shell'));
    } else if (CloudConfig.isConfigured &&
        cloud.signedIn &&
        cloud.status == CloudStatus.syncing) {
      home = const RestoringScreen(key: ValueKey('restoring'));
    } else if (CloudConfig.isConfigured &&
        !cloud.signedIn &&
        cloud.choice == null) {
      home = const AuthScreen(key: ValueKey('auth'));
    } else {
      home = const OnboardingScreen(key: ValueKey('onboarding'));
    }

    return MaterialApp(
      navigatorKey: _navigator,
      title: 'Fit One',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      // A tap on empty space ends typing, so no cursor keeps blinking.
      builder: (context, child) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: child,
      ),
      home: AnimatedSwitcher(
        duration: motionDuration(context, Motion.medium),
        child: home,
      ),
    );
  }
}
