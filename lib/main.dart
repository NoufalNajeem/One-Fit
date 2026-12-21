import 'package:flutter/foundation.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'core/providers/fit_providers.dart';
import 'core/services/notification_service.dart';
import 'core/storage/fit_storage.dart';
import 'core/theme/app_motion.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/shell/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  if (kDebugMode) {
    Animate.restartOnHotReload = true;
  }
  await FitStorage.init();
  runApp(const ProviderScope(child: FitOneApp()));
}

class FitOneApp extends ConsumerStatefulWidget {
  const FitOneApp({super.key});

  @override
  ConsumerState<FitOneApp> createState() => _FitOneAppState();
}

class _FitOneAppState extends ConsumerState<FitOneApp> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationService.instance.init();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notificationCoordinatorProvider);
    final themeMode = ref.watch(themeModeProvider);
    final onboardingComplete = ref.watch(
      userProfileProvider.select((p) => p.onboardingComplete),
    );

    return MaterialApp(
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
        child: onboardingComplete
            ? const AppShell(key: ValueKey('app_shell'))
            : const OnboardingScreen(key: ValueKey('onboarding')),
      ),
    );
  }
}
