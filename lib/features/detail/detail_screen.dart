import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/download_vault_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/ticket_tear_dialog.dart';

/// Movie & Web Series Detail Screen with Spatial Hero Card Morph,
/// interactive holographic tilt backdrop, live Download progress ring,
/// Rive-style watchlist/notify toggles, and Season/Episode drawer.
class DetailScreen extends StatefulWidget {
  const DetailScreen({
    super.key,
    required this.title,
    required this.onPlay,
  });

  final MediaTitle title;
  final void Function(MediaTitle title, {EpisodeItem? episode}) onPlay;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  int _selectedSeason = 1;
  Offset _tilt = Offset.zero;

  List<int> get _seasons {
    final set = widget.title.episodes.map((e) => e.seasonNumber).toSet().toList()
      ..sort();
    return set.isEmpty ? [1] : set;
  }

  List<EpisodeItem> get _seasonEpisodes => widget.title.episodes
      .where((e) => e.seasonNumber == _selectedSeason)
      .toList();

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
    );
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
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${widget.title.rating} ★',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: CineAuraTheme.goldHighlight,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${widget.title.releaseYear} • ${widget.title.languageLabel} • ${widget.title.category.label} • ${widget.title.durationLabel}',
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
                    // Primary Action Bar
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: _handleWatchTap,
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              decoration: BoxDecoration(
                                gradient: CineAuraTheme.primaryCtaGradient,
                                borderRadius: BorderRadius.circular(99),
                                boxShadow: [
                                  BoxShadow(
                                    color: widget.title.ambientColor.withValues(
                                      alpha: 0.42,
                                    ),
                                    blurRadius: 22,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.play_arrow_rounded,
                                    color: Colors.black,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    widget.title.isUpcoming &&
                                            !prefs.isTicketUnlocked(
                                              widget.title.id,
                                            )
                                        ? 'Tear Premiere Ticket'
                                        : 'Watch Now',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                      color: Colors.black,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (widget.title.isDownloadable)
                          _DownloadRingButton(
                            item: dlItem,
                            sizeLabel: '${widget.title.fileSizeMb} MB',
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              if (dlItem == null) {
                                vault.startDownload(title: widget.title);
                              } else if (dlItem.isPaused) {
                                vault.resumeDownload(widget.title);
                              } else if (!dlItem.isCompleted) {
                                vault.pauseDownload(dlItem.id);
                              } else {
                                widget.onPlay(widget.title);
                              }
                            },
                          ),
                        const SizedBox(width: 8),
                        _circleButton(
                          icon: inList
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          iconColor:
                              inList ? const Color(0xFFF43F5E) : Colors.white,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            prefs.toggleWatchlist(widget.title.id);
                          },
                        ),
                        const SizedBox(width: 8),
                        _circleButton(
                          icon: alerted
                              ? Icons.notifications_active_rounded
                              : Icons.notifications_none_rounded,
                          iconColor: alerted
                              ? CineAuraTheme.goldHighlight
                              : Colors.white,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            prefs.toggleReleaseAlert(widget.title.id);
                          },
                        ),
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
                            onTap: () =>
                                widget.onPlay(widget.title, episode: ep),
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
}

class _DownloadRingButton extends StatelessWidget {
  const _DownloadRingButton({
    required this.item,
    required this.sizeLabel,
    required this.onTap,
  });

  final VaultDownloadItem? item;
  final String sizeLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final completed = item?.isCompleted ?? false;
    final active = item != null && !completed;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              shape: BoxShape.circle,
              border: Border.all(
                color: completed
                    ? CineAuraTheme.successGreen
                    : Colors.white.withValues(alpha: 0.2),
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (active)
                  SizedBox(
                    width: 42,
                    height: 42,
                    child: CircularProgressIndicator(
                      value: item!.progress,
                      strokeWidth: 2.6,
                      color: CineAuraTheme.primaryViolet,
                    ),
                  ),
                Icon(
                  completed
                      ? Icons.check_rounded
                      : (active && !item!.isPaused
                          ? Icons.pause_rounded
                          : Icons.download_rounded),
                  size: 20,
                  color: completed ? CineAuraTheme.successGreen : Colors.white,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          completed
              ? 'Saved'
              : (active ? '${(item!.progress * 100).round()}%' : sizeLabel),
          style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF)),
        ),
      ],
    );
  }
}
