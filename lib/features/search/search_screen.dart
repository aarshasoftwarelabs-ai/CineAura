import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/adaptive_banner_slot.dart';
import '../../widgets/cinema_peek_overlay.dart';
import '../../widgets/poster_image.dart';

enum _SearchWorld {
  all,
  gujarati,
  south,
  bollywood,
  hollywood,
  webSeries,
  comingSoon,
}

/// Instant Search & Discovery (Option 1 — Visual Cinema Worlds Bento + Instant Grid):
/// Features a Solo Morpich (#00697D) search bar, interactive 2x3 Cinema Worlds
/// Bento selector with live counts, and a 2-column poster results grid.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.catalog,
    required this.onOpenDetail,
    required this.onPlayTitle,
  });

  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;
  final void Function(MediaTitle title) onPlayTitle;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _queryCtrl = TextEditingController();
  _SearchWorld _world = _SearchWorld.all;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<MediaTitle> _filterForWorld(_SearchWorld world) {
    return widget.catalog.where((m) {
      switch (world) {
        case _SearchWorld.all:
          return true;
        case _SearchWorld.gujarati:
          return m.category == MediaCategory.gujarati;
        case _SearchWorld.south:
          return m.category == MediaCategory.south;
        case _SearchWorld.bollywood:
          return m.category == MediaCategory.bollywood;
        case _SearchWorld.hollywood:
          return m.category == MediaCategory.hollywood;
        case _SearchWorld.webSeries:
          return m.category == MediaCategory.webSeries;
        case _SearchWorld.comingSoon:
          return m.isComingSoon;
      }
    }).toList();
  }

  List<MediaTitle> get _results {
    final q = _queryCtrl.text.trim().toLowerCase();
    return _filterForWorld(_world).where((m) {
      if (q.isEmpty) return true;
      return m.title.toLowerCase().contains(q) ||
          m.languageLabel.toLowerCase().contains(q) ||
          m.category.label.toLowerCase().contains(q) ||
          m.genres.any((g) => g.toLowerCase().contains(q));
    }).toList();
  }

  String get _resultsHeading {
    if (_queryCtrl.text.trim().isNotEmpty) {
      return 'Search Matches';
    }
    switch (_world) {
      case _SearchWorld.all:
        return 'Trending on Cimora';
      case _SearchWorld.gujarati:
        return 'Trending in Gujarati';
      case _SearchWorld.south:
        return 'South Hindi Dubbed';
      case _SearchWorld.bollywood:
        return 'Bollywood Hits';
      case _SearchWorld.hollywood:
        return 'Hollywood Dual Audio';
      case _SearchWorld.webSeries:
        return 'Indian Web Series';
      case _SearchWorld.comingSoon:
        return 'Upcoming Releases';
    }
  }

  void _toggleWorld(_SearchWorld world) {
    HapticFeedback.selectionClick();
    setState(() {
      _world = _world == world ? _SearchWorld.all : world;
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _results;
    final topPad = MediaQuery.paddingOf(context).top;

    final bentoSpecs = [
      (
        world: _SearchWorld.gujarati,
        tag: 'FEATURED',
        count: '${_filterForWorld(_SearchWorld.gujarati).length} Films',
        title: 'Gujarati Cinema',
      ),
      (
        world: _SearchWorld.south,
        tag: 'HINDI DUB',
        count: '${_filterForWorld(_SearchWorld.south).length} Films',
        title: 'South Movies',
      ),
      (
        world: _SearchWorld.bollywood,
        tag: 'HINDI',
        count: '${_filterForWorld(_SearchWorld.bollywood).length} Films',
        title: 'Bollywood Hits',
      ),
      (
        world: _SearchWorld.hollywood,
        tag: 'DUAL AUDIO',
        count: '${_filterForWorld(_SearchWorld.hollywood).length} Films',
        title: 'Hollywood',
      ),
      (
        world: _SearchWorld.webSeries,
        tag: 'SEASONS',
        count: '${_filterForWorld(_SearchWorld.webSeries).length} Shows',
        title: 'Indian Series',
      ),
      (
        world: _SearchWorld.comingSoon,
        tag: 'DATES',
        count: '${_filterForWorld(_SearchWorld.comingSoon).length} Soon',
        title: 'Coming Soon',
      ),
    ];

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, topPad + 14, 18, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Search',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (_world != _SearchWorld.all ||
                        _queryCtrl.text.trim().isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _queryCtrl.clear();
                          setState(() => _world = _SearchWorld.all);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: CineAuraTheme.brandMorpich,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'Reset All',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),

                // Sleek #00697D Border Search Pill Bar
                Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131722),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: CineAuraTheme.brandMorpich,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: CineAuraTheme.brandMorpich.withValues(
                          alpha: 0.25,
                        ),
                        blurRadius: 18,
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        color: CineAuraTheme.brandMorpichTint,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _queryCtrl,
                          onChanged: (_) => setState(() {}),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Search movies, Gujarati, South, Series...',
                            hintStyle: TextStyle(
                              color: Color(0xFF9CA3AF),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_queryCtrl.text.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _queryCtrl.clear();
                            setState(() {});
                          },
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: CineAuraTheme.brandMorpich.withValues(
                                alpha: 0.28,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // 2x3 Visual Cinema Worlds Bento Grid
                const SizedBox(height: 18),
                const Text(
                  'BROWSE CINEMA WORLDS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.25,
                  ),
                  itemCount: bentoSpecs.length,
                  itemBuilder: (context, idx) {
                    final spec = bentoSpecs[idx];
                    final active = _world == spec.world;
                    return GestureDetector(
                      onTap: () => _toggleWorld(spec.world),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? CineAuraTheme.brandMorpich
                              : const Color(0xFF121621),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: active
                                ? CineAuraTheme.brandMorpichTint
                                : Colors.white.withValues(alpha: 0.1),
                          ),
                          boxShadow: active
                              ? [
                                  BoxShadow(
                                    color: CineAuraTheme.brandMorpich
                                        .withValues(alpha: 0.45),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  spec.tag,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: active
                                        ? Colors.white.withValues(alpha: 0.9)
                                        : CineAuraTheme.brandMorpichTint,
                                  ),
                                ),
                                Text(
                                  spec.count,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? Colors.white.withValues(alpha: 0.9)
                                        : const Color(0xFF9CA3AF),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              spec.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

                // Inline Banner safely separated from Bento tiles & results
                const AdaptiveBannerSlot(margin: EdgeInsets.only(top: 16)),

                // Results Section Header
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        _resultsHeading,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    Text(
                      '${list.length} Results',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: CineAuraTheme.brandMorpichTint,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),

        if (list.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 120),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: const Color(0xFF121621),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      'No matching titles found',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Try another movie name or switch Cinema World above.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: () {
                        _queryCtrl.clear();
                        setState(() => _world = _SearchWorld.all);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: CineAuraTheme.brandMorpich,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: const Text(
                          'Show All Titles',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 118),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, idx) {
                  final title = list[idx];
                  return GestureDetector(
                    onTap: () => widget.onOpenDetail(title),
                    onLongPress: () {
                      final prefs = PreferencesService.instance;
                      showCinemaPeekOverlay(
                        context: context,
                        title: title,
                        isInWatchlist: prefs.isInWatchlist(title.id),
                        onWatch: () => widget.onPlayTitle(title),
                        onToggleWatchlist: () =>
                            prefs.toggleWatchlist(title.id),
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PosterImage(
                            url: title.posterUrl,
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
                                  Color(0xEE090A0F),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: title.isFullVideoPending
                                    ? CineAuraTheme.brandMorpich
                                    : Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                title.smartReleaseBadge,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 10,
                            right: 10,
                            bottom: 10,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  '${title.category.label} • ${title.languageLabel}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFFB8BECB),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                childCount: list.length,
              ),
            ),
          ),
      ],
    );
  }
}
