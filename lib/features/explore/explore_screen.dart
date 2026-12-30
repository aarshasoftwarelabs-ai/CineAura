import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';
import '../player/youtube_trailer_player_screen.dart';

/// Explore & Release Calendar tab featuring a 3D Desk Flip-Calendar stack
/// bound with metallic gold/violet top rings, sorted nearest-release-date-first,
/// live trailer previews, Notify Me alerts, and released titles below.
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
  int _outgoingIndex = 0;
  bool _flippingForward = true;
  late final AnimationController _flipCtrl;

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

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    );
  }

  @override
  void dispose() {
    _flipCtrl.dispose();
    super.dispose();
  }

  void _flipTo(int nextIndex, int total) {
    if (total <= 1 || _flipCtrl.isAnimating) return;
    final clamped = nextIndex.clamp(0, total - 1);
    if (clamped == _activeIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _outgoingIndex = _activeIndex;
      _flippingForward = clamped > _activeIndex;
      _activeIndex = clamped;
    });
    _flipCtrl.forward(from: 0);
  }

  Future<void> _handleTrailerTap(MediaTitle title) async {
    if (_loadingTrailerId != null) return;
    HapticFeedback.selectionClick();
    setState(() => _loadingTrailerId = title.id);
    final key = await CatalogService.instance.fetchTmdbTrailerKey(title);
    if (!mounted) return;
    setState(() => _loadingTrailerId = null);

    final fallbackQuery = title.officialTrailerSearchQuery;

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

  ({String month, String day, String year, String badge}) _dateParts(
    MediaTitle title,
  ) {
    final rel = title.releaseDate;
    final month = rel != null ? _months[rel.month - 1] : 'TBA';
    final day = rel != null ? '${rel.day}'.padLeft(2, '0') : '--';
    final year = rel != null ? '${rel.year}' : '${title.releaseYear}';
    final badge = title.daysUntilRelease <= 1
        ? title.smartReleaseBadge
        : '${title.daysUntilRelease}d';
    return (month: month, day: day, year: year, badge: badge);
  }

  @override
  Widget build(BuildContext context) {
    final comingSoon = widget.catalog.where((m) => m.isComingSoon).toList()
      ..sort((a, b) => a.daysUntilRelease.compareTo(b.daysUntilRelease));
    final released = widget.catalog.where((m) => m.isReleasedNow).toList();
    final prefs = PreferencesService.instance;
    final safeIdx =
        comingSoon.isEmpty ? 0 : _activeIndex.clamp(0, comingSoon.length - 1);

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        18,
        MediaQuery.paddingOf(context).top + 16,
        18,
        120,
      ),
      itemCount: released.length + 1,
      itemBuilder: (context, itemIndex) {
        if (itemIndex == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CineAuraTheme.accentAmber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: CineAuraTheme.accentAmber.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Text(
                      '${comingSoon.length} Upcoming',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: CineAuraTheme.goldHighlight,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              const Text(
                'Nearest release moves to the front • Flip pages like a calendar.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
              ),
              const SizedBox(height: 18),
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
                    'No upcoming releases found right now. Pull down on Home to refresh.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
                  ),
                )
              else ...[
                AnimatedBuilder(
                  animation: prefs,
                  builder: (_, _) => _buildDeskFlipCalendarStack(
                    comingSoon: comingSoon,
                    safeIdx: safeIdx,
                    prefs: prefs,
                  ),
                ),
                const SizedBox(height: 14),
                _buildFlipControlsBar(
                  safeIdx: safeIdx,
                  total: comingSoon.length,
                ),
              ],
              const SizedBox(height: 24),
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
            ],
          );
        }

        final m = released[itemIndex - 1];
        return RepaintBoundary(
          child: ListTile(
            onTap: () => widget.onOpenDetail(m),
            contentPadding: const EdgeInsets.symmetric(vertical: 4),
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: PosterImage(
                url: m.posterUrl.isNotEmpty ? m.posterUrl : m.backdropUrl,
                alignment: Alignment.topCenter,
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
        );
      },
    );
  }

  Widget _buildDeskFlipCalendarStack({
    required List<MediaTitle> comingSoon,
    required int safeIdx,
    required PreferencesService prefs,
  }) {
    final activeTitle = comingSoon[safeIdx];
    final next1 =
        safeIdx + 1 < comingSoon.length ? comingSoon[safeIdx + 1] : null;
    final next2 =
        safeIdx + 2 < comingSoon.length ? comingSoon[safeIdx + 2] : null;

    final outgoingSheet = _outgoingIndex < comingSoon.length
        ? RepaintBoundary(
            child: _buildFrontCalendarSheet(
              title: comingSoon[_outgoingIndex],
              prefs: prefs,
            ),
          )
        : null;

    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -250 && safeIdx + 1 < comingSoon.length) {
          _flipTo(safeIdx + 1, comingSoon.length);
        } else if (v > 250 && safeIdx > 0) {
          _flipTo(safeIdx - 1, comingSoon.length);
        }
      },
      child: Column(
        children: [
          // Top Metallic Gold & Violet Desk-Calendar Binder Rings
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(10, (i) {
                final color = i < 5
                    ? CineAuraTheme.goldHighlight
                    : CineAuraTheme.primaryViolet;
                return Container(
                  width: 9,
                  height: 22,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        color.withValues(alpha: 0.95),
                        color.withValues(alpha: 0.35),
                        color.withValues(alpha: 0.85),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.35),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),

          // Active 3D Calendar Sheet + Flipping Page Animation
          Transform.translate(
            offset: const Offset(0, -8),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Underlying current front page
                _buildFrontCalendarSheet(
                  title: activeTitle,
                  prefs: prefs,
                ),

                // Outgoing page flipping upward around the top binder rings!
                if (outgoingSheet != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _flipCtrl,
                        child: outgoingSheet,
                        builder: (_, sheetChild) {
                          if (!_flipCtrl.isAnimating) {
                            return const SizedBox.shrink();
                          }
                          final animT =
                              Curves.easeInOutCubic.transform(_flipCtrl.value);
                          return Opacity(
                            opacity: (1.0 - animT).clamp(0.0, 1.0),
                            child: Transform(
                              alignment: Alignment.topCenter,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0014)
                                ..rotateX(
                                  (_flippingForward ? -1 : 1) *
                                      animT *
                                      (math.pi * 0.55),
                                ),
                              child: sheetChild,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Stacked Upcoming Calendar Sheets Peeking Underneath
          if (next1 != null)
            _buildPeekSheet(
              title: next1,
              horizontalInset: 10,
              topOverlap: -8,
              onTap: () => _flipTo(safeIdx + 1, comingSoon.length),
            ),
          if (next2 != null)
            _buildPeekSheet(
              title: next2,
              horizontalInset: 20,
              topOverlap: 0,
              onTap: () => _flipTo(safeIdx + 2, comingSoon.length),
            ),
        ],
      ),
    );
  }

  Widget _buildPeekSheet({
    required MediaTitle title,
    required double horizontalInset,
    required double topOverlap,
    required VoidCallback onTap,
  }) {
    final dp = _dateParts(title);
    return Transform.translate(
      offset: Offset(0, topOverlap),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: EdgeInsets.symmetric(horizontal: horizontalInset),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFF161824),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(14),
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
            ),
          ),
          child: Row(
            children: [
              Text(
                '${dp.month} ${dp.day}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFD1D5DB),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: CineAuraTheme.accentAmber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  dp.badge,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: CineAuraTheme.goldHighlight,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_up_rounded,
                size: 16,
                color: Color(0xFF9CA3AF),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrontCalendarSheet({
    required MediaTitle title,
    required PreferencesService prefs,
  }) {
    final alerted = prefs.hasReleaseAlert(title.id);
    final loadingTrailer = _loadingTrailerId == title.id;
    final dp = _dateParts(title);

    return GestureDetector(
      onTap: () => widget.onOpenDetail(title),
      child: Container(
        decoration: BoxDecoration(
          color: CineAuraTheme.smokedCharcoal,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: title.ambientColor.withValues(alpha: 0.45),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Poster Header + Inset Date Block
            SizedBox(
              height: 175,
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
                          Color(0x33000000),
                          Colors.transparent,
                          Color(0xEE12141D),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: CineAuraTheme.obsidian.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: CineAuraTheme.goldHighlight
                              .withValues(alpha: 0.5),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${dp.month} ${dp.day}',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${dp.year} • ${dp.badge}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: CineAuraTheme.goldHighlight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 14,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Text(
                        title.category.label,
                        style: const TextStyle(
                          fontSize: 10.5,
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
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: CineAuraTheme.primaryViolet
                              .withValues(alpha: 0.24),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: CineAuraTheme.goldHighlight
                                .withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          'COMING • ${title.smartReleaseBadge}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${title.languageLabel} • Releases ${title.formattedReleaseDate}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CineAuraTheme.goldHighlight,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title.overview,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFFB8BECB),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _handleTrailerTap(title),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              gradient: CineAuraTheme.primaryCtaGradient,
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
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.black,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          prefs.toggleReleaseAlert(title.id);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: alerted
                                ? CineAuraTheme.accentAmber
                                    .withValues(alpha: 0.22)
                                : Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: alerted
                                  ? CineAuraTheme.accentAmber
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
                                    ? CineAuraTheme.goldHighlight
                                    : Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                alerted ? 'Alert Set' : 'Notify Me',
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFlipControlsBar({
    required int safeIdx,
    required int total,
  }) {
    final canPrev = safeIdx > 0;
    final canNext = safeIdx + 1 < total;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          onTap: canPrev ? () => _flipTo(safeIdx - 1, total) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: canPrev ? 0.09 : 0.03),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: Colors.white.withValues(alpha: canPrev ? 0.2 : 0.06),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: canPrev ? Colors.white : Colors.white30,
                ),
                const SizedBox(width: 4),
                Text(
                  'Prev Page',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: canPrev ? Colors.white : Colors.white30,
                  ),
                ),
              ],
            ),
          ),
        ),
        Text(
          'Page ${safeIdx + 1} / $total',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: CineAuraTheme.goldHighlight,
          ),
        ),
        GestureDetector(
          onTap: canNext ? () => _flipTo(safeIdx + 1, total) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: canNext
                  ? CineAuraTheme.primaryViolet.withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: canNext
                    ? CineAuraTheme.goldHighlight.withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.06),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Flip Next',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: canNext ? CineAuraTheme.goldHighlight : Colors.white30,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 16,
                  color: canNext ? CineAuraTheme.goldHighlight : Colors.white30,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
