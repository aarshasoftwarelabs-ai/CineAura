import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/app_config.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';
import '../player/youtube_trailer_player_screen.dart';

/// Explore & Release Calendar tab featuring a chronological Coming Soon timeline
/// grouped by release month ("This Week", "FEB 2027", ...), live trailer previews,
/// "Notify Me" release alerts, and released titles below.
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

class _ExploreScreenState extends State<ExploreScreen> {
  String? _loadingTrailerId;

  Future<void> _handleTrailerTap(MediaTitle title) async {
    if (_loadingTrailerId != null) return;
    HapticFeedback.selectionClick();
    setState(() => _loadingTrailerId = title.id);
    final key = await CatalogService.instance.fetchTmdbTrailerKey(title);
    if (!mounted) return;
    setState(() => _loadingTrailerId = null);

    final fallbackQuery =
        '${title.title} ${title.releaseYear} ${title.category.label} official trailer';

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YoutubeTrailerPlayerScreen(
          title: title,
          videoId: key,
          fallbackSearchQuery: fallbackQuery,
          isFullMovie: false,
          audioLabel: title.effectiveAudioTracks.first.label,
          onWatchFullMovie: () => widget.onPlayTitle(title),
        ),
      ),
    );
  }

  Map<String, List<MediaTitle>> _groupByMonthBucket(List<MediaTitle> items) {
    final map = <String, List<MediaTitle>>{};
    for (final item in items) {
      final key = item.releaseMonthBucket;
      map.putIfAbsent(key, () => []).add(item);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final comingSoon = widget.catalog.where((m) => m.isComingSoon).toList()
      ..sort((a, b) => a.daysUntilRelease.compareTo(b.daysUntilRelease));
    final released = widget.catalog.where((m) => m.isReleasedNow).toList();
    final groupedUpcoming = _groupByMonthBucket(comingSoon);
    final prefs = PreferencesService.instance;

    return AnimatedBuilder(
      animation: prefs,
      builder: (context, _) {
        return ListView(
          padding: EdgeInsets.fromLTRB(
            18,
            MediaQuery.paddingOf(context).top + 16,
            18,
            120,
          ),
          children: [
            const Text(
              'Explore & Release Calendar',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Auto-sorted upcoming releases with exact dates, trailers & alerts.',
              style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _statusChip('Internet Archive MP4', active: true),
                _statusChip('TVMaze Series API', active: true),
                _statusChip(
                  CatalogService.instance.tmdbLoadedCount > 0
                      ? 'TMDB (${CatalogService.instance.tmdbLoadedCount} Live)'
                      : (AppConfig.hasTmdb
                          ? 'TMDB (Check DNS/Network)'
                          : 'TMDB Sync'),
                  active: CatalogService.instance.tmdbLoadedCount > 0,
                ),
                _statusChip('Supabase Live', active: AppConfig.hasSupabase),
                _statusChip(
                  CatalogService.instance.gcoreLoadedCount > 0
                      ? 'Gcore VOD (${CatalogService.instance.gcoreLoadedCount})'
                      : 'Gcore VOD',
                  active: AppConfig.hasGcore,
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Flexible(
                  child: Text(
                    'Coming Soon • Mark Your Calendar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: CineAuraTheme.accentAmber.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: CineAuraTheme.accentAmber.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    '${comingSoon.length} Upcoming',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: CineAuraTheme.goldHighlight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (comingSoon.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: CineAuraTheme.smokedCharcoal,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: const Text(
                  'No upcoming releases found right now. Pull down on Home to refresh TMDB & Supabase feeds.',
                  style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
                ),
              )
            else
              ...groupedUpcoming.entries.expand((entry) {
                final bucket = entry.key;
                final items = entry.value;
                return [
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          bucket.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...items.map((title) {
                    final alerted = prefs.hasReleaseAlert(title.id);
                    final isLoadingThis = _loadingTrailerId == title.id;
                    return _buildTimelineItem(
                      title: title,
                      alerted: alerted,
                      loadingTrailer: isLoadingThis,
                      onToggleAlert: () {
                        HapticFeedback.selectionClick();
                        prefs.toggleReleaseAlert(title.id);
                      },
                    );
                  }),
                ];
              }),
            const SizedBox(height: 16),
            Row(
              children: [
                const Flexible(
                  child: Text(
                    'Now Released • Ready to Stream',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${released.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CineAuraTheme.successGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...released.map(
              (m) => ListTile(
                onTap: () => widget.onOpenDetail(m),
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: PosterImage(
                    url: m.posterUrl,
                    width: 54,
                    height: 76,
                    memCacheWidth: 200,
                  ),
                ),
                title: Text(
                  m.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  '${m.category.label} • ${m.formattedReleaseDate} • ${m.rating > 0 ? '${m.rating.toStringAsFixed(1)} ★' : 'NEW'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white54,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTimelineItem({
    required MediaTitle title,
    required bool alerted,
    required bool loadingTrailer,
    required VoidCallback onToggleAlert,
  }) {
    final rel = title.releaseDate;
    final monthStr = rel != null
        ? const [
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
          ][rel.month - 1]
        : 'TBA';
    final dayStr = rel != null ? '${rel.day}'.padLeft(2, '0') : '--';
    final yearStr = rel != null ? '${rel.year}' : '${title.releaseYear}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left Date Column
          SizedBox(
            width: 52,
            child: Column(
              children: [
                Text(
                  monthStr,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
                Text(
                  dayStr,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.05,
                  ),
                ),
                Text(
                  yearStr,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: CineAuraTheme.accentAmber.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    title.daysUntilRelease <= 1
                        ? title.smartReleaseBadge
                        : '${title.daysUntilRelease}d',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: CineAuraTheme.goldHighlight,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Right Timeline Card
          Expanded(
            child: GestureDetector(
              onTap: () => widget.onOpenDetail(title),
              child: Container(
                decoration: BoxDecoration(
                  color: CineAuraTheme.smokedCharcoal,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: title.ambientColor.withValues(alpha: 0.35),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 142,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PosterImage(
                            url: title.posterUrl.isNotEmpty
                                ? title.posterUrl
                                : title.backdropUrl,
                            alignment: Alignment.topCenter,
                            memCacheWidth: 700,
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Color(0xDD12141D),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: CineAuraTheme.accentAmber.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                              ),
                              child: Text(
                                'COMING • ${title.smartReleaseBadge}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: CineAuraTheme.goldHighlight,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                title.category.label,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${title.languageLabel} • Releases ${title.formattedReleaseDate}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: CineAuraTheme.goldHighlight,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            title.overview,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFB8BECB),
                            ),
                          ),
                          const SizedBox(height: 11),
                          Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => _handleTrailerTap(title),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient:
                                          CineAuraTheme.primaryCtaGradient,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    alignment: Alignment.center,
                                    child: loadingTrailer
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.black,
                                            ),
                                          )
                                        : const Text(
                                            '▶ Watch Trailer',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w900,
                                              color: Colors.black,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: onToggleAlert,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: alerted
                                        ? CineAuraTheme.accentAmber.withValues(
                                            alpha: 0.22,
                                          )
                                        : Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: alerted
                                          ? CineAuraTheme.accentAmber
                                          : Colors.white.withValues(
                                              alpha: 0.16,
                                            ),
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
                                            ? CineAuraTheme.goldHighlight
                                            : Colors.white,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        alerted ? 'Alert Set' : 'Notify Me',
                                        style: const TextStyle(
                                          fontSize: 11.5,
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
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String label, {required bool active}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: active
            ? CineAuraTheme.successGreen.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: active
              ? CineAuraTheme.successGreen.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.check_circle_rounded : Icons.settings_outlined,
            size: 13,
            color: active ? CineAuraTheme.successGreen : Colors.white54,
          ),
          const SizedBox(width: 5),
          Text(
            active ? '$label: Live' : '$label: Ready (Add Key)',
            style: const TextStyle(fontSize: 11, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
