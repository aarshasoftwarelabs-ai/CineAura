import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/cineaura_theme.dart';
import '../models/media_title.dart';

/// Design 1 + 2 Combo Banner: Animated Holographic Perforated VIP Cinema Ticket
/// with multi-tooth ticket edges, projector beam sweep, 3-step animated 4K Drop
/// Radar pipeline, flip-clock countdown/status tiles, and Fan Demand CTA.
class VipDropRadarBanner extends StatefulWidget {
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
  State<VipDropRadarBanner> createState() => _VipDropRadarBannerState();
}

class _VipDropRadarBannerState extends State<VipDropRadarBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Stage 2: Full 4K video is now LIVE for a user who reserved Notify Me!
    if (widget.title.isFullVideoReady) {
      if (!widget.hasAlert || widget.isTicketUnlocked) {
        return const SizedBox.shrink();
      }
      return AnimatedBuilder(
        animation: _animCtrl,
        builder: (context, _) {
          final pulse =
              0.5 + 0.5 * math.sin(_animCtrl.value * math.pi * 2);
          return CustomPaint(
            painter: _ScallopedTicketPainter(
              glowColor: CineAuraTheme.goldHighlight,
              accentColor: CineAuraTheme.primaryViolet,
              sweepProgress: _animCtrl.value,
              pulse: pulse,
            ),
            child: ClipPath(
              clipper: _ScallopedTicketClipper(),
              child: Container(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      CineAuraTheme.accentAmber.withValues(
                        alpha: 0.22 + pulse * 0.08,
                      ),
                      CineAuraTheme.primaryViolet.withValues(alpha: 0.2),
                      const Color(0xFF131122),
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    Transform.scale(
                      scale: 0.96 + pulse * 0.08,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: CineAuraTheme.primaryCtaGradient,
                          boxShadow: [
                            BoxShadow(
                              color: CineAuraTheme.goldHighlight.withValues(
                                alpha: 0.35 + pulse * 0.25,
                              ),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.confirmation_num_rounded,
                          color: Colors.black,
                          size: 22,
                        ),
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
                            'Tap "Tear Ticket & Watch" below for your confetti premiere!',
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
            ),
          );
        },
      );
    }

    // Stage 1: Full Movie Coming Soon / 4K Upload Pending
    final title = widget.title;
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
    final demandTotal = title.requestCount + (widget.hasRequested4k ? 1 : 0);
    final primaryLang = title.effectiveAudioTracks.first.label.toUpperCase();

    return AnimatedBuilder(
      animation: _animCtrl,
      builder: (context, _) {
        final t = _animCtrl.value;
        final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2);

        return CustomPaint(
          painter: _ScallopedTicketPainter(
            glowColor: CineAuraTheme.primaryViolet,
            accentColor: CineAuraTheme.goldHighlight,
            sweepProgress: t,
            pulse: pulse,
          ),
          child: ClipPath(
            clipper: _ScallopedTicketClipper(),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(-0.75 + t * 0.4, -0.9),
                  radius: 1.5,
                  colors: [
                    CineAuraTheme.primaryViolet.withValues(alpha: 0.24),
                    const Color(0xFF151423),
                    CineAuraTheme.smokedCharcoal,
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top VIP Cinema Ticket Badge
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: CineAuraTheme.accentAmber.withValues(
                          alpha: 0.14 + pulse * 0.06,
                        ),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: CineAuraTheme.goldHighlight.withValues(
                            alpha: 0.55 + pulse * 0.25,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.confirmation_num_outlined,
                            size: 12.5,
                            color: CineAuraTheme.goldHighlight,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              title.isComingSoon
                                  ? 'FULL MOVIE COMING SOON • REEL IN VAULT'
                                  : 'FULL MOVIE COMING SOON • 4K IN QUEUE',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.65,
                                color: CineAuraTheme.goldHighlight,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Animated 3-Step Drop Radar Pipeline (Design 2)
                  _buildAnimatedRadarPipeline(t, pulse),

                  const SizedBox(height: 14),

                  // Flip-Clock Countdown (if future date) OR 4K Drop Status Flip-Board (Design 1 look)
                  if (showCountdown) ...[
                    Row(
                      children: [
                        _flipCard('$days'.padLeft(2, '0'), 'DAYS'),
                        _colon(),
                        _flipCard('$hours'.padLeft(2, '0'), 'HOURS'),
                        _colon(),
                        _flipCard('$mins'.padLeft(2, '0'), 'MINS'),
                        _colon(),
                        _flipCard(
                          '$secs'.padLeft(2, '0'),
                          'SECS',
                          highlight: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Center(
                      child: Text(
                        'Expected 4K Drop: ${title.formattedReleaseDate} • ${widget.hasAlert ? 'VIP Pass Reserved' : 'Tap Notify Me'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFD1D5DB),
                        ),
                      ),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        _statusFlipCard('IN QUEUE', 'STATUS', pulse: pulse),
                        const SizedBox(width: 8),
                        _statusFlipCard(primaryLang, 'AUDIO'),
                        const SizedBox(width: 8),
                        _statusFlipCard('4K HDR', 'TARGET'),
                      ],
                    ),
                    const SizedBox(height: 9),
                    Center(
                      child: Text(
                        widget.hasAlert
                            ? 'VIP Pass Reserved • Instant alert + confetti drop when live!'
                            : 'Full 4K print arriving soon • Watch Official Trailer below',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFD1D5DB),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),

                  // Ticket Tear Perforated Divider
                  Row(
                    children: List.generate(
                      26,
                      (i) => Expanded(
                        child: Container(
                          height: 1.2,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          color: i.isEven
                              ? CineAuraTheme.goldHighlight.withValues(alpha: 0.28)
                              : Colors.transparent,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 11),

                  // Fan Demand Counter + Animated Priority Request CTA
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6.5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                            ),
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
                                      ? '$demandTotal Fans Waiting'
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
                        onTap: widget.onRequest4k,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7.5,
                          ),
                          decoration: BoxDecoration(
                            gradient: widget.hasRequested4k
                                ? null
                                : CineAuraTheme.primaryCtaGradient,
                            color: widget.hasRequested4k
                                ? CineAuraTheme.successGreen.withValues(
                                    alpha: 0.18,
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(99),
                            border: widget.hasRequested4k
                                ? Border.all(color: CineAuraTheme.successGreen)
                                : null,
                            boxShadow: widget.hasRequested4k
                                ? null
                                : [
                                    BoxShadow(
                                      color: CineAuraTheme.accentAmber
                                          .withValues(
                                        alpha: 0.28 + pulse * 0.24,
                                      ),
                                      blurRadius: 14,
                                    ),
                                  ],
                          ),
                          child: Text(
                            widget.hasRequested4k
                                ? '🔥 4K Requested ✓'
                                : '🔥 Request Priority 4K',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: widget.hasRequested4k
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
          ),
        );
      },
    );
  }

  Widget _buildAnimatedRadarPipeline(double t, double pulse) {
    return Row(
      children: [
        _radarNode(
          label: 'Listed ✓',
          color: CineAuraTheme.successGreen,
          filled: true,
        ),
        _animatedConnector(
          CineAuraTheme.successGreen,
          const Color(0xFF06B6D4),
          t,
        ),
        _radarNode(
          label: 'Trailer Live ✓',
          color: const Color(0xFF06B6D4),
          filled: true,
        ),
        _animatedConnector(
          const Color(0xFF06B6D4),
          CineAuraTheme.goldHighlight,
          t,
        ),
        _radarNode(
          label: '4K Soon ⏳',
          color: CineAuraTheme.goldHighlight,
          filled: false,
          pulseScale: 1.0 + pulse * 0.18,
        ),
      ],
    );
  }

  Widget _radarNode({
    required String label,
    required Color color,
    required bool filled,
    double pulseScale = 1.0,
  }) {
    return Column(
      children: [
        Transform.scale(
          scale: pulseScale,
          child: Container(
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled ? color : color.withValues(alpha: 0.18),
              border: Border.all(color: color, width: 2.3),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.6),
                  blurRadius: 10,
                ),
              ],
            ),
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

  Widget _animatedConnector(Color from, Color to, double t) {
    return Expanded(
      child: Container(
        height: 3,
        margin: const EdgeInsets.only(bottom: 18, left: 4, right: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: LinearGradient(
            stops: [
              0.0,
              t.clamp(0.05, 0.92),
              1.0,
            ],
            colors: [
              from.withValues(alpha: 0.6),
              Colors.white.withValues(alpha: 0.9),
              to.withValues(alpha: 0.8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _flipCard(String value, String label, {bool highlight = false}) {
    return Expanded(
      child: Column(
        children: [
          Container(
            height: 46,
            decoration: BoxDecoration(
              color: const Color(0xFF0A0B12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: highlight
                    ? CineAuraTheme.goldHighlight.withValues(alpha: 0.45)
                    : Colors.white.withValues(alpha: 0.14),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 6,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: Text(
                    value,
                    key: ValueKey<String>('${label}_$value'),
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: highlight
                          ? CineAuraTheme.goldHighlight
                          : Colors.white,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                // Classic mechanical split-flap center seam
                Positioned(
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 1,
                    color: Colors.black.withValues(alpha: 0.65),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Color(0xFF9CA3AF),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusFlipCard(
    String value,
    String label, {
    double pulse = 0.0,
  }) {
    return Expanded(
      child: Column(
        children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0B12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: pulse > 0
                    ? CineAuraTheme.goldHighlight.withValues(
                        alpha: 0.3 + pulse * 0.35,
                      )
                    : Colors.white.withValues(alpha: 0.14),
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: pulse > 0
                        ? CineAuraTheme.goldHighlight
                        : Colors.white,
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  child: Container(
                    height: 1,
                    color: Colors.black.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Color(0xFF9CA3AF),
            ),
          ),
        ],
      ),
    );
  }

  Widget _colon() {
    return const Padding(
      padding: EdgeInsets.only(left: 3, right: 3, bottom: 16),
      child: Text(
        ':',
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w900,
          color: CineAuraTheme.goldHighlight,
        ),
      ),
    );
  }
}

Path _buildScallopedTicketPath(Size size) {
  const r = 18.0;
  const teethCount = 6;
  const toothRadius = 5.5;
  final path = Path()
    ..moveTo(r, 0)
    ..lineTo(size.width - r, 0)
    ..quadraticBezierTo(size.width, 0, size.width, r);

  final usableHeight = (size.height - r * 2).clamp(40.0, 9999.0);
  final step = usableHeight / (teethCount + 1);

  // Right scalloped edge
  for (var i = 1; i <= teethCount; i++) {
    final cy = r + step * i;
    path.lineTo(size.width, cy - toothRadius);
    path.arcToPoint(
      Offset(size.width, cy + toothRadius),
      radius: const Radius.circular(toothRadius),
      clockwise: false,
    );
  }

  path
    ..lineTo(size.width, size.height - r)
    ..quadraticBezierTo(size.width, size.height, size.width - r, size.height)
    ..lineTo(r, size.height)
    ..quadraticBezierTo(0, size.height, 0, size.height - r);

  // Left scalloped edge (bottom to top)
  for (var i = teethCount; i >= 1; i--) {
    final cy = r + step * i;
    path.lineTo(0, cy + toothRadius);
    path.arcToPoint(
      Offset(0, cy - toothRadius),
      radius: const Radius.circular(toothRadius),
      clockwise: false,
    );
  }

  path
    ..lineTo(0, r)
    ..quadraticBezierTo(0, 0, r, 0)
    ..close();
  return path;
}

class _ScallopedTicketClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => _buildScallopedTicketPath(size);

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _ScallopedTicketPainter extends CustomPainter {
  _ScallopedTicketPainter({
    required this.glowColor,
    required this.accentColor,
    required this.sweepProgress,
    required this.pulse,
  });

  final Color glowColor;
  final Color accentColor;
  final double sweepProgress;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildScallopedTicketPath(size);
    final beginAlign = Alignment(-1.2 + sweepProgress * 2.4, -1.0);
    final endAlign = Alignment(0.2 + sweepProgress * 2.4, 1.0);

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
      ..shader = LinearGradient(
        begin: beginAlign,
        end: endAlign,
        colors: [
          glowColor.withValues(alpha: 0.45 + pulse * 0.25),
          accentColor.withValues(alpha: 0.65),
          glowColor.withValues(alpha: 0.4),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, glowPaint);

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = LinearGradient(
        begin: beginAlign,
        end: endAlign,
        colors: [
          glowColor.withValues(alpha: 0.9),
          accentColor.withValues(alpha: 0.95),
          glowColor.withValues(alpha: 0.85),
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _ScallopedTicketPainter oldDelegate) =>
      oldDelegate.sweepProgress != sweepProgress ||
      oldDelegate.pulse != pulse ||
      oldDelegate.glowColor != glowColor ||
      oldDelegate.accentColor != accentColor;
}
