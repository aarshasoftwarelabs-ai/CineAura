import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';

/// Embedded theater player for TMDB Official Trailers and Official YouTube
/// Studio Full Movies, supporting Hindi Dubbed, English, and Gujarati tags.
class YoutubeTrailerPlayerScreen extends StatefulWidget {
  const YoutubeTrailerPlayerScreen({
    super.key,
    required this.title,
    required this.videoId,
    required this.isFullMovie,
    this.audioLabel,
    this.onWatchFullMovie,
  });

  final MediaTitle title;
  final String videoId;
  final bool isFullMovie;
  final String? audioLabel;
  final VoidCallback? onWatchFullMovie;

  @override
  State<YoutubeTrailerPlayerScreen> createState() =>
      _YoutubeTrailerPlayerScreenState();
}

class _YoutubeTrailerPlayerScreenState
    extends State<YoutubeTrailerPlayerScreen> {
  late final YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showFullscreenButton: true,
        mute: false,
      ),
    );
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CineAuraTheme.deepTheater,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(
          widget.isFullMovie
              ? widget.title.title
              : '${widget.title.title} • Trailer',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          YoutubePlayer(controller: _controller, aspectRatio: 16 / 9),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _tag(
                      widget.isFullMovie
                          ? 'FULL MOVIE • OFFICIAL STREAM'
                          : 'OFFICIAL TRAILER',
                      CineAuraTheme.primaryViolet,
                    ),
                    if (widget.audioLabel != null)
                      _tag(
                        'Audio: ${widget.audioLabel}',
                        CineAuraTheme.accentAmber,
                      ),
                    _tag(widget.title.category.label, Colors.white24),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  widget.title.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.title.overview,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFFD1D5DB),
                    height: 1.45,
                  ),
                ),
                if (!widget.isFullMovie && widget.onWatchFullMovie != null) ...[
                  const SizedBox(height: 20),
                  GestureDetector(
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onWatchFullMovie!();
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        gradient: CineAuraTheme.primaryCtaGradient,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        '▶ Switch to Full Movie Player',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
