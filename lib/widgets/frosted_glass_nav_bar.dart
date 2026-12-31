import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/cineaura_theme.dart';

/// Floating frosted-glass capsule bottom navigation matching the finalized
/// Icon + Label + Glowing Liquid Violet Dot design.
class FrostedGlassNavBar extends StatefulWidget {
  const FrostedGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  State<FrostedGlassNavBar> createState() => _FrostedGlassNavBarState();
}

class _FrostedGlassNavBarState extends State<FrostedGlassNavBar> {
  static const _items = [
    (label: 'Home', active: Icons.home_rounded, inactive: Icons.home_outlined),
    (
      label: 'Explore',
      active: Icons.explore_rounded,
      inactive: Icons.explore_outlined,
    ),
    (
      label: 'Search',
      active: Icons.search_rounded,
      inactive: Icons.search_rounded,
    ),
    (
      label: 'Profile',
      active: Icons.person_rounded,
      inactive: Icons.person_outline_rounded,
    ),
  ];

  bool _isStretching = false;

  void _handleSelect(int index) {
    if (index == widget.currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() => _isStretching = true);
    widget.onTap(index);
    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _isStretching = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(36),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            height: 68,
            decoration: BoxDecoration(
              color: CineAuraTheme.glassFill,
              borderRadius: BorderRadius.circular(36),
              border: Border.all(color: CineAuraTheme.glassBorder),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tabWidth = constraints.maxWidth / _items.length;
                final centerOffset =
                    widget.currentIndex * tabWidth + tabWidth / 2;

                return Stack(
                  children: [
                    // Soft radial violet aura behind active icon
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      left: centerOffset - 22,
                      top: 6,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              CineAuraTheme.brandMorpich.withValues(
                                alpha: 0.55,
                              ),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Liquid droplet glowing violet dot beneath active label
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      left: centerOffset - (_isStretching ? 10 : 3),
                      bottom: 5,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: _isStretching ? 20 : 6,
                        height: 5,
                        decoration: BoxDecoration(
                          color: CineAuraTheme.brandMorpichTint,
                          borderRadius: BorderRadius.circular(99),
                          boxShadow: [
                            BoxShadow(
                              color: CineAuraTheme.brandMorpich.withValues(
                                alpha: 0.9,
                              ),
                              blurRadius: 10,
                              spreadRadius: 1.5,
                            ),
                          ],
                        ),
                      ),
                    ),

                    Row(
                      children: List.generate(_items.length, (i) {
                        final item = _items[i];
                        final selected = i == widget.currentIndex;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _handleSelect(i),
                            child: AnimatedSlide(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutBack,
                              offset: selected
                                  ? const Offset(0, -0.04)
                                  : Offset.zero,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    selected ? item.active : item.inactive,
                                    size: 22,
                                    color: selected
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: 0.56),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: selected
                                          ? Colors.white
                                          : Colors.white.withValues(
                                              alpha: 0.56,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
    );
  }
}
