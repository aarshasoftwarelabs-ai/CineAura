import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../widgets/ambient_glow_background.dart';

/// Interactive Mood & Category Onboarding allowing guest discovery with zero login wall.
class MoodOnboardingScreen extends StatefulWidget {
  const MoodOnboardingScreen({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  State<MoodOnboardingScreen> createState() => _MoodOnboardingScreenState();
}

class _MoodOnboardingScreenState extends State<MoodOnboardingScreen> {
  static const _vibes = [
    'Hollywood',
    'Bollywood',
    'Gujarati',
    'Web Series',
    'Thriller',
    'Sci-Fi',
    'Comedy',
    'Mystery',
  ];

  final Set<String> _selected = {'Gujarati', 'Bollywood', 'Web Series'};

  Future<void> _submit() async {
    HapticFeedback.mediumImpact();
    await PreferencesService.instance.completeOnboarding(_selected);
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AmbientGlowBackground(
            ambientColor: CineAuraTheme.primaryViolet,
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: CineAuraTheme.primaryCtaGradient,
                        ),
                        child: const Icon(
                          Icons.camera_rounded,
                          color: Colors.black,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'CINEAURA',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 3.2,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  const Text(
                    'Pick Your Vibe',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Choose your favorite cinema worlds for instant recommendations.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13.5, color: Color(0xFFB8BECB)),
                  ),
                  const SizedBox(height: 28),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: _vibes.map((vibe) {
                      final active = _selected.contains(vibe);
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            if (active) {
                              _selected.remove(vibe);
                            } else {
                              _selected.add(vibe);
                            }
                          });
                        },
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutBack,
                          scale: active ? 1.06 : 1.0,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              gradient: active
                                  ? LinearGradient(
                                      colors: [
                                        CineAuraTheme.primaryViolet.withValues(
                                          alpha: 0.45,
                                        ),
                                        CineAuraTheme.accentAmber.withValues(
                                          alpha: 0.35,
                                        ),
                                      ],
                                    )
                                  : null,
                              color: active
                                  ? null
                                  : Colors.white.withValues(alpha: 0.06),
                              border: Border.all(
                                color: active
                                    ? CineAuraTheme.goldHighlight.withValues(
                                        alpha: 0.85,
                                      )
                                    : Colors.white.withValues(alpha: 0.16),
                                width: active ? 1.4 : 1.0,
                              ),
                              boxShadow: active
                                  ? [
                                      BoxShadow(
                                        color: CineAuraTheme.primaryViolet
                                            .withValues(alpha: 0.35),
                                        blurRadius: 18,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (active) ...[
                                  const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: CineAuraTheme.goldHighlight,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Text(
                                  vibe,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _submit,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        gradient: CineAuraTheme.primaryCtaGradient,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: CineAuraTheme.primaryViolet.withValues(
                              alpha: 0.45,
                            ),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Start Exploring',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.black,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Browse free without login',
                    style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
