import 'package:flutter/material.dart';
import '../core/theme/cineaura_theme.dart';

/// Renders CineAura's dynamic Ambient Cinema radial halo layered over a zero-blur
/// GPU aurora gradient that cross-fades cleanly when the active poster changes.
class AmbientGlowBackground extends StatelessWidget {
  const AmbientGlowBackground({
    super.key,
    required this.ambientColor,
    this.enableAurora = true,
  });

  final Color ambientColor;
  final bool enableAurora;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.58),
                radius: 1.05,
                colors: [
                  ambientColor.withValues(alpha: 0.44),
                  ambientColor.withValues(alpha: 0.13),
                  CineAuraTheme.obsidian,
                ],
                stops: const [0.0, 0.45, 0.92],
              ),
            ),
          ),
          if (enableAurora)
            AnimatedContainer(
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.55, -0.32),
                  radius: 0.85,
                  colors: [
                    CineAuraTheme.accentAmber.withValues(alpha: 0.08),
                    ambientColor.withValues(alpha: 0.04),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
