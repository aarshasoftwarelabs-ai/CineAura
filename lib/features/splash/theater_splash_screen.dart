import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/cineaura_theme.dart';

/// 3D Cinema Theater Opening Splash Screen:
/// 1. Dark Theater Entry & Perspective Aisle Lights
/// 2. Volumetric Projector Light Beam + Floating Golden Dust Motes
/// 3. 3D Crimson Velvet Curtains Parting + Camera Z-Push
/// 4. Curved Screen Flare + Rotating CINEAURA Iris + Portal Zoom
class TheaterSplashScreen extends StatefulWidget {
  const TheaterSplashScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<TheaterSplashScreen> createState() => _TheaterSplashScreenState();
}

class _TheaterSplashScreenState extends State<TheaterSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _timeline;
  late final AnimationController _dustCtrl;
  late final List<_DustMote> _motes;
  bool _doneCalled = false;

  @override
  void initState() {
    super.initState();
    _timeline = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2650),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_doneCalled) {
          _doneCalled = true;
          widget.onFinished();
        }
      });

    _dustCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();

    final rng = math.Random(7);
    _motes = List.generate(
      26,
      (_) => _DustMote(
        xRatio: rng.nextDouble(),
        yRatio: rng.nextDouble(),
        radius: 0.9 + rng.nextDouble() * 1.8,
        speed: 0.25 + rng.nextDouble() * 0.5,
        alpha: 0.25 + rng.nextDouble() * 0.65,
      ),
    );

    _timeline.forward();
  }

  @override
  void dispose() {
    _timeline.dispose();
    _dustCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: CineAuraTheme.deepTheater,
      body: AnimatedBuilder(
        animation: Listenable.merge([_timeline, _dustCtrl]),
        builder: (context, _) {
          final t = _timeline.value;

          // Stage intervals
          final projectorFade = Curves.easeOut.transform(
            ((t - 0.04) / 0.20).clamp(0.0, 1.0),
          );
          final curtainOpen = Curves.easeInOutCubic.transform(
            ((t - 0.14) / 0.44).clamp(0.0, 1.0),
          );
          final cameraZoom =
              0.88 +
              0.20 *
                  Curves.easeOutCubic.transform(
                    ((t - 0.14) / 0.52).clamp(0.0, 1.0),
                  );
          final screenReveal = Curves.easeOutCubic.transform(
            ((t - 0.34) / 0.30).clamp(0.0, 1.0),
          );
          final flareProgress = Curves.easeInOut.transform(
            ((t - 0.42) / 0.24).clamp(0.0, 1.0),
          );
          final shockwave = Curves.easeOut.transform(
            ((t - 0.44) / 0.24).clamp(0.0, 1.0),
          );
          final portalZoom = Curves.easeInCubic.transform(
            ((t - 0.80) / 0.20).clamp(0.0, 1.0),
          );

          final totalScale = cameraZoom + portalZoom * 1.15;
          final fadeOut = (1 - portalZoom * 1.1).clamp(0.0, 1.0);

          return Opacity(
            opacity: fadeOut,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..scaleByDouble(totalScale, totalScale, 1.0, 1.0),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Perspective floor aisle lights
                  Positioned(
                    bottom: 60,
                    left: 0,
                    right: 0,
                    child: Opacity(
                      opacity: projectorFade * (1 - portalZoom),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.002)
                          ..rotateX(1.1),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _aisleStrip(),
                            const SizedBox(width: 110),
                            _aisleStrip(),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Volumetric Projector Cone + Floating Dust Motes
                  Positioned(
                    top: 38,
                    left: 0,
                    right: 0,
                    child: Opacity(
                      opacity: projectorFade * (1 - portalZoom),
                      child: Column(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: CineAuraTheme.goldHighlight,
                              boxShadow: [
                                BoxShadow(
                                  color: CineAuraTheme.accentAmber.withValues(
                                    alpha: 0.85,
                                  ),
                                  blurRadius: 28,
                                  spreadRadius: 8,
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: size.width * 0.9,
                            height: size.height * 0.56,
                            child: CustomPaint(
                              painter: _ProjectorDustPainter(
                                motes: _motes,
                                clock: _dustCtrl.value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Curved Cinema Screen + Iris Logo + Flare + Shockwave
                  Center(
                    child: Opacity(
                      opacity: (0.18 + 0.82 * screenReveal).clamp(0.0, 1.0),
                      child: Transform.scale(
                        scale: 0.84 + 0.18 * screenReveal,
                        child: Container(
                          width: size.width * 0.84,
                          height: 230,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                            ),
                            gradient: RadialGradient(
                              colors: [
                                CineAuraTheme.primaryViolet.withValues(
                                  alpha: 0.58,
                                ),
                                CineAuraTheme.accentAmber.withValues(
                                  alpha: 0.22,
                                ),
                                const Color(0xFF07080D),
                              ],
                              radius: 0.95,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: CineAuraTheme.primaryViolet.withValues(
                                  alpha: 0.35 * screenReveal,
                                ),
                                blurRadius: 48,
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Anamorphic Flare Sweep
                              if (flareProgress > 0 && flareProgress < 1)
                                Positioned(
                                  left:
                                      -140 +
                                      flareProgress * (size.width * 1.1),
                                  top: 0,
                                  bottom: 0,
                                  child: Transform(
                                    transform: Matrix4.skewX(-0.35),
                                    child: Container(
                                      width: 110,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            CineAuraTheme.accentAmber
                                                .withValues(alpha: 0.42),
                                            CineAuraTheme.primaryViolet
                                                .withValues(alpha: 0.5),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                              // Expanding Shockwave Ring
                              if (shockwave > 0 && shockwave < 1)
                                Transform.scale(
                                  scale: 0.5 + shockwave * 2.8,
                                  child: Opacity(
                                    opacity: (1 - shockwave).clamp(0.0, 1.0),
                                    child: Container(
                                      width: 72,
                                      height: 72,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: CineAuraTheme.goldHighlight,
                                          width: 2.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                              // Brand Aperture & Title
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Transform.rotate(
                                    angle: (1 - screenReveal) * -math.pi * 0.75,
                                    child: Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: CineAuraTheme.goldHighlight,
                                          width: 2.6,
                                        ),
                                        gradient: LinearGradient(
                                          colors: [
                                            CineAuraTheme.primaryViolet
                                                .withValues(alpha: 0.4),
                                            CineAuraTheme.accentAmber
                                                .withValues(alpha: 0.35),
                                          ],
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.camera_rounded,
                                        color: CineAuraTheme.goldHighlight,
                                        size: 36,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    AppConfig.appName.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 3.0 + 4.5 * screenReveal,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    AppConfig.tagline,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 2.2,
                                      color: CineAuraTheme.goldHighlight,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Left & Right 3D Velvet Theater Curtains
                  Positioned(
                    top: 0,
                    bottom: 64,
                    left: 0,
                    width: size.width / 2,
                    child: Transform(
                      alignment: Alignment.centerLeft,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0014)
                        ..translateByDouble(
                          -curtainOpen * (size.width * 0.56),
                          0.0,
                          0.0,
                          1.0,
                        )
                        ..rotateY(curtainOpen * 0.55),
                      child: _VelvetCurtain(isLeft: true),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    bottom: 64,
                    right: 0,
                    width: size.width / 2,
                    child: Transform(
                      alignment: Alignment.centerRight,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0014)
                        ..translateByDouble(
                          curtainOpen * (size.width * 0.56),
                          0.0,
                          0.0,
                          1.0,
                        )
                        ..rotateY(-curtainOpen * 0.55),
                      child: _VelvetCurtain(isLeft: false),
                    ),
                  ),

                  // Top Marquee Valance Pelmet
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 44,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFF2B0509),
                            Color(0xFF4C0A12),
                            Colors.transparent,
                          ],
                        ),
                        border: Border(
                          bottom: BorderSide(
                            color: CineAuraTheme.accentAmber.withValues(
                              alpha: 0.25,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Bottom 3D Theater Seats Silhouette
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: 92,
                    child: Opacity(
                      opacity: (1 - portalZoom).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(0, curtainOpen * 18),
                        child: Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                CineAuraTheme.deepTheater,
                              ],
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              _seatRow(width: 28, count: 4, alpha: 0.55),
                              const SizedBox(height: 6),
                              _seatRow(width: 36, count: 4, alpha: 0.9),
                              const SizedBox(height: 10),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _aisleStrip() {
    return Container(
      width: 4,
      height: 140,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            CineAuraTheme.accentAmber.withValues(alpha: 0.75),
            CineAuraTheme.primaryViolet.withValues(alpha: 0.35),
            Colors.transparent,
          ],
        ),
      ),
    );
  }

  Widget _seatRow({
    required double width,
    required int count,
    required double alpha,
  }) {
    return Opacity(
      opacity: alpha,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i == count ~/ 2) const SizedBox(width: 24),
            Container(
              width: width,
              height: width * 0.55,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF1F0A14),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                ),
                border: Border(
                  top: BorderSide(
                    color: CineAuraTheme.accentAmber.withValues(alpha: 0.22),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VelvetCurtain extends StatelessWidget {
  const _VelvetCurtain({required this.isLeft});
  final bool isLeft;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF3E070D),
            Color(0xFF7F1D1D),
            Color(0xFF3B0712),
            Color(0xFF6B141A),
            Color(0xFF3B0712),
          ],
        ),
        border: Border(
          right: isLeft
              ? BorderSide(
                  color: CineAuraTheme.goldHighlight.withValues(alpha: 0.45),
                  width: 2,
                )
              : BorderSide.none,
          left: !isLeft
              ? BorderSide(
                  color: CineAuraTheme.goldHighlight.withValues(alpha: 0.45),
                  width: 2,
                )
              : BorderSide.none,
        ),
      ),
    );
  }
}

class _DustMote {
  const _DustMote({
    required this.xRatio,
    required this.yRatio,
    required this.radius,
    required this.speed,
    required this.alpha,
  });

  final double xRatio;
  final double yRatio;
  final double radius;
  final double speed;
  final double alpha;
}

class _ProjectorDustPainter extends CustomPainter {
  const _ProjectorDustPainter({required this.motes, required this.clock});

  final List<_DustMote> motes;
  final double clock;

  @override
  void paint(Canvas canvas, Size size) {
    final conePath = Path()
      ..moveTo(size.width * 0.48, 0)
      ..lineTo(size.width * 0.52, 0)
      ..lineTo(size.width * 0.98, size.height)
      ..lineTo(size.width * 0.02, size.height)
      ..close();

    final beamPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          CineAuraTheme.accentAmber.withValues(alpha: 0.36),
          CineAuraTheme.primaryViolet.withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(conePath, beamPaint);

    canvas.save();
    canvas.clipPath(conePath);
    for (final m in motes) {
      final y = ((m.yRatio - clock * m.speed) % 1.0 + 1.0) % 1.0;
      final x = m.xRatio + math.sin(clock * math.pi * 2 + m.yRatio * 6) * 0.02;
      final dotPaint = Paint()
        ..color = CineAuraTheme.goldHighlight.withValues(alpha: m.alpha);
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        m.radius,
        dotPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ProjectorDustPainter oldDelegate) =>
      oldDelegate.clock != clock;
}
