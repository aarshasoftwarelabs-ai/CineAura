import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/adaptive_banner_slot.dart';
import '../../widgets/poster_image.dart';
import '../player/youtube_trailer_player_screen.dart';

/// Explore & Release Calendar tab (Option 1 — Cinema Timeline Spine & Week Strip):
/// Interactive release-date strip along the top, glowing Solo Morpich (#00697D)
/// timeline spine with pulse animation on day selection, spotlight upcoming movie
/// card with Watch Trailer / Notify controls, and a 3-column Now Streaming grid below.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    required this.catalog,
    required this.onOpenDetail,
    required this.onPlayTitle,
  });

  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;
  final void Function(MediaTitle title) onPlayTitle;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with SingleTickerProviderStateMixin {
  String? _loadingTrailerId;
  int _activeIndex = 0;
  bool _slidingForward = true;
  late final AnimationController _pulseCtrl;

  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  static const _weekdays = [
    'MON',
    'TUE',
    'WED',
    'THU',
    'FRI',
    'SAT',
    'SUN',
  ];

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _selectTimelineIndex(int nextIndex, int total) {
    if (total <= 0) return;
    final clamped = nextIndex.clamp(0, total - 1);
    HapticFeedback.selectionClick();
    if (clamped != _activeIndex) {
      setState(() {
        _slidingForward = clamped > _activeIndex;
        _activeIndex = clamped;
      });
    }
    _pulseCtrl.forward(from: 0.0);
  }

  Future<void> _handleTrailerTap(MediaTitle title) async {
    if (_loadingTrailerId != null) return;
    HapticFeedback.selectionClick();
    setState(() => _loadingTrailerId = title.id);
    final key = await CatalogService.instance.fetchTmdbTrailerKey(title);
    if (!mounted) return;
    setState(() => _loadingTrailerId = null);

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YoutubeTrailerPlayerScreen(
          title: title,
          videoId: key,
          fallbackSearchQuery: title.officialTrailerSearchQuery,
          isFullMovie: false,
          audioLabel: title.effectiveAudioTracks.first.label,
          onWatchFullMovie: () => widget.onPlayTitle(title),
        ),
      ),
    );
  }

  ({String month, String weekday, String day, String year, String badge})
      _dateParts(MediaTitle title) {
    final rel = title.releaseDate;
    final month = rel != null ? _months[rel.month - 1] : 'TBA';
    final weekday = rel != null ? _weekdays[rel.weekday - 1] : 'SOON';
    final day = rel != null ? '${rel.day}'.padLeft(2, '0') : '--';
    final year = rel != null ? '${rel.year}' : '${title.releaseYear}';
    final badge = title.daysUntilRelease <= 1
        ? title.smartReleaseBadge
        : '${title.daysUntilRelease}d';
    return (
      month: month,
      weekday: weekday,
      day: day,
      year: year,
      badge: badge,
    );
  }

  @override
  Widget build(BuildContext context) {
    final comingSoon = widget.catalog.where((m) => m.isComingSoon).toList()
      ..sort((a, b) => a.daysUntilRelease.compareTo(b.daysUntilRelease));
    final released = widget.catalog.where((m) => m.isReleasedNow).toList();
    final prefs = PreferencesService.instance;
    final safeIdx =
        comingSoon.isEmpty ? 0 : _activeIndex.clamp(0, comingSoon.length - 1);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        18,
        MediaQuery.paddingOf(context).top + 16,
        18,
        120,
      ),
      children: [
        // Header Row
        Row(
          children: [
            const Flexible(
              child: Text(
                'Release Calendar',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: CineAuraTheme.brandMorpich,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '${comingSoon.length} Upcoming',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        const Text(
          'Timeline spine — tap any day to slide into premiere spotlight.',
          style: TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
        ),

        if (comingSoon.isEmpty) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: CineAuraTheme.smokedCharcoal,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: const Text(
              'No upcoming releases found right now. Pull down on Home to refresh.',
              style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
            ),
          ),
        ] else ...[
          const SizedBox(height: 16),
          _buildWeekStrip(comingSoon: comingSoon, safeIdx: safeIdx),
          const SizedBox(height: 18),
          AnimatedBuilder(
            animation: prefs,
            builder: (_, _) => _buildTimelineSpotlight(
              comingSoon: comingSoon,
              safeIdx: safeIdx,
              prefs: prefs,
            ),
          ),
        ],

        if (released.isNotEmpty) ...[
          const AdaptiveBannerSlot(margin: EdgeInsets.only(top: 18)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Now Streaming',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              Text(
                '${released.length} Titles',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CineAuraTheme.brandMorpichTint,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.66,
            ),
            itemCount: released.length,
            itemBuilder: (context, idx) => _buildNowStreamingCard(released[idx]),
          ),
        ],
      ],
    );
  }

  Widget _buildWeekStrip({
    required List<MediaTitle> comingSoon,
    required int safeIdx,
  }) {
    final stripCount = comingSoon.length.clamp(1, 7);
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: stripCount,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final item = comingSoon[idx];
          final dp = _dateParts(item);
          final selected = idx == safeIdx;
          return GestureDetector(
            onTap: () => _selectTimelineIndex(idx, comingSoon.length),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: 56,
              decoration: BoxDecoration(
                color: selected
                    ? CineAuraTheme.brandMorpich
                    : const Color(0xFF12151F),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? CineAuraTheme.brandMorpichTint
                      : Colors.white.withValues(alpha: 0.1),
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: CineAuraTheme.brandMorpich.withValues(
                            alpha: 0.5,
                          ),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    selected ? dp.weekday : dp.month,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: selected
                          ? Colors.white.withValues(alpha: 0.9)
                          : const Color(0xFF9CA3AF),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dp.day,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: selected ? Colors.white : const Color(0xFFE5E7EB),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTimelineSpotlight({
    required List<MediaTitle> comingSoon,
    required int safeIdx,
    required PreferencesService prefs,
  }) {
    final activeTitle = comingSoon[safeIdx];
    final nextIdx = safeIdx + 1 < comingSoon.length ? safeIdx + 1 : null;
    final nextTitle = nextIdx != null ? comingSoon[nextIdx] : null;
    final dp = _dateParts(activeTitle);
    final alerted = prefs.hasReleaseAlert(activeTitle.id);
    final loadingTrailer = _loadingTrailerId == activeTitle.id;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left #00697D Timeline Spine Column
        SizedBox(
          width: 22,
          child: Column(
            children: [
              const SizedBox(height: 4),
              AnimatedBuilder(
                animation: _pulseCtrl,
                builder: (context, _) {
                  final p = Curves.easeOutCubic.transform(_pulseCtrl.value);
                  final ringSize = 16.0 + (p * 14.0);
                  final ringAlpha = _pulseCtrl.isAnimating
                      ? (1.0 - p).clamp(0.0, 1.0)
                      : 0.0;
                  return SizedBox(
                    width: 22,
                    height: 24,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (ringAlpha > 0.01)
                          Container(
                            width: ringSize,
                            height: ringSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: CineAuraTheme.brandMorpichTint.withValues(
                                  alpha: ringAlpha,
                                ),
                                width: 2,
                              ),
                            ),
                          ),
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: CineAuraTheme.brandMorpich,
                            border: Border.all(
                              color: CineAuraTheme.brandMorpichTint,
                              width: 2.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: CineAuraTheme.brandMorpich.withValues(
                                  alpha: 0.85,
                                ),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Container(
                width: 2,
                height: nextTitle != null ? 292 : 230,
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      CineAuraTheme.brandMorpich,
                      Colors.white.withValues(alpha: 0.14),
                    ],
                  ),
                ),
              ),
              if (nextTitle != null)
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E2433),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.4),
                      width: 2,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),

        // Right Spotlight Card + Actions + Next Drop Row
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Release Date Tag Line
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: CineAuraTheme.brandMorpich,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      activeTitle.smartReleaseBadge,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${activeTitle.formattedReleaseDate} • ${activeTitle.category.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Animated Slide + Fade Spotlight Card
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 340),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) {
                  final beginOffset = Offset(
                    _slidingForward ? 0.14 : -0.14,
                    0.0,
                  );
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: beginOffset,
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  );
                },
                child: GestureDetector(
                  key: ValueKey(activeTitle.id),
                  onTap: () => widget.onOpenDetail(activeTitle),
                  child: Container(
                    height: 196,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: CineAuraTheme.smokedCharcoal,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: CineAuraTheme.brandMorpich.withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PosterImage(
                          url: activeTitle.backdropUrl.isNotEmpty
                              ? activeTitle.backdropUrl
                              : activeTitle.posterUrl,
                          alignment: Alignment.topCenter,
                          memCacheWidth: 700,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0x28000000),
                                Colors.transparent,
                                Color(0xF0090A0F),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: CineAuraTheme.obsidian.withValues(
                                alpha: 0.9,
                              ),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: CineAuraTheme.brandMorpich,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  dp.month,
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: CineAuraTheme.brandMorpichTint,
                                  ),
                                ),
                                Text(
                                  dp.day,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                    height: 1.05,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'CIMORA PREMIERE RADAR',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.0,
                                  color: CineAuraTheme.brandMorpichTint,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                activeTitle.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                activeTitle.genres.isNotEmpty
                                    ? '${activeTitle.genres.take(2).join(' • ')} • Official Trailer'
                                    : '${activeTitle.languageLabel} • Official Trailer',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFFD1D5DB),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Watch Trailer + Notify Actions
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _handleTrailerTap(activeTitle),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11.5),
                        decoration: BoxDecoration(
                          color: CineAuraTheme.brandMorpich,
                          borderRadius: BorderRadius.circular(13),
                          boxShadow: [
                            BoxShadow(
                              color: CineAuraTheme.brandMorpich.withValues(
                                alpha: 0.42,
                              ),
                              blurRadius: 16,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: loadingTrailer
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Watch Trailer',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      prefs.toggleReleaseAlert(activeTitle.id);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11.5,
                      ),
                      decoration: BoxDecoration(
                        color: alerted
                            ? CineAuraTheme.brandMorpich.withValues(alpha: 0.3)
                            : const Color(0xFF141824),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: alerted
                              ? CineAuraTheme.brandMorpichTint
                              : Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            alerted
                                ? Icons.notifications_active_rounded
                                : Icons.notifications_none_rounded,
                            size: 16,
                            color: alerted
                                ? CineAuraTheme.brandMorpichTint
                                : Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            alerted ? 'Alert Set' : 'Notify',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Next on Timeline Card
              if (nextTitle != null) ...[
                const SizedBox(height: 12),
                _buildNextTimelineTile(
                  nextTitle: nextTitle,
                  onTap: () => _selectTimelineIndex(nextIdx!, comingSoon.length),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNextTimelineTile({
    required MediaTitle nextTitle,
    required VoidCallback onTap,
  }) {
    final dp = _dateParts(nextTitle);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF12151F),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 54,
              decoration: BoxDecoration(
                color: CineAuraTheme.brandMorpich.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: CineAuraTheme.brandMorpich.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    dp.month,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: CineAuraTheme.brandMorpichTint,
                    ),
                  ),
                  Text(
                    dp.day,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nextTitle.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${nextTitle.category.label} • ${nextTitle.languageLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: CineAuraTheme.brandMorpich,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                dp.badge,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNowStreamingCard(MediaTitle title) {
    return GestureDetector(
      onTap: () => widget.onOpenDetail(title),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: CineAuraTheme.smokedCharcoal,
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PosterImage(
              url: title.posterUrl.isNotEmpty
                  ? title.posterUrl
                  : title.backdropUrl,
              memCacheWidth: 260,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xE8090A0F),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: CineAuraTheme.brandMorpich,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  title.rating > 0
                      ? '${title.rating.toStringAsFixed(1)} ★'
                      : 'LIVE',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 7,
              right: 7,
              bottom: 7,
              child: Text(
                title.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1.15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
