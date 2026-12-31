import 'package:flutter/material.dart';

/// Custom Sleek-Tight typographic wordmark ("Cimora.") with zero left-side icon.
class CimoraWordmark extends StatelessWidget {
  const CimoraWordmark({
    super.key,
    this.fontSize = 23,
    this.suffixBadge,
  });

  final double fontSize;
  final String? suffixBadge;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            text: 'Cimora',
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.1,
              height: 1.0,
              color: Colors.white,
            ),
            children: [
              TextSpan(
                text: '.',
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF00B4D8),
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
