import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/download_vault_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/ticket_tear_dialog.dart';
import '../../widgets/vip_drop_radar_banner.dart';
import '../player/youtube_trailer_player_screen.dart';

/// Movie & Web Series Detail Screen with Spatial Hero Card Morph,
/// interactive holographic tilt backdrop, audio language pills (Hindi Dubbed /
/// English / Gujarati), live TMDB Trailer player, and Download progress ring.
class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.title,
    required this.onPlay,
  });

  final MediaTitle title;
  final void Function(
    MediaTitle title, {
    EpisodeItem? episode,
    AudioTrackSource? audioTrack,
  }) onPlay;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  int _selectedSeason = 1;
  int _selectedAudioIdx = 0;
  bool _loadingTrailer = false;
  bool _loadingSeasonTrailer = false;
  bool _loadingSeasons = false;
  bool _loadingSeasonEps = false;
  List<CastMember> _cast = const [];
  List<SeasonInfo> _seasonsList = const [];
  final Map<int, SeasonInfo> _loadedSeasonDetails = {};
  bool _loadingCast = true;
  WatchProvidersResult _watchProviders = const WatchProvidersResult();
  Offset _tilt = Offset.zero;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    if (widget.title.isSeries) {
      _seasonsList = CatalogService.instance.cachedSeasonsFor(widget.title);
      if (_seasonsList.isNotEmpty) {
        _selectedSeason = _seasonsList.first.seasonNumber;
      }
      _loadingSeasons = _seasonsList.isEmpty;
    }
    _loadCastAndDetails();
    if (widget.title.isComingSoon && widget.title.releaseDate != null) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCastAndDetails() async {
    final res = await CatalogService.instance.fetchTmdbDetailsAndCast(
      widget.title,
    );
    var wp = CatalogService.instance.cachedWatchProvidersFor(widget.title);
    if (!wp.hasAny) {
      wp = await CatalogService.instance.fetchWatchProviders(widget.title);
    }
    if (!mounted) return;
    setState(() {
      _cast = res.cast;
      _watchProviders = wp;
      _loadingCast = false;
    });

    if (widget.title.isSeries) {
      var seasons = CatalogService.instance.cachedSeasonsFor(widget.title);
      if (seasons.isEmpty) {
        seasons = [
          SeasonInfo(
            seasonNumber: 1,
            name: 'Season 1',
            overview: widget.title.overview,
            posterUrl: widget.title.posterUrl,
            episodeCount: widget.title.episodes.length,
            episodes: widget.title.episodes,
          ),
        ];
      }
      if (!mounted) return;
      final selected = seasons.any((s) => s.seasonNumber == _selectedSeason)
          ? _selectedSeason
          : seasons.first.seasonNumber;
      setState(() {
        _seasonsList = seasons;
        _selectedSeason = selected;
        _loadingSeasons = false;
      });
      await _loadSeasonDetails(selected);
    }
  }

  Future<void> _loadSeasonDetails(int seasonNum) async {
    if (_loadedSeasonDetails.containsKey(seasonNum)) return;
    setState(() => _loadingSeasonEps = true);
    final info = await CatalogService.instance.fetchTmdbSeasonDetails(
      widget.title,
      seasonNum,
    );
    if (!mounted) return;
    setState(() {
      if (info != null) {
        _loadedSeasonDetails[seasonNum] = info;
      }
      _loadingSeasonEps = false;
    });
  }

  List<SeasonInfo> get _effectiveSeasons {
    if (_seasonsList.isNotEmpty) return _seasonsList;
    final cached = CatalogService.instance.cachedSeasonsFor(widget.title);
    if (cached.isNotEmpty) return cached;
    return [
      SeasonInfo(
        seasonNumber: 1,
        name: 'Season 1',
        overview: widget.title.overview,
        posterUrl: widget.title.posterUrl,
        episodeCount: widget.title.episodes.length,
        episodes: widget.title.episodes,
      ),
    ];
  }

  SeasonInfo get _activeSeason {
    final loaded = _loadedSeasonDetails[_selectedSeason];
    if (loaded != null) return loaded;
    final list = _effectiveSeasons;
    return list.firstWhere(
      (s) => s.seasonNumber == _selectedSeason,
      orElse: () => list.first,
    );
  }

  List<EpisodeItem> get _seasonEpisodes {
    final active = _activeSeason;
    if (active.episodes.isNotEmpty) return active.episodes;
    return widget.title.episodes
        .where((e) => e.seasonNumber == _selectedSeason)
        .toList();
  }

  AudioTrackSource get _activeAudioTrack {
    final tracks = widget.title.effectiveAudioTracks;
    return tracks[_selectedAudioIdx.clamp(0, tracks.length - 1)];
  }

  Future<void> _handleWatchTap() async {
    final prefs = PreferencesService.instance;
    final needsPremiereTear = (widget.title.isUpcoming ||
            prefs.hasReleaseAlert(widget.title.id)) &&
        !prefs.isTicketUnlocked(widget.title.id);
    if (needsPremiereTear) {
      final unlocked = await showTicketTearDialog(
        context: context,
        title: widget.title,
      );
      if (!unlocked) return;
      await prefs.unlockTicket(widget.title.id);
    }
    widget.onPlay(
      widget.title,
      episode: widget.title.episodes.isNotEmpty
          ? widget.title.episodes.first
          : null,
      audioTrack: _activeAudioTrack,
    );
  }

  Future<void> _handleTrailerTap() async {
    if (_loadingTrailer) return;
    HapticFeedback.selectionClick();
    setState(() => _loadingTrailer = true);
    final key = await CatalogService.instance.fetchTmdbTrailerKey(widget.title);
    if (!mounted) return;
    setState(() => _loadingTrailer = false);

    final fallbackQuery = widget.title.officialTrailerSearchQuery;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YoutubeTrailerPlayerScreen(
          title: widget.title,
          videoId: key,
          fallbackSearchQuery: fallbackQuery,
          isFullMovie: false,
          audioLabel: _activeAudioTrack.label,
          onWatchFullMovie: _handleWatchTap,
        ),
      ),
    );
  }

  Future<void> _handleSeasonTrailerTap(SeasonInfo season) async {
    if (_loadingSeasonTrailer) return;
    HapticFeedback.selectionClick();
    setState(() => _loadingSeasonTrailer = true);
    final detail =
        _loadedSeasonDetails[season.seasonNumber] ??
        await CatalogService.instance.fetchTmdbSeasonDetails(
          widget.title,
          season.seasonNumber,
        );
    String? key = detail?.trailerYoutubeKey ?? season.trailerYoutubeKey;
    if (key == null && season.seasonNumber == 1) {
      key = await CatalogService.instance.fetchTmdbTrailerKey(widget.title);
    }
    if (!mounted) return;
    if (detail != null) {
      _loadedSeasonDetails[season.seasonNumber] = detail;
    }
    setState(() => _loadingSeasonTrailer = false);

    final seasonTitle = MediaTitle(
      id: '${widget.title.id}_s${season.seasonNumber}',
      title: '${widget.title.title} • SEASON ${season.seasonNumber}',
      tagline: season.name,
      overview:
          season.overview.isNotEmpty ? season.overview : widget.title.overview,
      category: widget.title.category,
      languageLabel: widget.title.languageLabel,
      releaseYear: season.airDate?.year ?? widget.title.releaseYear,
      rating: widget.title.rating,
      runtimeMinutes: widget.title.runtimeMinutes,
      posterUrl:
          season.posterUrl.isNotEmpty ? season.posterUrl : widget.title.posterUrl,
      backdropUrl: widget.title.backdropUrl,
      ambientColor: widget.title.ambientColor,
      genres: widget.title.genres,
      streamUrl: widget.title.streamUrl,
      hasFullMovieVideo: widget.title.hasFullMovieVideo,
      isSeries: true,
      tmdbId: widget.title.tmdbId,
    );

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YoutubeTrailerPlayerScreen(
          title: seasonTitle,
          videoId: key,
          fallbackSearchQuery: season.seasonTrailerSearchQuery(widget.title),
          isFullMovie: false,
          audioLabel: _activeAudioTrack.label,
          onWatchFullMovie:
              widget.title.isFullVideoReady ? _handleWatchTap : null,
        ),
      ),
    );
  }

  String _cleanMetadataSummary() {
    final durLabel = (widget.title.isSeries && _effectiveSeasons.isNotEmpty)
        ? '${_effectiveSeasons.length} ${_effectiveSeasons.length == 1 ? 'Season' : 'Seasons'}'
        : widget.title.durationLabel;
    final parts = <String>[
      '${widget.title.releaseYear}',
      widget.title.category.label,
      if (widget.title.languageLabel.toLowerCase() !=
          widget.title.category.label.toLowerCase())
        widget.title.languageLabel,
      durLabel,
    ];
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final prefs = PreferencesService.instance;
    final vault = DownloadVaultService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([prefs, vault]),
      builder: (context, _) {
        final inList = prefs.isInWatchlist(widget.title.id);
        final alerted = prefs.hasReleaseAlert(widget.title.id);
        final requested4k = prefs.hasRequested4k(widget.title.id);
        final ticketUnlocked = prefs.isTicketUnlocked(widget.title.id);
        final dlItem = vault.getById(widget.title.id);

        return Scaffold(
          backgroundColor: CineAuraTheme.obsidian,
          body: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 360,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Holographic tilt-reactive Hero backdrop
                      GestureDetector(
                        onPanUpdate: (d) {
                          setState(() {
                            _tilt = Offset(
                              (_tilt.dx + d.delta.dx * 0.015).clamp(-1.0, 1.0),
                              (_tilt.dy + d.delta.dy * 0.015).clamp(-1.0, 1.0),
                            );
                          });
                        },
                        onPanEnd: (_) => setState(() => _tilt = Offset.zero),
                        child: Hero(
                          tag: 'poster_${widget.title.id}',
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0014)
                              ..rotateY(_tilt.dx * 0.16)
                              ..rotateX(-_tilt.dy * 0.16),
                            child: PosterImage(
                              url: widget.title.posterUrl.isNotEmpty
                                  ? widget.title.posterUrl
                                  : widget.title.backdropUrl,
                              alignment: Alignment.topCenter,
                              memCacheWidth: 900,
                            ),
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              const Color(0x88090A0F),
                              widget.title.ambientColor.withValues(alpha: 0.14),
                              CineAuraTheme.obsidian,
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: MediaQuery.paddingOf(context).top + 8,
                        left: 16,
                        right: 16,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _circleButton(
                              icon: Icons.arrow_back_rounded,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            _circleButton(
                              icon: Icons.share_rounded,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Share link ready for ${widget.title.title}',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 18,
                        right: 18,
                        bottom: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title.title,
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: widget.title.isFullVideoPending
                                        ? CineAuraTheme.accentAmber.withValues(
                                            alpha: 0.2,
                                          )
                                        : Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                    border: widget.title.isFullVideoPending
                                        ? Border.all(
                                            color: CineAuraTheme.accentAmber
                                                .withValues(alpha: 0.6),
                                          )
                                        : null,
                                  ),
                                  child: Text(
                                    widget.title.isComingSoon
                                        ? 'COMING • ${widget.title.smartReleaseBadge}'
                                        : (widget.title.isFullVideoPending
                                            ? '4K SOON • TRAILER'
                                            : (widget.title.rating > 0
                                                ? '${widget.title.rating.toStringAsFixed(1)} ★'
                                                : '4K LIVE')),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: CineAuraTheme.goldHighlight,
                                    ),
                                  ),
                                ),
                                Text(
                                  _cleanMetadataSummary(),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFFD1D5DB),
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

              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Audio Language Selector (Hindi Dubbed / English for Hollywood, strictly Gujarati for Gujarati)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Audio:',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                          ...List.generate(
                            widget.title.effectiveAudioTracks.length,
                            (idx) {
                              final track =
                                  widget.title.effectiveAudioTracks[idx];
                              final active = idx == _selectedAudioIdx;
                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _selectedAudioIdx = idx);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? CineAuraTheme.primaryViolet.withValues(
                                            alpha: 0.28,
                                          )
                                        : Colors.white.withValues(alpha: 0.07),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: active
                                          ? CineAuraTheme.goldHighlight
                                          : Colors.white.withValues(
                                              alpha: 0.14,
                                            ),
                                    ),
                                  ),
                                  child: Text(
                                    track.label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: active
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                      color: active
                                          ? CineAuraTheme.goldHighlight
                                          : Colors.white70,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    if (widget.title.isFullVideoPending ||
                        (alerted && !ticketUnlocked)) ...[
                      VipDropRadarBanner(
                        title: widget.title,
                        hasAlert: alerted,
                        hasRequested4k: requested4k,
                        isTicketUnlocked: ticketUnlocked,
                        onRequest4k: () async {
                          HapticFeedback.mediumImpact();
                          final added =
                              await prefs.toggle4kRequest(widget.title.id);
                          if (added) {
                            CatalogService.instance
                                .incrementUploadRequest(widget.title);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Priority 4K upload request recorded!',
                                  ),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            }
                          }
                        },
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Row 1: Stage 1 (Pending Full Movie) -> Watch Trailer + Notify Me; Stage 2 (Live) -> Tear Ticket or Watch Movie + Trailer
                    if (widget.title.isFullVideoPending)
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: GestureDetector(
                              onTap: _handleTrailerTap,
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      CineAuraTheme.goldHighlight,
                                      CineAuraTheme.accentAmber,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                  boxShadow: [
                                    BoxShadow(
                                      color: CineAuraTheme.accentAmber
                                          .withValues(alpha: 0.42),
                                      blurRadius: 22,
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: _loadingTrailer
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.black,
                                          ),
                                        )
                                      : const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.play_arrow_rounded,
                                              color: Colors.black,
                                              size: 20,
                                            ),
                                            SizedBox(width: 5),
                                            Text(
                                              'Watch Trailer',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 14,
                                                color: Colors.black,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                final willReserve = !alerted;
                                prefs.toggleReleaseAlert(widget.title.id);
                                if (willReserve) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'VIP Pass Reserved! Tear your Golden Ticket when 4K goes live.',
                                      ),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  color: alerted
                                      ? CineAuraTheme.primaryViolet.withValues(
                                          alpha: 0.24,
                                        )
                                      : CineAuraTheme.primaryViolet.withValues(
                                          alpha: 0.1,
                                        ),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: alerted
                                        ? CineAuraTheme.goldHighlight
                                        : CineAuraTheme.primaryViolet
                                            .withValues(alpha: 0.65),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      alerted
                                          ? Icons.notifications_active_rounded
                                          : Icons.notifications_none_rounded,
                                      size: 18,
                                      color: alerted
                                          ? CineAuraTheme.goldHighlight
                                          : Colors.white,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        alerted ? 'Reserved' : 'Notify Me',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: alerted
                                              ? CineAuraTheme.goldHighlight
                                              : Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: GestureDetector(
                              onTap: _handleWatchTap,
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      CineAuraTheme.goldHighlight,
                                      CineAuraTheme.accentAmber,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(99),
                                  boxShadow: [
                                    BoxShadow(
                                      color: CineAuraTheme.accentAmber
                                          .withValues(alpha: 0.42),
                                      blurRadius: 22,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      alerted && !ticketUnlocked
                                          ? Icons.confirmation_num_rounded
                                          : Icons.play_arrow_rounded,
                                      color: Colors.black,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        alerted && !ticketUnlocked
                                            ? 'Tear Ticket & Watch'
                                            : 'Watch Movie',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 14,
                                          color: Colors.black,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: GestureDetector(
                              onTap: _handleTrailerTap,
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Center(
                                  child: _loadingTrailer
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.ondemand_video_rounded,
                                              size: 18,
                                              color:
                                                  CineAuraTheme.goldHighlight,
                                            ),
                                            SizedBox(width: 6),
                                            Text(
                                              'Trailer',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13.5,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    // Row 2: Evenly Aligned Utility Actions
                    Row(
                      children: [
                        if (widget.title.isDownloadable &&
                            widget.title.isFullVideoReady) ...[
                          Expanded(
                            child: _utilityPill(
                              icon: dlItem?.isCompleted == true
                                  ? Icons.check_circle_rounded
                                  : (dlItem != null && !dlItem.isPaused
                                      ? Icons.pause_circle_outline_rounded
                                      : Icons.download_rounded),
                              iconColor: dlItem?.isCompleted == true
                                  ? CineAuraTheme.successGreen
                                  : Colors.white,
                              label: dlItem?.isCompleted == true
                                  ? 'Saved'
                                  : (dlItem != null
                                      ? '${(dlItem.progress * 100).round()}%'
                                      : '${widget.title.fileSizeMb} MB'),
                              progress: (dlItem != null && !dlItem.isCompleted)
                                  ? dlItem.progress
                                  : null,
                              active: dlItem?.isCompleted == true,
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                if (dlItem == null) {
                                  vault.startDownload(title: widget.title);
                                } else if (dlItem.isPaused) {
                                  vault.resumeDownload(widget.title);
                                } else if (!dlItem.isCompleted) {
                                  vault.pauseDownload(dlItem.id);
                                } else {
                                  widget.onPlay(
                                    widget.title,
                                    audioTrack: _activeAudioTrack,
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: _utilityPill(
                            icon: inList
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            iconColor: inList
                                ? const Color(0xFFF43F5E)
                                : Colors.white,
                            label: inList ? 'Saved' : 'Watchlist',
                            active: inList,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              prefs.toggleWatchlist(widget.title.id);
                            },
                          ),
                        ),
                        if (widget.title.isFullVideoReady) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _utilityPill(
                              icon: alerted
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded,
                              iconColor: alerted
                                  ? CineAuraTheme.goldHighlight
                                  : Colors.white,
                              label: alerted ? 'Alert Set' : 'Notify Me',
                              active: alerted,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                prefs.toggleReleaseAlert(widget.title.id);
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (_watchProviders.hasAny) ...[
                      const SizedBox(height: 16),
                      _buildWatchProvidersSection(),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      widget.title.overview,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFFD1D5DB),
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 22),
                    const Text(
                      'Cast & Actors',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_loadingCast)
                      const SizedBox(
                        height: 92,
                        child: Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: CineAuraTheme.primaryViolet,
                          ),
                        ),
                      )
                    else
                      SizedBox(
                        height: 128,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _cast.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, idx) {
                            final actor = _cast[idx];
                            return SizedBox(
                              width: 86,
                              child: Column(
                                children: [
                                  ClipOval(
                                    child: Container(
                                      width: 62,
                                      height: 62,
                                      color: CineAuraTheme.smokedCharcoal,
                                      child: actor.profileUrl.isNotEmpty
                                          ? PosterImage(
                                              url: actor.profileUrl,
                                              width: 62,
                                              height: 62,
                                              memCacheWidth: 185,
                                            )
                                          : const Icon(
                                              Icons.person_rounded,
                                              color: Colors.white54,
                                              size: 30,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    actor.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    actor.character,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),

                    if (widget.title.isSeries) ...[
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          const Text(
                            'Seasons & Trailers',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: CineAuraTheme.primaryViolet.withValues(
                                alpha: 0.22,
                              ),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: CineAuraTheme.primaryViolet.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                            ),
                            child: Text(
                              '${_effectiveSeasons.length} ${_effectiveSeasons.length == 1 ? 'Season' : 'Seasons'}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: CineAuraTheme.goldHighlight,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_loadingSeasons)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: LinearProgressIndicator(
                            minHeight: 2.5,
                            color: CineAuraTheme.primaryViolet,
                            backgroundColor: Colors.white12,
                          ),
                        )
                      else ...[
                        SizedBox(
                          height: 38,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _effectiveSeasons.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, idx) {
                              final season = _effectiveSeasons[idx];
                              final active =
                                  season.seasonNumber == _selectedSeason;
                              final isNewest =
                                  _effectiveSeasons.length > 1 &&
                                  idx == _effectiveSeasons.length - 1;
                              final badgeText = season.isUpcoming
                                  ? 'SOON'
                                  : (isNewest ? 'NEW' : null);
                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(
                                    () => _selectedSeason = season.seasonNumber,
                                  );
                                  _loadSeasonDetails(season.seasonNumber);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(99),
                                    color: active
                                        ? CineAuraTheme.primaryViolet
                                            .withValues(alpha: 0.3)
                                        : Colors.white.withValues(alpha: 0.07),
                                    border: Border.all(
                                      color: active
                                          ? CineAuraTheme.goldHighlight
                                          : Colors.white.withValues(
                                              alpha: 0.14,
                                            ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Season ${season.seasonNumber}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: active
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: active
                                              ? CineAuraTheme.goldHighlight
                                              : Colors.white,
                                        ),
                                      ),
                                      if (badgeText != null) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: season.isUpcoming
                                                ? CineAuraTheme.accentAmber
                                                : CineAuraTheme.primaryViolet,
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            badgeText,
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w900,
                                              color: season.isUpcoming
                                                  ? Colors.black
                                                  : Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        Builder(
                          builder: (context) {
                            final season = _activeSeason;
                            final isNewest =
                                _effectiveSeasons.length > 1 &&
                                season.seasonNumber ==
                                    _effectiveSeasons.last.seasonNumber;
                            final trailerBtnLabel = (season.isUpcoming ||
                                    isNewest)
                                ? 'New Season ${season.seasonNumber} Trailer'
                                : 'Season ${season.seasonNumber} Trailer';
                            final epsCount = _seasonEpisodes.isNotEmpty
                                ? _seasonEpisodes.length
                                : season.episodeCount;
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: CineAuraTheme.smokedCharcoal,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: season.isUpcoming
                                      ? CineAuraTheme.accentAmber.withValues(
                                          alpha: 0.55,
                                        )
                                      : CineAuraTheme.primaryViolet.withValues(
                                          alpha: 0.4,
                                        ),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: SizedBox(
                                      width: 78,
                                      height: 112,
                                      child: PosterImage(
                                        url: season.posterUrl.isNotEmpty
                                            ? season.posterUrl
                                            : widget.title.posterUrl,
                                        memCacheWidth: 260,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                season.name,
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                            if (season.isUpcoming || isNewest)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: season.isUpcoming
                                                      ? CineAuraTheme
                                                          .accentAmber
                                                          .withValues(
                                                            alpha: 0.22,
                                                          )
                                                      : CineAuraTheme
                                                          .primaryViolet
                                                          .withValues(
                                                            alpha: 0.26,
                                                          ),
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                ),
                                                child: Text(
                                                  season.isUpcoming
                                                      ? 'COMING SOON'
                                                      : 'NEW SEASON',
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: season.isUpcoming
                                                        ? CineAuraTheme
                                                            .goldHighlight
                                                        : const Color(
                                                            0xFFD8B4FE,
                                                          ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          [
                                            if (season.airDate != null)
                                              '${season.airDate!.year}',
                                            if (epsCount > 0)
                                              '$epsCount Episodes',
                                            widget.title.languageLabel,
                                          ].join(' • '),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: Color(0xFF9CA3AF),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          season.overview.isNotEmpty
                                              ? season.overview
                                              : widget.title.overview,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: Color(0xFFD1D5DB),
                                            height: 1.35,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        GestureDetector(
                                          onTap: () =>
                                              _handleSeasonTrailerTap(season),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 8,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient: CineAuraTheme
                                                  .primaryCtaGradient,
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (_loadingSeasonTrailer)
                                                  const SizedBox(
                                                    width: 14,
                                                    height: 14,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.black,
                                                    ),
                                                  )
                                                else
                                                  const Icon(
                                                    Icons.play_arrow_rounded,
                                                    color: Colors.black,
                                                    size: 16,
                                                  ),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                  child: Text(
                                                    trailerBtnLabel,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: Colors.black,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text(
                            'Season $_selectedSeason Episodes (${_seasonEpisodes.length})',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          if (_loadingSeasonEps) ...[
                            const SizedBox(width: 10),
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: CineAuraTheme.primaryViolet,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_seasonEpisodes.isEmpty && !_loadingSeasonEps)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: CineAuraTheme.smokedCharcoal,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.upcoming_rounded,
                                color: CineAuraTheme.goldHighlight,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Season $_selectedSeason episodes are arriving soon — tap Season $_selectedSeason Trailer above to watch preview!',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFFD1D5DB),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ..._seasonEpisodes.map((ep) {
                        final epDl = vault.getById(
                          '${widget.title.id}_ep_${ep.id}',
                        );
                        final hasEpStream = ep.streamUrl.trim().isNotEmpty;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: CineAuraTheme.smokedCharcoal,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.09),
                            ),
                          ),
                          child: InkWell(
                            onTap: () {
                              if (hasEpStream) {
                                widget.onPlay(
                                  widget.title,
                                  episode: ep,
                                  audioTrack: _activeAudioTrack,
                                );
                              } else {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Full Episode ${ep.episodeNumber} coming soon — playing Season $_selectedSeason Trailer!',
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                                _handleSeasonTrailerTap(_activeSeason);
                              }
                            },
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 112,
                                    height: 68,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        PosterImage(
                                          url: ep.stillUrl.isNotEmpty
                                              ? ep.stillUrl
                                              : (_activeSeason
                                                      .posterUrl
                                                      .isNotEmpty
                                                  ? _activeSeason.posterUrl
                                                  : widget.title.posterUrl),
                                          memCacheWidth: 320,
                                        ),
                                        Center(
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(
                                                alpha: 0.55,
                                              ),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              hasEpStream
                                                  ? Icons.play_arrow_rounded
                                                  : Icons
                                                      .ondemand_video_rounded,
                                              size: 18,
                                              color: hasEpStream
                                                  ? Colors.white
                                                  : CineAuraTheme.goldHighlight,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${ep.episodeNumber}. ${ep.title}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        hasEpStream
                                            ? '${ep.runtimeMinutes}m • Ready'
                                            : '${ep.runtimeMinutes}m • Watch Season $_selectedSeason Trailer',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: hasEpStream
                                              ? CineAuraTheme.successGreen
                                              : const Color(0xFF9CA3AF),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        ep.overview.isNotEmpty
                                            ? ep.overview
                                            : 'Episode ${ep.episodeNumber} of Season $_selectedSeason.',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFFB8BECB),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (hasEpStream && ep.isDownloadable)
                                  IconButton(
                                    onPressed: () {
                                      HapticFeedback.selectionClick();
                                      if (epDl == null) {
                                        vault.startDownload(
                                          title: widget.title,
                                          episode: ep,
                                        );
                                      } else if (!epDl.isCompleted) {
                                        vault.pauseDownload(epDl.id);
                                      }
                                    },
                                    icon: epDl != null && !epDl.isCompleted
                                        ? SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              value: epDl.progress,
                                              strokeWidth: 2.2,
                                              color:
                                                  CineAuraTheme.primaryViolet,
                                            ),
                                          )
                                        : Icon(
                                            epDl?.isCompleted == true
                                                ? Icons.check_circle_rounded
                                                : Icons
                                                    .arrow_circle_down_rounded,
                                            color: epDl?.isCompleted == true
                                                ? CineAuraTheme.successGreen
                                                : Colors.white70,
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openOfficialWatchLink() async {
    final raw = _watchProviders.watchLink.trim();
    if (raw.isEmpty) return;
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    HapticFeedback.selectionClick();
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildWatchProvidersSection() {
    final providers = _watchProviders.providers;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CineAuraTheme.smokedCharcoal,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: CineAuraTheme.primaryViolet.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified_rounded,
                size: 16,
                color: CineAuraTheme.goldHighlight,
              ),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'Where to Watch Officially',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  _watchProviders.regionCode == 'IN' ? 'India • OTT' : 'Global',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFD1D5DB),
                  ),
                ),
              ),
            ],
          ),
          if (providers.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 50,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: providers.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final p = providers[idx];
                  return GestureDetector(
                    onTap: _openOfficialWatchLink,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (p.logoUrl.isNotEmpty) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(7),
                              child: PosterImage(
                                url: p.logoUrl,
                                width: 30,
                                height: 30,
                                memCacheWidth: 92,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.name,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                p.accessType,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: CineAuraTheme.goldHighlight,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          if (_watchProviders.watchLink.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: GestureDetector(
                onTap: _openOfficialWatchLink,
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: CineAuraTheme.primaryViolet.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: CineAuraTheme.primaryViolet.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Open Official Streaming Partner',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required VoidCallback onTap,
    Color iconColor = Colors.white,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
    );
  }
  Widget _utilityPill({
    required IconData icon,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
    double? progress,
    bool active = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: active
              ? CineAuraTheme.primaryViolet.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active
                ? CineAuraTheme.primaryViolet.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (progress != null)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 2.2,
                  color: CineAuraTheme.primaryViolet,
                ),
              )
            else
              Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
