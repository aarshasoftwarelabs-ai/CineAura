import 'package:dio/dio.dart';
import '../config/app_config.dart';

/// Represents a hosted video entry from Gcore Video Streaming (`Video Hosting`).
class GcoreVideoItem {
  const GcoreVideoItem({
    required this.id,
    required this.name,
    required this.status,
    required this.hlsUrl,
    this.hlsCmafUrl = '',
    this.dashUrl = '',
    this.posterUrl = '',
    this.durationSeconds = 0,
    this.createdAt,
  });

  final int id;
  final String name;
  final String status;
  final String hlsUrl;
  final String hlsCmafUrl;
  final String dashUrl;
  final String posterUrl;
  final int durationSeconds;
  final DateTime? createdAt;

  bool get isReady => status.toLowerCase() == 'ready';

  String get bestStreamUrl => hlsUrl.isNotEmpty
      ? hlsUrl
      : (hlsCmafUrl.isNotEmpty ? hlsCmafUrl : dashUrl);

  factory GcoreVideoItem.fromJson(Map<String, dynamic> json) {
    // Do not fall back to raw video frame screenshots (`json['screenshot']`)
    // so the catalog always hydrates the official TMDB movie poster instead.
    final rawPoster = (json['poster'] as String?) ?? '';
    return GcoreVideoItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?)?.trim() ?? 'Untitled Video',
      status: (json['status'] as String?)?.trim() ?? 'pending',
      hlsUrl: (json['hls_url'] as String?)?.trim() ?? '',
      hlsCmafUrl: (json['hls_cmaf_url'] as String?)?.trim() ?? '',
      dashUrl: (json['dash_url'] as String?)?.trim() ?? '',
      posterUrl: rawPoster.trim(),
      durationSeconds: (json['duration'] as num?)?.toInt() ?? 0,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

/// Client for Gcore Video Streaming API (`https://api.gcore.com/streaming`).
/// Uses `Authorization: APIKey <GCORE_API_KEY>` from [AppConfig].
class GcoreStreamingService {
  GcoreStreamingService._();
  static final GcoreStreamingService instance = GcoreStreamingService._();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 9),
      receiveTimeout: const Duration(seconds: 12),
    ),
  );

  String? lastError;
  bool loadedSuccessfully = false;
  Set<String> readyStreamUrls = {};
  Set<String> unreadyStreamUrls = {};

  /// Returns true when a stream URL is known to be encoding/unready OR is a
  /// `gvideo.io` / Gcore URL that is no longer present in the live ready library.
  bool isDeadOrUnreadyStream(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    if (unreadyStreamUrls.contains(trimmed)) return true;
    if (loadedSuccessfully) {
      final lower = trimmed.toLowerCase();
      final isGcoreHosted =
          lower.contains('gvideo.io') || lower.contains('gcore.');
      if (isGcoreHosted && !readyStreamUrls.contains(trimmed)) {
        return true;
      }
    }
    return false;
  }

  Options _authOptions() => Options(
        headers: {
          'Authorization': 'APIKey ${AppConfig.gcoreApiKey}',
          'Content-Type': 'application/json',
        },
      );

  /// Fetches uploaded/imported videos from the connected Gcore Streaming account.
  Future<List<GcoreVideoItem>> fetchVideos() async {
    lastError = null;
    loadedSuccessfully = false;
    if (!AppConfig.hasGcore) {
      lastError = 'Add GCORE_API_KEY in assets/env.json first.';
      return const [];
    }
    try {
      final parsed = <GcoreVideoItem>[];
      for (var page = 1; page <= 20; page++) {
        final resp = await _dio.get<dynamic>(
          '${AppConfig.gcoreStreamingBaseUrl}/videos',
          queryParameters: {'per_page': 100, 'page': page},
          options: _authOptions(),
        );
        final data = resp.data;
        final List<dynamic> rawList;
        if (data is List<dynamic>) {
          rawList = data;
        } else if (data is Map<String, dynamic> &&
            data['results'] is List<dynamic>) {
          rawList = data['results'] as List<dynamic>;
        } else {
          rawList = const [];
        }
        final batch = rawList
            .whereType<Map<String, dynamic>>()
            .map(GcoreVideoItem.fromJson)
            .toList();
        parsed.addAll(batch);
        if (batch.length < 100) break;
      }

      unreadyStreamUrls = parsed
          .where((v) => !v.isReady && v.bestStreamUrl.isNotEmpty)
          .map((v) => v.bestStreamUrl)
          .toSet();

      // Hydrate ready items missing hls_url using individual lookup if needed.
      final hydrated = <GcoreVideoItem>[];
      final readySet = <String>{};
      for (final item in parsed) {
        GcoreVideoItem resolved = item;
        if (item.isReady && item.bestStreamUrl.isEmpty && item.id > 0) {
          resolved = await fetchVideoDetails(item.id) ?? item;
        }
        if (resolved.isReady) {
          if (resolved.hlsUrl.isNotEmpty) readySet.add(resolved.hlsUrl);
          if (resolved.hlsCmafUrl.isNotEmpty) readySet.add(resolved.hlsCmafUrl);
          if (resolved.dashUrl.isNotEmpty) readySet.add(resolved.dashUrl);
        }
        hydrated.add(resolved);
      }
      readyStreamUrls = readySet;
      loadedSuccessfully = true;
      return hydrated;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      lastError = status == 401 || status == 403
          ? 'Gcore API Key invalid or missing Streaming role ($status).'
          : 'Gcore fetch failed: ${e.message ?? e.type.name}';
      return const [];
    } catch (e) {
      lastError = 'Gcore error: $e';
      return const [];
    }
  }

  /// Fetches details (including `hls_url` & `hls_cmaf_url`) for one Gcore video.
  Future<GcoreVideoItem?> fetchVideoDetails(int videoId) async {
    if (!AppConfig.hasGcore) return null;
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '${AppConfig.gcoreStreamingBaseUrl}/videos/$videoId',
        options: _authOptions(),
      );
      if (resp.data == null) return null;
      return GcoreVideoItem.fromJson(resp.data!);
    } catch (_) {
      return null;
    }
  }
}
