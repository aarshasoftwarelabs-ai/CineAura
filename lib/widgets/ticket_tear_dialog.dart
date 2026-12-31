import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/services/admob_service.dart';
import '../core/theme/cineaura_theme.dart';
import '../models/media_title.dart';

/// Interactive 3D Perforated Cinema Ticket dialog that tears open with a
/// confetti burst to unlock simultaneous premiere titles.
Future<bool> showTicketTearDialog({
  required BuildContext context,
  required MediaTitle title,
}) async {
  final unlocked = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.8),
    builder: (_) => _TicketTearDialog(title: title),
  );
  return unlocked ?? false;
}

class _TicketTearDialog extends StatefulWidget {
  const _TicketTearDialog({required this.title});
  final MediaTitle title;

  @override
  State<_TicketTearDialog> createState() => _TicketTearDialogState();
}

class _TicketTearDialogState extends State<_TicketTearDialog>
    with TickerProviderStateMixin {
  late final AnimationController _tearCtrl;
  late final AnimationController _confettiCtrl;
  bool _torn = false;
  late final List<_ConfettiDot> _dots;

  @override
  void initState() {
    super.initState();
    _tearCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    _confettiCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    final rng = math.Random(42);
    _dots = List.generate(34, (_) {
      final angle = -math.pi / 2 + (rng.nextDouble() - 0.5) * 1.9;
      final speed = 120 + rng.nextDouble() * 190;
      return _ConfettiDot(
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed,
        size: 4 + rng.nextDouble() * 4,
        color: [
          CineAuraTheme.primaryViolet,
          CineAuraTheme.accentAmber,
          CineAuraTheme.goldHighlight,
          CineAuraTheme.successGreen,
          Colors.white,
        ][rng.nextInt(5)],
      );
    });
  }

  @override
  void dispose() {
    _tearCtrl.dispose();
    _confettiCtrl.dispose();
    super.dispose();
  }

  Future<void> _tearNow() async {
    if (_torn) return;
    HapticFeedback.heavyImpact();
    final rewarded = await AdMobService.instance.showRewardedAdIfReady();
    if (!mounted || !rewarded) return;
    setState(() => _torn = true);
    _tearCtrl.forward();
    _confettiCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 1150));
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Upper ticket body
              Container(
                width: 290,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2D1B69), Color(0xFF141320)],
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                  border: Border.all(
                    color: CineAuraTheme.goldHighlight.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'CIMORA PREMIERE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'HALL 01',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.title.title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${widget.title.languageLabel} • ${widget.title.durationLabel}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFD1D5DB),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _torn
                            ? CineAuraTheme.successGreen.withValues(alpha: 0.22)
                            : Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        _torn
                            ? '✓ Unlocked — Launching Player!'
                            : 'Tap ticket stub below to unlock',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _torn
                              ? const Color(0xFF86EFAC)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Perforated seam with side cutouts
              SizedBox(
                width: 290,
                height: 18,
                child: CustomPaint(painter: _PerforationPainter()),
              ),

              // Tearable bottom stub
              AnimatedBuilder(
                animation: _tearCtrl,
                builder: (context, child) {
                  final t = Curves.easeInOutCubic.transform(_tearCtrl.value);
                  return Opacity(
                    opacity: (1 - t).clamp(0.0, 1.0),
                    child: Transform(
                      alignment: Alignment.topLeft,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.002)
                        ..translateByDouble(0.0, t * 72, 0.0, 1.0)
                        ..rotateZ(t * 0.26)
                        ..rotateX(-t * 0.55),
                      child: child,
                    ),
                  );
                },
                child: GestureDetector(
                  onTap: _tearNow,
                  child: Container(
                    width: 290,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: const BoxDecoration(
                      color: CineAuraTheme.brandMorpich,
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(22),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TEAR TO UNLOCK',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              'Admit 1 • Tap Stub',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        Icon(
                          Icons.content_cut_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _confettiCtrl,
                builder: (context, _) {
                  if (!_torn) return const SizedBox.shrink();
                  return CustomPaint(
                    painter: _ConfettiPainter(
                      progress: _confettiCtrl.value,
                      dots: _dots,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PerforationPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF141320);
    canvas.drawRect(Offset.zero & size, bg);

    final hole = Paint()..color = Colors.black.withValues(alpha: 0.85);
    canvas.drawCircle(Offset(0, size.height / 2), 9, hole);
    canvas.drawCircle(Offset(size.width, size.height / 2), 9, hole);

    final dash = Paint()
      ..color = CineAuraTheme.goldHighlight.withValues(alpha: 0.45)
      ..strokeWidth = 1.6;
    for (double x = 16; x < size.width - 16; x += 10) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(x + 5, size.height / 2),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ConfettiDot {
  const _ConfettiDot({
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
  });

  final double vx;
  final double vy;
  final double size;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter({required this.progress, required this.dots});
  final double progress;
  final List<_ConfettiDot> dots;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.56;
    final alpha = (1 - progress).clamp(0.0, 1.0);
    for (final d in dots) {
      final x = cx + d.vx * progress;
      final y = cy + d.vy * progress + 220 * progress * progress;
      final paint = Paint()..color = d.color.withValues(alpha: alpha);
      canvas.drawRect(Rect.fromLTWH(x, y, d.size, d.size), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
