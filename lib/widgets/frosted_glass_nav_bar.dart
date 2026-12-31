import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/services/preferences_service.dart';
import '../core/theme/cineaura_theme.dart';

/// Split Discovery Pill + Profile Island Orb bottom navigation bar.
/// Displays clean icon-only tabs (Local Folder, Movies, Explore, Search) with
/// crisp Material outlined icons when inactive and filled rounded icons inside
/// the gliding Solo Morpich (#00697D) pill when selected, paired beside the
/// standalone 3D Avatar Profile Orb.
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
  static const _discoveryItems = [
    (
      label: 'Local',
      active: Icons.folder_rounded,
      inactive: Icons.folder_outlined,
    ),
    (
      label: 'Movies',
      active: Icons.movie_rounded,
      inactive: Icons.movie_outlined,
    ),
    (
      label: 'Explore',
      active: Icons.explore_rounded,
      inactive: Icons.explore_outlined,
    ),
    (
      label: 'Search',
      active: Icons.search_rounded,
      inactive: Icons.search_outlined,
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
    final discoveryIndex = widget.currentIndex < _discoveryItems.length
        ? widget.currentIndex
        : 0;
    final inDiscovery = widget.currentIndex < _discoveryItems.length;
    final profileActive = widget.currentIndex == _discoveryItems.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
      child: RepaintBoundary(
        child: Row(
          children: [
            // Left Frosted Discovery Pill (Home, Explore, Search — icon only)
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(34),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Container(
                    height: 60,
                    decoration: BoxDecoration(
                      color: CineAuraTheme.glassFill,
                      borderRadius: BorderRadius.circular(34),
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
                        const horizontalPad = 6.0;
                        final innerWidth =
                            (constraints.maxWidth - horizontalPad * 2)
                                .clamp(60.0, double.infinity);
                        final tabWidth = innerWidth / _discoveryItems.length;
                        final discLeft =
                            horizontalPad + discoveryIndex * tabWidth;

                        return Stack(
                          children: [
                            // Gliding Solo Morpich (#00697D) Pill
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 380),
                              curve: Curves.easeOutBack,
                              left: discLeft + (_isStretching ? 2 : 0),
                              top: 6,
                              width: tabWidth - (_isStretching ? 4 : 0),
                              height: 48,
                              child: AnimatedOpacity(
                                duration: const Duration(milliseconds: 220),
                                opacity: inDiscovery ? 1.0 : 0.0,
                                child: AnimatedScale(
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutBack,
                                  scale: inDiscovery ? 1.0 : 0.72,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: CineAuraTheme.brandMorpich,
                                      borderRadius: BorderRadius.circular(24),
                                      boxShadow: [
                                        BoxShadow(
                                          color: CineAuraTheme.brandMorpich
                                              .withValues(alpha: 0.55),
                                          blurRadius: 16,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Discovery Icons Row
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: horizontalPad,
                              ),
                              child: Row(
                                children: List.generate(_discoveryItems.length, (
                                  i,
                                ) {
                                  final item = _discoveryItems[i];
                                  final selected =
                                      inDiscovery && i == discoveryIndex;
                                  return Expanded(
                                    child: Tooltip(
                                      message: item.label,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => _handleSelect(i),
                                        child: AnimatedScale(
                                          duration: const Duration(
                                            milliseconds: 260,
                                          ),
                                          curve: Curves.easeOutBack,
                                          scale: selected ? 1.1 : 1.0,
                                          child: Center(
                                            child: Icon(
                                              selected
                                                  ? item.active
                                                  : item.inactive,
                                              size: 24,
                                              color: selected
                                                  ? Colors.white
                                                  : Colors.white.withValues(
                                                      alpha: 0.58,
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            // Right Standalone 3D Avatar Profile Island Orb
            AnimatedBuilder(
              animation: PreferencesService.instance,
              builder: (context, _) {
                final avatarAsset = PreferencesService.instance.avatarAssetPath;
                return Tooltip(
                  message: 'Profile',
                  child: GestureDetector(
                    onTap: () => _handleSelect(_discoveryItems.length),
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutBack,
                      scale: profileActive ? 1.08 : 1.0,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        width: 60,
                        height: 60,
                        padding: EdgeInsets.all(profileActive ? 3.5 : 4.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: profileActive
                              ? CineAuraTheme.brandMorpich
                              : CineAuraTheme.glassFill,
                          border: Border.all(
                            color: profileActive
                                ? CineAuraTheme.brandMorpichTint
                                : CineAuraTheme.glassBorder,
                            width: profileActive ? 2.0 : 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: profileActive
                                  ? CineAuraTheme.brandMorpich.withValues(
                                      alpha: 0.72,
                                    )
                                  : const Color(0x99000000),
                              blurRadius: profileActive ? 20 : 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipOval(
                              child: Image.asset(
                                avatarAsset,
                                fit: BoxFit.cover,
                              ),
                            ),
                            if (profileActive)
                              Align(
                                alignment: Alignment.bottomRight,
                                child: Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: CineAuraTheme.brandMorpichTint,
                                    border: Border.all(
                                      color: CineAuraTheme.obsidian,
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
