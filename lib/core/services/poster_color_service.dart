import 'dart:async';
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Extracts and caches vivid dominant cinema glow colors directly from movie
/// poster pixels using fast hue-bucketed chroma weighting.
class PosterColorService {
  PosterColorService._();
  static final PosterColorService instance = PosterColorService._();

  final Map<String, Color> _cache = {};
  final Set<String> _inFlight = {};

  /// Increments whenever a newly extracted poster color becomes available.
  final ValueNotifier<int> version = ValueNotifier<int>(0);

  static const _fallbackPalette = [
    Color(0xFF00697D),
    Color(0xFFE11D48),
    Color(0xFFD97706),
    Color(0xFF0EA5E9),
    Color(0xFF10B981),
    Color(0xFFEC4899),
    Color(0xFF6366F1),
    Color(0xFFF59E0B),
  ];

  /// Returns the cached vibrant color for [id]/[posterUrl], triggering async
  /// pixel extraction when [posterUrl] is non-empty and not yet cached.
  Color colorFor({required String id, required String posterUrl}) {
    final trimmed = posterUrl.trim();
    if (trimmed.isNotEmpty) {
      final cached = _cache[trimmed];
      if (cached != null) return cached;
      _extractAsync(trimmed);
    }
    final hash = id.codeUnits.fold<int>(17, (h, c) => (h * 31 + c) & 0x7fffffff);
    return _fallbackPalette[hash % _fallbackPalette.length];
  }

  /// Pre-extracts dominant colors for all Hero items cleanly.
  void prefetch(Iterable<({String id, String posterUrl})> items) {
    for (final item in items) {
      final url = item.posterUrl.trim();
      if (url.isNotEmpty && !_cache.containsKey(url)) {
        _extractAsync(url);
      }
    }
  }

  Future<void> _extractAsync(String url) async {
    if (_inFlight.contains(url) || _cache.containsKey(url)) return;
    _inFlight.add(url);
    ImageStream? stream;
    ImageStreamListener? listener;
    try {
      final provider = ResizeImage(
        CachedNetworkImageProvider(url),
        width: 18,
        height: 26,
      );
      final completer = Completer<ui.Image>();
      stream = provider.resolve(ImageConfiguration.empty);
      listener = ImageStreamListener(
        (info, _) {
          if (!completer.isCompleted) completer.complete(info.image);
        },
        onError: (err, _) {
          if (!completer.isCompleted) completer.completeError(err);
        },
      );
      stream.addListener(listener);

      final img = await completer.future.timeout(const Duration(seconds: 15));
      final bytes = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (bytes == null) return;

      final data = bytes.buffer.asUint8List();
      final bucketScore = List<double>.filled(12, 0.0);
      final bucketR = List<double>.filled(12, 0.0);
      final bucketG = List<double>.filled(12, 0.0);
      final bucketB = List<double>.filled(12, 0.0);
      final bucketCount = List<double>.filled(12, 0.0);

      for (int i = 0; i + 3 < data.length; i += 4) {
        if (data[i + 3] < 128) continue;
        final r = data[i];
        final g = data[i + 1];
        final b = data[i + 2];
        final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
        if (hsl.lightness < 0.10 || hsl.lightness > 0.90) continue;
        if (hsl.saturation < 0.16) continue;

        final weight =
            hsl.saturation * hsl.saturation * (1.0 - (hsl.lightness - 0.5).abs());
        final bucket = (hsl.hue / 30.0).floor() % 12;
        bucketScore[bucket] += weight;
        bucketR[bucket] += r * weight;
        bucketG[bucket] += g * weight;
        bucketB[bucket] += b * weight;
        bucketCount[bucket] += weight;
      }

      var best = -1;
      var bestScore = 0.0;
      for (int b = 0; b < 12; b++) {
        if (bucketScore[b] > bestScore) {
          bestScore = bucketScore[b];
          best = b;
        }
      }
      if (best != -1 && bucketCount[best] > 0) {
        final avg = Color.fromARGB(
          255,
          (bucketR[best] / bucketCount[best]).round().clamp(0, 255),
          (bucketG[best] / bucketCount[best]).round().clamp(0, 255),
          (bucketB[best] / bucketCount[best]).round().clamp(0, 255),
        );
        _cache[url] = _boostCinemaGlow(avg);
        version.value++;
      }
    } catch (_) {
      // Keep distinct fallback quietly when offline/in tests.
    } finally {
      if (stream != null && listener != null) {
        stream.removeListener(listener);
      }
      _inFlight.remove(url);
    }
  }

  static Color _boostCinemaGlow(Color raw) {
    final hsl = HSLColor.fromColor(raw);
    final sat = hsl.saturation.clamp(0.58, 0.94);
    final light = hsl.lightness.clamp(0.42, 0.58);
    return hsl.withSaturation(sat).withLightness(light).toColor();
  }
}
