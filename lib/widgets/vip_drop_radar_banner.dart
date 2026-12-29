import 'package:flutter/material.dart';
import '../core/theme/cineaura_theme.dart';
import '../models/media_title.dart';

/// Design 1 + 2 Combo Banner: Holographic Perforated VIP Cinema Ticket with a
/// 3-Step 4K Drop Radar pipeline, Flip-Clock Countdown, Fan Demand Request
/// button, and Stage 2 "VIP Premiere Unlocked" shimmer banner.
class VipDropRadarBanner extends StatelessWidget {
  const VipDropRadarBanner({
    super.key,
    required this.title,
    required this.hasAlert,
    required this.hasRequested4k,
    required this.isTicketUnlocked,
    required this.onRequest4k,
  });

  final MediaTitle title;
  final bool hasAlert;
  final bool hasRequested4k;
  final bool isTicketUnlocked;
  final VoidCallback onRequest4k;

  @override
  Widget build(BuildContext context) {
    // Stage 2: Full 4K video is now LIVE for a user who reserved Notify Me!
    if (title.isFullVideoReady) {
      if (!hasAlert || isTicketUnlocked) {
        return const SizedBox.shrink();
      }
      return CustomPaint(
        painter: _PerforatedTicketBorderPainter(
          glowColor: CineAuraTheme.goldHighlight,
          accentColor: CineAuraTheme.primaryViolet,
        ),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                CineAuraTheme.accentAmber.withValues(alpha: 0.2),
                CineAuraTheme.primaryViolet.withValues(alpha: 0.16),
              ],
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: CineAuraTheme.primaryCtaGradient,
                ),
                child: const Icon(
                  Icons.confirmation_num_rounded,
                  color: Colors.black,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'VIP PREMIERE UNLOCKED • 4K LIVE!',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                        color: CineAuraTheme.goldHighlight,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Tap "Tear Ticket & Watch 4K" below for confetti premiere.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFFE5E7EB),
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

    // Stage 1: Full Movie Pending (Either future release or 4K upload pending)
    final rel = title.releaseDate;
    final showCountdown = title.isComingSoon && rel != null;
    final now = DateTime.now();
    final target =
        rel != null ? DateTime(rel.year, rel.month, rel.day) : now;
    final diff = target.isAfter(now) ? target.difference(now) : Duration.zero;
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final mins = diff.inMinutes % 60;
    final secs = diff.inSeconds % 60;
    final demandTotal = title.requestCount + (hasRequested4k ? 1 : 0);

    return CustomPaint(
      painter: _PerforatedTicketBorderPainter(
        glowColor: CineAuraTheme.primaryViolet,
        accentColor: CineAuraTheme.goldHighlight,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 15, 20, 15),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              CineAuraTheme.smokedCharcoal.withValues(alpha: 0.96),
              const Color(0xFF191529),
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top VIP Ticket Header Pill
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                decoration: BoxDecoration(
                  color: CineAuraTheme.accentAmber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: CineAuraTheme.accentAmber.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  title.isComingSoon
                      ? 'FULL MOVIE COMING SOON • REEL IN VAULT'
                      : '4K FULL PRINT PENDING • TRAILER READY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: CineAuraTheme.goldHighlight,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 13),

            // 3-Step Neon Drop Radar Pipeline (Design 2)
            _buildRadarPipeline(),

            if (showCountdown) ...[
              const SizedBox(height: 13),
              Row(
                children: [
                  _flipDigit('$days'.padLeft(2, '0'), 'DAYS'),
                  _colon(),
                  _flipDigit('$hours'.padLeft(2, '0'), 'HRS'),
                  _colon(),
                  _flipDigit('$mins'.padLeft(2, '0'), 'MIN'),
                  _colon(),
                  _flipDigit('$secs'.padLeft(2, '0'), 'SEC'),
                ],
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Releasing on ${title.formattedReleaseDate} • ${hasAlert ? 'VIP Ticket Reserved' : 'Tap Notify Me to Reserve Pass'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFD1D5DB),
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(height: 10),
              Center(
                child: Text(
                  hasAlert
                      ? 'VIP Pass Reserved • Instant alert when 4K drops!'
                      : 'Full 4K video arriving soon • Watch Trailer below.',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFD1D5DB),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 12),

            // Dashed ticket divider + Fan Demand Request Footer
            Row(
              children: List.generate(
                28,
                (i) => Expanded(
                  child: Container(
                    height: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    color: i.isEven
                        ? Colors.white.withValues(alpha: 0.16)
                        : Colors.transparent,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.groups_rounded,
                          size: 14,
                          color: Color(0xFF9CA3AF),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            demandTotal > 0
                                ? '$demandTotal Waiting'
                                : 'Be 1st to Request',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFD1D5DB),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: onRequest4k,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      gradient:
                          hasRequested4k ? null : CineAuraTheme.primaryCtaGradient,
                      color: hasRequested4k
                          ? CineAuraTheme.successGreen.withValues(alpha: 0.18)
                          : null,
                      borderRadius: BorderRadius.circular(99),
                      border: hasRequested4k
                          ? Border.all(
                              color: CineAuraTheme.successGreen,
                            )
                          : null,
                    ),
                    child: Text(
                      hasRequested4k
                          ? '🔥 4K Requested ✓'
                          : '🔥 Request Priority 4K',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: hasRequested4k
                            ? CineAuraTheme.successGreen
                            : Colors.black,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRadarPipeline() {
    return Row(
      children: [
        _radarNode(
          label: 'Listed ✓',
          color: CineAuraTheme.successGreen,
          filled: true,
        ),
        _radarConnector(CineAuraTheme.successGreen, const Color(0xFF06B6D4)),
        _radarNode(
          label: 'Trailer Live ✓',
          color: const Color(0xFF06B6D4),
          filled: true,
        ),
        _radarConnector(const Color(0xFF06B6D4), CineAuraTheme.goldHighlight),
        _radarNode(
          label: '4K Soon ⏳',
          color: CineAuraTheme.goldHighlight,
          filled: false,
        ),
      ],
    );
  }

  Widget _radarNode({
    required String label,
    required Color color,
    required bool filled,
  }) {
    return Column(
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? color : Colors.transparent,
            border: Border.all(color: color, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.5),
                blurRadius: 8,
              ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _radarConnector(Color from, Color to) {
    return Expanded(
      child: Container(
        height: 2.5,
        margin: const EdgeInsets.only(bottom: 18, left: 4, right: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: LinearGradient(colors: [from, to]),
        ),
      ),
    );
  }

  Widget _flipDigit(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: CineAuraTheme.goldHighlight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _colon() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        ':',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w900,
          color: CineAuraTheme.goldHighlight,
        ),
      ),
    );
  }
}

class _PerforatedTicketBorderPainter extends CustomPainter {
  _PerforatedTicketBorderPainter({
    required this.glowColor,
    required this.accentColor,
  });

  final Color glowColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 20.0;
    const notchRadius = 9.0;
    final notchY = size.height * 0.56;

    final path = Path()
      ..moveTo(r, 0)
      ..lineTo(size.width - r, 0)
      ..quadraticBezierTo(size.width, 0, size.width, r)
      ..lineTo(size.width, notchY - notchRadius)
      ..arcToPoint(
        Offset(size.width, notchY + notchRadius),
        radius: const Radius.circular(notchRadius),
        clockwise: false,
      )
      ..lineTo(size.width, size.height - r)
      ..quadraticBezierTo(size.width, size.height, size.width - r, size.height)
      ..lineTo(r, size.height)
      ..quadraticBezierTo(0, size.height, 0, size.height - r)
      ..lineTo(0, notchY + notchRadius)
      ..arcToPoint(
        Offset(0, notchY - notchRadius),
        radius: const Radius.circular(notchRadius),
        clockwise: false,
      )
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..close();

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
      ..shader = LinearGradient(
        colors: [glowColor.withValues(alpha: 0.45), accentColor.withValues(alpha: 0.45)],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, glowPaint);

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        colors: [glowColor.withValues(alpha: 0.85), accentColor.withValues(alpha: 0.85)],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _PerforatedTicketBorderPainter oldDelegate) =>
      oldDelegate.glowColor != glowColor ||
      oldDelegate.accentColor != accentColor;
}
