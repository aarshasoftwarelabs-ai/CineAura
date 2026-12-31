import 'package:flutter/material.dart';
import 'core/services/preferences_service.dart';
import 'core/theme/cineaura_theme.dart';
import 'features/login/spotlight_login_screen.dart';
import 'features/onboarding/mood_onboarding_screen.dart';
import 'features/shell/main_shell.dart';
import 'features/splash/theater_splash_screen.dart';
import 'models/media_title.dart';

/// Root CineAura application orchestrating the 3D Theater Splash,
/// Mood Onboarding, Spotlight Studio Login with 35mm Filmstrip Gate Roll
/// transition, and Main Discovery Shell.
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

class _CineAuraAppState extends State<CineAuraApp>
    with SingleTickerProviderStateMixin {
  late bool _splashDone;
  late bool _onboarded;
  late bool _loggedIn;
  bool _rollingToHome = false;

  late final AnimationController _gateRollCtrl;
  late final Animation<double> _gateCurve;

  @override
  void initState() {
    super.initState();
    _splashDone = widget.skipSplash;
    final prefs = PreferencesService.instance;
    _onboarded = prefs.hasCompletedOnboarding;
    _loggedIn = prefs.hasCompletedLogin;

    _gateRollCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    );
    _gateCurve = CurvedAnimation(
      parent: _gateRollCtrl,
      curve: const Cubic(0.65, 0.0, 0.35, 1.0),
    );
    _gateRollCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() {
          _rollingToHome = false;
          _loggedIn = true;
        });
        _gateRollCtrl.reset();
      }
    });
  }

  @override
  void dispose() {
    _gateRollCtrl.dispose();
    super.dispose();
  }

  void _trigger35mmGateRollToHome() {
    if (!mounted) return;
    setState(() => _rollingToHome = true);
    _gateRollCtrl.forward(from: 0.0);
  }

  Widget _buildActiveScreen() {
    if (!_splashDone) {
      return TheaterSplashScreen(
        key: const ValueKey('splash'),
        onFinished: () {
          if (!mounted) return;
          final prefs = PreferencesService.instance;
          setState(() {
            _splashDone = true;
            _onboarded = prefs.hasCompletedOnboarding;
            _loggedIn = prefs.hasCompletedLogin;
          });
        },
      );
    }

    if (!_onboarded) {
      return MoodOnboardingScreen(
        key: const ValueKey('onboarding'),
        onContinue: () {
          if (mounted) setState(() => _onboarded = true);
        },
      );
    }

    return _CineAuraStage(
      key: const ValueKey('stage'),
      loggedIn: _loggedIn,
      rollingToHome: _rollingToHome,
      gateProgress: _gateCurve,
      loginBuilder: () => SpotlightLoginScreen(
        onLoginSuccess: _trigger35mmGateRollToHome,
      ),
      home: MainShell(
        key: const ValueKey('main_shell'),
        initialCatalog: widget.initialCatalog,
        onRequestEditProfile: () {
          if (mounted) setState(() => _loggedIn = false);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CineAura',
      debugShowCheckedModeBanner: false,
      theme: CineAuraTheme.darkTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _buildActiveScreen(),
      ),
    );
  }
}

/// Option B — 35mm Filmstrip Vertical Gate Roll stage:
/// Keeps a single MainShell instance without AnimatedSwitcher duplication.
class _CineAuraStage extends StatelessWidget {
  const _CineAuraStage({
    super.key,
    required this.loggedIn,
    required this.rollingToHome,
    required this.gateProgress,
    required this.loginBuilder,
    required this.home,
  });

  final bool loggedIn;
  final bool rollingToHome;
  final Animation<double> gateProgress;
  final Widget Function() loginBuilder;
  final Widget home;

  @override
  Widget build(BuildContext context) {
    if (loggedIn && !rollingToHome) {
      return home;
    }
    if (!rollingToHome) {
      return loginBuilder();
    }

    final login = loginBuilder();
    return AnimatedBuilder(
      animation: gateProgress,
      builder: (context, _) {
        final t = gateProgress.value;
        final h = MediaQuery.sizeOf(context).height;
        final railOpacity = t < 0.15
            ? (t / 0.15)
            : (t > 0.85 ? ((1.0 - t) / 0.15).clamp(0.0, 1.0) : 1.0);

        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(
              offset: Offset(0, (1.0 - t) * h * 1.02),
              child: home,
            ),
            Transform.translate(
              offset: Offset(0, -t * h * 1.02),
              child: login,
            ),
            if (railOpacity > 0.01)
              Positioned.fill(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: railOpacity,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _SprocketRail(scrollOffset: t * 180),
                        _SprocketRail(scrollOffset: t * 180),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SprocketRail extends StatelessWidget {
  const _SprocketRail({required this.scrollOffset});

  final double scrollOffset;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      color: Colors.black.withValues(alpha: 0.45),
      child: CustomPaint(
        painter: _SprocketPainter(scrollOffset: scrollOffset),
      ),
    );
  }
}

class _SprocketPainter extends CustomPainter {
  const _SprocketPainter({required this.scrollOffset});

  final double scrollOffset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = CineAuraTheme.accentAmber.withValues(alpha: 0.78)
      ..style = PaintingStyle.fill;

    const pitch = 20.0;
    const holeW = 7.0;
    const holeH = 9.0;
    final startY = -(scrollOffset % pitch);

    for (var y = startY; y < size.height + pitch; y += pitch) {
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH((size.width - holeW) / 2, y, holeW, holeH),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(_SprocketPainter oldDelegate) =>
      oldDelegate.scrollOffset != scrollOffset;
}
