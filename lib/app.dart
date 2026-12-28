import 'package:flutter/material.dart';
import 'core/services/preferences_service.dart';
import 'core/theme/cineaura_theme.dart';
import 'features/onboarding/mood_onboarding_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/splash/theater_splash_screen.dart';
import 'models/media_title.dart';

/// Root CineAura application orchestrating the 3D Theater Splash,
/// Mood Onboarding, and Main Discovery Shell.
class CineAuraApp extends StatefulWidget {
  const CineAuraApp({
    super.key,
    this.skipSplash = false,
    this.initialCatalog,
  });

  final bool skipSplash;
  final List<MediaTitle>? initialCatalog;

  @override
  State<CineAuraApp> createState() => _CineAuraAppState();
}

class _CineAuraAppState extends State<CineAuraApp> {
  late bool _splashDone;
  late bool _onboarded;

  @override
  void initState() {
    super.initState();
    _splashDone = widget.skipSplash;
    _onboarded = PreferencesService.instance.hasCompletedOnboarding;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CineAura',
      debugShowCheckedModeBanner: false,
      theme: CineAuraTheme.darkTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 520),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: !_splashDone
            ? TheaterSplashScreen(
                key: const ValueKey('splash'),
                onFinished: () {
                  if (mounted) {
                    setState(() {
                      _splashDone = true;
                      _onboarded =
                          PreferencesService.instance.hasCompletedOnboarding;
                    });
                  }
                },
              )
            : (!_onboarded
                ? MoodOnboardingScreen(
                    key: const ValueKey('onboarding'),
                    onContinue: () {
                      if (mounted) setState(() => _onboarded = true);
                    },
                  )
                : MainShell(
                    key: const ValueKey('main_shell'),
                    initialCatalog: widget.initialCatalog,
                  )),
      ),
    );
  }
}
