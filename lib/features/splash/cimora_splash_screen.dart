import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Option 1 — Director Slate Clapper Snap Splash Screen (1.5s, 60fps).
/// Seamless #00697D Solo Morpich canvas where the angled two-part slate bar
/// hinges open like a director's clapperboard, snaps shut with a crisp cyan
/// impact ripple, and reveals the "cimora." wordmark smoothly into focus.
class CimoraSplashScreen extends StatefulWidget {
  const CimoraSplashScreen({
    super.key,
    required this.onComplete,
  });

  final VoidCallback onComplete;

  @override
  State<CimoraSplashScreen> createState() => _CimoraSplashScreenState();
}

class _CimoraSplashScreenState extends State<CimoraSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _impactHapticFired = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _ctrl.addListener(_handleTick);
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        widget.onComplete();
      }
    });
    _ctrl.forward();
  }

  void _handleTick() {
    if (!_impactHapticFired && _ctrl.value >= 0.56) {
      _impactHapticFired = true;
      try {
        HapticFeedback.lightImpact();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _ctrl.removeListener(_handleTick);
    _ctrl.dispose();
    super.dispose();
  }

  double _slateAngleRad(double t) {
    // 0.0..0.38: hold open (-22 deg = -0.384 rad)
    // 0.38..0.62: fast snap shut with +2.8 deg overshoot
    // 0.62..0.78: crisp settle back to 0.0 rad
    const openAngle = -0.384;
    const overshootAngle = 0.048;
    if (t < 0.38) {
      final entry = Curves.easeOutCubic.transform((t / 0.32).clamp(0.0, 1.0));
      return openAngle * entry;
    }
    if (t < 0.62) {
      final snap = Curves.easeInCubic.transform(((t - 0.38) / 0.24).clamp(0.0, 1.0));
      return openAngle + (overshootAngle - openAngle) * snap;
    }
    if (t < 0.78) {
      final settle = Curves.easeOutCubic.transform(((t - 0.62) / 0.16).clamp(0.0, 1.0));
      return overshootAngle * (1.0 - settle);
    }
    return 0.0;
  }

  double _slateLiftY(double t) {
    if (t < 0.38) {
      final entry = Curves.easeOutCubic.transform((t / 0.32).clamp(0.0, 1.0));
      return -14.0 * entry;
    }
    if (t < 0.62) {
      final snap = Curves.easeInCubic.transform(((t - 0.38) / 0.24).clamp(0.0, 1.0));
      return -14.0 * (1.0 - snap);
    }
    return 0.0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF00697D),
      body: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          final slateOpacity = (t / 0.22).clamp(0.0, 1.0);
          final angle = _slateAngleRad(t);
          final liftY = _slateLiftY(t);

          // Impact ripple at clapper snap (t: 0.50..0.95)
          final rippleT = ((t - 0.50) / 0.45).clamp(0.0, 1.0);
          final rippleScale = 0.65 + (0.85 * Curves.easeOutCubic.transform(rippleT));
          final rippleOpacity = (t >= 0.50 && t < 0.95)
              ? (1.0 - Curves.easeOut.transform(rippleT)) * 0.36
              : 0.0;

          // Wordmark rise on snap (t: 0.48..0.88)
          final wordT = Curves.easeOutCubic.transform(
            ((t - 0.48) / 0.40).clamp(0.0, 1.0),
          );
          final wordY = 20.0 * (1.0 - wordT);

          return Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (rippleOpacity > 0.005)
                  Transform.scale(
                    scale: rippleScale,
                    child: Container(
                      width: 210,
                      height: 210,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFF7CE8FF).withValues(alpha: rippleOpacity),
                            const Color(0xFF7CE8FF).withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Opacity(
                      opacity: slateOpacity,
                      child: Transform.translate(
                        offset: Offset(0, liftY),
                        child: Transform.rotate(
                          angle: angle,
                          alignment: const Alignment(-0.65, 0.7),
                          child: CustomPaint(
                            size: const Size(192, 38),
                            painter: const _SlateBarPainter(),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Opacity(
                      opacity: wordT,
                      child: Transform.translate(
                        offset: Offset(0, wordY),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            const Text(
                              'cimora',
                              style: TextStyle(
                                fontSize: 48,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -2.4,
                                height: 1.0,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFF7CE8FF),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SlateBarPainter extends CustomPainter {
  const _SlateBarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 360.0;
    final sy = size.height / 76.0;
    canvas.save();
    canvas.scale(sx, sy);

    final cyanPaint = Paint()
      ..color = const Color(0xFF7CE8FF)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final cyanPath = Path()
      ..moveTo(24, 48)
      ..lineTo(150, 28)
      ..lineTo(158, 48)
      ..lineTo(32, 68)
      ..close();
    canvas.drawPath(cyanPath, cyanPaint);

    final whitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final whitePath = Path()
      ..moveTo(172, 25)
      ..lineTo(330, 2)
      ..lineTo(338, 22)
      ..lineTo(180, 45)
      ..close();
    canvas.drawPath(whitePath, whitePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SlateBarPainter oldDelegate) => false;
}
