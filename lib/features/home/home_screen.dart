import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/cinema_partner.dart';
import '../../models/media_title.dart';
import '../../widgets/ambient_glow_background.dart';
import '../../widgets/card_deal_poster_rail.dart';
import '../../widgets/cinema_peek_overlay.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/shimmer_skeleton.dart';
import '../../widgets/star_film_reel_section.dart';
import '../../widgets/walk_of_fame_partners_section.dart';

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
    this.onOpenProfile,
    this.onRefresh,
  });

  final List<MediaTitle> catalog;
  final bool isLoading;
  final ValueChanged<MediaTitle> onOpenDetail;
  final void Function(MediaTitle title, {EpisodeItem? episode}) onPlayTitle;
  final VoidCallback onOpenNotifications;
  final VoidCallback? onOpenProfile;
  final Future<void> Function()? onRefresh;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final PageController _heroPageCtrl;
  final ScrollController _scrollCtrl = ScrollController();
  final ValueNotifier<int> _activeHeroIdxN = ValueNotifier<int>(0);
  final ValueNotifier<double> _verticalScrollN = ValueNotifier<double>(0.0);
  int _savedHeroPage = 0;

  MediaCategory _selectedCategory = MediaCategory.all;
  List<CinemaPartner> _partners = CinemaPartner.defaultShowcase;
  ReleaseStatusFilter _releaseFilter = ReleaseStatusFilter.all;

  @override
  void initState() {
    super.initState();
    _heroPageCtrl = PageController(viewportFraction: 0.65)
      ..addListener(() {
        if (!_heroPageCtrl.hasClients || _heroPageCtrl.positions.length != 1) {
          return;
        }
        final p = _heroPageCtrl.page;
        if (p == null) return;
        final rounded = p.round();
        _savedHeroPage = rounded;
        if (_activeHeroIdxN.value != rounded) {
          _activeHeroIdxN.value = rounded;
        }
      });
    _scrollCtrl.addListener(() {
      // Only notify while scrolling within the collapsible/sticky top zone (0..380px).
      final next = _scrollCtrl.offset.clamp(0.0, 380.0);
      if ((_verticalScrollN.value - next).abs() > 0.5) {
        _verticalScrollN.value = next;
      }
    });
    final cached = CatalogService.instance.cachedPartners;
    if (cached != null && cached.isNotEmpty) {
      _partners = cached;
    }
    _loadPartners();
  }

  Future<void> _loadPartners() async {
    final loaded = await CatalogService.instance.fetchCinemaPartners();
    if (!mounted) return;
    setState(() => _partners = loaded);
  }

  @override
  void dispose() {
    _heroPageCtrl.dispose();
    _scrollCtrl.dispose();
    _activeHeroIdxN.dispose();
    _verticalScrollN.dispose();
    super.dispose();
  }

  double _currentHeroPage() {
    if (_heroPageCtrl.hasClients &&
        _heroPageCtrl.positions.length == 1 &&
        _heroPageCtrl.position.hasContentDimensions) {
      return _heroPageCtrl.page ?? _savedHeroPage.toDouble();
    }
    return _savedHeroPage.toDouble();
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

  Color _ambientForIndex(List<MediaTitle> heroList, int rawIdx) {
    if (heroList.isEmpty) return CineAuraTheme.primaryViolet;
    final idx = rawIdx.clamp(0, heroList.length - 1);
    return heroList[idx].ambientColor;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredTitles;
    final heroList = filtered.take(8).toList();
    final heroWidget = widget.isLoading
        ? _buildHeroShimmer()
        : _buildArcFanCarousel(heroList);

    return Stack(
      fit: StackFit.expand,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: _activeHeroIdxN,
          builder: (_, activeIdx, _) => AmbientGlowBackground(
            ambientColor: _ambientForIndex(heroList, activeIdx),
          ),
        ),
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

              // Arc Fan Hero Carousel clipped strictly inside its sliver bounds so it never bleeds into pills below
              SliverToBoxAdapter(
                child: ClipRect(
                  child: ValueListenableBuilder<double>(
                    valueListenable: _verticalScrollN,
                    child: heroWidget,
                    builder: (_, scrollY, child) {
                      if (scrollY <= 1.0) return child!;
                      final collapse = (1.0 - scrollY / 1500).clamp(0.88, 1.0);
                      return Transform.translate(
                        offset: Offset(0, scrollY * 0.14),
                        child: Transform.scale(
                          scale: collapse,
                          child: child,
                        ),
                      );
                    },
                  ),
                ),
              ),

            // Opaque Rising Content Sheet cleanly below Hero Carousel (prevents overlap)
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.only(top: 18, bottom: 118),
                decoration: BoxDecoration(
                  color: CineAuraTheme.obsidian,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildReleaseFilterToggle(),
                    const SizedBox(height: 18),
                    StarFilmReelSection(
                      selectedCategory: _selectedCategory,
                      catalog: widget.catalog,
                      onOpenDetail: widget.onOpenDetail,
                    ),
                    const SizedBox(height: 22),
                    if (_releaseFilter == ReleaseStatusFilter.comingSoon) ...[
                      _buildDealRail(
                        title: 'Coming Soon • Release Dates',
                        badge: 'UPCOMING',
                        items: _comingSoonSorted,
                        showRank: false,
                      ),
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
                        _buildDealRail(
                          title: 'Coming Soon • Mark Your Calendar',
                          badge: 'DATES',
                          items: _comingSoonSorted,
                          showRank: false,
                        ),
                        const SizedBox(height: 22),
                      ],
                    ] else ...[
                      _buildDealRail(
                        title: '${_selectedCategory.label} • Released',
                        badge: 'NOW STREAMING',
                        items: filtered.where((m) => m.isReleasedNow).toList(),
                        showRank: false,
                      ),
                      if (_releaseFilter == ReleaseStatusFilter.all &&
                          _comingSoonSorted.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        _buildDealRail(
                          title: '${_selectedCategory.label} • Coming Soon',
                          badge: 'UPCOMING',
                          items: _comingSoonSorted,
                          showRank: false,
                        ),
                      ],
                    ],
                    const SizedBox(height: 14),
                    _buildDealRail(
                      title: _releaseFilter == ReleaseStatusFilter.comingSoon
                          ? 'Releasing Next'
                          : 'Top Picks • Gujarat & India',
                      items: _releaseFilter == ReleaseStatusFilter.comingSoon
                          ? _comingSoonSorted
                          : filtered.where((m) => m.isReleasedNow).toList(),
                      showRank: true,
                    ),
                    const SizedBox(height: 20),
                    WalkOfFamePartnersSection(partners: _partners),
                  ],
                ),
              ),
            ),
          ],
        ),
        ),

        // Sticky Obsidian Glass Header + Category Pills (zero blur-thrash)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: RepaintBoundary(
            child: ValueListenableBuilder<double>(
              valueListenable: _verticalScrollN,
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
                      AnimatedBuilder(
                        animation: PreferencesService.instance,
                        builder: (context, _) {
                          final p = PreferencesService.instance;
                          if (!p.hasCompletedLogin) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: GestureDetector(
                              onTap: widget.onOpenProfile,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: CineAuraTheme.goldHighlight
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ClipOval(
                                      child: Image.asset(
                                        p.avatarAssetPath,
                                        width: 24,
                                        height: 24,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    if (p.firstName.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Text(
                                        p.firstName,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: CineAuraTheme.goldHighlight,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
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
              builder: (context, scrollY, headerChild) {
                final headerRatio = (scrollY / 120).clamp(0.0, 1.0);
                return Container(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    MediaQuery.paddingOf(context).top + 8,
                    18,
                    12,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        CineAuraTheme.obsidian.withValues(
                          alpha: (0.94 * headerRatio).clamp(0.0, 0.94),
                        ),
                        CineAuraTheme.obsidian.withValues(
                          alpha: (0.82 * headerRatio).clamp(0.0, 0.82),
                        ),
                      ],
                    ),
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.white.withValues(
                          alpha: headerRatio * 0.1,
                        ),
                      ),
                    ),
                  ),
                  child: headerChild,
                );
              },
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
                _savedHeroPage = 0;
                _activeHeroIdxN.value = 0;
                if (_heroPageCtrl.hasClients) {
                  _heroPageCtrl.animateToPage(
                    0,
                    duration: const Duration(milliseconds: 320),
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

    final safeSaved = _savedHeroPage.clamp(0, heroList.length - 1);
    if (_activeHeroIdxN.value != safeSaved) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _activeHeroIdxN.value != safeSaved) {
          _activeHeroIdxN.value = safeSaved;
        }
      });
    }

    return Column(
      children: [
        SizedBox(
          height: heroHeight + 18,
          child: PageView.builder(
            key: PageStorageKey<String>(
              'hero_${_selectedCategory.name}_${_releaseFilter.name}',
            ),
            controller: _heroPageCtrl,
            clipBehavior: Clip.none,
            onPageChanged: (idx) {
              _savedHeroPage = idx;
              if (_activeHeroIdxN.value != idx) {
                _activeHeroIdxN.value = idx;
              }
            },
            itemCount: heroList.length,
            itemBuilder: (context, index) {
              final title = heroList[index];
              final staticCard = RepaintBoundary(
                child: GestureDetector(
                  onTap: () => widget.onOpenDetail(title),
                  onLongPress: () => _openPeek(title),
                  child: Hero(
                    tag: 'poster_${title.id}',
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(4, 10, 4, 20),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: title.ambientColor.withValues(alpha: 0.20),
                            blurRadius: 24,
                            spreadRadius: -3,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PosterImage(
                            url: title.posterUrl,
                            memCacheWidth: 700,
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
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 16,
                            child: Material(
                              color: Colors.transparent,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                title.isFullVideoPending
                                                    ? Icons
                                                        .confirmation_num_rounded
                                                    : Icons.play_arrow_rounded,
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
                                                  fontWeight: FontWeight.w800,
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
                        ],
                      ),
                    ),
                  ),
                ),
              );

              return AnimatedBuilder(
                animation: _heroPageCtrl,
                child: staticCard,
                builder: (_, cardChild) {
                  final pageOffset = _currentHeroPage();
                  final delta = (index - pageOffset).clamp(-1.4, 1.4);
                  final absDelta = delta.abs();
                  final scale = (1.0 - absDelta * 0.09).clamp(0.86, 1.0);
                  final arcDropY = absDelta * absDelta * 12.0;
                  final rotZ = delta * 0.085;
                  if (absDelta <= 0.002) return cardChild!;
                  final matrix = Matrix4.identity()
                    ..translateByDouble(0.0, arcDropY, 0.0, 1.0)
                    ..rotateZ(rotZ)
                    ..scaleByDouble(scale, scale, 1.0, 1.0);
                  return Transform(
                    alignment: Alignment.center,
                    transform: matrix,
                    child: cardChild,
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        ValueListenableBuilder<int>(
          valueListenable: _activeHeroIdxN,
          builder: (_, activeIndex, _) {
            final safeDot = activeIndex.clamp(0, heroList.length - 1);
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(heroList.length, (i) {
                final active = i == safeDot;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 22 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color:
                        active ? Colors.white : Colors.white.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(99),
                  ),
                );
              }),
            );
          },
        ),
        const SizedBox(height: 6),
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
                setState(() {
                  _releaseFilter = filter;
                  _savedHeroPage = 0;
                  _activeHeroIdxN.value = 0;
                });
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

  Widget _buildDealRail({
    required String title,
    required List<MediaTitle> items,
    required bool showRank,
    String? badge,
  }) {
    return CardDealPosterRail(
      title: title,
      badge: badge,
      items: items,
      showRank: showRank,
      dealTriggerKey: '${_selectedCategory.name}_${_releaseFilter.name}',
      onTapTitle: widget.onOpenDetail,
      onLongPressTitle: _openPeek,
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
        _buildDealRail(
          title: title,
          badge: badge,
          items: items,
          showRank: false,
        ),
        const SizedBox(height: 22),
      ],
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
