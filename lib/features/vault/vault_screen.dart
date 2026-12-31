import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/legal_privacy_sheet.dart';
import '../../widgets/poster_image.dart';

/// Profile & Watchlist hub displaying the user's Pixar-3D Spotlight Avatar,
/// Live Monthly Watch Story cards, Personal Watchlist, and Legal/TMDB Attribution.
class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.catalog,
    required this.onOpenDetail,
    this.onEditProfile,
  });

  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;
  final VoidCallback? onEditProfile;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  int _storyIndex = 0;

  List<({String badge, String value, String unit, String sub})> _buildLiveStories(
    PreferencesService prefs,
  ) {
    final watchedCount = prefs.watchProgress.length;
    final watchlistCount = prefs.watchlistIds.length;
    final liveCatalogCount = widget.catalog.length;

    return [
      (
        badge: 'LIVE PLATFORM STATS',
        value: '$liveCatalogCount',
        unit: 'Live Movies & Series',
        sub:
            'Real-time synced across Gujarati, Bollywood, South, Hollywood & Web Series',
      ),
      (
        badge: 'YOUR ACTIVITY',
        value: '$watchedCount',
        unit: 'Titles Started • $watchlistCount Saved',
        sub: 'Your personal watchlist & watch progress sync live',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final prefs = PreferencesService.instance;

    return AnimatedBuilder(
      animation: prefs,
      builder: (context, _) {
        final watchlist =
            widget.catalog.where((m) => prefs.isInWatchlist(m.id)).toList();
        final stories = _buildLiveStories(prefs);
        final story = stories[_storyIndex % stories.length];
        final displayName = prefs.fullName.isNotEmpty
            ? prefs.fullName
            : 'CineAura Member';

        return ListView(
          padding: EdgeInsets.fromLTRB(
            18,
            MediaQuery.paddingOf(context).top + 16,
            18,
            120,
          ),
          children: [
            Row(
              children: [
                const Flexible(
                  child: Text(
                    'My Profile',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => showLegalPrivacySheet(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: const Icon(
                      Icons.policy_outlined,
                      size: 16,
                      color: CineAuraTheme.goldHighlight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 3D Pixar Spotlight Profile Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    CineAuraTheme.primaryViolet.withValues(alpha: 0.22),
                    CineAuraTheme.smokedCharcoal,
                    CineAuraTheme.accentAmber.withValues(alpha: 0.14),
                  ],
                ),
                border: Border.all(
                  color: CineAuraTheme.goldHighlight.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 78,
                    height: 78,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [
                          CineAuraTheme.primaryViolet,
                          CineAuraTheme.goldHighlight,
                          CineAuraTheme.accentAmber,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: CineAuraTheme.primaryViolet.withValues(
                            alpha: 0.4,
                          ),
                          blurRadius: 18,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        prefs.avatarAssetPath,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: CineAuraTheme.accentAmber.withValues(
                              alpha: 0.18,
                            ),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: CineAuraTheme.goldHighlight.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: Text(
                            '✨ 3D STUDIO PASS • ${prefs.gender.toUpperCase()}',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: CineAuraTheme.goldHighlight,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        if (prefs.email.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            prefs.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFB8BECB),
                            ),
                          ),
                        ],
                        if (prefs.birthdate.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'DOB: ${prefs.birthdate}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.onEditProfile != null)
                    IconButton(
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        widget.onEditProfile!();
                      },
                      tooltip: 'Switch / Edit Profile',
                      icon: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.edit_rounded,
                          size: 16,
                          color: CineAuraTheme.goldHighlight,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            const Text(
              'Monthly Watch Story',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _storyIndex = (_storyIndex + 1) % stories.length);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF2E1065),
                      Color(0xFF1E1B2E),
                      Color(0xFF451A03),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: List.generate(stories.length, (i) {
                        return Expanded(
                          child: Container(
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: i <= _storyIndex
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      story.badge,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.4,
                        color: CineAuraTheme.goldHighlight,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      story.value,
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      story.unit,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      story.sub,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFD1D5DB),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Tap card for next story →',
                      style: TextStyle(fontSize: 11, color: Colors.white54),
                    ),
                  ],
                ),
              ),
            ),

            if (watchlist.isNotEmpty) ...[
              const SizedBox(height: 22),
              const Text(
                'My Watchlist',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: watchlist.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final m = watchlist[idx];
                    return GestureDetector(
                      onTap: () => widget.onOpenDetail(m),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: PosterImage(
                          url: m.posterUrl,
                          width: 104,
                          memCacheWidth: 280,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 22),
            GestureDetector(
              onTap: () => showLegalPrivacySheet(context),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: CineAuraTheme.smokedCharcoal,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.policy_outlined,
                      color: CineAuraTheme.goldHighlight,
                      size: 20,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Privacy Policy, Copyright & TMDB Attribution',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'This product uses the TMDB API but is not endorsed or certified by TMDB.',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white54,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
