import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/services/catalog_service.dart';
import '../core/theme/cineaura_theme.dart';
import '../models/media_title.dart';
import 'poster_image.dart';

/// Option 3 + Card-Deal Combo:
/// Cinema Film-Reel Strip of popular Actors/Actresses per industry.
/// Tapping any star casts a Projector Light Beam + Curtain Roll and deals
/// their movies/web series out like playing cards with real posters.
class StarFilmReelSection extends StatefulWidget {
  const StarFilmReelSection({
    super.key,
    required this.selectedCategory,
    required this.catalog,
    required this.onOpenDetail,
  });

  final MediaCategory selectedCategory;
  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;

  @override
  State<StarFilmReelSection> createState() => _StarFilmReelSectionState();
}

class _StarFilmReelSectionState extends State<StarFilmReelSection>
    with SingleTickerProviderStateMixin {
  late List<StarProfile> _stars;
  StarProfile? _selectedStar;
  List<MediaTitle> _starMovies = const [];
  bool _loadingMovies = false;
  late final AnimationController _comboCtrl;

  @override
  void initState() {
    super.initState();
    _comboCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _stars = CatalogService.instance.getSeededStars(widget.selectedCategory);
    _hydrateStars();
  }

  @override
  void didUpdateWidget(covariant StarFilmReelSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCategory != widget.selectedCategory) {
      _stars = CatalogService.instance.getSeededStars(widget.selectedCategory);
      if (_selectedStar != null &&
          widget.selectedCategory != MediaCategory.all &&
          _selectedStar!.category != widget.selectedCategory) {
        _selectedStar = null;
        _starMovies = const [];
      }
      _hydrateStars();
    }
  }

  @override
  void dispose() {
    _comboCtrl.dispose();
    super.dispose();
  }

  Future<void> _hydrateStars() async {
    final targetCategory = widget.selectedCategory;
    final hydrated = await CatalogService.instance.fetchPopularStars(
      targetCategory,
    );
    if (!mounted || widget.selectedCategory != targetCategory) return;
    setState(() {
      _stars = hydrated;
      if (_selectedStar != null) {
        _selectedStar = hydrated.firstWhere(
          (s) => s.id == _selectedStar!.id,
          orElse: () => _selectedStar!,
        );
      }
    });
  }

  Future<void> _onTapStar(StarProfile star) async {
    HapticFeedback.selectionClick();
    if (_selectedStar?.id == star.id) {
      await _comboCtrl.reverse();
      if (!mounted) return;
      setState(() {
        _selectedStar = null;
        _starMovies = const [];
      });
      return;
    }

    setState(() {
      _selectedStar = star;
      _loadingMovies = true;
      _starMovies = const [];
    });
    _comboCtrl.forward(from: 0);

    final movies = await CatalogService.instance.fetchActorFilmography(
      star,
      widget.catalog,
    );
    if (!mounted || _selectedStar?.id != star.id) return;
    setState(() {
      _starMovies = movies;
      _loadingMovies = false;
    });
    _comboCtrl.forward(from: 0);
  }

  String _sectionHeading() {
    if (widget.selectedCategory == MediaCategory.all) {
      return 'Popular Stars • Gujarat & India';
    }
    return 'Popular ${widget.selectedCategory.label} Stars';
  }

  @override
  Widget build(BuildContext context) {
    if (_stars.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  _sectionHeading(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: CineAuraTheme.accentAmber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: CineAuraTheme.accentAmber.withValues(alpha: 0.55),
                  ),
                ),
                child: const Text(
                  'STARS REEL',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: CineAuraTheme.goldHighlight,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Option 3: Cinema Film-Reel Strip framing real Star portraits
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: CineAuraTheme.smokedCharcoal.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              SizedBox(
                height: 12,
                width: double.infinity,
                child: CustomPaint(painter: _FilmSprocketPainter()),
              ),
              Container(
                height: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              SizedBox(
                height: 148,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  scrollDirection: Axis.horizontal,
                  itemCount: _stars.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    final star = _stars[idx];
                    final active = _selectedStar?.id == star.id;
                    return GestureDetector(
                      onTap: () => _onTapStar(star),
                      child: AnimatedScale(
                        scale: active ? 1.04 : 1.0,
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutBack,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: 96,
                          decoration: BoxDecoration(
                            color: CineAuraTheme.obsidian,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: active
                                  ? star.accentColor
                                  : Colors.white.withValues(alpha: 0.14),
                              width: active ? 1.8 : 1.0,
                            ),
                            boxShadow: active
                                ? [
                                    BoxShadow(
                                      color: star.accentColor.withValues(
                                        alpha: 0.35,
                                      ),
                                      blurRadius: 16,
                                    ),
                                  ]
                                : null,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (star.profileUrl.isNotEmpty)
                                PosterImage(
                                  url: star.profileUrl,
                                  alignment: Alignment.topCenter,
                                  memCacheWidth: 260,
                                )
                              else
                                _StarMonogram(star: star),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    stops: [0.35, 1.0],
                                    colors: [
                                      Colors.transparent,
                                      Color(0xEB090A0F),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? star.accentColor
                                        : Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Icon(
                                    active
                                        ? Icons.expand_less_rounded
                                        : Icons.movie_filter_rounded,
                                    size: 11,
                                    color: active ? Colors.black : Colors.white,
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 7,
                                right: 7,
                                bottom: 6,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      star.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    Text(
                                      star.roleLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 9.5,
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
                    );
                  },
                ),
              ),
              Container(
                height: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              SizedBox(
                height: 12,
                width: double.infinity,
                child: CustomPaint(painter: _FilmSprocketPainter()),
              ),
            ],
          ),
        ),

        // Projector Light Beam + Curtain Roll + Card-Deal Game Drawer
        if (_selectedStar != null)
          AnimatedBuilder(
            animation: _comboCtrl,
            builder: (context, _) {
              final star = _selectedStar!;
              final curtainProgress = CurvedAnimation(
                parent: _comboCtrl,
                curve: const Interval(0.0, 0.52, curve: Curves.easeOutCubic),
              ).value;
              final beamOpacity = CurvedAnimation(
                parent: _comboCtrl,
                curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
              ).value;

              return Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                child: SizeTransition(
                  sizeFactor: AlwaysStoppedAnimation(
                    curtainProgress.clamp(0.05, 1.0),
                  ),
                  alignment: Alignment.topCenter,
                  child: Container(
                    decoration: BoxDecoration(
                      color: CineAuraTheme.smokedCharcoal,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: star.accentColor.withValues(alpha: 0.48),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        // Projector Light Cone Beam radiating downward
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 110,
                          child: IgnorePointer(
                            child: Opacity(
                              opacity: beamOpacity * 0.24,
                              child: CustomPaint(
                                painter: _ProjectorBeamPainter(
                                  color: star.accentColor,
                                  progress: beamOpacity,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: star.profileUrl.isNotEmpty
                                          ? PosterImage(
                                              url: star.profileUrl,
                                              alignment: Alignment.topCenter,
                                              memCacheWidth: 185,
                                            )
                                          : _StarMonogram(star: star),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${star.name} • Movies & Series',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                        Text(
                                          _loadingMovies
                                              ? 'Dealing filmography cards...'
                                              : '${_starMovies.length} titles found',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF9CA3AF),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      color: Colors.white70,
                                      size: 20,
                                    ),
                                    onPressed: () => _onTapStar(star),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (_loadingMovies)
                                const SizedBox(
                                  height: 170,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: CineAuraTheme.goldHighlight,
                                    ),
                                  ),
                                )
                              else if (_starMovies.isEmpty)
                                SizedBox(
                                  height: 90,
                                  child: Center(
                                    child: Text(
                                      'Pull down to refresh live TMDB catalog for ${star.name}.',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF9CA3AF),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                SizedBox(
                                  height: 194,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: _starMovies.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(width: 11),
                                    itemBuilder: (context, idx) {
                                      final movie = _starMovies[idx];
                                      final start = (0.10 + idx * 0.06).clamp(
                                        0.0,
                                        0.62,
                                      );
                                      final end = (start + 0.38).clamp(
                                        0.2,
                                        1.0,
                                      );
                                      final dealT = CurvedAnimation(
                                        parent: _comboCtrl,
                                        curve: Interval(
                                          start,
                                          end,
                                          curve: Curves.easeOutBack,
                                        ),
                                      ).value;
                                      final inv = 1.0 - dealT;
                                      final startDx =
                                          (idx % 3 - 1) * -42.0 * inv;
                                      final startDy = -26.0 * inv;
                                      final startRot =
                                          (idx.isEven ? -0.20 : 0.16) * inv;
                                      final cardScale = 0.72 + 0.28 * dealT;

                                      return Opacity(
                                        opacity: dealT.clamp(0.0, 1.0),
                                        child: Transform.translate(
                                          offset: Offset(startDx, startDy),
                                          child: Transform.rotate(
                                            angle: startRot,
                                            child: Transform.scale(
                                              scale: cardScale,
                                              child: _DealtMovieCard(
                                                movie: movie,
                                                onTap: () =>
                                                    widget.onOpenDetail(movie),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _DealtMovieCard extends StatelessWidget {
  const _DealtMovieCard({required this.movie, required this.onTap});

  final MediaTitle movie;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 118,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PosterImage(url: movie.posterUrl, memCacheWidth: 320),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xAA090A0F)],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: movie.isFullVideoReady
                              ? CineAuraTheme.primaryViolet.withValues(
                                  alpha: 0.9,
                                )
                              : Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          movie.isFullVideoReady
                              ? '4K LIVE'
                              : movie.smartReleaseBadge,
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              movie.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            Text(
              '${movie.releaseYear} • ${movie.category.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF)),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarMonogram extends StatelessWidget {
  const _StarMonogram({required this.star});
  final StarProfile star;

  @override
  Widget build(BuildContext context) {
    final parts = star.name.trim().split(RegExp(r'\s+'));
    final initials = parts.length >= 2
        ? '${parts.first[0]}${parts.last[0]}'.toUpperCase()
        : star.name.substring(0, 2).toUpperCase();
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            star.accentColor.withValues(alpha: 0.45),
            CineAuraTheme.obsidian,
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _FilmSprocketPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.28);
    const step = 16.0;
    for (var x = 8.0; x < size.width; x += step) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, size.height / 2), width: 7, height: 4.5),
          const Radius.circular(1.5),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ProjectorBeamPainter extends CustomPainter {
  const _ProjectorBeamPainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final topHalf = 20.0;
    final bottomHalf = size.width * 0.5 * progress.clamp(0.15, 1.0);
    final cx = size.width * 0.5;
    final path = Path()
      ..moveTo(cx - topHalf, 0)
      ..lineTo(cx + topHalf, 0)
      ..lineTo(cx + bottomHalf, size.height)
      ..lineTo(cx - bottomHalf, size.height)
      ..close();

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color, Colors.transparent],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ProjectorBeamPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
