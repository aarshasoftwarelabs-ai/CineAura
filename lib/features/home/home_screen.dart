import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/local_media_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/poster_color_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/cinema_partner.dart';
import '../../models/media_title.dart';
import '../../widgets/adaptive_banner_slot.dart';
import '../../widgets/ambient_glow_background.dart';
import '../../widgets/card_deal_poster_rail.dart';
import '../../widgets/cimora_wordmark.dart';
import '../../widgets/cinema_peek_overlay.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/quick_pull_refresh.dart';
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
    this.isActiveTab = true,
    required this.onOpenDetail,
    required this.onPlayTitle,
    required this.onOpenNotifications,
    this.onOpenProfile,
    this.onRefresh,
  });

  final List<MediaTitle> catalog;
  final bool isLoading;
  final bool isActiveTab;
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
  final ValueNotifier<double> _heroPageN = ValueNotifier<double>(0.0);
  final ValueNotifier<double> _verticalScrollN = ValueNotifier<double>(0.0);
  int _savedHeroPage = 0;
  Timer? _autoScrollTimer;
  bool _userDraggingHero = false;

  List<CinemaPartner> _partners = CinemaPartner.defaultShowcase;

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
        _heroPageN.value = p;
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
    _startAutoScrollTimer();
  }

  void _startAutoScrollTimer() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = Timer.periodic(
      const Duration(milliseconds: 4200),
      (_) => _advanceHeroAutoScroll(),
    );
  }

  void _advanceHeroAutoScroll() {
    if (!mounted ||
        !widget.isActiveTab ||
        widget.isLoading ||
        _userDraggingHero ||
        _verticalScrollN.value >= 220) {
      return;
    }
    if (!_heroPageCtrl.hasClients ||
        _heroPageCtrl.positions.length != 1 ||
        !_heroPageCtrl.position.hasContentDimensions) {
      return;
    }
    final heroCount = widget.catalog.take(8).length;
    if (heroCount <= 1) return;

    final nextPage = (_savedHeroPage + 1) % heroCount;
    _heroPageCtrl.animateToPage(
      nextPage,
      duration: Duration(milliseconds: nextPage == 0 ? 900 : 780),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _loadPartners() async {
    final loaded = await CatalogService.instance.fetchCinemaPartners();
    if (!mounted) return;
    setState(() => _partners = loaded);
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _heroPageCtrl.dispose();
    _scrollCtrl.dispose();
    _activeHeroIdxN.dispose();
    _heroPageN.dispose();
    _verticalScrollN.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.catalog != oldWidget.catalog && widget.catalog.isNotEmpty) {
      PosterColorService.instance.prefetch(
        widget.catalog.take(8).map((m) => (id: m.id, posterUrl: m.posterUrl)),
      );
    }
  }

  double _currentHeroPage() {
    if (_heroPageCtrl.hasClients &&
        _heroPageCtrl.positions.length == 1 &&
        _heroPageCtrl.position.hasContentDimensions) {
      return _heroPageCtrl.page ?? _savedHeroPage.toDouble();
    }
    return _savedHeroPage.toDouble();
  }

  List<MediaTitle> get _comingSoonSorted {
    final list = widget.catalog.where((m) => m.isComingSoon).toList();
    list.sort((a, b) => a.daysUntilRelease.compareTo(b.daysUntilRelease));
    return list;
  }

  Color _posterGlowFor(MediaTitle title) {
    return PosterColorService.instance.colorFor(
      id: title.id,
      posterUrl: title.posterUrl,
    );
  }

  Color _lerpedAmbientColor(List<MediaTitle> heroList, double page) {
    if (heroList.isEmpty) return CineAuraTheme.brandMorpich;
    final maxIdx = heroList.length - 1;
    final low = page.floor().clamp(0, maxIdx);
    final high = page.ceil().clamp(0, maxIdx);
    final t = (page - page.floor()).clamp(0.0, 1.0);
    final c1 = _posterGlowFor(heroList[low]);
    final c2 = _posterGlowFor(heroList[high]);
    return Color.lerp(c1, c2, t) ?? c1;
  }

  @override
  Widget build(BuildContext context) {
    final heroList = widget.catalog.take(8).toList();
    if (heroList.isNotEmpty) {
      PosterColorService.instance.prefetch(
        heroList.map((m) => (id: m.id, posterUrl: m.posterUrl)),
      );
    }
    final heroWidget = widget.isLoading
        ? _buildHeroShimmer()
        : _buildArcFanCarousel(heroList);

    return Stack(
      fit: StackFit.expand,
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([
            _heroPageN,
            PosterColorService.instance.version,
          ]),
          builder: (_, _) => AmbientGlowBackground(
            ambientColor: _lerpedAmbientColor(heroList, _heroPageN.value),
          ),
        ),
        QuickPullRefresh(
          topOffset: MediaQuery.paddingOf(context).top + 56,
          onRefresh: widget.onRefresh ?? () async {},
          child: CustomScrollView(
            controller: _scrollCtrl,
            physics: const AlwaysScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(height: MediaQuery.paddingOf(context).top + 66),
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
                    StarFilmReelSection(
                      selectedCategory: MediaCategory.all,
                      catalog: widget.catalog,
                      onOpenDetail: widget.onOpenDetail,
                    ),
                    const SizedBox(height: 22),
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
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 18),
                      child: AdaptiveBannerSlot(
                        margin: EdgeInsets.only(bottom: 14),
                      ),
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
                    if (_comingSoonSorted.isNotEmpty) ...[
                      _buildDealRail(
                        title: 'Coming Soon • Mark Your Calendar',
                        badge: 'DATES',
                        items: _comingSoonSorted,
                        showRank: false,
                      ),
                      const SizedBox(height: 22),
                    ],
                    const SizedBox(height: 14),
                    _buildDealRail(
                      title: 'Top Picks • Gujarat & India',
                      items: widget.catalog
                          .where((m) => m.isReleasedNow)
                          .toList(),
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
                      const CimoraWordmark(fontSize: 22),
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
                        child: AnimatedBuilder(
                          animation: Listenable.merge([
                            NotificationService.instance,
                            PreferencesService.instance,
                            LocalMediaService.instance,
                          ]),
                          builder: (context, _) {
                            final unread = NotificationService.instance
                                .unreadCount(
                                  catalog: widget.catalog,
                                  prefs: PreferencesService.instance,
                                  localMedia: LocalMediaService.instance,
                                );
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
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
                                if (unread > 0)
                                  Positioned(
                                    right: 3,
                                    top: 3,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0xFF00B4D8),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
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
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification && n.dragDetails != null) {
                _userDraggingHero = true;
                _autoScrollTimer?.cancel();
              } else if (n is ScrollEndNotification) {
                _userDraggingHero = false;
                _startAutoScrollTimer();
              }
              return false;
            },
            child: PageView.builder(
              key: const PageStorageKey<String>('hero_all'),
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
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.55),
                              blurRadius: 24,
                              spreadRadius: -3,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        foregroundDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              PosterImage(
                                url: title.posterUrl,
                                alignment: Alignment.topCenter,
                                memCacheWidth: 700,
                              ),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: [0.0, 0.35, 0.78, 1.0],
                                    colors: [
                                      Color(0x44000000),
                                      Colors.transparent,
                                      Color(0xCC090A0F),
                                      Color(0xF5090A0F),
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
                                color: (title.isFullVideoPending ||
                                        title.isJustReleased)
                                    ? CineAuraTheme.brandMorpich
                                    : Colors.black.withValues(alpha: 0.55),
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
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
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
                                            color: CineAuraTheme.brandMorpich,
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
                                                color: Colors.white,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                title.isFullVideoPending
                                                    ? 'VIP Coming Soon'
                                                    : 'Watch Now',
                                                style: const TextStyle(
                                                  color: Colors.white,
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
      dealTriggerKey: 'home_default',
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
