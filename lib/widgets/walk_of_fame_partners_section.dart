import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/cineaura_theme.dart';
import '../models/cinema_partner.dart';

/// Concept A: Brushed-Brass Hollywood Walk-of-Fame Stars showcase for
/// Instagram & YouTube Cinema Partners. Tapping a star stamps it with a
/// golden sparkle burst and reveals the partner's Creator Pass drawer.
class WalkOfFamePartnersSection extends StatefulWidget {
  const WalkOfFamePartnersSection({
    super.key,
    required this.partners,
  });

  final List<CinemaPartner> partners;

  @override
  State<WalkOfFamePartnersSection> createState() =>
      _WalkOfFamePartnersSectionState();
}

class _WalkOfFamePartnersSectionState extends State<WalkOfFamePartnersSection>
    with SingleTickerProviderStateMixin {
  int _selectedIdx = 0;
  late final AnimationController _burstCtrl;

  @override
  void initState() {
    super.initState();
    _burstCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _burstCtrl.dispose();
    super.dispose();
  }

  void _onStarTap(int idx) {
    HapticFeedback.selectionClick();
    setState(() => _selectedIdx = idx);
    _burstCtrl.forward(from: 0);
  }

  Future<void> _openPartner(CinemaPartner partner) async {
    HapticFeedback.mediumImpact();
    final url = partner.profileUrl.trim();
    if (url.isNotEmpty) {
      final uri = Uri.tryParse(url);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF131622),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: CineAuraTheme.goldHighlight.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  color: CineAuraTheme.goldHighlight,
                  size: 20,
                ),
                SizedBox(width: 8),
                Text(
                  'Claim Your Walk-of-Fame Star',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Own an Instagram cinema page or YouTube channel? Partner with CineAura for 0-cost cross-promotion or 30%–40% net Ad revenue share on licensed indie films.',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: Color(0xFFD1D5DB),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.38),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: CineAuraTheme.goldHighlight.withValues(alpha: 0.3),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.mail_outline_rounded,
                    size: 16,
                    color: CineAuraTheme.goldHighlight,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Partner Desk: support@cineaura.app',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.partners.isNotEmpty
        ? widget.partners
        : CinemaPartner.defaultShowcase;
    final safeIdx = _selectedIdx.clamp(0, items.length - 1);
    final active = items[safeIdx];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF141622),
            Color(0xFF0C0D14),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: CineAuraTheme.goldHighlight.withValues(alpha: 0.35),
        ),
        boxShadow: [
          BoxShadow(
            color: CineAuraTheme.accentAmber.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: CineAuraTheme.goldHighlight.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: CineAuraTheme.goldHighlight.withValues(alpha: 0.45),
                  ),
                ),
                child: const Text(
                  '★ WALK OF FAME',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: CineAuraTheme.goldHighlight,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Official Cinema Partners',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, idx) {
                final partner = items[idx];
                final isSelected = idx == safeIdx;
                return GestureDetector(
                  onTap: () => _onStarTap(idx),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    width: 104,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? CineAuraTheme.accentAmber.withValues(alpha: 0.14)
                          : Colors.black.withValues(alpha: 0.34),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? CineAuraTheme.goldHighlight
                            : Colors.white.withValues(alpha: 0.1),
                        width: isSelected ? 1.4 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 54,
                          height: 54,
                          child: AnimatedBuilder(
                            animation: _burstCtrl,
                            builder: (context, child) {
                              final t = isSelected ? _burstCtrl.value : 0.0;
                              final stampScale = isSelected && t > 0
                                  ? 1.0 + math.sin(t * math.pi) * 0.14
                                  : (isSelected ? 1.04 : 1.0);
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (isSelected && t > 0 && t < 1)
                                    CustomPaint(
                                      size: const Size(54, 54),
                                      painter: _SparkleBurstPainter(
                                        progress: t,
                                        color: CineAuraTheme.goldHighlight,
                                      ),
                                    ),
                                  Transform.scale(
                                    scale: stampScale,
                                    child: child,
                                  ),
                                ],
                              );
                            },
                            child: CustomPaint(
                              size: const Size(50, 50),
                              painter: _BrassStarPainter(
                                initials: partner.displayInitials,
                                highlight: isSelected,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          partner.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isSelected
                                ? CineAuraTheme.goldHighlight
                                : Colors.white,
                          ),
                        ),
                        Text(
                          partner.platform,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          // Active Partner Pass Drawer
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            child: Container(
              key: ValueKey(active.id),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.44),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: CineAuraTheme.goldHighlight.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                active.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: active.accentColor.withValues(
                                  alpha: 0.2,
                                ),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                active.followersLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: active.accentColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          active.tagline,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFFD1D5DB),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => _openPartner(active),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        gradient: CineAuraTheme.primaryCtaGradient,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        active.isInviteSlot ? 'Join ★' : 'Open ↗',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrassStarPainter extends CustomPainter {
  const _BrassStarPainter({
    required this.initials,
    required this.highlight,
  });

  final String initials;
  final bool highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final outerR = size.width * 0.47;
    final innerR = outerR * 0.43;

    final path = Path();
    for (int i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + (i * math.pi / 5);
      final r = i.isEven ? outerR : innerR;
      final px = cx + r * math.cos(angle);
      final py = cy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();

    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: outerR);
    final fillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFEF3C7),
          Color(0xFFF59E0B),
          Color(0xFFB45309),
        ],
      ).createShader(rect);

    if (highlight) {
      canvas.drawShadow(path, const Color(0xFFF59E0B), 6, true);
    }
    canvas.drawPath(path, fillPaint);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = highlight ? 1.8 : 1.1
      ..color = const Color(0xFFFEF9C3);
    canvas.drawPath(path, strokePaint);

    final tp = TextPainter(
      text: TextSpan(
        text: initials,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: Color(0xFF111827),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2 + 1));
  }

  @override
  bool shouldRepaint(covariant _BrassStarPainter oldDelegate) =>
      oldDelegate.initials != initials || oldDelegate.highlight != highlight;
}

class _SparkleBurstPainter extends CustomPainter {
  const _SparkleBurstPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final alpha = (1.0 - progress).clamp(0.0, 1.0);
    final paint = Paint()..color = color.withValues(alpha: alpha);

    for (int i = 0; i < 8; i++) {
      final ang = (i * math.pi / 4) + progress * 0.6;
      final dist = (size.width * 0.32) + progress * (size.width * 0.25);
      final pt = Offset(cx + dist * math.cos(ang), cy + dist * math.sin(ang));
      canvas.drawCircle(pt, (1.0 - progress) * 2.6 + 0.8, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SparkleBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
