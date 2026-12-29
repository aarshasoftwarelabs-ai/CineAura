import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';

/// Embedded theater player for TMDB Official Trailers, Official YouTube Studio
/// Full Movies, and in-app YouTube Trailer Search fallback when TMDB lacks a
/// direct video ID.
class YoutubeTrailerPlayerScreen extends StatefulWidget {
  const YoutubeTrailerPlayerScreen({
    super.key,
    required this.title,
    this.videoId,
    this.fallbackSearchQuery,
    required this.isFullMovie,
    this.audioLabel,
    this.onWatchFullMovie,
  });

  final MediaTitle title;
  final String? videoId;
  final String? fallbackSearchQuery;
  final bool isFullMovie;
  final String? audioLabel;
  final VoidCallback? onWatchFullMovie;

  @override
  State<YoutubeTrailerPlayerScreen> createState() =>
      _YoutubeTrailerPlayerScreenState();
}

class _YoutubeTrailerPlayerScreenState
    extends State<YoutubeTrailerPlayerScreen> {
  YoutubePlayerController? _ytController;
  WebViewController? _webController;

  bool get _hasDirectVideo =>
      widget.videoId != null && widget.videoId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hasDirectVideo) {
      _ytController = YoutubePlayerController.fromVideoId(
        videoId: widget.videoId!,
        autoPlay: true,
        params: const YoutubePlayerParams(
          showFullscreenButton: true,
          mute: false,
        ),
      );
    } else {
      final query = Uri.encodeQueryComponent(
        widget.fallbackSearchQuery ??
            '${widget.title.title} ${widget.title.releaseYear} official trailer',
      );
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(CineAuraTheme.deepTheater)
        ..loadRequest(
          Uri.parse('https://m.youtube.com/results?search_query=$query'),
        );
    }
  }

  @override
  void dispose() {
    _ytController?.close();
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
      body: _hasDirectVideo
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                YoutubePlayer(controller: _ytController!, aspectRatio: 16 / 9),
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
                      if (!widget.isFullMovie &&
                          widget.onWatchFullMovie != null) ...[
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
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  color: CineAuraTheme.smokedCharcoal,
                  child: Text(
                    'Showing YouTube Trailer results for "${widget.title.title}"',
                    style: const TextStyle(
                      fontSize: 12,
                      color: CineAuraTheme.goldHighlight,
                    ),
                  ),
                ),
                Expanded(child: WebViewWidget(controller: _webController!)),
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
