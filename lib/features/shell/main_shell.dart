import 'dart:ui';
import 'package:flutter/material.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/download_vault_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/frosted_glass_nav_bar.dart';
import '../../widgets/poster_image.dart';
import '../detail/detail_screen.dart';
import '../explore/explore_screen.dart';
import '../home/home_screen.dart';
import '../player/custom_video_player_screen.dart';
import '../player/youtube_trailer_player_screen.dart';
import '../search/search_screen.dart';
import '../vault/vault_screen.dart';

/// Main application shell hosting the 4 top-level tabs, the persistent
/// glassmorphic Mini-Player Dock, and the Frosted Glass Capsule Bottom Nav Bar.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.initialCatalog});

  final List<MediaTitle>? initialCatalog;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tabIndex = 0;
  bool _loading = true;
  List<MediaTitle> _catalog = const [];
  MiniPlayerResult? _miniPlayer;

  @override
  void initState() {
    super.initState();
    if (widget.initialCatalog != null) {
      _catalog = widget.initialCatalog!;
      _loading = false;
    } else {
      _loadCatalog();
    }
  }

  Future<void> _loadCatalog({bool forceRefresh = false}) async {
    final items = await CatalogService.instance.loadCatalog(
      forceRefresh: forceRefresh,
    );
    if (!mounted) return;
    setState(() {
      _catalog = items;
      _loading = false;
    });
  }

  void _openDetail(MediaTitle title) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 340),
        pageBuilder: (_, anim, _) => FadeTransition(
          opacity: anim,
          child: DetailScreen(
            title: title,
            onPlay: (t, {episode, audioTrack}) =>
                _launchPlayer(t, episode: episode, audioTrack: audioTrack),
          ),
        ),
      ),
    );
  }

  Future<void> _launchPlayer(
    MediaTitle title, {
    EpisodeItem? episode,
    AudioTrackSource? audioTrack,
    Duration initialPosition = Duration.zero,
    Uri? offlineUri,
  }) async {
    setState(() => _miniPlayer = null);
    final selectedTrack = audioTrack ?? title.effectiveAudioTracks.first;

    if (offlineUri == null && selectedTrack.isYoutube) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => YoutubeTrailerPlayerScreen(
            title: title,
            videoId: selectedTrack.youtubeVideoId!,
            isFullMovie: true,
            audioLabel: selectedTrack.label,
          ),
        ),
      );
      return;
    }

    final result = await Navigator.of(context).push<MiniPlayerResult>(
      MaterialPageRoute(
        builder: (_) => CustomVideoPlayerScreen(
          title: title,
          episode: episode,
          initialAudioTrack: selectedTrack,
          initialPosition: initialPosition,
          offlineUri: offlineUri,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() => _miniPlayer = result);
    }
  }

  Future<void> _playOfflineItem(
    VaultDownloadItem item,
    MediaTitle? matched,
  ) async {
    final uri = await DownloadVaultService.instance.getOfflinePlaybackUri(
      item.id,
    );
    if (uri == null || !mounted) return;
    final title = matched ??
        MediaTitle(
          id: item.titleId,
          title: item.title,
          tagline: 'Offline Encrypted Vault',
          overview: item.subtitle,
          category: MediaCategory.hollywood,
          languageLabel: item.quality,
          releaseYear: 2026,
          rating: 8.5,
          runtimeMinutes: 110,
          posterUrl: item.posterUrl,
          backdropUrl: item.posterUrl,
          ambientColor: item.ambientColor,
          genres: const ['Offline'],
          streamUrl: '',
        );
    await _launchPlayer(title, offlineUri: uri);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CineAuraTheme.obsidian,
      body: Stack(
        fit: StackFit.expand,
        children: [
          IndexedStack(
            index: _tabIndex,
            children: [
              HomeScreen(
                catalog: _catalog,
                isLoading: _loading,
                onOpenDetail: _openDetail,
                onPlayTitle: (t, {episode}) =>
                    _launchPlayer(t, episode: episode),
                onOpenNotifications: () => setState(() => _tabIndex = 1),
              ),
              ExploreScreen(
                catalog: _catalog,
                onOpenDetail: _openDetail,
                onPlayTitle: (t) => _launchPlayer(t),
              ),
              SearchScreen(
                catalog: _catalog,
                onOpenDetail: _openDetail,
                onPlayTitle: (t) => _launchPlayer(t),
              ),
              VaultScreen(
                catalog: _catalog,
                onPlayOffline: _playOfflineItem,
                onOpenDetail: _openDetail,
                onRefreshCatalog: () => _loadCatalog(forceRefresh: true),
              ),
            ],
          ),

          // Persistent Glassmorphic Mini-Player Dock above Bottom Nav
          if (_miniPlayer != null)
            Positioned(
              left: 18,
              right: 18,
              bottom: 92,
              child: GestureDetector(
                onTap: () => _launchPlayer(
                  _miniPlayer!.title,
                  episode: _miniPlayer!.episode,
                  initialPosition: _miniPlayer!.position,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: CineAuraTheme.glassFill,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _miniPlayer!.title.ambientColor.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: PosterImage(
                              url: _miniPlayer!.title.backdropUrl,
                              width: 56,
                              height: 38,
                              memCacheWidth: 200,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _miniPlayer!.episode != null
                                      ? '${_miniPlayer!.title.title} • E${_miniPlayer!.episode!.episodeNumber}'
                                      : _miniPlayer!.title.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const Text(
                                  'Tap to expand player ↑',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: CineAuraTheme.goldHighlight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.close_rounded,
                              color: Colors.white70,
                              size: 18,
                            ),
                            onPressed: () => setState(() => _miniPlayer = null),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Exact Frosted Glass Capsule Bottom Nav Bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: FrostedGlassNavBar(
                currentIndex: _tabIndex,
                onTap: (idx) => setState(() => _tabIndex = idx),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
