import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/ambient_glow_background.dart';
import '../../widgets/cinema_peek_overlay.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/shimmer_skeleton.dart';

/// Home Discovery screen featuring the finalized Arc Fan Hero Carousel,
/// JioHotstar-style vertical scroll collapse with sticky frosted header,
/// multi-layer depth parallax, and 4-category sliding pill filter.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.catalog,
    required this.isLoading,
    required this.onOpenDetail,
    required this.onPlayTitle,
    required this.onOpenNotifications,
    this.onRefresh,
  });

  final List<MediaTitle> catalog;
  final bool isLoading;
  final ValueChanged<MediaTitle> onOpenDetail;
  final void Function(MediaTitle title, {EpisodeItem? episode}) onPlayTitle;
  final VoidCallback onOpenNotifications;
  final Future<void> Function()? onRefresh;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final PageController _heroPageCtrl;
  final ScrollController _scrollCtrl = ScrollController();

  MediaCategory _selectedCategory = MediaCategory.all;
  ReleaseStatusFilter _releaseFilter = ReleaseStatusFilter.all;
  double _heroPageOffset = 0.0;
  double _verticalScroll = 0.0;

  @override
  void initState() {
    super.initState();
    _heroPageCtrl = PageController(viewportFraction: 0.65)
      ..addListener(() {
        if (mounted) {
          setState(() => _heroPageOffset = _heroPageCtrl.page ?? 0.0);
        }
      });
    _scrollCtrl.addListener(() {
      if (mounted) {
        setState(() => _verticalScroll = _scrollCtrl.offset);
      }
    });
  }

  @override
  void dispose() {
    _heroPageCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  List<MediaTitle> get _filteredTitles {
    return widget.catalog.where((m) {
      if (_selectedCategory != MediaCategory.all &&
          m.category != _selectedCategory) {
        return false;
      }
      if (_releaseFilter == ReleaseStatusFilter.released && !m.isReleasedNow) {
        return false;
      }
      if (_releaseFilter == ReleaseStatusFilter.comingSoon && !m.isComingSoon) {
        return false;
      }
      return true;
    }).toList();
  }

  List<MediaTitle> get _comingSoonSorted {
    final list = widget.catalog.where((m) {
      if (!m.isComingSoon) return false;
      if (_selectedCategory != MediaCategory.all &&
          m.category != _selectedCategory) {
        return false;
      }
      return true;
    }).toList();
    list.sort((a, b) => a.daysUntilRelease.compareTo(b.daysUntilRelease));
    return list;
  }

  Color _currentAmbientColor(List<MediaTitle> heroList) {
    if (heroList.isEmpty) return CineAuraTheme.primaryViolet;
    final idx = _heroPageOffset.round().clamp(0, heroList.length - 1);
    final next = (idx + 1).clamp(0, heroList.length - 1);
    final frac = (_heroPageOffset - _heroPageOffset.floor()).clamp(0.0, 1.0);
    return Color.lerp(
          heroList[idx].ambientColor,
          heroList[next].ambientColor,
          frac,
        ) ??
        heroList[idx].ambientColor;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTitles;
    final heroList = filtered.take(8).toList();
    final ambient = _currentAmbientColor(heroList);
    final headerBlurRatio = (_verticalScroll / 140).clamp(0.0, 1.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        AmbientGlowBackground(ambientColor: ambient),
        RefreshIndicator(
          color: CineAuraTheme.goldHighlight,
          backgroundColor: CineAuraTheme.smokedCharcoal,
          onRefresh: widget.onRefresh ?? () async {},
          child: CustomScrollView(
            controller: _scrollCtrl,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
          slivers: [
            SliverToBoxAdapter(
              child: SizedBox(height: MediaQuery.paddingOf(context).top + 114),
            ),

            // Arc Fan Hero Carousel with JioHotstar Vertical Parallax Collapse
            SliverToBoxAdapter(
              child: Opacity(
                opacity: (1 - _verticalScroll / 320).clamp(0.25, 1.0),
                child: Transform.translate(
                  offset: Offset(0, _verticalScroll * 0.34),
                  child: Transform.scale(
                    scale: (1 - _verticalScroll / 1200).clamp(0.86, 1.0),
                    child: widget.isLoading
                        ? _buildHeroShimmer()
                        : _buildArcFanCarousel(heroList),
                  ),
                ),
              ),
            ),

            // Rising Content Sheet with smooth gradient top blend (no sharp glow cut)
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.only(top: 26, bottom: 118),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      CineAuraTheme.obsidian.withValues(alpha: 0.0),
                      CineAuraTheme.obsidian.withValues(alpha: 0.88),
                      CineAuraTheme.obsidian,
                    ],
                    stops: const [0.0, 0.09, 0.22],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildReleaseFilterToggle(),
                    const SizedBox(height: 18),
                    if (_releaseFilter != ReleaseStatusFilter.comingSoon) ...[
                      _buildContinueWatchingRow(),
                      const SizedBox(height: 22),
                    ],
                    if (_releaseFilter == ReleaseStatusFilter.comingSoon) ...[
                      _buildSectionTitle(
                        'Coming Soon • Release Dates',
                        badge: 'UPCOMING',
                      ),
                      const SizedBox(height: 12),
                      _buildPosterRail(_comingSoonSorted, showRank: false),
                    ] else if (_selectedCategory == MediaCategory.all) ...[
                      _buildCategoryRail(
                        title: 'Gujarati Cinema',
                        category: MediaCategory.gujarati,
                        badge: 'GUJARATI',
                      ),
                      _buildCategoryRail(
                        title: 'Bollywood Hits',
                        category: MediaCategory.bollywood,
                        badge: 'HINDI',
                      ),
                      _buildCategoryRail(
                        title: 'South Movies • Hindi Dubbed',
                        category: MediaCategory.south,
                        badge: 'SOUTH HINDI',
                      ),
                      _buildCategoryRail(
                        title: 'Hollywood • Hindi Dubbed & English',
                        category: MediaCategory.hollywood,
                        badge: 'DUAL AUDIO',
                      ),
                      _buildCategoryRail(
                        title: 'Binge Web Series',
                        category: MediaCategory.webSeries,
                        badge: 'SERIES',
                      ),
                      if (_releaseFilter == ReleaseStatusFilter.all &&
                          _comingSoonSorted.isNotEmpty) ...[
                        _buildSectionTitle(
                          'Coming Soon • Mark Your Calendar',
                          badge: 'DATES',
                        ),
                        const SizedBox(height: 12),
                        _buildPosterRail(_comingSoonSorted, showRank: false),
                        const SizedBox(height: 22),
                      ],
                    ] else ...[
                      _buildSectionTitle(
                        '${_selectedCategory.label} • Released',
                        badge: 'NOW STREAMING',
                      ),
                      const SizedBox(height: 12),
                      _buildPosterRail(
                        filtered.where((m) => m.isReleasedNow).toList(),
                        showRank: false,
                      ),
                      if (_releaseFilter == ReleaseStatusFilter.all &&
                          _comingSoonSorted.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        _buildSectionTitle(
                          '${_selectedCategory.label} • Coming Soon',
                          badge: 'UPCOMING',
                        ),
                        const SizedBox(height: 12),
                        _buildPosterRail(_comingSoonSorted, showRank: false),
                      ],
                    ],
                    const SizedBox(height: 14),
                    _buildSectionTitle(
                      _releaseFilter == ReleaseStatusFilter.comingSoon
                          ? 'Releasing Next'
                          : 'Top Picks • Gujarat & India',
                    ),
                    const SizedBox(height: 12),
                    _buildPosterRail(
                      _releaseFilter == ReleaseStatusFilter.comingSoon
                          ? _comingSoonSorted
                          : filtered.where((m) => m.isReleasedNow).toList(),
                      showRank: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),

        // Sticky Frosted Glass Header + Category Pills (JioHotstar Scroll Morph)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: headerBlurRatio * 16,
                sigmaY: headerBlurRatio * 16,
              ),
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  18,
                  MediaQuery.paddingOf(context).top + 8,
                  18,
                  12,
                ),
                decoration: BoxDecoration(
                  color: CineAuraTheme.obsidian.withValues(
                    alpha: headerBlurRatio * 0.78,
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.white.withValues(
                        alpha: headerBlurRatio * 0.1,
                      ),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: CineAuraTheme.primaryCtaGradient,
                          ),
                          child: const Icon(
                            Icons.camera_rounded,
                            color: Colors.black,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'CineAura',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: onOpenBell,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: const Icon(
                              Icons.notifications_none_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildCategoryPills(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void onOpenBell() {
    HapticFeedback.selectionClick();
    widget.onOpenNotifications();
  }

  Widget _buildCategoryPills() {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: MediaCategory.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = MediaCategory.values[index];
          final active = cat == _selectedCategory;
          return GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedCategory = cat;
                if (_heroPageCtrl.hasClients) {
                  _heroPageCtrl.animateToPage(
                    0,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutCubic,
                  );
                }
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
              decoration: BoxDecoration(
                gradient: active ? CineAuraTheme.primaryCtaGradient : null,
                color: active ? null : Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: active
                      ? Colors.transparent
                      : Colors.white.withValues(alpha: 0.15),
                ),
              ),
              child: Text(
                cat.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                  color: active ? Colors.black : Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeroShimmer() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 42),
      child: ShimmerSkeleton(width: double.infinity, height: 340, borderRadius: 24),
    );
  }

  Widget _buildArcFanCarousel(List<MediaTitle> heroList) {
    if (heroList.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(child: Text('No titles in this category yet.')),
      );
    }

    final heroHeight = (MediaQuery.sizeOf(context).height * 0.41).clamp(
      300.0,
      380.0,
    );

    return Column(
      children: [
        SizedBox(
          height: heroHeight,
          child: PageView.builder(
            controller: _heroPageCtrl,
            itemCount: heroList.length,
            itemBuilder: (context, index) {
              final title = heroList[index];
              final delta = index - _heroPageOffset;
              final absDelta = delta.abs().clamp(0.0, 2.0);
              final scale = (1.0 - absDelta * 0.10).clamp(0.85, 1.0);
              final arcDropY = absDelta * absDelta * 16.0;
              final rotZ = delta * 0.10;
              final fgShift = delta * 22.0;

              return Transform.translate(
                offset: Offset(0, arcDropY),
                child: Transform.rotate(
                  angle: rotZ,
                  child: Transform.scale(
                    scale: scale,
                    child: GestureDetector(
                      onTap: () => widget.onOpenDetail(title),
                      onLongPress: () => _openPeek(title),
                      child: Hero(
                        tag: 'poster_${title.id}',
                        child: Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: title.ambientColor.withValues(
                                  alpha: absDelta < 0.4 ? 0.26 : 0.08,
                                ),
                                blurRadius: 34,
                                spreadRadius: -3,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Transform.translate(
                                offset: Offset(-delta * 16, 0),
                                child: Transform.scale(
                                  scale: 1.08,
                                  child: PosterImage(
                                    url: title.posterUrl,
                                    memCacheWidth: 700,
                                  ),
                                ),
                              ),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0x44000000),
                                      Colors.transparent,
                                      Color(0xEE090A0F),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 14,
                                left: 14,
                                child: Transform.translate(
                                  offset: Offset(fgShift * 0.5, 0),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: title.isFullVideoPending
                                          ? CineAuraTheme.accentAmber
                                              .withValues(alpha: 0.88)
                                          : (title.isJustReleased
                                              ? CineAuraTheme.primaryViolet
                                                  .withValues(alpha: 0.85)
                                              : Colors.black
                                                  .withValues(alpha: 0.55)),
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.24,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      title.isComingSoon
                                          ? 'COMING • ${title.smartReleaseBadge}'
                                          : (title.isFullVideoPending
                                              ? '4K SOON • TRAILER'
                                              : '4K LIVE • ${title.smartReleaseBadge}'),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: title.isFullVideoPending
                                            ? Colors.black
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 16,
                                right: 16,
                                bottom: 16,
                                child: Transform.translate(
                                  offset: Offset(fgShift, 0),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          {title.languageLabel, ...title.genres}
                                              .take(3)
                                              .join(' • '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: CineAuraTheme.goldHighlight,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          title.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 21,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            GestureDetector(
                                              onTap: () => title.isFullVideoPending
                                                  ? widget.onOpenDetail(title)
                                                  : widget.onPlayTitle(title),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 16,
                                                  vertical: 8,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      title.isFullVideoPending
                                                          ? Icons
                                                              .confirmation_num_rounded
                                                          : Icons
                                                              .play_arrow_rounded,
                                                      color: Colors.black,
                                                      size: 18,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      title.isFullVideoPending
                                                          ? 'VIP Coming Soon'
                                                          : 'Watch Now',
                                                      style: const TextStyle(
                                                        color: Colors.black,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 12.5,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: 0.14,
                                                ),
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.2),
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.info_outline_rounded,
                                                color: Colors.white,
                                                size: 16,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(heroList.length, (i) {
            final active = i == _heroPageOffset.round();
            return AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 22 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: active ? Colors.white : Colors.white.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(99),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildReleaseFilterToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: ReleaseStatusFilter.values.map((filter) {
          final active = _releaseFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _releaseFilter = filter);
                if (_heroPageCtrl.hasClients) {
                  _heroPageCtrl.jumpToPage(0);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? (filter == ReleaseStatusFilter.comingSoon
                          ? CineAuraTheme.accentAmber.withValues(alpha: 0.24)
                          : CineAuraTheme.primaryViolet.withValues(alpha: 0.28))
                      : Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: active
                        ? (filter == ReleaseStatusFilter.comingSoon
                            ? CineAuraTheme.accentAmber
                            : CineAuraTheme.primaryViolet)
                        : Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Text(
                  filter.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                    color: active ? Colors.white : Colors.white70,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildContinueWatchingRow() {
    final readyItems =
        widget.catalog.where((m) => m.isFullVideoReady).take(4).toList();
    final items = readyItems.isNotEmpty
        ? readyItems
        : widget.catalog.where((m) => m.isReleasedNow).take(4).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Continue Watching', subtitle: 'Hold card for Peek'),
        const SizedBox(height: 12),
        SizedBox(
          height: 146,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final title = items[index];
              final savedFrac = PreferencesService.instance.progressFor(
                title.id,
              );
              return GestureDetector(
                onTap: () => title.isFullVideoPending
                    ? widget.onOpenDetail(title)
                    : widget.onPlayTitle(title),
                onLongPress: () => _openPeek(title),
                child: SizedBox(
                  width: 176,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              PosterImage(
                                url: title.posterUrl.isNotEmpty
                                    ? title.posterUrl
                                    : title.backdropUrl,
                                alignment: Alignment.topCenter,
                                memCacheWidth: 420,
                              ),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Color(0xBB000000),
                                    ],
                                  ),
                                ),
                              ),
                              Center(
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              if (savedFrac > 0)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: LinearProgressIndicator(
                                    value: savedFrac.clamp(0.02, 1.0),
                                    minHeight: 3.5,
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.2),
                                    valueColor: const AlwaysStoppedAnimation(
                                      CineAuraTheme.accentAmber,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        title.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPosterRail(List<MediaTitle> items, {required bool showRank}) {
    return SizedBox(
      height: 196,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final title = items[index];
          return GestureDetector(
            onTap: () => widget.onOpenDetail(title),
            onLongPress: () => _openPeek(title),
            child: SizedBox(
              width: 126,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PosterImage(
                            url: title.posterUrl,
                            memCacheWidth: 360,
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Color(0xAA090A0F),
                                ],
                              ),
                            ),
                          ),
                          if (showRank)
                            Positioned(
                              left: 8,
                              bottom: 4,
                              child: Text(
                                '${index + 1}',
                                style: TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white.withValues(alpha: 0.72),
                                  height: 0.9,
                                ),
                              ),
                            ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: title.isFullVideoPending
                                    ? CineAuraTheme.accentAmber
                                        .withValues(alpha: 0.92)
                                    : Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                title.smartReleaseBadge,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: title.isFullVideoPending
                                      ? Colors.black
                                      : CineAuraTheme.goldHighlight,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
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

  Widget _buildCategoryRail({
    required String title,
    required MediaCategory category,
    required String badge,
  }) {
    final items = widget.catalog
        .where((m) => m.category == category && m.isReleasedNow)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(title, badge: badge),
        const SizedBox(height: 12),
        _buildPosterRail(items, showRank: false),
        const SizedBox(height: 22),
      ],
    );
  }

  Widget _buildSectionTitle(String title, {String? badge, String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: CineAuraTheme.primaryViolet.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: CineAuraTheme.primaryViolet.withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                badge,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFD8B4FE),
                ),
              ),
            ),
          ],
          if (subtitle != null) ...[
            const SizedBox(width: 8),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
            ),
          ],
        ],
      ),
    );
  }

  void _openPeek(MediaTitle title) {
    final prefs = PreferencesService.instance;
    showCinemaPeekOverlay(
      context: context,
      title: title,
      isInWatchlist: prefs.isInWatchlist(title.id),
      onWatch: () => widget.onPlayTitle(title),
      onToggleWatchlist: () => prefs.toggleWatchlist(title.id),
    );
  }
}
