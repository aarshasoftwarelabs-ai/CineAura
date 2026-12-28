import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/cineaura_theme.dart';

/// Renders CineAura's dynamic Ambient Cinema radial halo layered over subtle
/// slow-breathing Liquid Aurora waves that cross-fade smoothly when the active
/// movie poster changes.
class AmbientGlowBackground extends StatefulWidget {
  const AmbientGlowBackground({
    super.key,
    required this.ambientColor,
    this.enableAurora = true,
  });

  final Color ambientColor;
  final bool enableAurora;

  @override
  State<AmbientGlowBackground> createState() => _AmbientGlowBackgroundState();
}

class _AmbientGlowBackgroundState extends State<AmbientGlowBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 520),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.58),
                radius: 1.05,
                colors: [
                  widget.ambientColor.withValues(alpha: 0.48),
                  widget.ambientColor.withValues(alpha: 0.14),
                  CineAuraTheme.obsidian,
                ],
                stops: const [0.0, 0.45, 0.92],
              ),
            ),
          ),
          if (widget.enableAurora)
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return CustomPaint(
                  painter: _AuroraWavePainter(
                    phase: _controller.value * math.pi * 2,
                    color: widget.ambientColor,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _AuroraWavePainter extends CustomPainter {
  const _AuroraWavePainter({required this.phase, required this.color});

  final double phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (var wave = 0; wave < 2; wave++) {
      final path = Path()..moveTo(0, 0);
      final baseHeight = size.height * (0.24 + wave * 0.08);
      for (double x = 0; x <= size.width; x += 14) {
        final y =
            baseHeight +
            math.sin(x * 0.014 + phase + wave * 1.7) * 22 +
            math.cos(x * 0.008 - phase) * 10;
        path.lineTo(x, y);
      }
      path
        ..lineTo(size.width, 0)
        ..close();

      final paint = Paint()
        ..color = (wave == 0 ? color : CineAuraTheme.accentAmber).withValues(
          alpha: wave == 0 ? 0.09 : 0.05,
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraWavePainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.color != color;
  }
}
