import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import '../../core/services/download_vault_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';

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

/// Custom landscape OTT Video Player supporting online streams AND offline
/// AES-CTR decrypted playback via `127.0.0.1` loopback proxy.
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
  VideoPlayerController? _controller;
  bool _initializing = true;
  String? _error;

  late AudioTrackSource _currentAudio;
  bool _showControls = true;
  bool _isLocked = false;
  bool _cinemaDim = false;
  double _playbackSpeed = 1.0;
  double _brightness = 0.85;
  double _volume = 0.8;
  bool _showBrightnessHud = false;
  bool _showVolumeHud = false;
  String? _seekRippleText;
  bool _seekRippleLeft = false;
  bool _isScrubbing = false;
  double _scrubSeconds = 0.0;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _currentAudio =
        widget.initialAudioTrack ?? widget.title.effectiveAudioTracks.first;
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _initPlayer();
  }

  Future<void> _initPlayer({Duration? seekAt}) async {
    try {
      Uri playbackUri;
      if (widget.offlineUri != null) {
        playbackUri = widget.offlineUri!;
      } else {
        final itemId = widget.episode != null
            ? '${widget.title.id}_ep_${widget.episode!.id}'
            : widget.title.id;
        final vaultUri = await DownloadVaultService.instance
            .getOfflinePlaybackUri(itemId);
        final fallbackUrl = _currentAudio.streamUrl.isNotEmpty
            ? _currentAudio.streamUrl
            : (widget.episode?.streamUrl ?? widget.title.streamUrl);
        if (vaultUri == null && fallbackUrl.trim().isEmpty) {
          if (!mounted) return;
          setState(() {
            _error =
                'Full movie video is not uploaded yet. Watch the Official Trailer from the movie page!';
            _initializing = false;
          });
          return;
        }
        playbackUri = vaultUri ?? Uri.parse(fallbackUrl.trim());
      }

      final prev = _controller;
      final isHls = playbackUri.path.toLowerCase().contains('.m3u8') ||
          widget.title.sourceType == VideoSourceType.directHls;
      final ctrl = VideoPlayerController.networkUrl(
        playbackUri,
        formatHint: isHls ? VideoFormat.hls : null,
      );
      await ctrl.initialize();
      await ctrl.setVolume(_volume);
      final targetPos = seekAt ?? widget.initialPosition;
      if (targetPos > Duration.zero) {
        await ctrl.seekTo(targetPos);
      }
      await ctrl.play();
      ctrl.addListener(_onPlayerTick);

      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _initializing = false;
      });
      await prev?.dispose();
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

  Future<void> _switchAudioTrack() async {
    final tracks = widget.title.effectiveAudioTracks;
    if (tracks.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Audio locked to ${_currentAudio.label}')),
      );
      return;
    }
    HapticFeedback.selectionClick();
    final curIdx = tracks.indexWhere(
      (t) => t.languageCode == _currentAudio.languageCode,
    );
    final next = tracks[(curIdx + 1) % tracks.length];
    final pos = _controller?.value.position ?? Duration.zero;
    setState(() {
      _currentAudio = next;
      _initializing = true;
    });
    await _initPlayer(seekAt: pos);
  }

  void _onPlayerTick() {
    if (!mounted || _controller == null) return;
    final val = _controller!.value;
    if (val.isInitialized && val.duration.inSeconds > 0) {
      final frac = val.position.inSeconds / val.duration.inSeconds;
      PreferencesService.instance.saveProgress(widget.title.id, frac);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller?.removeListener(_onPlayerTick);
    _controller?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && (_controller?.value.isPlaying ?? false) && !_isLocked) {
        setState(() => _showControls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleAutoHide();
  }

  Future<void> _seekBy(int seconds, {required bool leftSide}) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    HapticFeedback.lightImpact();
    final target = ctrl.value.position + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > ctrl.value.duration ? ctrl.value.duration : target);
    await ctrl.seekTo(clamped);
    setState(() {
      _seekRippleLeft = leftSide;
      _seekRippleText = seconds < 0 ? '-10s' : '+10s';
    });
    Future.delayed(const Duration(milliseconds: 520), () {
      if (mounted) setState(() => _seekRippleText = null);
    });
  }

  Color _currentAmbilightColor() {
    final chapters = widget.title.chapters;
    if (chapters.isEmpty || _controller == null) {
      return widget.title.ambientColor;
    }
    final sec = _isScrubbing
        ? _scrubSeconds.round()
        : _controller!.value.position.inSeconds;
    var active = chapters.first.sceneColor;
    for (final c in chapters) {
      if (sec >= c.startSeconds) active = c.sceneColor;
    }
    return active;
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

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final initialized = ctrl != null && ctrl.value.isInitialized;
    final position = initialized ? ctrl.value.position : Duration.zero;
    final duration = initialized ? ctrl.value.duration : const Duration(minutes: 1);
    final totalSecs = duration.inSeconds.clamp(1, 999999).toDouble();
    final currentSecs = _isScrubbing
        ? _scrubSeconds.clamp(0.0, totalSecs)
        : position.inSeconds.clamp(0, totalSecs.toInt()).toDouble();

    final introStart = widget.episode?.introStartSec ?? 4;
    final introEnd = widget.episode?.introEndSec ?? 16;
    final showSkipIntro =
        initialized &&
        position.inSeconds >= introStart &&
        position.inSeconds <= introEnd;

    final ambilight = _currentAmbilightColor();

    return Scaffold(
      backgroundColor: _cinemaDim ? Colors.black : CineAuraTheme.deepTheater,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Ambilight theater halo around video frame
          AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: _cinemaDim ? 0.95 : 1.1,
                colors: [
                  ambilight.withValues(alpha: _cinemaDim ? 0.36 : 0.24),
                  Colors.black,
                ],
              ),
            ),
          ),

          // Video Surface + Brightness tint simulation
          Center(
            child: _initializing
                ? const CircularProgressIndicator(
                    color: CineAuraTheme.primaryViolet,
                  )
                : _error != null
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: CineAuraTheme.smokedCharcoal.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: CineAuraTheme.accentAmber.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            color: CineAuraTheme.goldHighlight,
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
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton(
                                onPressed: () => Navigator.of(context).pop(),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: const Text('Go Back'),
                              ),
                              const SizedBox(width: 10),
                              ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _error = null;
                                    _initializing = true;
                                  });
                                  _initPlayer();
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: CineAuraTheme.accentAmber,
                                  foregroundColor: Colors.black,
                                ),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : AspectRatio(
                    aspectRatio: ctrl!.value.aspectRatio,
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        Colors.black.withValues(
                          alpha: (1 - _brightness).clamp(0.0, 0.72),
                        ),
                        BlendMode.darken,
                      ),
                      child: VideoPlayer(ctrl),
                    ),
                  ),
          ),

          // Gesture Layer: Left brightness / Right volume / Double-tap seek
          if (!_isLocked && _error == null)
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _toggleControls,
                    onDoubleTap: () => _seekBy(-10, leftSide: true),
                    onVerticalDragUpdate: (d) {
                      setState(() {
                        _showBrightnessHud = true;
                        _brightness = (_brightness - d.delta.dy * 0.005)
                            .clamp(0.25, 1.0);
                      });
                    },
                    onVerticalDragEnd: (_) =>
                        setState(() => _showBrightnessHud = false),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _toggleControls,
                    onDoubleTap: () => _seekBy(10, leftSide: false),
                    onVerticalDragUpdate: (d) async {
                      final nextVol = (_volume - d.delta.dy * 0.005)
                          .clamp(0.0, 1.0);
                      setState(() {
                        _showVolumeHud = true;
                        _volume = nextVol;
                      });
                      await _controller?.setVolume(nextVol);
                    },
                    onVerticalDragEnd: (_) =>
                        setState(() => _showVolumeHud = false),
                  ),
                ),
              ],
            )
          else
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleControls,
            ),

          // Double-tap -10s / +10s ripple feedback
          if (_seekRippleText != null)
            Align(
              alignment: _seekRippleLeft
                  ? const Alignment(-0.55, 0)
                  : const Alignment(0.55, 0),
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ambilight.withValues(alpha: 0.35),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  _seekRippleText!,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

          // Vertical Edge Brightness & Volume HUD Pills
          if (_showBrightnessHud)
            _edgeHud(
              alignment: Alignment.centerLeft,
              icon: Icons.wb_sunny_rounded,
              value: _brightness,
              color: CineAuraTheme.accentAmber,
            ),
          if (_showVolumeHud)
            _edgeHud(
              alignment: Alignment.centerRight,
              icon: Icons.volume_up_rounded,
              value: _volume,
              color: CineAuraTheme.primaryViolet,
            ),

          // HUD Controls Overlay
          if (_showControls)
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xAA000000),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xCC000000),
                  ],
                ),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top Bar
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
                            child: Text(
                              widget.episode != null
                                  ? 'S${widget.episode!.seasonNumber} E${widget.episode!.episodeNumber} • ${widget.episode!.title}'
                                  : widget.title.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (!_isLocked) ...[
                            _hudPill(
                              label: _cinemaDim ? 'Dim: ON' : 'Dim: OFF',
                              onTap: () =>
                                  setState(() => _cinemaDim = !_cinemaDim),
                            ),
                            const SizedBox(width: 8),
                            _hudPill(
                              label: 'Mini ↓',
                              onTap: () {
                                Navigator.of(context).pop(
                                  MiniPlayerResult(
                                    title: widget.title,
                                    episode: widget.episode,
                                    position: position,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                          IconButton(
                            icon: Icon(
                              _isLocked
                                  ? Icons.lock_rounded
                                  : Icons.lock_open_rounded,
                              color: _isLocked
                                  ? CineAuraTheme.goldHighlight
                                  : Colors.white,
                            ),
                            onPressed: () =>
                                setState(() => _isLocked = !_isLocked),
                          ),
                        ],
                      ),

                      // Center Transport Controls
                      if (!_isLocked && initialized)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _transportButton(
                              label: '-10s',
                              onTap: () => _seekBy(-10, leftSide: true),
                            ),
                            const SizedBox(width: 28),
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                if (ctrl.value.isPlaying) {
                                  ctrl.pause();
                                } else {
                                  ctrl.play();
                                  _scheduleAutoHide();
                                }
                                setState(() {});
                              },
                              child: ClipOval(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: 10,
                                    sigmaY: 10,
                                  ),
                                  child: Container(
                                    width: 64,
                                    height: 64,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.2,
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    child: Icon(
                                      ctrl.value.isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      size: 36,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 28),
                            _transportButton(
                              label: '+10s',
                              onTap: () => _seekBy(10, leftSide: false),
                            ),
                          ],
                        )
                      else
                        const SizedBox.shrink(),

                      // Bottom Timeline + Skip Intro + Chapter Bubble
                      if (!_isLocked)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${_formatDuration(position)} / ${_formatDuration(duration)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.white70,
                                  ),
                                ),
                                if (_isScrubbing)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      _chapterLabelFor(_scrubSeconds.round()),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                if (showSkipIntro)
                                  GestureDetector(
                                    onTap: () async {
                                      HapticFeedback.mediumImpact();
                                      await ctrl.seekTo(
                                        Duration(seconds: introEnd + 1),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(
                                          color: CineAuraTheme.goldHighlight
                                              .withValues(alpha: 0.7),
                                        ),
                                      ),
                                      child: const Text(
                                        'Skip Intro →',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: CineAuraTheme.goldHighlight,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            SliderTheme(
                              data: SliderThemeData(
                                trackHeight: 4,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 7,
                                ),
                                activeTrackColor: CineAuraTheme.primaryViolet,
                                inactiveTrackColor:
                                    Colors.white.withValues(alpha: 0.22),
                                thumbColor: CineAuraTheme.goldHighlight,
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
                                  await ctrl?.seekTo(
                                    Duration(seconds: v.round()),
                                  );
                                  setState(() => _isScrubbing = false);
                                  _scheduleAutoHide();
                                },
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _hudPill(
                                  label: '${_playbackSpeed}x Speed',
                                  onTap: () async {
                                    const speeds = [1.0, 1.25, 1.5, 2.0, 0.75];
                                    final next =
                                        speeds[(speeds.indexOf(_playbackSpeed) +
                                                1) %
                                            speeds.length];
                                    setState(() => _playbackSpeed = next);
                                    await ctrl?.setPlaybackSpeed(next);
                                  },
                                ),
                                const SizedBox(width: 10),
                                _hudPill(
                                  label: 'Audio: ${_currentAudio.label}',
                                  onTap: _switchAudioTrack,
                                ),
                                const SizedBox(width: 10),
                                _hudPill(
                                  label: widget.offlineUri != null
                                      ? 'AES-CTR Offline'
                                      : '1080p HD',
                                  onTap: () {},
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

  Widget _edgeHud({
    required Alignment alignment,
    required IconData icon,
    required double value,
    required Color color,
  }) {
    return Align(
      alignment: alignment,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 92,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(99),
              ),
              alignment: Alignment.bottomCenter,
              child: Container(
                width: 8,
                height: 92 * value,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Icon(icon, color: Colors.white, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _transportButton({
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _hudPill({required String label, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
