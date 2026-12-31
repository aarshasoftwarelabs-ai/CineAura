import 'package:flutter/material.dart';
import '../core/theme/cineaura_theme.dart';

/// Displays Play Store & API compliance disclosures:
/// - Privacy & Data Safety overview
/// - Content Licensing, Official OTT Links & DMCA Policy
/// - Required TMDB & YouTube API Attributions
Future<void> showLegalPrivacySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, controller) {
          return Container(
            decoration: const BoxDecoration(
              color: Color(0xFF12141E),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(
                top: BorderSide(color: Color(0x338B5CF6)),
              ),
            ),
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Icon(
                      Icons.verified_user_rounded,
                      color: CineAuraTheme.goldHighlight,
                      size: 22,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Legal, Privacy & Attribution',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _policySection(
                  icon: Icons.movie_filter_rounded,
                  title: 'Content & Copyright Policy',
                  body:
                      'Cimora showcases movie metadata, release calendars, official trailers, official embeddable studio videos via YouTube IFrame API, public-domain classics, and directly licensed independent works. Commercial OTT titles link out to official streaming partners via TMDB Watch Providers.\n\nFor copyright or licensing inquiries / DMCA notices, contact: support@cineaura.app',
                ),
                const SizedBox(height: 12),
                _policySection(
                  icon: Icons.lock_outline_rounded,
                  title: 'Privacy, Data Safety & Local Player Access',
                  body:
                      'Your profile, watchlist, and playback progress are stored locally on your device. When you grant video access on launch (Android READ_MEDIA_VIDEO / READ_EXTERNAL_STORAGE), Cimora indexes downloaded videos strictly on-device across folders like Download and Movies for local playback — private files are never uploaded to external servers and never shared or sold.\n\nCimora displays third-party advertisements served via Google AdMob, which may use device Advertising IDs in accordance with Google Privacy Policy.',
                ),
                const SizedBox(height: 12),
                _policySection(
                  icon: Icons.public_rounded,
                  title: 'TMDB & YouTube Attribution',
                  body:
                      'This product uses the TMDB API but is not endorsed or certified by TMDB.\n\nTrailers and embeddable videos are played through official YouTube player interfaces in accordance with YouTube Terms of Service.',
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

Widget _policySection({
  required IconData icon,
  required String title,
  required String body,
}) {
  return Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: CineAuraTheme.smokedCharcoal,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: CineAuraTheme.primaryViolet),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          body,
          style: const TextStyle(
            fontSize: 12.5,
            height: 1.5,
            color: Color(0xFFD1D5DB),
          ),
        ),
      ],
    ),
  );
}
