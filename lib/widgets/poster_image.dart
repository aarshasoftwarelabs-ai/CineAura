import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/theme/cineaura_theme.dart';

/// Shared cached poster/backdrop widget with smooth dark fallback for offline
/// vault playback or empty URLs.
class PosterImage extends StatelessWidget {
  const PosterImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.memCacheWidth = 500,
    this.width,
    this.height,
  });

  final String url;
  final BoxFit fit;
  final Alignment alignment;
  final int memCacheWidth;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) {
      return _fallback();
    }
    return CachedNetworkImage(
      imageUrl: url,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      memCacheWidth: memCacheWidth,
      placeholder: (_, _) => _fallback(),
      errorWidget: (_, _, _) => _fallback(),
    );
  }

  Widget _fallback() {
    return Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF102026), CineAuraTheme.smokedCharcoal],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.movie_creation_outlined,
        color: Colors.white.withValues(alpha: 0.28),
        size: 26,
      ),
    );
  }
}
