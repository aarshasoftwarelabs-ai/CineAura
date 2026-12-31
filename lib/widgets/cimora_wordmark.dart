import 'package:flutter/material.dart';

/// Custom Slate-Bar "cimora." brand logo:
/// - Slate bar width matches the exact rendered width of "cimora" via IntrinsicWidth
///   so the cyan slate bar starts cleanly above 'c' and ends cleanly above 'a'.
/// - Signature cyan '.' dot is anchored strictly on the alphabetic baseline next to 'a'.
class CimoraWordmark extends StatelessWidget {
  const CimoraWordmark({
    super.key,
    this.fontSize = 22,
    this.suffixBadge,
  });

  final double fontSize;
  final String? suffixBadge;

  @override
  Widget build(BuildContext context) {
    final slateHeight = fontSize * 0.42;
    final dotSize = (fontSize * 0.21).clamp(4.5, 11.0);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: slateHeight,
                child: const CustomPaint(painter: SlateBarPainter()),
              ),
              SizedBox(height: (fontSize * 0.06).clamp(1.0, 4.0)),
              Text.rich(
                TextSpan(
                  text: 'cimora',
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -(fontSize * 0.048),
                    height: 0.98,
                    color: Colors.white,
                  ),
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: (fontSize * 0.06).clamp(1.2, 3.5),
                        ),
                        child: Container(
                          width: dotSize,
                          height: dotSize,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF7CE8FF),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (suffixBadge != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: const Color(0xFF00697D).withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFF4FB8CC).withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              suffixBadge!,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
                color: Color(0xFF4FB8CC),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Vector painter for the crisp angled two-part cinema slate bar aligned from 'c' to 'a'.
class SlateBarPainter extends CustomPainter {
  const SlateBarPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 360.0;
    final sy = size.height / 76.0;
    canvas.save();
    canvas.scale(sx, sy);

    final cyanPaint = Paint()
      ..color = const Color(0xFF7CE8FF)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final cyanPath = Path()
      ..moveTo(4, 48)
      ..lineTo(140, 27)
      ..lineTo(148, 49)
      ..lineTo(12, 70)
      ..close();
    canvas.drawPath(cyanPath, cyanPaint);

    final whitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final whitePath = Path()
      ..moveTo(164, 24)
      ..lineTo(324, 0)
      ..lineTo(332, 22)
      ..lineTo(172, 46)
      ..close();
    canvas.drawPath(whitePath, whitePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SlateBarPainter oldDelegate) => false;
}
