import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/device_controls_service.dart';
import '../../core/services/local_media_service.dart';
import '../../core/services/preferences_service.dart';
import '../../models/media_title.dart';
import 'youtube_trailer_player_screen.dart';

enum VideoFitMode {
  fit('Fit', 'Original Ratio'),
  fill('Fill', 'Full Screen Crop'),
  stretch('Stretch', 'Stretch to Screen'),
  wide16x9('16:9', '16:9 Cinema'),
  zoom125('1.25x', '1.25x Zoom');

  const VideoFitMode(this.label, this.description);
  final String label;
  final String description;
}

class HlsQualityVariant {
  const HlsQualityVariant({
    required this.label,
    required this.height,
    required this.bandwidth,
    required this.url,
  });

  final String label;
  final int height;
  final int bandwidth;
  final String url;
}

enum _GestureMode {
  none,
  horizontalSeek,
  verticalBrightness,
  verticalVolume,
  pinchZoom,
}

class MiniPlayerResult {
  const MiniPlayerResult({
    required this.title,
    this.episode,
    required this.position,
  });

  final MediaTitle title;
  final EpisodeItem? episode;
  final Duration position;
}

/// Parses an HLS master playlist string into sorted quality variants (highest first)
/// so multi-bitrate streams automatically start at the sharpest HD/4K rendition
/// instead of blurry 360p startup fragments.
List<HlsQualityVariant> parseHlsQualityVariants(
  String masterPlaylistBody,
  Uri masterUri,
) {
  final lines = masterPlaylistBody.split(RegExp(r'\r?\n'));
  final variants = <HlsQualityVariant>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;

    final bwMatch = RegExp(r'BANDWIDTH=(\d+)').firstMatch(line);
    final resMatch = RegExp(r'RESOLUTION=(\d+)x(\d+)').firstMatch(line);
    final bw = int.tryParse(bwMatch?.group(1) ?? '') ?? 0;
    final h = int.tryParse(resMatch?.group(2) ?? '') ?? 0;

    String? nextUrlLine;
    for (var j = i + 1; j < lines.length; j++) {
      final candidate = lines[j].trim();
      if (candidate.isEmpty) continue;
      if (!candidate.startsWith('#')) {
        nextUrlLine = candidate;
        break;
      }
    }
    if (nextUrlLine == null) continue;
    final resolved = masterUri.resolve(nextUrlLine).toString();
    final label = h >= 2160
        ? '4K ${h}p'
        : (h > 0 ? '${h}p' : '${(bw / 1000).round()}kbps');
    variants.add(
      HlsQualityVariant(
        label: label,
        height: h,
        bandwidth: bw,
        url: resolved,
      ),
    );
  }
  variants.sort((a, b) {
    final cmpH = b.height.compareTo(a.height);
    return cmpH != 0 ? cmpH : b.bandwidth.compareTo(a.bandwidth);
  });
  return variants;
}

/// Custom landscape OTT Video Player powered by media_kit (libmpv/FFmpeg)
/// in Minimalist Director's Cut White UI, supporting sharp hardware-decoded
/// 1080p/4K MP4, MKV, HEVC/x265, and HLS highest-quality locking.
class CustomVideoPlayerScreen extends StatefulWidget {
  const CustomVideoPlayerScreen({
    super.key,
    required this.title,
    this.episode,
    this.initialAudioTrack,
    this.initialPosition = Duration.zero,
    this.offlineUri,
  });

  final MediaTitle title;
  final EpisodeItem? episode;
  final AudioTrackSource? initialAudioTrack;
  final Duration initialPosition;
  final Uri? offlineUri;

  @override
  State<CustomVideoPlayerScreen> createState() =>
      _CustomVideoPlayerScreenState();
}

class _CustomVideoPlayerScreenState extends State<CustomVideoPlayerScreen> {
  Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription> _subs = [];

  bool _initializing = true;
  bool _isReady = false;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = const Duration(minutes: 1);
  String? _error;

  late AudioTrackSource _currentAudio;
  List<HlsQualityVariant> _hlsVariants = const [];
  HlsQualityVariant? _selectedVariant;
  bool _showQualityMenu = false;

  bool _showControls = true;
  bool _showScreenMenu = false;
  bool _isLocked = false;
  bool _cinemaDim = false;
  double _playbackSpeed = 1.0;
  double _brightness = 0.75;
  double _volume = 0.82;
  VideoFitMode _fitMode = VideoFitMode.fit;
  double _pinchScale = 1.0;
  double _basePinchScale = 1.0;
  String? _screenModeBanner;
  bool _showBrightnessHud = false;
  bool _showVolumeHud = false;
  String? _seekRippleText;
  bool _seekRippleLeft = false;

  _GestureMode _gestureMode = _GestureMode.none;
  double _accumDx = 0.0;
  double _accumDy = 0.0;
  bool _isHorizontalSwiping = false;
  int _swipeStartSec = 0;
  int _swipeTargetSec = 0;
  int _swipeDeltaSec = 0;

  bool _isScrubbing = false;
  double _scrubSeconds = 0.0;
  Timer? _hideTimer;
  Timer? _bannerTimer;
  int _lastSavedProgressSec = -10;
  bool _retriedFreshUrl = false;
  String _activePlaybackUrl = '';

  @override
  void initState() {
    super.initState();
    _fitMode = _fitModeFromPref(PreferencesService.instance.defaultScreenFit);
    _currentAudio =
        widget.initialAudioTrack ?? widget.title.effectiveAudioTracks.first;
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    DeviceControlsService.setCutoutMode(true);
    _syncInitialDeviceLevels();
    _initPlayer();
  }

  Future<void> _syncInitialDeviceLevels() async {
    final results = await Future.wait([
      DeviceControlsService.getBrightness(),
      DeviceControlsService.getVolume(),
    ]);
    if (!mounted) return;
    setState(() {
      _brightness = results[0];
      _volume = results[1];
    });
  }

  Future<Uri> _resolveBestStreamUri(Uri originalUri) async {
    final lowerPath = originalUri.path.toLowerCase();
    if (!lowerPath.contains('.m3u8')) {
      return originalUri;
    }
    try {
      final resp = await Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          headers: const {'User-Agent': 'CineAura-Player/1.0'},
        ),
      ).get<String>(originalUri.toString());
      final body = resp.data ?? '';
      if (body.contains('#EXT-X-STREAM-INF:')) {
        final variants = parseHlsQualityVariants(body, originalUri);
        if (variants.isNotEmpty) {
          _hlsVariants = variants;
          // Auto-select the sharpest variant so 720p/1080p/4K starts immediately.
          final best = _selectedVariant ?? variants.first;
          _selectedVariant = best;
          return Uri.parse(best.url);
        }
      }
    } catch (_) {
      // Keep originalUri when master fetch fails/times out.
    }
    return originalUri;
  }

  Future<void> _clearSubscriptions() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }

  Future<void> _initPlayer({
    Duration? seekAt,
    String? overrideStreamUrl,
  }) async {
    try {
      Uri playbackUri;
      if (overrideStreamUrl != null) {
        playbackUri = Uri.parse(overrideStreamUrl);
      } else if (widget.offlineUri != null) {
        playbackUri = widget.offlineUri!;
      } else {
        var fallbackUrl = _currentAudio.streamUrl.isNotEmpty
            ? _currentAudio.streamUrl
            : (widget.episode?.streamUrl ?? widget.title.streamUrl);
        if (widget.title.id.startsWith('sb_') &&
            _currentAudio.streamUrl == widget.title.streamUrl) {
          final freshUrl = await CatalogService.instance
              .fetchFreshStreamUrl(
                widget.title.id,
                episodeId: widget.episode?.id,
              )
              .timeout(const Duration(milliseconds: 2200), onTimeout: () => null);
          if (freshUrl != null && freshUrl.isNotEmpty) {
            fallbackUrl = freshUrl;
          }
        }
        if (fallbackUrl.trim().isEmpty) {
          if (!mounted) return;
          setState(() {
            _error =
                'Full movie video is not uploaded yet. Watch the Official Trailer from the movie page!';
            _initializing = false;
          });
          return;
        }
        playbackUri = Uri.parse(fallbackUrl.trim());
        playbackUri = await _resolveBestStreamUri(playbackUri);
      }

      await _clearSubscriptions();
      final prevPlayer = _player;
      _activePlaybackUrl = playbackUri.toString();

      final player = Player(
        configuration: const PlayerConfiguration(
          bufferSize: 64 * 1024 * 1024,
          logLevel: MPVLogLevel.warn,
        ),
      );
      final platform = player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty('hwdec', 'auto-safe');
        await platform.setProperty('scale', 'spline36');
        await platform.setProperty('cscale', 'spline36');
        await platform.setProperty('hls-bitrate', 'max');
        await platform.setProperty('tls-verify', 'no');
        await platform.setProperty(
          'user-agent',
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
        );
        await platform.setProperty('network-timeout', '30');
        await platform.setProperty(
          'stream-lavf-o',
          'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5',
        );
      }

      String lastLogErr = '';
      _subs.add(
        player.stream.log.listen((log) {
          if (log.level == 'error' || log.level == 'fatal') {
            lastLogErr = log.text.trim();
          }
        }),
      );

      final videoController = VideoController(
        player,
        configuration: const VideoControllerConfiguration(
          enableHardwareAcceleration: true,
        ),
      );

      _subs.add(
        player.stream.playing.listen((playing) {
          if (!mounted) return;
          setState(() => _isPlaying = playing);
        }),
      );
      _subs.add(
        player.stream.duration.listen((dur) {
          if (!mounted) return;
          setState(() {
            if (dur > Duration.zero) {
              _duration = dur;
              _isReady = true;
            }
          });
        }),
      );
      _subs.add(
        player.stream.position.listen((pos) {
          if (!mounted) return;
          _position = pos;
          if (_duration.inSeconds > 0 &&
              (pos.inSeconds - _lastSavedProgressSec).abs() >= 4) {
            _lastSavedProgressSec = pos.inSeconds;
            final frac = pos.inSeconds / _duration.inSeconds;
            PreferencesService.instance.saveProgress(widget.title.id, frac);
            if (widget.title.id.startsWith('local_')) {
              LocalMediaService.instance.savePlaybackPosition(
                widget.title.id,
                pos,
              );
            }
          }
          setState(() {});
        }),
      );
      _subs.add(
        player.stream.error.listen((err) async {
          if (!mounted || err.trim().isEmpty) return;
          if (!_retriedFreshUrl && widget.title.id.startsWith('sb_')) {
            _retriedFreshUrl = true;
            final fresh = await CatalogService.instance.fetchFreshStreamUrl(
              widget.title.id,
              episodeId: widget.episode?.id,
            );
            if (!mounted) return;
            if (fresh != null &&
                fresh.isNotEmpty &&
                fresh != _activePlaybackUrl) {
              setState(() => _initializing = true);
              await _initPlayer(seekAt: _position, overrideStreamUrl: fresh);
              return;
            }
          }
          if (!mounted) return;
          setState(() {
            final extra = lastLogErr.isNotEmpty ? ' ($lastLogErr)' : '';
            _error = err.contains('404') || err.contains('Source error')
                ? 'Video source is still uploading or unavailable (404). Verify the stream URL is live.'
                : 'Stream error: $err$extra';
            _initializing = false;
          });
        }),
      );

      await player.open(
        Media(
          playbackUri.toString(),
          httpHeaders: playbackUri.scheme.startsWith('http')
              ? const {
                  'User-Agent':
                      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
                }
              : null,
        ),
        play: true,
      );
      await player.setVolume(_volume <= 0.01 ? 0.0 : 100.0);
      await player.setRate(_playbackSpeed);

      final targetPos = seekAt ?? widget.initialPosition;
      if (targetPos > Duration.zero) {
        await player.seek(targetPos);
      }

      if (!mounted) {
        await player.dispose();
        return;
      }
      setState(() {
        _player = player;
        _videoController = videoController;
        _initializing = false;
        _isReady = true;
      });
      await prevPlayer?.dispose();
      _scheduleAutoHide();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final rawErr = e.toString();
        _error = rawErr.contains('Source error') || rawErr.contains('404')
            ? 'Video source is still uploading or unavailable (404 / Source error). Verify the Gcore video status is "ready".'
            : 'Unable to load stream: $rawErr';
        _initializing = false;
      });
    }
  }

  Future<void> _handleRetry() async {
    HapticFeedback.selectionClick();
    setState(() {
      _error = null;
      _initializing = true;
      _retriedFreshUrl = false;
    });
    String? fresh;
    if (widget.title.id.startsWith('sb_')) {
      fresh = await CatalogService.instance
          .fetchFreshStreamUrl(
            widget.title.id,
            episodeId: widget.episode?.id,
          )
          .timeout(const Duration(seconds: 4), onTimeout: () => null);
    }
    if (!mounted) return;
    await _initPlayer(
      seekAt: _position > Duration.zero ? _position : null,
      overrideStreamUrl: (fresh != null && fresh.isNotEmpty) ? fresh : null,
    );
  }

  Future<void> _switchAudioTrack() async {
    final player = _player;
    final embeddedTracks = (player?.state.tracks.audio ?? const [])
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    final tracks = widget.title.effectiveAudioTracks;

    if (tracks.length > 1) {
      HapticFeedback.selectionClick();
      final curIdx = tracks.indexWhere(
        (t) => t.languageCode == _currentAudio.languageCode,
      );
      final next = tracks[(curIdx + 1) % tracks.length];
      final pos = _position;
      setState(() {
        _currentAudio = next;
        _selectedVariant = null;
        _hlsVariants = const [];
        _initializing = true;
      });
      await _initPlayer(seekAt: pos);
      return;
    }

    if (player != null && embeddedTracks.length > 1) {
      HapticFeedback.selectionClick();
      final curId = player.state.track.audio.id;
      final curIdx = embeddedTracks.indexWhere((t) => t.id == curId);
      final nextTrack = embeddedTracks[(curIdx + 1) % embeddedTracks.length];
      await player.setAudioTrack(nextTrack);
      final trackName = nextTrack.title ?? nextTrack.language ?? 'Track ${nextTrack.id}';
      _showScreenBanner('Audio • $trackName');
      setState(() {});
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Audio locked to ${_currentAudio.label}')),
    );
  }

  Future<void> _selectHlsVariant(HlsQualityVariant variant) async {
    HapticFeedback.selectionClick();
    final pos = _position;
    setState(() {
      _selectedVariant = variant;
      _showQualityMenu = false;
      _initializing = true;
    });
    _showScreenBanner('Quality • ${variant.label}');
    await _initPlayer(seekAt: pos, overrideStreamUrl: variant.url);
  }

  @override
  void dispose() {
    if (widget.title.id.startsWith('local_') && _position > Duration.zero) {
      unawaited(
        LocalMediaService.instance.savePlaybackPosition(
          widget.title.id,
          _position,
        ),
      );
    }
    _hideTimer?.cancel();
    _bannerTimer?.cancel();
    unawaited(_clearSubscriptions());
    unawaited(_player?.dispose());
    DeviceControlsService.resetBrightness();
    DeviceControlsService.setCutoutMode(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _isPlaying && !_isLocked) {
        setState(() {
          _showControls = false;
          _showScreenMenu = false;
          _showQualityMenu = false;
        });
      }
    });
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
      if (!_showControls) {
        _showScreenMenu = false;
        _showQualityMenu = false;
      }
    });
    if (_showControls) _scheduleAutoHide();
  }

  void _showScreenBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _screenModeBanner = text);
    _bannerTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _screenModeBanner = null);
    });
  }

  VideoFitMode _fitModeFromPref(String raw) {
    for (final m in VideoFitMode.values) {
      if (m.name == raw) return m;
    }
    return VideoFitMode.fit;
  }

  void _selectFitMode(VideoFitMode mode) {
    HapticFeedback.selectionClick();
    setState(() {
      _fitMode = mode;
      _pinchScale = 1.0;
      _showScreenMenu = false;
    });
    _showScreenBanner('Screen • ${mode.label} (${mode.description})');
    _scheduleAutoHide();
  }

  Widget _buildAdjustedVideoSurface(VideoController vc) {
    final BoxFit boxFit;
    double? aspectRatio;
    double baseScale = 1.0;

    switch (_fitMode) {
      case VideoFitMode.fit:
        boxFit = BoxFit.contain;
      case VideoFitMode.fill:
        boxFit = BoxFit.cover;
      case VideoFitMode.stretch:
        boxFit = BoxFit.fill;
      case VideoFitMode.wide16x9:
        boxFit = BoxFit.fill;
        aspectRatio = 16 / 9;
      case VideoFitMode.zoom125:
        boxFit = BoxFit.contain;
        baseScale = 1.25;
    }

    final videoWidget = Video(
      controller: vc,
      controls: NoVideoControls,
      fit: boxFit,
      aspectRatio: aspectRatio,
      filterQuality: FilterQuality.high,
      wakelock: true,
    );

    final effectiveScale = baseScale * _pinchScale;
    return SizedBox.expand(
      child: ClipRect(
        child: (effectiveScale - 1.0).abs() > 0.01
            ? Transform.scale(scale: effectiveScale, child: videoWidget)
            : videoWidget,
      ),
    );
  }

  Future<void> _seekBy(int seconds, {required bool leftSide}) async {
    final player = _player;
    if (player == null || !_isReady) return;
    HapticFeedback.lightImpact();
    final target = _position + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > _duration ? _duration : target);
    await player.seek(clamped);
    setState(() {
      _seekRippleLeft = leftSide;
      _seekRippleText = seconds < 0 ? '-10s' : '+10s';
    });
    Future.delayed(const Duration(milliseconds: 520), () {
      if (mounted) setState(() => _seekRippleText = null);
    });
  }

  String _chapterLabelFor(int sec) {
    final chapters = widget.title.chapters;
    if (chapters.isEmpty) return _formatDuration(Duration(seconds: sec));
    var label = chapters.first.title;
    for (final c in chapters) {
      if (sec >= c.startSeconds) label = c.title;
    }
    return '${_formatDuration(Duration(seconds: sec))} • $label';
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      return '${d.inHours}:$mins:$secs';
    }
    return '$mins:$secs';
  }

  String _metadataSubtitle() {
    final resH = _player?.state.height;
    final parts = <String>[
      '${widget.title.releaseYear}',
      if (widget.title.languageLabel.isNotEmpty) widget.title.languageLabel,
      if (resH != null && resH >= 360) '${resH}p',
      widget.title.durationLabel,
    ];
    return parts.join('  •  ');
  }

  @override
  Widget build(BuildContext context) {
    final vc = _videoController;
    final player = _player;
    final initialized = vc != null && player != null && _isReady;
    final position = _position;
    final duration = _duration.inSeconds > 0 ? _duration : const Duration(minutes: 1);
    final totalSecs = duration.inSeconds.clamp(1, 999999).toDouble();
    final currentSecs = _isHorizontalSwiping
        ? _swipeTargetSec.toDouble().clamp(0.0, totalSecs)
        : (_isScrubbing
              ? _scrubSeconds.clamp(0.0, totalSecs)
              : position.inSeconds.clamp(0, totalSecs.toInt()).toDouble());

    final introStart = widget.episode?.introStartSec ?? 4;
    final introEnd = widget.episode?.introEndSec ?? 16;
    final showSkipIntro =
        initialized &&
        position.inSeconds >= introStart &&
        position.inSeconds <= introEnd;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: _initializing
                ? const CircularProgressIndicator(color: Colors.white)
                : _error != null
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF14151B),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            color: Colors.white,
                            size: 36,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              OutlinedButton(
                                onPressed: () => Navigator.of(context).pop(),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: const Text('Go Back'),
                              ),
                              ElevatedButton.icon(
                                onPressed: () async {
                                  final trailerKey = await CatalogService.instance
                                      .fetchTmdbTrailerKey(widget.title);
                                  if (!context.mounted) return;
                                  final query =
                                      widget.title.officialTrailerSearchQuery;
                                  await Navigator.of(context).pushReplacement(
                                    MaterialPageRoute(
                                      builder: (_) => YoutubeTrailerPlayerScreen(
                                        title: widget.title,
                                        videoId: trailerKey,
                                        fallbackSearchQuery: query,
                                        isFullMovie: false,
                                        audioLabel: _currentAudio.label,
                                      ),
                                    ),
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: Colors.black,
                                ),
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 18,
                                ),
                                label: const Text('Watch Trailer'),
                              ),
                              OutlinedButton(
                                onPressed: _handleRetry,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : (vc != null
                    ? _buildAdjustedVideoSurface(vc)
                    : const SizedBox.shrink()),
          ),

          if (_cinemaDim && _error == null)
            IgnorePointer(
              child: Container(color: Colors.black.withValues(alpha: 0.18)),
            ),

          // Gesture Layer: Left Brightness / Right Volume / Horizontal Swipe Seek / Pinch Zoom / Double-Tap
          if (!_isLocked && _error == null && PreferencesService.instance.swipeGesturesEnabled)
            LayoutBuilder(
              builder: (context, constraints) {
                final halfWidth = constraints.maxWidth / 2;
                return GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleControls,
                  onDoubleTapDown: (d) {
                    final left = d.localPosition.dx < halfWidth;
                    _seekBy(left ? -10 : 10, leftSide: left);
                  },
                  onDoubleTap: () {},
                  onScaleStart: (d) {
                    _basePinchScale = _pinchScale;
                    _accumDx = 0.0;
                    _accumDy = 0.0;
                    _gestureMode = d.pointerCount >= 2
                        ? _GestureMode.pinchZoom
                        : _GestureMode.none;
                    _swipeStartSec = position.inSeconds;
                    _swipeTargetSec = _swipeStartSec;
                    _swipeDeltaSec = 0;
                  },
                  onScaleUpdate: (d) async {
                    if (d.pointerCount >= 2 ||
                        _gestureMode == _GestureMode.pinchZoom ||
                        (d.scale - 1.0).abs() > 0.04) {
                      final nextZoom =
                          (_basePinchScale * d.scale).clamp(1.0, 2.5);
                      setState(() {
                        _gestureMode = _GestureMode.pinchZoom;
                        _showBrightnessHud = false;
                        _showVolumeHud = false;
                        _isHorizontalSwiping = false;
                        _pinchScale = nextZoom;
                        _screenModeBanner =
                            'Zoom ${nextZoom.toStringAsFixed(2)}x';
                      });
                      return;
                    }

                    final dx = d.focalPointDelta.dx;
                    final dy = d.focalPointDelta.dy;
                    _accumDx += dx;
                    _accumDy += dy;

                    if (_gestureMode == _GestureMode.none) {
                      if (_accumDx.abs() < 6 && _accumDy.abs() < 6) return;
                      if (_accumDx.abs() > _accumDy.abs()) {
                        _gestureMode = _GestureMode.horizontalSeek;
                      } else {
                        _gestureMode = d.localFocalPoint.dx < halfWidth
                            ? _GestureMode.verticalBrightness
                            : _GestureMode.verticalVolume;
                      }
                    }

                    if (_gestureMode == _GestureMode.horizontalSeek) {
                      if (!initialized) return;
                      final deltaSec = (_accumDx * 0.35).round();
                      final target = (_swipeStartSec + deltaSec)
                          .clamp(0, duration.inSeconds.clamp(1, 999999));
                      setState(() {
                        _isHorizontalSwiping = true;
                        _swipeTargetSec = target;
                        _swipeDeltaSec = target - _swipeStartSec;
                      });
                    } else if (_gestureMode ==
                        _GestureMode.verticalBrightness) {
                      final nextBright =
                          (_brightness - dy * 0.0045).clamp(0.01, 1.0);
                      setState(() {
                        _showBrightnessHud = true;
                        _showVolumeHud = false;
                        _brightness = nextBright;
                      });
                      await DeviceControlsService.setBrightness(nextBright);
                    } else if (_gestureMode == _GestureMode.verticalVolume) {
                      final nextVol = (_volume - dy * 0.0045).clamp(0.0, 1.0);
                      setState(() {
                        _showVolumeHud = true;
                        _showBrightnessHud = false;
                        _volume = nextVol;
                      });
                      await DeviceControlsService.setVolume(nextVol);
                      await _player?.setVolume(
                        nextVol <= 0.01 ? 0.0 : 100.0,
                      );
                    }
                  },
                  onScaleEnd: (_) async {
                    if (_gestureMode == _GestureMode.pinchZoom) {
                      _showScreenBanner(
                        'Zoom ${_pinchScale.toStringAsFixed(2)}x',
                      );
                    } else if (_gestureMode == _GestureMode.horizontalSeek &&
                        _isHorizontalSwiping &&
                        initialized) {
                      final target = _swipeTargetSec;
                      setState(() => _isHorizontalSwiping = false);
                      await player.seek(Duration(seconds: target));
                    }
                    _gestureMode = _GestureMode.none;
                    if (_showBrightnessHud || _showVolumeHud) {
                      setState(() {
                        _showBrightnessHud = false;
                        _showVolumeHud = false;
                      });
                    }
                  },
                );
              },
            )
          else
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleControls,
            ),

          if (_isHorizontalSwiping)
            Align(
              alignment: const Alignment(0, -0.34),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _swipeDeltaSec >= 0
                          ? Icons.fast_forward_rounded
                          : Icons.fast_rewind_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_formatDuration(Duration(seconds: _swipeTargetSec))}  (${_swipeDeltaSec >= 0 ? '+${_swipeDeltaSec}s' : '${_swipeDeltaSec}s'})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_seekRippleText != null && !_isHorizontalSwiping)
            Align(
              alignment: _seekRippleLeft
                  ? const Alignment(-0.55, 0)
                  : const Alignment(0.55, 0),
              child: Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.black.withValues(alpha: 0.55),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _seekRippleText!,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

          if ((_showControls && !_isLocked && _error == null) ||
              _showBrightnessHud)
            _edgeHairlineHud(
              alignment: Alignment.centerLeft,
              value: _brightness,
              label: '${(_brightness * 100).round().clamp(0, 100)}%',
              textOnRight: true,
              emphasized: _showBrightnessHud,
            ),
          if ((_showControls && !_isLocked && _error == null) ||
              _showVolumeHud)
            _edgeHairlineHud(
              alignment: Alignment.centerRight,
              value: _volume,
              label: '${(_volume * 100).round().clamp(0, 100)}%',
              textOnRight: false,
              emphasized: _showVolumeHud,
            ),

          if (_screenModeBanner != null)
            Align(
              alignment: const Alignment(0, -0.58),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  _screenModeBanner!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

          if (_showControls)
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.22, 0.76, 1.0],
                  colors: [
                    Color(0xB3000000),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xCC000000),
                  ],
                ),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          if (!_isLocked)
                            IconButton(
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                color: Colors.white,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.episode != null
                                      ? 'S${widget.episode!.seasonNumber} E${widget.episode!.episodeNumber} • ${widget.episode!.title}'
                                      : widget.title.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _metadataSubtitle(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.72),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!_isLocked) ...[
                            IconButton(
                              tooltip: _cinemaDim ? 'Dim: ON' : 'Dim: OFF',
                              icon: Icon(
                                _cinemaDim
                                    ? Icons.brightness_4_rounded
                                    : Icons.brightness_6_outlined,
                                color: Colors.white.withValues(
                                  alpha: _cinemaDim ? 1.0 : 0.85,
                                ),
                                size: 21,
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                setState(() => _cinemaDim = !_cinemaDim);
                                _scheduleAutoHide();
                              },
                            ),
                            IconButton(
                              tooltip: 'Mini Player',
                              icon: Icon(
                                Icons.picture_in_picture_alt_rounded,
                                color: Colors.white.withValues(alpha: 0.85),
                                size: 21,
                              ),
                              onPressed: () {
                                Navigator.of(context).pop(
                                  MiniPlayerResult(
                                    title: widget.title,
                                    episode: widget.episode,
                                    position: position,
                                  ),
                                );
                              },
                            ),
                          ],
                          IconButton(
                            tooltip: _isLocked ? 'Unlock' : 'Lock',
                            icon: Icon(
                              _isLocked
                                  ? Icons.lock_rounded
                                  : Icons.lock_outline_rounded,
                              color: Colors.white,
                              size: 21,
                            ),
                            onPressed: () =>
                                setState(() => _isLocked = !_isLocked),
                          ),
                        ],
                      ),

                      if (!_isLocked && initialized && _error == null)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            player.playOrPause();
                            _scheduleAutoHide();
                          },
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.65),
                                width: 1.4,
                              ),
                            ),
                            child: Icon(
                              _isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 34,
                              color: Colors.white,
                            ),
                          ),
                        )
                      else
                        const SizedBox.shrink(),

                      if (!_isLocked)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_isScrubbing || showSkipIntro)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    if (_isScrubbing)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.72,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: 0.45,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          _chapterLabelFor(
                                            _scrubSeconds.round(),
                                          ),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      )
                                    else
                                      const SizedBox.shrink(),
                                    if (showSkipIntro)
                                      GestureDetector(
                                        onTap: () async {
                                          HapticFeedback.mediumImpact();
                                          await player.seek(
                                            Duration(seconds: introEnd + 1),
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 13,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(
                                              alpha: 0.68,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              99,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.7,
                                              ),
                                            ),
                                          ),
                                          child: const Text(
                                            'Skip Intro →',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (_showScreenMenu)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.85,
                                        ),
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.35,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ...VideoFitMode.values.map((mode) {
                                            final active =
                                                _fitMode == mode &&
                                                (_pinchScale - 1.0).abs() <
                                                    0.02;
                                            return Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 3,
                                              ),
                                              child: GestureDetector(
                                                onTap: () =>
                                                    _selectFitMode(mode),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 11,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: active
                                                        ? Colors.white
                                                        : Colors.transparent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      99,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    mode.label,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: active
                                                          ? Colors.black
                                                          : Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          }),
                                          if ((_pinchScale - 1.0).abs() >=
                                              0.02)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                left: 4,
                                              ),
                                              child: GestureDetector(
                                                onTap: () =>
                                                    _selectFitMode(_fitMode),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.16,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      99,
                                                    ),
                                                  ),
                                                  child: const Text(
                                                    'Reset Zoom',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Colors.white,
                                                    ),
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
                            if (_showQualityMenu && _hlsVariants.length > 1)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.85,
                                        ),
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.35,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: _hlsVariants.map((variant) {
                                          final active =
                                              _selectedVariant?.url ==
                                                  variant.url;
                                          return Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 3,
                                            ),
                                            child: GestureDetector(
                                              onTap: () =>
                                                  _selectHlsVariant(variant),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 11,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: active
                                                      ? Colors.white
                                                      : Colors.transparent,
                                                  borderRadius:
                                                      BorderRadius.circular(99),
                                                ),
                                                child: Text(
                                                  variant.label,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: active
                                                        ? Colors.black
                                                        : Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            SizedBox(
                              height: 28,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  IgnorePointer(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: CustomPaint(
                                        size: const Size(double.infinity, 10),
                                        painter: _TimelineTicksPainter(),
                                      ),
                                    ),
                                  ),
                                  SliderTheme(
                                    data: SliderThemeData(
                                      trackHeight: 2.0,
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                        overlayRadius: 14,
                                      ),
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6,
                                      ),
                                      activeTrackColor: Colors.white,
                                      inactiveTrackColor: Colors.white
                                          .withValues(alpha: 0.28),
                                      thumbColor: Colors.white,
                                      overlayColor: Colors.white.withValues(
                                        alpha: 0.14,
                                      ),
                                    ),
                                    child: Slider(
                                      min: 0,
                                      max: totalSecs,
                                      value: currentSecs,
                                      onChangeStart: (v) {
                                        setState(() {
                                          _isScrubbing = true;
                                          _scrubSeconds = v;
                                        });
                                      },
                                      onChanged: (v) {
                                        setState(() => _scrubSeconds = v);
                                      },
                                      onChangeEnd: (v) async {
                                        await player?.seek(
                                          Duration(seconds: v.round()),
                                        );
                                        setState(() => _isScrubbing = false);
                                        _scheduleAutoHide();
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: [
                                        _hudPill(
                                          label: (_pinchScale - 1.0).abs() >=
                                                  0.02
                                              ? 'Screen • ${_pinchScale.toStringAsFixed(1)}x'
                                              : 'Screen • ${_fitMode.label}',
                                          active: _showScreenMenu ||
                                              _fitMode != VideoFitMode.fit ||
                                              (_pinchScale - 1.0).abs() >= 0.02,
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            setState(() {
                                              _showScreenMenu =
                                                  !_showScreenMenu;
                                              if (_showScreenMenu) {
                                                _showQualityMenu = false;
                                              }
                                            });
                                            _scheduleAutoHide();
                                          },
                                        ),
                                        if (_hlsVariants.length > 1) ...[
                                          const SizedBox(width: 8),
                                          _hudPill(
                                            label:
                                                'Quality • ${_selectedVariant?.label ?? _hlsVariants.first.label}',
                                            active: _showQualityMenu,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                _showQualityMenu =
                                                    !_showQualityMenu;
                                                if (_showQualityMenu) {
                                                  _showScreenMenu = false;
                                                }
                                              });
                                              _scheduleAutoHide();
                                            },
                                          ),
                                        ],
                                        const SizedBox(width: 8),
                                        _hudPill(
                                          label: 'Speed • ${_playbackSpeed}x',
                                          active: _playbackSpeed != 1.0,
                                          onTap: () async {
                                            const speeds = [
                                              1.0,
                                              1.25,
                                              1.5,
                                              2.0,
                                              0.75,
                                            ];
                                            final next = speeds[(speeds.indexOf(
                                                      _playbackSpeed,
                                                    ) +
                                                    1) %
                                                speeds.length];
                                            setState(
                                              () => _playbackSpeed = next,
                                            );
                                            await player?.setRate(next);
                                            _scheduleAutoHide();
                                          },
                                        ),
                                        const SizedBox(width: 8),
                                        _hudPill(
                                          label: 'Audio • ${_currentAudio.label}',
                                          onTap: _switchAudioTrack,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '${_formatDuration(position)}  /  ${_formatDuration(duration)}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _edgeHairlineHud({
    required Alignment alignment,
    required double value,
    required String label,
    required bool textOnRight,
    required bool emphasized,
  }) {
    final norm = value.clamp(0.0, 1.0);
    const barHeight = 124.0;
    final needleTrack = SizedBox(
      width: 16,
      height: barHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 1.8,
            height: barHeight,
            color: Colors.white.withValues(alpha: emphasized ? 0.45 : 0.28),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: 2.2,
              height: barHeight * norm,
              color: Colors.white,
            ),
          ),
          Positioned(
            bottom: ((barHeight - 8) * norm).clamp(0.0, barHeight - 8),
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );

    final pctText = Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
        color: Colors.white.withValues(alpha: emphasized ? 1.0 : 0.8),
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    return IgnorePointer(
      child: Align(
        alignment: alignment,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: textOnRight
                ? [needleTrack, const SizedBox(width: 8), pctText]
                : [pctText, const SizedBox(width: 8), needleTrack],
          ),
        ),
      ),
    );
  }

  Widget _hudPill({
    required String label,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? Colors.white.withValues(alpha: 0.22)
              : Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: Colors.white.withValues(alpha: active ? 0.85 : 0.34),
            width: 1.0,
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _TimelineTicksPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.32)
      ..strokeWidth = 1.0;
    const count = 28;
    for (var i = 0; i <= count; i++) {
      final x = (size.width / count) * i;
      final tall = i % 7 == 0;
      final top = tall ? 1.0 : 3.0;
      final bottom = tall ? size.height - 1.0 : size.height - 3.0;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
