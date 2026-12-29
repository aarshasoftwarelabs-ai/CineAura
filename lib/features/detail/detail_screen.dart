import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/download_vault_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/ticket_tear_dialog.dart';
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
  List<CastMember> _cast = const [];
  bool _loadingCast = true;
  Offset _tilt = Offset.zero;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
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
    if (!mounted) return;
    setState(() {
      _cast = res.cast;
      _loadingCast = false;
    });
  }

  List<int> get _seasons {
    final set = widget.title.episodes.map((e) => e.seasonNumber).toSet().toList()
      ..sort();
    return set.isEmpty ? [1] : set;
  }

  List<EpisodeItem> get _seasonEpisodes => widget.title.episodes
      .where((e) => e.seasonNumber == _selectedSeason)
      .toList();

  AudioTrackSource get _activeAudioTrack {
    final tracks = widget.title.effectiveAudioTracks;
    return tracks[_selectedAudioIdx.clamp(0, tracks.length - 1)];
  }

  Future<void> _handleWatchTap() async {
    final prefs = PreferencesService.instance;
    if (widget.title.isUpcoming && !prefs.isTicketUnlocked(widget.title.id)) {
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

    final fallbackQuery =
        '${widget.title.title} ${widget.title.releaseYear} ${widget.title.category.label} official trailer';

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

  String _cleanMetadataSummary() {
    final parts = <String>[
      '${widget.title.releaseYear}',
      widget.title.category.label,
      if (widget.title.languageLabel.toLowerCase() !=
          widget.title.category.label.toLowerCase())
        widget.title.languageLabel,
      widget.title.durationLabel,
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
                              url: widget.title.backdropUrl,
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
                                    color: widget.title.isComingSoon
                                        ? CineAuraTheme.accentAmber.withValues(
                                            alpha: 0.2,
                                          )
                                        : Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                    border: widget.title.isComingSoon
                                        ? Border.all(
                                            color: CineAuraTheme.accentAmber
                                                .withValues(alpha: 0.6),
                                          )
                                        : null,
                                  ),
                                  child: Text(
                                    widget.title.isComingSoon
                                        ? 'COMING • ${widget.title.smartReleaseBadge}'
                                        : (widget.title.rating > 0
                                            ? '${widget.title.rating.toStringAsFixed(1)} ★'
                                            : 'RELEASED'),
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

                    if (widget.title.isComingSoon) ...[
                      _buildCountdownBanner(),
                      const SizedBox(height: 14),
                    ],

                    // Row 1: Coming Soon -> Watch Trailer + Notify Me; Released -> Watch Movie + Trailer
                    if (widget.title.isComingSoon)
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: GestureDetector(
                              onTap: _handleTrailerTap,
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  gradient: CineAuraTheme.primaryCtaGradient,
                                  borderRadius: BorderRadius.circular(99),
                                  boxShadow: [
                                    BoxShadow(
                                      color: widget.title.ambientColor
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
                                prefs.toggleReleaseAlert(widget.title.id);
                              },
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  color: alerted
                                      ? CineAuraTheme.accentAmber.withValues(
                                          alpha: 0.22,
                                        )
                                      : Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: alerted
                                        ? CineAuraTheme.goldHighlight
                                        : Colors.white.withValues(alpha: 0.2),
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
                                    const SizedBox(width: 6),
                                    Text(
                                      alerted ? 'Alert Set' : 'Notify Me',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: alerted
                                            ? CineAuraTheme.goldHighlight
                                            : Colors.white,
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
                                  gradient: CineAuraTheme.primaryCtaGradient,
                                  borderRadius: BorderRadius.circular(99),
                                  boxShadow: [
                                    BoxShadow(
                                      color: widget.title.ambientColor
                                          .withValues(alpha: 0.42),
                                      blurRadius: 22,
                                    ),
                                  ],
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      color: Colors.black,
                                      size: 20,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Watch Movie',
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
                            widget.title.isReleasedNow) ...[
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
                        if (widget.title.isReleasedNow) ...[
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

                    if (widget.title.isSeries &&
                        widget.title.episodes.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _seasons.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, idx) {
                            final s = _seasons[idx];
                            final active = s == _selectedSeason;
                            return GestureDetector(
                              onTap: () => setState(() => _selectedSeason = s),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(99),
                                  color: active
                                      ? CineAuraTheme.primaryViolet.withValues(
                                          alpha: 0.28,
                                        )
                                      : Colors.white.withValues(alpha: 0.07),
                                  border: Border.all(
                                    color: active
                                        ? CineAuraTheme.primaryViolet
                                        : Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                                child: Text(
                                  'Season $s',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Episodes (${_seasonEpisodes.length})',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ..._seasonEpisodes.map((ep) {
                        final epDl = vault.getById(
                          '${widget.title.id}_ep_${ep.id}',
                        );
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
                            onTap: () => widget.onPlay(
                              widget.title,
                              episode: ep,
                              audioTrack: _activeAudioTrack,
                            ),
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
                                          url: ep.stillUrl,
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
                                            child: const Icon(
                                              Icons.play_arrow_rounded,
                                              size: 18,
                                              color: Colors.white,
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
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${ep.runtimeMinutes}m • ${ep.fileSizeMb} MB',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF9CA3AF),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        ep.overview,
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
                                            color: CineAuraTheme.primaryViolet,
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

  Widget _buildCountdownBanner() {
    final rel = widget.title.releaseDate;
    final now = DateTime.now();
    final target = rel != null ? DateTime(rel.year, rel.month, rel.day) : now;
    final diff = target.isAfter(now) ? target.difference(now) : Duration.zero;
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final mins = diff.inMinutes % 60;
    final secs = diff.inSeconds % 60;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CineAuraTheme.smokedCharcoal,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: CineAuraTheme.accentAmber.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.event_available_rounded,
                size: 16,
                color: CineAuraTheme.goldHighlight,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  rel != null
                      ? 'RELEASING ON ${widget.title.formattedReleaseDate.toUpperCase()}'
                      : 'COMING SOON • OFFICIAL RELEASE PENDING',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: CineAuraTheme.goldHighlight,
                  ),
                ),
              ),
            ],
          ),
          if (rel != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                _countdownBox('$days'.padLeft(2, '0'), 'DAYS'),
                const SizedBox(width: 8),
                _countdownBox('$hours'.padLeft(2, '0'), 'HRS'),
                const SizedBox(width: 8),
                _countdownBox('$mins'.padLeft(2, '0'), 'MIN'),
                const SizedBox(width: 8),
                _countdownBox('$secs'.padLeft(2, '0'), 'SEC'),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _countdownBox(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: CineAuraTheme.goldHighlight,
              ),
            ),
          ],
        ),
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
