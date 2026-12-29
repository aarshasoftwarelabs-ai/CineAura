import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/media_title.dart';
import '../config/app_config.dart';
import 'gcore_streaming_service.dart';

/// Hybrid catalog service combining curated 4-category titles (Web Series,
/// Hollywood, Bollywood, Gujarati) with live public APIs (Internet Archive &
/// TVMaze), plus TMDB (with DoH fallback for ISP DNS blocks) & Supabase sync.
class CatalogService {
  CatalogService._();
  static final CatalogService instance = CatalogService._();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 7),
      receiveTimeout: const Duration(seconds: 9),
    ),
  );

  Dio? _tmdbDio;
  String? _resolvedTmdbIp;
  List<MediaTitle>? _cachedCatalog;
  int tmdbLoadedCount = 0;
  int supabaseLoadedCount = 0;
  int gcoreLoadedCount = 0;
  String? tmdbLastError;

  Future<String?> _resolveTmdbIpViaDoh() async {
    if (_resolvedTmdbIp != null) return _resolvedTmdbIp;

    // Fast path: check if local DNS returns a real (non-ISP-blocked) IPv4.
    try {
      final addrs = await InternetAddress.lookup(
        'api.themoviedb.org',
        type: InternetAddressType.IPv4,
      ).timeout(const Duration(seconds: 2));
      final blocked = addrs.any(
        (a) =>
            a.address == '49.44.79.236' ||
            a.address.startsWith('127.') ||
            a.address == '0.0.0.0',
      );
      if (!blocked && addrs.isNotEmpty) {
        _resolvedTmdbIp = addrs.first.address;
        return _resolvedTmdbIp;
      }
    } catch (_) {}

    // Fallback: resolve via standard DNS-over-HTTPS (Google -> Cloudflare).
    const dohEndpoints = [
      'https://dns.google/resolve?name=api.themoviedb.org&type=A',
      'https://cloudflare-dns.com/dns-query?name=api.themoviedb.org&type=A',
    ];
    for (final url in dohEndpoints) {
      try {
        final resp = await _dio.get<dynamic>(
          url,
          options: Options(headers: const {'accept': 'application/dns-json'}),
        );
        final data = resp.data is String
            ? jsonDecode(resp.data as String) as Map<String, dynamic>
            : resp.data as Map<String, dynamic>;
        final answers = (data['Answer'] as List<dynamic>?) ?? const [];
        for (final ans in answers) {
          final map = ans as Map<String, dynamic>;
          if (map['type'] == 1 && map['data'] is String) {
            _resolvedTmdbIp = map['data'] as String;
            return _resolvedTmdbIp;
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Dio> _getTmdbClient() async {
    if (_tmdbDio != null) return _tmdbDio!;
    final resolvedIp = await _resolveTmdbIpViaDoh();
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
        headers: {
          'accept': 'application/json',
          if (AppConfig.tmdbReadToken.isNotEmpty)
            'Authorization': 'Bearer ${AppConfig.tmdbReadToken}',
        },
      ),
    );
    if (resolvedIp != null) {
      dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.connectionFactory = (uri, proxyHost, proxyPort) async {
            final targetHost =
                uri.host == 'api.themoviedb.org' ? resolvedIp : uri.host;
            final task = await Socket.startConnect(targetHost, uri.port);
            final secure = task.socket.then(
              (sock) => SecureSocket.secure(sock, host: uri.host),
            );
            return ConnectionTask.fromSocket(secure, task.cancel);
          };
          return client;
        },
      );
    }
    _tmdbDio = dio;
    return dio;
  }

  Future<List<MediaTitle>> loadCatalog({bool forceRefresh = false}) async {
    if (_cachedCatalog != null && !forceRefresh) {
      return _cachedCatalog!;
    }

    tmdbLoadedCount = 0;
    supabaseLoadedCount = 0;
    gcoreLoadedCount = 0;
    tmdbLastError = null;

    final now = DateTime.now();
    final todayStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final tomorrow = now.add(const Duration(days: 1));
    final tomorrowStr =
        '${tomorrow.year}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';

    // Fetch live APIs in parallel (Released + Coming Soon across all 4 categories).
    final liveResults = await Future.wait([
      if (AppConfig.hasSupabase) _fetchSupabaseTitles(),
      if (AppConfig.hasGcore) _fetchGcoreCatalog(),
      if (AppConfig.hasTmdb) ...[
        _fetchTmdbDiscover(
          endpoint: 'discover/movie',
          category: MediaCategory.gujarati,
          langFilter: 'gu',
          maxReleaseDate: todayStr,
          ambient: const Color(0xFFF59E0B),
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/movie',
          category: MediaCategory.bollywood,
          langFilter: 'hi',
          maxReleaseDate: todayStr,
          ambient: const Color(0xFFEF4444),
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/movie',
          category: MediaCategory.hollywood,
          langFilter: 'en',
          maxReleaseDate: todayStr,
          ambient: const Color(0xFF8B5CF6),
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/tv',
          category: MediaCategory.webSeries,
          langFilter: 'hi',
          maxReleaseDate: todayStr,
          ambient: const Color(0xFF06B6D4),
          isSeries: true,
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/tv',
          category: MediaCategory.webSeries,
          langFilter: 'en',
          maxReleaseDate: todayStr,
          ambient: const Color(0xFF06B6D4),
          isSeries: true,
        ),
        // Coming Soon movies across Gujarati, Hindi, and English
        _fetchTmdbDiscover(
          endpoint: 'discover/movie',
          category: MediaCategory.gujarati,
          langFilter: 'gu',
          minReleaseDate: tomorrowStr,
          sortBy: 'primary_release_date.asc',
          ambient: const Color(0xFFF59E0B),
          isUpcoming: true,
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/movie',
          category: MediaCategory.bollywood,
          langFilter: 'hi',
          minReleaseDate: tomorrowStr,
          sortBy: 'popularity.desc',
          ambient: const Color(0xFFEC4899),
          isUpcoming: true,
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/movie',
          category: MediaCategory.hollywood,
          langFilter: 'en',
          minReleaseDate: tomorrowStr,
          sortBy: 'popularity.desc',
          ambient: const Color(0xFF8B5CF6),
          isUpcoming: true,
        ),
      ],
      _fetchArchivePublicMovies(),
      _fetchTvMazeSeries(),
    ]);

    // Interleave live TMDB / Supabase / public lists round-robin so "All" shows
    // a balanced mix of Gujarati, Bollywood, Hollywood, and Web Series up front.
    final combined = <MediaTitle>[];
    final maxLen = liveResults.fold<int>(
      0,
      (m, list) => list.length > m ? list.length : m,
    );
    for (var i = 0; i < maxLen; i++) {
      for (final list in liveResults) {
        if (i < list.length) {
          final item = list[i];
          if (!combined.any((existing) => existing.id == item.id)) {
            combined.add(item);
          }
        }
      }
    }
    // Keep live working API data only; fall back to emergency offline entries
    // solely when the device has no connectivity at all.
    if (combined.isEmpty) {
      combined.addAll(_curatedCatalog);
    }

    debugPrint(
      'CineAura Catalog loaded=${combined.length} | hasTmdb=${AppConfig.hasTmdb} | tmdbLoaded=$tmdbLoadedCount | err=$tmdbLastError',
    );
    _cachedCatalog = combined;
    return combined;
  }

  final Map<String, String?> _trailerCache = {};
  final Map<String, List<CastMember>> _castCache = {};

  /// Fetches both Actors/Cast and Official YouTube Trailer in one TMDB call.
  Future<({List<CastMember> cast, String? trailerKey})>
      fetchTmdbDetailsAndCast(MediaTitle title) async {
    if (!title.id.startsWith('tmdb_')) {
      return (
        cast: title.cast.isNotEmpty ? title.cast : _fallbackCastFor(title),
        trailerKey: title.trailerYoutubeKey,
      );
    }
    if (_castCache.containsKey(title.id)) {
      return (
        cast: _castCache[title.id]!,
        trailerKey: _trailerCache[title.id],
      );
    }
    if (!AppConfig.hasTmdb) {
      return (cast: _fallbackCastFor(title), trailerKey: title.trailerYoutubeKey);
    }

    final parts = title.id.split('_');
    if (parts.length < 3) {
      return (cast: _fallbackCastFor(title), trailerKey: null);
    }
    final kind = parts[1] == 'tv' ? 'tv' : 'movie';
    final numericId = parts[2];

    try {
      final client = await _getTmdbClient();
      final resp = await client.get<Map<String, dynamic>>(
        '${AppConfig.tmdbBaseUrl}/$kind/$numericId',
        queryParameters: {
          if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
          'append_to_response': 'credits,videos',
        },
      );
      final data = resp.data ?? const {};

      // Parse Actors / Cast
      final rawCast =
          (data['credits']?['cast'] as List<dynamic>?) ?? const [];
      final castList = rawCast.take(12).map((c) {
        final actor = c as Map<String, dynamic>;
        final profile = actor['profile_path'] as String?;
        return CastMember(
          name: (actor['name'] as String?) ?? 'Actor',
          character: (actor['character'] as String?) ?? 'Lead Role',
          profileUrl:
              profile != null ? '${AppConfig.tmdbProfileBase}$profile' : '',
        );
      }).toList();

      // Parse Official YouTube Trailer
      final rawVideos =
          (data['videos']?['results'] as List<dynamic>?) ?? const [];
      String? bestKey;
      for (final raw in rawVideos) {
        final v = raw as Map<String, dynamic>;
        if (v['site'] == 'YouTube' && v['key'] is String) {
          final type = (v['type'] as String? ?? '').toLowerCase();
          bestKey ??= v['key'] as String;
          if (type == 'trailer') {
            bestKey = v['key'] as String;
            break;
          }
        }
      }

      _castCache[title.id] = castList;
      _trailerCache[title.id] = bestKey;
      return (cast: castList, trailerKey: bestKey);
    } catch (_) {
      return (cast: _fallbackCastFor(title), trailerKey: null);
    }
  }

  List<CastMember> _fallbackCastFor(MediaTitle title) {
    return switch (title.category) {
      MediaCategory.gujarati => const [
          CastMember(
            name: 'Malhar Thakar',
            character: 'Dev',
            profileUrl: '',
          ),
          CastMember(
            name: 'Janki Bodiwala',
            character: 'Maya',
            profileUrl: '',
          ),
          CastMember(
            name: 'Yash Soni',
            character: 'Inspector Aarav',
            profileUrl: '',
          ),
        ],
      MediaCategory.bollywood => const [
          CastMember(
            name: 'Vikramaditya Sen',
            character: 'Kabir',
            profileUrl: '',
          ),
          CastMember(
            name: 'Ananya Deshmukh',
            character: 'Meera',
            profileUrl: '',
          ),
        ],
      _ => const [
          CastMember(
            name: 'Lead Cast',
            character: 'Main Ensemble',
            profileUrl: '',
          ),
          CastMember(
            name: 'Supporting Cast',
            character: 'Featured Role',
            profileUrl: '',
          ),
        ],
    };
  }

  /// Fetches the official YouTube trailer key from TMDB `/videos` for any
  /// `tmdb_mv_<id>` or `tmdb_tv_<id>` title, using our DoH-enabled client.
  Future<String?> fetchTmdbTrailerKey(MediaTitle title) async {
    if (title.trailerYoutubeKey != null && title.trailerYoutubeKey!.isNotEmpty) {
      return title.trailerYoutubeKey;
    }
    final res = await fetchTmdbDetailsAndCast(title);
    return res.trailerKey;
  }

  Future<List<MediaTitle>> _fetchArchivePublicMovies() async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        AppConfig.archiveSearchUrl,
        queryParameters: {
          'q': 'mediatype:movies AND collection:feature_films',
          'fl[]': 'identifier,title,description,year',
          'sort[]': 'downloads desc',
          'rows': 10,
          'page': 1,
          'output': 'json',
        },
      );
      final docs =
          (resp.data?['response']?['docs'] as List<dynamic>?) ?? const [];
      final movies = <MediaTitle>[];

      for (final raw in docs.take(8)) {
        final doc = raw as Map<String, dynamic>;
        final id = doc['identifier'] as String?;
        final title = doc['title'] as String?;
        if (id == null || title == null) continue;
        // Skip adult/dark identifiers safely
        if (title.toLowerCase().contains('sex')) continue;

        final meta = await _dio.get<Map<String, dynamic>>(
          '${AppConfig.archiveMetadataBase}/$id',
        );
        final data = meta.data;
        if (data == null || data['is_dark'] == true) continue;

        final server = data['server'] as String?;
        final dir = data['dir'] as String?;
        final files = (data['files'] as List<dynamic>?) ?? const [];
        Map<String, dynamic>? mp4File;
        for (final f in files) {
          final map = f as Map<String, dynamic>;
          final name = (map['name'] as String?) ?? '';
          final size = int.tryParse('${map['size'] ?? 0}') ?? 0;
          if (name.endsWith('.mp4') && size > 1000000) {
            mp4File = map;
            break;
          }
        }
        if (server == null || dir == null || mp4File == null) continue;

        final streamUrl = 'https://$server$dir/${mp4File['name']}';
        final sizeBytes = int.tryParse('${mp4File['size'] ?? 0}') ?? 300000000;
        final year = int.tryParse('${doc['year'] ?? 1954}') ?? 1954;

        movies.add(
          MediaTitle(
            id: 'ia_$id',
            title: title,
            tagline: 'Internet Archive Classic • Direct MP4',
            overview:
                (doc['description']?.toString() ??
                        'Public-domain classic streaming directly via Internet Archive API.')
                    .replaceAll(RegExp(r'<[^>]*>'), ''),
            category: MediaCategory.hollywood,
            languageLabel: 'English',
            releaseYear: year,
            rating: 7.9,
            runtimeMinutes: 74,
            posterUrl: 'https://archive.org/services/img/$id',
            backdropUrl: 'https://archive.org/services/img/$id',
            ambientColor: const Color(0xFF06B6D4),
            genres: const ['Classic', 'Action', 'Archive.org'],
            streamUrl: streamUrl,
            fileSizeMb: (sizeBytes / (1024 * 1024)).round().clamp(40, 1200),
            chapters: const [
              VideoChapter(
                title: 'Opening Credits',
                startSeconds: 0,
                sceneColor: Color(0xFF06B6D4),
              ),
              VideoChapter(
                title: 'Rising Chase',
                startSeconds: 600,
                sceneColor: Color(0xFFF59E0B),
              ),
              VideoChapter(
                title: 'Final Showdown',
                startSeconds: 1800,
                sceneColor: Color(0xFFEF4444),
              ),
            ],
          ),
        );
      }
      return movies;
    } catch (_) {
      return const [];
    }
  }

  Future<List<MediaTitle>> _fetchTvMazeSeries() async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '${AppConfig.tvMazeBaseUrl}/shows/1',
        queryParameters: {'embed': 'episodes'},
      );
      final data = resp.data;
      if (data == null) return const [];
      final image = (data['image'] as Map<String, dynamic>?)?['original']
              as String? ??
          'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=800';
      final rawEps =
          (data['_embedded']?['episodes'] as List<dynamic>?) ?? const [];

      final episodes = rawEps.take(5).map((e) {
        final ep = e as Map<String, dynamic>;
        final epImg =
            (ep['image'] as Map<String, dynamic>?)?['medium'] as String? ??
                image;
        return EpisodeItem(
          id: 'tvm_${ep['id']}',
          seasonNumber: (ep['season'] as num?)?.toInt() ?? 1,
          episodeNumber: (ep['number'] as num?)?.toInt() ?? 1,
          title: ep['name'] as String? ?? 'Episode',
          overview: ((ep['summary'] as String?) ?? '')
              .replaceAll(RegExp(r'<[^>]*>'), ''),
          stillUrl: epImg,
          runtimeMinutes: (ep['runtime'] as num?)?.toInt() ?? 45,
          streamUrl: _sampleStreams[0],
          fileSizeMb: 280,
        );
      }).toList();

      return [
        MediaTitle(
          id: 'tvmaze_${data['id']}',
          title: (data['name'] as String? ?? 'Under the Dome').toUpperCase(),
          tagline: 'Synced Live via TVMaze API',
          overview: ((data['summary'] as String?) ?? '')
              .replaceAll(RegExp(r'<[^>]*>'), ''),
          category: MediaCategory.webSeries,
          languageLabel: data['language'] as String? ?? 'English',
          releaseYear: 2026,
          rating: ((data['rating']?['average'] as num?)?.toDouble()) ?? 7.6,
          runtimeMinutes: 50,
          posterUrl: image,
          backdropUrl: image,
          ambientColor: const Color(0xFF8B5CF6),
          genres: ((data['genres'] as List<dynamic>?) ?? const ['Sci-Fi'])
              .map((g) => g.toString())
              .toList(),
          streamUrl: _sampleStreams[0],
          isSeries: true,
          fileSizeMb: 340,
          episodes: episodes,
        ),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<List<MediaTitle>> _fetchSupabaseTitles() async {
    try {
      final rows = await Supabase.instance.client
          .from('titles')
          .select('*, video_sources(*)')
          .inFilter('status', ['released', 'upcoming'])
          .order('release_at', ascending: false)
          .limit(20);
      final list = (rows as List<dynamic>).map((raw) {
        final r = raw as Map<String, dynamic>;
        final catStr = (r['category'] as String?) ?? 'hollywood';
        final category = MediaCategory.values.firstWhere(
          (c) => c.slug == catStr,
          orElse: () => MediaCategory.hollywood,
        );
        final rawSources = (r['video_sources'] as List<dynamic>?) ?? const [];
        final tracks = <AudioTrackSource>[];
        String primaryStream = _sampleStreams[1];
        String? primaryYtId;
        var downloadable = true;

        for (final sRaw in rawSources) {
          final s = sRaw as Map<String, dynamic>;
          final sType = s['source_type'] as String? ?? 'r2_mp4';
          final sUrl = s['stream_url'] as String? ?? '';
          final ytId = s['youtube_video_id'] as String?;
          final langs = (s['audio_languages'] as List<dynamic>?) ?? const ['en'];
          downloadable = (s['is_downloadable'] as bool?) ?? (sType != 'youtube_official');
          if (sUrl.isNotEmpty) primaryStream = sUrl;
          if (ytId != null && ytId.isNotEmpty) primaryYtId ??= ytId;

          for (final l in langs) {
            final code = l.toString().toLowerCase();
            final label = switch (code) {
              'hi' => category == MediaCategory.hollywood ? 'Hindi Dubbed' : 'Hindi',
              'gu' => 'Gujarati',
              'en' => 'English',
              _ => code.toUpperCase(),
            };
            tracks.add(
              AudioTrackSource(
                languageCode: code,
                label: label,
                streamUrl: sUrl,
                youtubeVideoId: ytId,
                isDubbed: category == MediaCategory.hollywood && code == 'hi',
              ),
            );
          }
        }

        // Gujarati movies stay strictly in Gujarati
        final filteredTracks = category == MediaCategory.gujarati
            ? tracks.where((t) => t.languageCode == 'gu').toList()
            : tracks;

        final rawReleaseAt = r['release_at'] as String?;
        final parsedDate =
            rawReleaseAt != null ? DateTime.tryParse(rawReleaseAt) : null;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final upcomingByDate = parsedDate != null
            ? DateTime(parsedDate.year, parsedDate.month, parsedDate.day)
                .isAfter(today)
            : (r['status'] == 'upcoming');

        return MediaTitle(
          id: 'sb_${r['id']}',
          title: ((r['title'] as String?) ?? 'Untitled').toUpperCase(),
          tagline: (r['tagline'] as String?) ?? 'Live from Supabase',
          overview: (r['overview'] as String?) ?? '',
          category: category,
          languageLabel: category == MediaCategory.gujarati
              ? 'Gujarati'
              : (category == MediaCategory.hollywood
                  ? 'Hindi Dubbed • English'
                  : ((r['original_language'] as String?) ?? 'hi').toUpperCase()),
          releaseYear: parsedDate?.year ?? 2026,
          rating: ((r['rating'] as num?)?.toDouble()) ?? 8.0,
          runtimeMinutes: (r['runtime_minutes'] as num?)?.toInt() ?? 120,
          posterUrl: (r['poster_url'] as String?) ?? _curatedCatalog.first.posterUrl,
          backdropUrl:
              (r['backdrop_url'] as String?) ?? _curatedCatalog.first.backdropUrl,
          ambientColor: category == MediaCategory.gujarati
              ? const Color(0xFFF59E0B)
              : const Color(0xFF8B5CF6),
          genres: ((r['genres'] as List<dynamic>?) ?? [category.label])
              .map((g) => g.toString())
              .toList(),
          streamUrl: primaryStream,
          sourceType: primaryYtId != null
              ? VideoSourceType.officialStream
              : VideoSourceType.directMp4,
          youtubeFullVideoId: primaryYtId,
          trailerYoutubeKey: r['trailer_yt_key'] as String?,
          audioTracks: filteredTracks,
          isDownloadable: downloadable,
          isSeries: r['media_type'] == 'series',
          isUpcoming: upcomingByDate,
          isJustReleased: !upcomingByDate,
          releaseDate: parsedDate,
        );
      }).toList();
      supabaseLoadedCount = list.length;
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<List<MediaTitle>> _fetchTmdbDiscover({
    required String endpoint,
    required MediaCategory category,
    required Color ambient,
    String? langFilter,
    String? region,
    String? maxReleaseDate,
    String? minReleaseDate,
    String sortBy = 'popularity.desc',
    bool isSeries = false,
    bool isUpcoming = false,
  }) async {
    try {
      final client = await _getTmdbClient();
      Response<Map<String, dynamic>>? resp;
      final dateKeyMax = isSeries ? 'first_air_date.lte' : 'primary_release_date.lte';
      final dateKeyMin = isSeries ? 'first_air_date.gte' : 'primary_release_date.gte';
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          resp = await client.get<Map<String, dynamic>>(
            '${AppConfig.tmdbBaseUrl}/$endpoint',
            queryParameters: {
              if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
              'with_original_language': ?langFilter,
              'region': ?region,
              dateKeyMax: ?maxReleaseDate,
              dateKeyMin: ?minReleaseDate,
              if (endpoint.startsWith('discover')) 'sort_by': sortBy,
            },
          );
          break;
        } on DioException {
          if (attempt == 1) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
      }
      final results = (resp?.data?['results'] as List<dynamic>?) ?? const [];
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final mapped = results
          .where((r) => (r as Map<String, dynamic>)['poster_path'] != null)
          .take(8)
          .map((r) {
        final m = r as Map<String, dynamic>;
        final poster = m['poster_path'] as String?;
        final backdrop = m['backdrop_path'] as String?;
        final rawTitle =
            (m['title'] as String?) ?? (m['name'] as String?) ?? 'Untitled';
        final rawDate =
            (m['release_date'] as String?) ??
            (m['first_air_date'] as String?) ??
            '';
        final parsedDate = rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : null;
        final computedUpcoming = parsedDate != null
            ? DateTime(parsedDate.year, parsedDate.month, parsedDate.day)
                .isAfter(today)
            : isUpcoming;

        final langCode = (m['original_language'] as String?) ?? 'en';
        final langDisplay = switch (langCode) {
          'gu' => 'Gujarati',
          'hi' => 'Hindi',
          'en' => category == MediaCategory.hollywood
              ? 'Hindi Dubbed • English'
              : 'English',
          _ => langCode.toUpperCase(),
        };

        return MediaTitle(
          id: 'tmdb_${isSeries ? 'tv' : 'mv'}_${m['id']}',
          title: rawTitle.toUpperCase(),
          tagline: computedUpcoming
              ? 'Coming Soon • Mark Your Calendar'
              : 'Released • Official Trailer & Preview',
          overview: (m['overview'] as String?)?.isNotEmpty == true
              ? m['overview'] as String
              : 'Live discovery metadata fetched from TMDB.',
          category: category,
          languageLabel: langDisplay,
          releaseYear: parsedDate?.year ?? 2026,
          rating: ((m['vote_average'] as num?)?.toDouble()) ?? 0.0,
          runtimeMinutes: isSeries ? 45 : 128,
          posterUrl: poster != null
              ? '${AppConfig.tmdbImageBase}$poster'
              : _curatedCatalog.first.posterUrl,
          backdropUrl: backdrop != null
              ? '${AppConfig.tmdbImageBase}$backdrop'
              : (poster != null
                  ? '${AppConfig.tmdbImageBase}$poster'
                  : _curatedCatalog.first.backdropUrl),
          ambientColor: ambient,
          genres: [category.label, langDisplay],
          streamUrl: _sampleStreams[isSeries ? 2 : 1],
          isSeries: isSeries,
          isUpcoming: computedUpcoming,
          isJustReleased: !computedUpcoming,
          releaseDate: parsedDate,
          releaseCountdownLabel: computedUpcoming && parsedDate != null
              ? 'Releasing $rawDate'
              : '',
        );
      }).toList();
      tmdbLoadedCount += mapped.length;
      return mapped;
    } catch (e) {
      tmdbLastError = e.toString();
      return const [];
    }
  }

  Future<List<MediaTitle>> _fetchGcoreCatalog() async {
    try {
      final videos = await GcoreStreamingService.instance.fetchVideos();
      final ready = videos
          .where((v) => v.isReady && v.bestStreamUrl.isNotEmpty)
          .toList();
      final mapped = ready.map((v) {
        final mins =
            v.durationSeconds > 0 ? (v.durationSeconds / 60).round() : 120;
        final poster = v.posterUrl.isNotEmpty
            ? v.posterUrl
            : _curatedCatalog.first.posterUrl;
        return MediaTitle(
          id: 'gcore_${v.id}',
          title: v.name.toUpperCase(),
          tagline: '4K/HD Adaptive Stream • Gcore VOD',
          overview:
              'Hosted in your Gcore Video Streaming library with adaptive HLS playback.',
          category: MediaCategory.hollywood,
          languageLabel: 'Hindi Dubbed • English',
          releaseYear: (v.createdAt ?? DateTime.now()).year,
          rating: 8.8,
          runtimeMinutes: mins.clamp(1, 300),
          posterUrl: poster,
          backdropUrl: poster,
          ambientColor: const Color(0xFF06B6D4),
          genres: const ['Gcore VOD', '4K HLS'],
          streamUrl: v.bestStreamUrl,
          sourceType: VideoSourceType.directHls,
          isDownloadable: false,
          isJustReleased: true,
          releaseDate: v.createdAt ?? DateTime.now(),
        );
      }).toList();
      gcoreLoadedCount = mapped.length;
      return mapped;
    } catch (_) {
      return const [];
    }
  }

  /// Searches TMDB by movie/series title or numeric TMDB ID for Admin Studio auto-fill.
  Future<List<TmdbSearchHit>> searchTmdb(
    String rawQuery, {
    bool isSeries = false,
  }) async {
    final q = rawQuery.trim();
    if (q.isEmpty || !AppConfig.hasTmdb) return const [];

    try {
      final client = await _getTmdbClient();
      final numericId = int.tryParse(q);
      if (numericId != null) {
        final kind = isSeries ? 'tv' : 'movie';
        final resp = await client.get<Map<String, dynamic>>(
          '${AppConfig.tmdbBaseUrl}/$kind/$numericId',
          queryParameters: {
            if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
          },
        );
        final m = resp.data;
        if (m == null) return const [];
        return [TmdbSearchHit.fromMap(m, isSeries: isSeries)];
      }

      final resp = await client.get<Map<String, dynamic>>(
        '${AppConfig.tmdbBaseUrl}/search/${isSeries ? 'tv' : 'movie'}',
        queryParameters: {
          if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
          'query': q,
          'include_adult': false,
        },
      );
      final results = (resp.data?['results'] as List<dynamic>?) ?? const [];
      return results
          .whereType<Map<String, dynamic>>()
          .take(8)
          .map((m) => TmdbSearchHit.fromMap(m, isSeries: isSeries))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Publishes a title and its 4K/HD video source(s) directly to Supabase.
  Future<({bool ok, String message, bool needsRlsPolicy})>
      publishTitleToSupabase({
    int? tmdbId,
    required String title,
    required MediaCategory category,
    required bool isSeries,
    required String originalLanguage,
    required String overview,
    required String posterUrl,
    required String backdropUrl,
    required double rating,
    required int runtimeMinutes,
    required DateTime releaseDate,
    required String sourceType,
    required String primaryStreamUrl,
    String secondaryHindiOrEnglishUrl = '',
    String youtubeVideoId = '',
    String quality = '4K',
    int fileSizeMb = 1800,
    bool isDownloadable = true,
  }) async {
    if (!AppConfig.hasSupabase) {
      return (
        ok: false,
        needsRlsPolicy: false,
        message: 'Supabase keys are missing in assets/env.json.',
      );
    }

    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final relDay =
          DateTime(releaseDate.year, releaseDate.month, releaseDate.day);
      final status = relDay.isAfter(today) ? 'upcoming' : 'released';

      final titlePayload = <String, dynamic>{
        'tmdb_id': ?tmdbId,
        'media_type': isSeries ? 'series' : 'movie',
        'category': category.slug,
        'original_language': originalLanguage,
        'title': title.trim(),
        'tagline': status == 'upcoming'
            ? 'Coming Soon • Mark Your Calendar'
            : '$quality Studio Stream',
        'overview': overview.trim(),
        'poster_url': posterUrl.trim(),
        'backdrop_url': backdropUrl.trim(),
        'rating': double.parse(rating.toStringAsFixed(1)),
        'runtime_minutes': runtimeMinutes,
        'release_at': relDay.toUtc().toIso8601String(),
        'status': status,
      };

      final client = Supabase.instance.client;
      Map<String, dynamic> insertedTitle;
      if (tmdbId != null) {
        insertedTitle = await client
            .from('titles')
            .upsert(titlePayload, onConflict: 'tmdb_id')
            .select('id')
            .single();
      } else {
        insertedTitle = await client
            .from('titles')
            .insert(titlePayload)
            .select('id')
            .single();
      }

      final titleId = insertedTitle['id'];
      final sources = <Map<String, dynamic>>[];
      final primaryLang = switch (category) {
        MediaCategory.gujarati => 'gu',
        MediaCategory.bollywood => 'hi',
        MediaCategory.hollywood => 'en',
        _ => originalLanguage,
      };

      sources.add({
        'title_id': titleId,
        'source_type': sourceType,
        'stream_url': primaryStreamUrl.trim(),
        if (youtubeVideoId.trim().isNotEmpty)
          'youtube_video_id': youtubeVideoId.trim(),
        'quality': quality,
        'file_size_mb': fileSizeMb,
        'is_downloadable':
            sourceType == 'r2_hls' || sourceType == 'youtube_official'
                ? false
                : isDownloadable,
        'audio_languages': [primaryLang],
      });

      if (category == MediaCategory.hollywood &&
          secondaryHindiOrEnglishUrl.trim().isNotEmpty) {
        sources.add({
          'title_id': titleId,
          'source_type': sourceType,
          'stream_url': secondaryHindiOrEnglishUrl.trim(),
          'quality': quality,
          'file_size_mb': fileSizeMb,
          'is_downloadable':
              sourceType == 'r2_hls' ? false : isDownloadable,
          'audio_languages': const ['hi'],
        });
      }

      await client.from('video_sources').insert(sources);
      await loadCatalog(forceRefresh: true);
      return (
        ok: true,
        needsRlsPolicy: false,
        message: 'Published "$title" ($quality) live to CineAura!',
      );
    } on PostgrestException catch (e) {
      final isRls = e.code == '42501' ||
          e.message.toLowerCase().contains('permission') ||
          e.message.toLowerCase().contains('policy');
      return (
        ok: false,
        needsRlsPolicy: isRls,
        message: isRls
            ? 'Supabase write permission required. Sign in below & run the Admin SQL once.'
            : 'Supabase error: ${e.message}',
      );
    } catch (e) {
      return (
        ok: false,
        needsRlsPolicy: false,
        message: 'Publish failed: $e',
      );
    }
  }

  static const _sampleStreams = [
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
    'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/Sintel.mp4',
    'https://dn600303.us.archive.org/0/items/TheFastandtheFuriousJohnIreland1954goofyrip/TheFastandtheFuriousJohnIreland1954goofyrip_512kb.mp4',
  ];

  static final List<MediaTitle> _curatedCatalog = [
    MediaTitle(
      id: 'rann_of_shadows',
      title: 'RANN OF SHADOWS',
      tagline: 'Secrets buried beneath the white desert',
      overview:
          'When mysterious signals emerge from the salt flats of Kutch, an investigative journalist and a local ranger uncover an ancient conspiracy stretching across decades.',
      category: MediaCategory.gujarati,
      languageLabel: 'Gujarati',
      releaseYear: 2026,
      rating: 8.7,
      runtimeMinutes: 48,
      posterUrl:
          'https://images.unsplash.com/photo-1509316785289-025f5b846b35?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1509316785289-025f5b846b35?w=1200',
      ambientColor: const Color(0xFFF59E0B),
      genres: const ['Gujarati', 'Mystery', 'Thriller'],
      streamUrl: _sampleStreams[2],
      isSeries: true,
      isJustReleased: true,
      fileSizeMb: 640,
      chapters: const [
        VideoChapter(
          title: 'Intro • Salt Horizon',
          startSeconds: 0,
          sceneColor: Color(0xFF8B5CF6),
        ),
        VideoChapter(
          title: 'Desert Chase',
          startSeconds: 18,
          sceneColor: Color(0xFFF59E0B),
        ),
        VideoChapter(
          title: 'Midnight Signal',
          startSeconds: 36,
          sceneColor: Color(0xFFEF4444),
        ),
      ],
      episodes: [
        EpisodeItem(
          id: 'ros_1',
          seasonNumber: 1,
          episodeNumber: 1,
          title: 'The Salt Horizon',
          overview:
              'An eerie radio transmission from the coastal salt flats changes everything.',
          stillUrl:
              'https://images.unsplash.com/photo-1509316785289-025f5b846b35?w=800',
          runtimeMinutes: 48,
          streamUrl: _sampleStreams[2],
          introStartSec: 4,
          introEndSec: 16,
          fileSizeMb: 420,
        ),
        EpisodeItem(
          id: 'ros_2',
          seasonNumber: 1,
          episodeNumber: 2,
          title: 'Echoes in the Mist',
          overview:
              'Dev and Maya trace the last known coordinates into the foggy marsh.',
          stillUrl:
              'https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?w=800',
          runtimeMinutes: 52,
          streamUrl: _sampleStreams[1],
          introStartSec: 4,
          introEndSec: 16,
          fileSizeMb: 460,
        ),
        EpisodeItem(
          id: 'ros_3',
          seasonNumber: 2,
          episodeNumber: 1,
          title: 'Crimson Tide',
          overview:
              'Season 2 opens as buried secrets surface along the desolate shore.',
          stillUrl:
              'https://images.unsplash.com/photo-1507525428034-b723cf961d3e?w=800',
          runtimeMinutes: 45,
          streamUrl: _sampleStreams[0],
          introStartSec: 4,
          introEndSec: 16,
          fileSizeMb: 390,
        ),
      ],
    ),
    MediaTitle(
      id: 'neon_eclipse',
      title: 'NEON ECLIPSE',
      tagline: 'When the grid falls dark, only rebels see',
      overview:
          'In a rain-soaked megacity powered by orbital mirrors, three strangers race against a 12-hour blackout engineered to erase an entire district.',
      category: MediaCategory.hollywood,
      languageLabel: 'English',
      releaseYear: 2026,
      rating: 8.4,
      runtimeMinutes: 128,
      posterUrl:
          'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=1200',
      ambientColor: const Color(0xFF8B5CF6),
      genres: const ['Hollywood', 'Sci-Fi', 'Action'],
      streamUrl: _sampleStreams[1],
      isJustReleased: true,
      fileSizeMb: 820,
      chapters: const [
        VideoChapter(
          title: 'Orbital Intro',
          startSeconds: 0,
          sceneColor: Color(0xFF8B5CF6),
        ),
        VideoChapter(
          title: 'Sector 7 Heist',
          startSeconds: 20,
          sceneColor: Color(0xFF06B6D4),
        ),
        VideoChapter(
          title: 'Eclipse Finale',
          startSeconds: 40,
          sceneColor: Color(0xFFEC4899),
        ),
      ],
    ),
    MediaTitle(
      id: 'mumbai_noir',
      title: 'MUMBAI NOIR',
      tagline: 'Every alley keeps a score',
      overview:
          'A sharp-witted sound recordist accidentally captures a confession on Marine Drive and must outsmart Mumbai’s underworld before dawn.',
      category: MediaCategory.bollywood,
      languageLabel: 'Hindi',
      releaseYear: 2026,
      rating: 8.9,
      runtimeMinutes: 142,
      posterUrl:
          'https://images.unsplash.com/photo-1514565131-fce0801e5785?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1514565131-fce0801e5785?w=1200',
      ambientColor: const Color(0xFFEF4444),
      genres: const ['Bollywood', 'Thriller', 'Crime'],
      streamUrl: _sampleStreams[0],
      isJustReleased: true,
      fileSizeMb: 760,
      chapters: const [
        VideoChapter(
          title: 'Marine Drive Tape',
          startSeconds: 0,
          sceneColor: Color(0xFFEF4444),
        ),
        VideoChapter(
          title: 'Monsoon Pursuit',
          startSeconds: 15,
          sceneColor: Color(0xFFF59E0B),
        ),
      ],
    ),
    MediaTitle(
      id: 'midnight_signal',
      title: 'MIDNIGHT SIGNAL',
      tagline: 'Season 1 • All Episodes Streaming',
      overview:
          'A gripping Indian sci-fi web series following an isolated observatory team decoding deep-space pulses.',
      category: MediaCategory.webSeries,
      languageLabel: 'Hindi • English',
      releaseYear: 2026,
      rating: 8.6,
      runtimeMinutes: 46,
      posterUrl:
          'https://images.unsplash.com/photo-1451187580459-43490279c0fa?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1451187580459-43490279c0fa?w=1200',
      ambientColor: const Color(0xFF06B6D4),
      genres: const ['Web Series', 'Sci-Fi', 'Drama'],
      streamUrl: _sampleStreams[2],
      isSeries: true,
      fileSizeMb: 510,
      episodes: [
        EpisodeItem(
          id: 'ms_1',
          seasonNumber: 1,
          episodeNumber: 1,
          title: 'First Frequency',
          overview: 'The dish locks onto a repeating rhythm at 00:00 IST.',
          stillUrl:
              'https://images.unsplash.com/photo-1451187580459-43490279c0fa?w=800',
          runtimeMinutes: 46,
          streamUrl: _sampleStreams[2],
          fileSizeMb: 380,
        ),
        EpisodeItem(
          id: 'ms_2',
          seasonNumber: 1,
          episodeNumber: 2,
          title: 'Midnight Signal',
          overview: 'A second signal echoes back from underneath the facility.',
          stillUrl:
              'https://images.unsplash.com/photo-1462331940025-496dfbfc7564?w=800',
          runtimeMinutes: 54,
          streamUrl: _sampleStreams[1],
          fileSizeMb: 440,
        ),
      ],
    ),
    MediaTitle(
      id: 'agantuk_upcoming',
      title: 'AGANTUK: PREMIERE',
      tagline: 'Simultaneous Platform Premiere • Tear Ticket to Unlock',
      overview:
          'A gripping Gujarati mystery drama releasing simultaneously in theaters and on CineAura. Tear your digital premiere ticket to unlock full playback!',
      category: MediaCategory.gujarati,
      languageLabel: 'Gujarati',
      releaseYear: 2026,
      rating: 9.0,
      runtimeMinutes: 134,
      posterUrl:
          'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=1200',
      ambientColor: const Color(0xFFF59E0B),
      genres: const ['Gujarati', 'Mystery', 'Premiere'],
      streamUrl: _sampleStreams[1],
      isUpcoming: true,
      releaseCountdownLabel: 'Releasing Today • 8:00 PM',
      fileSizeMb: 690,
    ),
    MediaTitle(
      id: 'sitaare_bollywood',
      title: 'CHAKRAVYUH 2026',
      tagline: 'Upcoming Bollywood Heist Thriller',
      overview:
          'Two rival detectives join forces across Jaipur and Mumbai to stop a digital heist synchronized to the stock bell.',
      category: MediaCategory.bollywood,
      languageLabel: 'Hindi',
      releaseYear: 2026,
      rating: 8.5,
      runtimeMinutes: 138,
      posterUrl:
          'https://images.unsplash.com/photo-1485846234645-a62644f84728?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1485846234645-a62644f84728?w=1200',
      ambientColor: const Color(0xFFEC4899),
      genres: const ['Bollywood', 'Action', 'Thriller'],
      streamUrl: _sampleStreams[0],
      isUpcoming: true,
      releaseCountdownLabel: 'Releasing Friday • 9:00 PM',
      fileSizeMb: 710,
    ),
  ];
}

/// Lightweight TMDB search match used to auto-fill Admin Studio metadata.
class TmdbSearchHit {
  const TmdbSearchHit({
    required this.tmdbId,
    required this.title,
    required this.overview,
    required this.posterUrl,
    required this.backdropUrl,
    required this.originalLanguage,
    required this.rating,
    required this.runtimeMinutes,
    required this.isSeries,
    this.releaseDate,
  });

  final int tmdbId;
  final String title;
  final String overview;
  final String posterUrl;
  final String backdropUrl;
  final String originalLanguage;
  final double rating;
  final int runtimeMinutes;
  final bool isSeries;
  final DateTime? releaseDate;

  MediaCategory get inferredCategory {
    if (isSeries) return MediaCategory.webSeries;
    return switch (originalLanguage) {
      'gu' => MediaCategory.gujarati,
      'hi' => MediaCategory.bollywood,
      _ => MediaCategory.hollywood,
    };
  }

  factory TmdbSearchHit.fromMap(
    Map<String, dynamic> m, {
    required bool isSeries,
  }) {
    final poster = m['poster_path'] as String?;
    final backdrop = m['backdrop_path'] as String?;
    final rawDate = (m['release_date'] as String?) ??
        (m['first_air_date'] as String?) ??
        '';
    return TmdbSearchHit(
      tmdbId: (m['id'] as num?)?.toInt() ?? 0,
      title: ((m['title'] as String?) ?? (m['name'] as String?) ?? 'Untitled')
          .trim(),
      overview: (m['overview'] as String?)?.trim() ?? '',
      posterUrl: poster != null ? '${AppConfig.tmdbImageBase}$poster' : '',
      backdropUrl: backdrop != null
          ? '${AppConfig.tmdbImageBase}$backdrop'
          : (poster != null ? '${AppConfig.tmdbImageBase}$poster' : ''),
      originalLanguage:
          ((m['original_language'] as String?) ?? 'en').toLowerCase(),
      rating: ((m['vote_average'] as num?)?.toDouble()) ?? 0.0,
      runtimeMinutes:
          (m['runtime'] as num?)?.toInt() ?? (isSeries ? 45 : 130),
      isSeries: isSeries,
      releaseDate: rawDate.length >= 8 ? DateTime.tryParse(rawDate) : null,
    );
  }
}
