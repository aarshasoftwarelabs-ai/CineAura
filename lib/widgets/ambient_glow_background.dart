import 'package:flutter/material.dart';
import '../core/theme/cineaura_theme.dart';

/// Renders CineAura's dynamic Ambient Cinema radial halo layered over a zero-blur
/// GPU aurora gradient driven purely by the active movie poster's dominant color.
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
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.42),
                radius: 1.15,
                colors: [
                  ambientColor.withValues(alpha: 0.62),
                  ambientColor.withValues(alpha: 0.22),
                  CineAuraTheme.obsidian,
                ],
                stops: const [0.0, 0.44, 0.92],
              ),
            ),
          ),
          if (enableAurora)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.55, -0.22),
                  radius: 0.90,
                  colors: [
                    ambientColor.withValues(alpha: 0.22),
                    ambientColor.withValues(alpha: 0.06),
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
