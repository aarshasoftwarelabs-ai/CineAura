import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/cinema_partner.dart';
import '../../models/media_title.dart';
import '../config/app_config.dart';
import 'gcore_streaming_service.dart';

/// Hybrid catalog service combining curated 4-category titles (Web Series,
/// Hollywood, Bollywood, Gujarati) with live public APIs (Internet Archive &
/// TVMaze), plus TMDB (with DoH fallback for ISP DNS blocks) & Supabase sync.
class CatalogService {
  CatalogService._();
  static final CatalogService instance = CatalogService._();

  static const Set<String> southLanguageCodes = {'te', 'ta', 'kn', 'ml'};

  /// Guarantees South Indian movies (te/ta/kn/ml) stay in [MediaCategory.south]
  /// and English movies stay in [MediaCategory.hollywood] without mixing.
  static MediaCategory strictCategoryFor({
    required MediaCategory rawCategory,
    required String originalLanguage,
    required bool isSeries,
  }) {
    if (isSeries) return MediaCategory.webSeries;
    final lang = originalLanguage.trim().toLowerCase();
    if (southLanguageCodes.contains(lang)) return MediaCategory.south;
    if (lang == 'gu') return MediaCategory.gujarati;
    if (lang == 'en') return MediaCategory.hollywood;
    if (rawCategory == MediaCategory.webSeries) return MediaCategory.bollywood;
    return rawCategory;
  }

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 7),
      receiveTimeout: const Duration(seconds: 9),
    ),
  );

  Dio? _tmdbDio;
  Future<Dio>? _tmdbDioFuture;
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
            a.address.startsWith('49.44.') ||
            a.address.startsWith('10.') ||
            a.address.startsWith('192.168.') ||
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

  Future<Dio> _getTmdbClient() {
    if (_tmdbDio != null) return Future.value(_tmdbDio!);
    return _tmdbDioFuture ??= _initTmdbClient();
  }

  Future<Dio> _initTmdbClient() async {
    try {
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
              if (uri.host != 'api.themoviedb.org') {
                return Socket.startConnect(uri.host, uri.port);
              }
              try {
                final task = await Socket.startConnect(resolvedIp, uri.port)
                    .timeout(const Duration(seconds: 4));
                final secure = task.socket.then(
                  (sock) => SecureSocket.secure(sock, host: uri.host),
                );
                return ConnectionTask.fromSocket(secure, task.cancel);
              } catch (_) {
                // Fallback to OS DNS / IPv6 dual-stack on 5G+ mobile carriers
                final task = await Socket.startConnect(uri.host, uri.port);
                final secure = task.socket.then(
                  (sock) => SecureSocket.secure(sock, host: uri.host),
                );
                return ConnectionTask.fromSocket(secure, task.cancel);
              }
            };
            return client;
          },
        );
      }
      _tmdbDio = dio;
      return dio;
    } finally {
      _tmdbDioFuture = null;
    }
  }

  Future<List<MediaTitle>> loadCatalog({bool forceRefresh = false}) async {
    if (_cachedCatalog != null && !forceRefresh) {
      return _cachedCatalog!;
    }

    if (forceRefresh) {
      _tmdbDio = null;
      _resolvedTmdbIp = null;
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
          category: MediaCategory.south,
          langFilter: 'te|ta|kn|ml',
          region: 'IN',
          maxReleaseDate: todayStr,
          ambient: const Color(0xFF10B981),
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/movie',
          category: MediaCategory.hollywood,
          langFilter: 'en',
          maxReleaseDate: todayStr,
          ambient: const Color(0xFF8B5CF6),
        ),
        // Indian OTT Web Series ONLY (Pages 1-3 top hits + 2024-2026 latest)
        _fetchTmdbDiscover(
          endpoint: 'discover/tv',
          category: MediaCategory.webSeries,
          langFilter: 'hi|en|gu',
          originCountry: 'IN',
          withoutGenres: '10766,10767,10764,10763,10762',
          watchProviders: '8|119|122|237|232|515',
          watchRegion: 'IN',
          minReleaseDate: '2018-01-01',
          maxReleaseDate: todayStr,
          sortBy: 'vote_count.desc',
          page: 1,
          limit: 20,
          ambient: const Color(0xFF06B6D4),
          isSeries: true,
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/tv',
          category: MediaCategory.webSeries,
          langFilter: 'hi|en|gu',
          originCountry: 'IN',
          withoutGenres: '10766,10767,10764,10763,10762',
          watchProviders: '8|119|122|237|232|515',
          watchRegion: 'IN',
          minReleaseDate: '2018-01-01',
          maxReleaseDate: todayStr,
          sortBy: 'vote_count.desc',
          page: 2,
          limit: 20,
          ambient: const Color(0xFF06B6D4),
          isSeries: true,
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/tv',
          category: MediaCategory.webSeries,
          langFilter: 'hi|en|gu',
          originCountry: 'IN',
          withoutGenres: '10766,10767,10764,10763,10762',
          watchProviders: '8|119|122|237|232|515',
          watchRegion: 'IN',
          minReleaseDate: '2018-01-01',
          maxReleaseDate: todayStr,
          sortBy: 'vote_count.desc',
          page: 3,
          limit: 20,
          ambient: const Color(0xFF06B6D4),
          isSeries: true,
        ),
        _fetchTmdbDiscover(
          endpoint: 'discover/tv',
          category: MediaCategory.webSeries,
          langFilter: 'hi|en|gu',
          originCountry: 'IN',
          withoutGenres: '10766,10767,10764,10763,10762',
          watchProviders: '8|119|122|237|232|515',
          watchRegion: 'IN',
          minReleaseDate: '2024-01-01',
          maxReleaseDate: todayStr,
          voteCountGte: 2,
          sortBy: 'popularity.desc',
          page: 1,
          limit: 20,
          ambient: const Color(0xFF06B6D4),
          isSeries: true,
        ),
        // Coming Soon movies & Indian web series across all 5 worlds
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
          category: MediaCategory.south,
          langFilter: 'te|ta|kn|ml',
          region: 'IN',
          minReleaseDate: tomorrowStr,
          sortBy: 'popularity.desc',
          ambient: const Color(0xFF10B981),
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
        _fetchTmdbDiscover(
          endpoint: 'discover/tv',
          category: MediaCategory.webSeries,
          langFilter: 'hi|en|gu',
          originCountry: 'IN',
          withoutGenres: '10766,10767,10764,10763,10762',
          minReleaseDate: tomorrowStr,
          sortBy: 'popularity.desc',
          limit: 20,
          ambient: const Color(0xFF06B6D4),
          isSeries: true,
          isUpcoming: true,
        ),
      ],
      _fetchArchivePublicMovies(),
    ]);

    final combined = mergeLiveResults(liveResults);
    // Keep live working API data; only add emergency fallback entries when
    // offline OR when live Coming Soon feeds failed on mobile carrier networks.
    if (combined.isEmpty) {
      combined.addAll(_curatedCatalog);
    } else if (!combined.any((m) => m.isComingSoon)) {
      combined.addAll(_curatedCatalog.where((m) => m.isComingSoon));
    }

    if (AppConfig.hasGcore) {
      markDeadOrUnreadyStreamsAsPending(
        combined,
        GcoreStreamingService.instance,
      );
    }

    if (AppConfig.hasTmdb) {
      await _hydrateMissingTmdbArtwork(combined);
      deduplicateHydratedByTmdbId(combined);
    }
    if (AppConfig.hasSupabase) {
      await _attachUploadRequestCounts(combined);
    }

    debugPrint(
      'CineAura Catalog loaded=${combined.length} | hasTmdb=${AppConfig.hasTmdb} | tmdbLoaded=$tmdbLoadedCount | err=$tmdbLastError',
    );
    _cachedCatalog = combined;
    return combined;
  }

  final Map<String, String?> _trailerCache = {};
  final Map<String, List<CastMember>> _castCache = {};
  final Map<String, List<SeasonInfo>> _seasonsCache = {};
  final Map<String, SeasonInfo> _seasonDetailCache = {};
  final Map<String, WatchProvidersResult> _watchProvidersCache = {};

  /// Parses TMDB `watch/providers` payload prioritizing India (`IN`),
  /// with fallback to `US`, returning deduplicated official OTT platforms.
  static WatchProvidersResult parseWatchProvidersResponse(
    Map<String, dynamic> data,
  ) {
    final results = data['results'];
    if (results is! Map<String, dynamic>) {
      return const WatchProvidersResult();
    }
    String region = 'IN';
    var regionMap = results['IN'] as Map<String, dynamic>?;
    if (regionMap == null ||
        ((regionMap['flatrate'] as List?)?.isEmpty != false &&
            (regionMap['free'] as List?)?.isEmpty != false &&
            (regionMap['ads'] as List?)?.isEmpty != false &&
            (regionMap['rent'] as List?)?.isEmpty != false &&
            (regionMap['buy'] as List?)?.isEmpty != false)) {
      if (results['US'] is Map<String, dynamic>) {
        region = 'US';
        regionMap = results['US'] as Map<String, dynamic>;
      }
    }
    if (regionMap == null) return const WatchProvidersResult();

    final link = (regionMap['link'] as String? ?? '').trim();
    final seenNames = <String>{};
    final items = <WatchProviderItem>[];

    void addBucket(String key, String label) {
      final list = regionMap?[key];
      if (list is! List) return;
      for (final raw in list) {
        if (raw is! Map<String, dynamic>) continue;
        final name = (raw['provider_name'] as String? ?? '').trim();
        if (name.isEmpty || !seenNames.add(name.toLowerCase())) continue;
        final logoPath = (raw['logo_path'] as String? ?? '').trim();
        items.add(
          WatchProviderItem(
            name: name,
            logoUrl: logoPath.isNotEmpty
                ? '${AppConfig.tmdbProfileBase}$logoPath'
                : '',
            accessType: label,
          ),
        );
      }
    }

    addBucket('flatrate', 'Stream');
    addBucket('free', 'Free');
    addBucket('ads', 'Free Ads');
    addBucket('rent', 'Rent');
    addBucket('buy', 'Buy');

    return WatchProvidersResult(
      watchLink: link,
      regionCode: region,
      providers: items.take(8).toList(),
    );
  }

  WatchProvidersResult cachedWatchProvidersFor(MediaTitle title) =>
      _watchProvidersCache[title.id] ?? const WatchProvidersResult();

  Future<WatchProvidersResult> fetchWatchProviders(MediaTitle title) async {
    final cached = _watchProvidersCache[title.id];
    if (cached != null) return cached;
    if (!AppConfig.hasTmdb) return const WatchProvidersResult();
    try {
      final resolved = await _resolveTmdbKindAndId(title);
      if (resolved.numericId == null) return const WatchProvidersResult();
      final client = await _getTmdbClient();
      final resp = await client.get<Map<String, dynamic>>(
        '${AppConfig.tmdbBaseUrl}/${resolved.kind}/${resolved.numericId}/watch/providers',
        queryParameters: {
          if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
        },
      );
      final parsed = parseWatchProvidersResponse(resp.data ?? const {});
      _watchProvidersCache[title.id] = parsed;
      return parsed;
    } catch (_) {
      return const WatchProvidersResult();
    }
  }

  Future<({String kind, String? numericId})> _resolveTmdbKindAndId(
    MediaTitle title,
  ) async {
    String kind = title.isSeries ? 'tv' : 'movie';
    String? numericId;
    if (title.id.startsWith('tmdb_')) {
      final parts = title.id.split('_');
      if (parts.length >= 3) {
        kind = parts[1] == 'tv' ? 'tv' : 'movie';
        numericId = parts[2];
      }
    } else if (title.tmdbId != null && title.tmdbId! > 0) {
      numericId = '${title.tmdbId}';
    }
    if (numericId != null) return (kind: kind, numericId: numericId);
    if (!AppConfig.hasTmdb) return (kind: kind, numericId: null);

    try {
      final client = await _getTmdbClient();
      final split = splitTitleAndYear(title.title);
      if (split.query.isEmpty) return (kind: kind, numericId: null);
      final yearParam = kind == 'tv' ? 'first_air_date_year' : 'year';
      var searchResp = await client.get<Map<String, dynamic>>(
        '${AppConfig.tmdbBaseUrl}/search/$kind',
        queryParameters: {
          if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
          'query': split.query,
          yearParam: ?split.year,
          'include_adult': false,
        },
      );
      var results =
          (searchResp.data?['results'] as List<dynamic>?) ?? const [];
      if (results.isEmpty && split.year != null) {
        searchResp = await client.get<Map<String, dynamic>>(
          '${AppConfig.tmdbBaseUrl}/search/$kind',
          queryParameters: {
            if (AppConfig.tmdbApiKey.isNotEmpty)
              'api_key': AppConfig.tmdbApiKey,
            'query': split.query,
            'include_adult': false,
          },
        );
        results = (searchResp.data?['results'] as List<dynamic>?) ?? const [];
      }
      if (results.isNotEmpty) {
        final first = results.first as Map<String, dynamic>;
        final foundId = (first['id'] as num?)?.toInt();
        if (foundId != null && foundId > 0) {
          numericId = '$foundId';
        }
      }
    } catch (_) {}
    return (kind: kind, numericId: numericId);
  }

  /// Returns cached or inline seasons for any web series (grouped cleanly).
  List<SeasonInfo> cachedSeasonsFor(MediaTitle title) {
    final cached = _seasonsCache[title.id];
    if (cached != null && cached.isNotEmpty) return cached;
    if (title.seasons.isNotEmpty) return title.seasons;
    if (title.episodes.isNotEmpty) {
      final grouped = <int, List<EpisodeItem>>{};
      for (final ep in title.episodes) {
        (grouped[ep.seasonNumber] ??= []).add(ep);
      }
      final nums = grouped.keys.toList()..sort();
      return nums
          .map(
            (n) => SeasonInfo(
              seasonNumber: n,
              name: 'Season $n',
              posterUrl: title.posterUrl,
              episodeCount: grouped[n]!.length,
              episodes: grouped[n]!,
            ),
          )
          .toList();
    }
    return const [];
  }

  /// Fetches real Actors/Cast (with profile photos), Series Seasons, and
  /// Official YouTube Trailer from TMDB for any title.
  Future<({List<CastMember> cast, String? trailerKey})>
      fetchTmdbDetailsAndCast(MediaTitle title) async {
    if (_castCache.containsKey(title.id)) {
      return (
        cast: _castCache[title.id]!,
        trailerKey: _trailerCache[title.id],
      );
    }
    if (!AppConfig.hasTmdb) {
      return (
        cast: title.cast.isNotEmpty ? title.cast : _fallbackCastFor(title),
        trailerKey: title.trailerYoutubeKey,
      );
    }

    try {
      final client = await _getTmdbClient();
      final resolved = await _resolveTmdbKindAndId(title);
      final kind = resolved.kind;
      final numericId = resolved.numericId;

      if (numericId == null) {
        return (
          cast: title.cast.isNotEmpty ? title.cast : _fallbackCastFor(title),
          trailerKey: title.trailerYoutubeKey,
        );
      }

      final resp = await client.get<Map<String, dynamic>>(
        '${AppConfig.tmdbBaseUrl}/$kind/$numericId',
        queryParameters: {
          if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
          'append_to_response': 'credits,videos,watch/providers',
        },
      );
      final data = resp.data ?? const {};
      final wpRaw = data['watch/providers'];
      if (wpRaw is Map<String, dynamic>) {
        _watchProvidersCache[title.id] = parseWatchProvidersResponse(wpRaw);
      }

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

      // Parse TV Seasons when this title is a Web Series
      if (title.isSeries && data['seasons'] is List<dynamic>) {
        final rawSeasons = (data['seasons'] as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();
        final filtered = rawSeasons
            .where((s) => ((s['season_number'] as num?)?.toInt() ?? 0) > 0)
            .toList();
        final sourceSeasons = filtered.isNotEmpty ? filtered : rawSeasons;
        final existingByNum = {
          for (final s in title.seasons) s.seasonNumber: s,
        };
        final epBySeason = <int, List<EpisodeItem>>{};
        for (final ep in title.episodes) {
          (epBySeason[ep.seasonNumber] ??= []).add(ep);
        }

        final parsedSeasons = sourceSeasons.map((s) {
          final numVal = (s['season_number'] as num?)?.toInt() ?? 1;
          final existing = existingByNum[numVal];
          final posterPath = s['poster_path'] as String?;
          final airStr = s['air_date'] as String?;
          final airDate =
              (airStr != null && airStr.isNotEmpty)
                  ? DateTime.tryParse(airStr)
                  : existing?.airDate;
          final rawName = (s['name'] as String?)?.trim() ?? '';
          final name = rawName.isNotEmpty ? rawName : 'Season $numVal';
          final ov = ((s['overview'] as String?) ?? '').trim();
          final poster = posterPath != null
              ? '${AppConfig.tmdbImageBase}$posterPath'
              : (existing?.posterUrl.isNotEmpty == true
                  ? existing!.posterUrl
                  : title.posterUrl);
          return SeasonInfo(
            seasonNumber: numVal,
            name: name,
            overview: ov.isNotEmpty ? ov : (existing?.overview ?? title.overview),
            posterUrl: poster,
            airDate: airDate,
            episodeCount:
                (s['episode_count'] as num?)?.toInt() ??
                existing?.episodeCount ??
                0,
            trailerYoutubeKey: existing?.trailerYoutubeKey,
            episodes:
                existing?.episodes.isNotEmpty == true
                    ? existing!.episodes
                    : (epBySeason[numVal] ?? const []),
          );
        }).toList()
          ..sort((a, b) => a.seasonNumber.compareTo(b.seasonNumber));
        if (parsedSeasons.isNotEmpty) {
          _seasonsCache[title.id] = parsedSeasons;
        }
      }

      // Parse & verify Official YouTube Trailer (rejects Tamil/Kannada/Urdu or mismatched trailers)
      final rawVideos =
          (data['videos']?['results'] as List<dynamic>?) ?? const [];
      final verifiedKey = await _pickVerifiedTrailerKey(
        rawVideos: rawVideos,
        presetKey: title.trailerYoutubeKey,
        title: title,
      );

      _castCache[title.id] = castList;
      _trailerCache[title.id] = verifiedKey;
      return (cast: castList, trailerKey: verifiedKey);
    } catch (_) {
      return (cast: _fallbackCastFor(title), trailerKey: null);
    }
  }

  /// Fetches real episodes and the season-specific verified YouTube trailer
  /// for a given [seasonNumber] of any Web Series.
  Future<SeasonInfo?> fetchTmdbSeasonDetails(
    MediaTitle title,
    int seasonNumber,
  ) async {
    final cacheKey = '${title.id}_s$seasonNumber';
    final cachedDetail = _seasonDetailCache[cacheKey];
    if (cachedDetail != null) return cachedDetail;

    final existingSeasons = cachedSeasonsFor(title);
    final baseSeason = existingSeasons
        .where((s) => s.seasonNumber == seasonNumber)
        .firstOrNull;
    final uploadedEps = title.episodes
        .where((e) => e.seasonNumber == seasonNumber)
        .toList();

    if (!AppConfig.hasTmdb) {
      final fallback = baseSeason ??
          SeasonInfo(
            seasonNumber: seasonNumber,
            name: 'Season $seasonNumber',
            posterUrl: title.posterUrl,
            episodeCount: uploadedEps.length,
            episodes: uploadedEps,
          );
      return fallback;
    }

    try {
      final resolved = await _resolveTmdbKindAndId(title);
      if (resolved.numericId == null) {
        return baseSeason;
      }
      final client = await _getTmdbClient();
      final resp = await client.get<Map<String, dynamic>>(
        '${AppConfig.tmdbBaseUrl}/tv/${resolved.numericId}/season/$seasonNumber',
        queryParameters: {
          if (AppConfig.tmdbApiKey.isNotEmpty) 'api_key': AppConfig.tmdbApiKey,
          'append_to_response': 'videos',
        },
      );
      final data = resp.data ?? const {};
      final rawEps = (data['episodes'] as List<dynamic>?) ?? const [];
      final uploadedByNum = {
        for (final ep in uploadedEps) ep.episodeNumber: ep,
      };

      final episodes = rawEps.whereType<Map<String, dynamic>>().map((ep) {
        final epNum = (ep['episode_number'] as num?)?.toInt() ?? 1;
        final existingEp = uploadedByNum[epNum];
        final still = ep['still_path'] as String?;
        return EpisodeItem(
          id: existingEp?.id ?? 'tmdb_s${seasonNumber}_e$epNum',
          seasonNumber: seasonNumber,
          episodeNumber: epNum,
          title:
              ((ep['name'] as String?)?.trim().isNotEmpty == true)
                  ? ep['name'] as String
                  : (existingEp?.title ?? 'Episode $epNum'),
          overview:
              ((ep['overview'] as String?)?.trim().isNotEmpty == true)
                  ? ep['overview'] as String
                  : (existingEp?.overview ?? ''),
          stillUrl:
              still != null
                  ? '${AppConfig.tmdbImageBase}$still'
                  : (existingEp?.stillUrl ??
                      baseSeason?.posterUrl ??
                      title.posterUrl),
          runtimeMinutes:
              (ep['runtime'] as num?)?.toInt() ??
              existingEp?.runtimeMinutes ??
              title.runtimeMinutes,
          streamUrl: existingEp?.streamUrl ?? '',
          fileSizeMb: existingEp?.fileSizeMb ?? 350,
          isDownloadable: existingEp?.isDownloadable ?? false,
        );
      }).toList()
        ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));

      // Prefer uploaded episode streams if TMDB returned none.
      final mergedEpisodes = episodes.isNotEmpty ? episodes : uploadedEps;

      final seasonVideos =
          (data['videos']?['results'] as List<dynamic>?) ?? const [];
      var verifiedSeasonTrailer = await _pickVerifiedTrailerKey(
        rawVideos: seasonVideos,
        presetKey: baseSeason?.trailerYoutubeKey,
        title: title,
        seasonNumber: seasonNumber,
      );
      if (verifiedSeasonTrailer == null && seasonNumber == 1) {
        verifiedSeasonTrailer = await fetchTmdbTrailerKey(title);
      }

      final posterPath = data['poster_path'] as String?;
      final airStr = data['air_date'] as String?;
      final info = SeasonInfo(
        seasonNumber: seasonNumber,
        name:
            ((data['name'] as String?)?.trim().isNotEmpty == true)
                ? data['name'] as String
                : (baseSeason?.name ?? 'Season $seasonNumber'),
        overview:
            ((data['overview'] as String?)?.trim().isNotEmpty == true)
                ? data['overview'] as String
                : (baseSeason?.overview ?? title.overview),
        posterUrl:
            posterPath != null
                ? '${AppConfig.tmdbImageBase}$posterPath'
                : (baseSeason?.posterUrl ?? title.posterUrl),
        airDate:
            (airStr != null && airStr.isNotEmpty)
                ? DateTime.tryParse(airStr)
                : baseSeason?.airDate,
        episodeCount: mergedEpisodes.length,
        trailerYoutubeKey: verifiedSeasonTrailer,
        episodes: mergedEpisodes,
      );
      _seasonDetailCache[cacheKey] = info;
      return info;
    } catch (_) {
      return baseSeason;
    }
  }

  /// Ensures trailer titles strictly use Hindi/English/Gujarati (no Tamil,
  /// Kannada, Urdu, etc.) and actually match the requested movie title.
  static bool isAllowedAndMatchingTrailerTitle(
    String youtubeTitle,
    String movieTitle,
  ) {
    final ytLower = youtubeTitle.toLowerCase();
    final mvLower = cleanSearchTitle(movieTitle).toLowerCase();
    const bannedLangs = [
      'tamil',
      'kannada',
      'urdu',
      'malayalam',
      'tulu',
      'bhojpuri',
      'odia',
      'marathi',
      'bengali',
      'punjabi',
    ];
    for (final lang in bannedLangs) {
      if (RegExp('\\b$lang\\b').hasMatch(ytLower) && !mvLower.contains(lang)) {
        return false;
      }
    }
    if (RegExp(r'\btelugu\b').hasMatch(ytLower) &&
        !RegExp(r'\bhindi\b').hasMatch(ytLower) &&
        !mvLower.contains('telugu')) {
      return false;
    }

    final mvTokens = mvLower
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where(
          (w) =>
              w.length >= 2 &&
              !const {
                'the',
                'and',
                'of',
                'in',
                'a',
                'an',
                'part',
                'movie',
              }.contains(w) &&
              !RegExp(r'^(19|20)\d{2}$').hasMatch(w),
        )
        .toList();
    if (mvTokens.isEmpty) return true;

    final ytClean = ytLower.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    final ytWords = ytClean.split(RegExp(r'\s+')).toSet();
    var hits = 0;
    for (final tok in mvTokens) {
      if (ytWords.contains(tok) || (tok.length >= 4 && ytClean.contains(tok))) {
        hits++;
      }
    }
    final minNeeded = mvTokens.length <= 2
        ? mvTokens.length
        : (mvTokens.length * 0.6).ceil();
    return hits >= minNeeded;
  }

  Future<bool> _verifyYoutubeKeyMatchesTitle(
    String key,
    String movieTitle,
  ) async {
    if (key.trim().isEmpty) return false;
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        'https://www.youtube.com/oembed',
        queryParameters: {
          'url': 'https://www.youtube.com/watch?v=$key',
          'format': 'json',
        },
        options: Options(receiveTimeout: const Duration(seconds: 5)),
      );
      final ytTitle = (resp.data?['title'] as String?) ?? '';
      if (ytTitle.isEmpty) return false;
      return isAllowedAndMatchingTrailerTitle(ytTitle, movieTitle);
    } catch (_) {
      return false;
    }
  }

  Future<String?> _pickVerifiedTrailerKey({
    required List<dynamic> rawVideos,
    required String? presetKey,
    required MediaTitle title,
    int? seasonNumber,
  }) async {
    final candidates = <String>[];
    if (presetKey != null && presetKey.trim().isNotEmpty) {
      candidates.add(presetKey.trim());
    }

    final preferredLangs = switch (title.category) {
      MediaCategory.gujarati => const ['gu'],
      MediaCategory.bollywood || MediaCategory.south => const ['hi'],
      MediaCategory.hollywood || MediaCategory.webSeries || MediaCategory.all =>
        const ['hi', 'en'],
    };
    const blockedIsoLangs = {'ta', 'kn', 'ur', 'ml', 'te', 'bn', 'mr', 'pa'};

    final parsed = <({String key, int score})>[];
    for (final raw in rawVideos) {
      final v = raw as Map<String, dynamic>;
      if (v['site'] != 'YouTube' || v['key'] is! String) continue;
      final key = (v['key'] as String).trim();
      final isoLang = ((v['iso_639_1'] as String?) ?? '').toLowerCase();
      final vName = ((v['name'] as String?) ?? '').toLowerCase();
      final type = ((v['type'] as String?) ?? '').toLowerCase();
      if (blockedIsoLangs.contains(isoLang)) continue;
      if (const ['tamil', 'kannada', 'urdu', 'malayalam']
          .any((b) => vName.contains(b))) {
        continue;
      }
      var score = 0;
      if (type == 'trailer') score += 10;
      if (type == 'teaser') score += 4;
      if (preferredLangs.contains(isoLang)) score += 6;
      if (vName.contains('hindi') || vName.contains('gujarati')) score += 4;
      if (seasonNumber != null &&
          (vName.contains('season $seasonNumber') ||
              vName.contains('s$seasonNumber') ||
              vName.contains('s0$seasonNumber'))) {
        score += 8;
      }
      parsed.add((key: key, score: score));
    }
    parsed.sort((a, b) => b.score.compareTo(a.score));
    for (final p in parsed) {
      if (!candidates.contains(p.key)) candidates.add(p.key);
    }

    for (final key in candidates.take(4)) {
      if (await _verifyYoutubeKeyMatchesTitle(key, title.title)) {
        return key;
      }
    }
    return null;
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

  /// Fetches the verified YouTube trailer key (strictly matching this movie
  /// in Hindi/English/Gujarati; falls back to trailer search if invalid).
  Future<String?> fetchTmdbTrailerKey(MediaTitle title) async {
    if (_trailerCache.containsKey(title.id)) {
      return _trailerCache[title.id];
    }
    final res = await fetchTmdbDetailsAndCast(title);
    if (res.trailerKey != null) return res.trailerKey;
    if (title.trailerYoutubeKey != null &&
        title.trailerYoutubeKey!.isNotEmpty) {
      final ok = await _verifyYoutubeKeyMatchesTitle(
        title.trailerYoutubeKey!,
        title.title,
      );
      if (ok) {
        _trailerCache[title.id] = title.trailerYoutubeKey;
        return title.trailerYoutubeKey;
      }
    }
    return null;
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

  Future<List<MediaTitle>> _fetchSupabaseTitles() async {
    try {
      const pageSize = 250;
      const maxRows = 10000;
      final allRows = <dynamic>[];
      var offset = 0;
      while (offset < maxRows) {
        final batch = await Supabase.instance.client
            .from('titles')
            .select('*, video_sources(*), seasons(*), episodes(*)')
            .inFilter('status', ['released', 'upcoming'])
            .order('created_at', ascending: false)
            .range(offset, offset + pageSize - 1);
        final batchList = batch as List<dynamic>;
        if (batchList.isEmpty) break;
        allRows.addAll(batchList);
        if (batchList.length < pageSize) break;
        offset += pageSize;
      }

      final list = allRows.map((raw) {
        final r = raw as Map<String, dynamic>;
        final catStr = (r['category'] as String?) ?? 'hollywood';
        final rawCategory = MediaCategory.values.firstWhere(
          (c) => c.slug == catStr,
          orElse: () => MediaCategory.hollywood,
        );
        final origLangRaw =
            ((r['original_language'] as String?) ?? 'hi').toLowerCase();
        final isSeriesRow = r['media_type'] == 'series';
        final category = strictCategoryFor(
          rawCategory: rawCategory,
          originalLanguage: origLangRaw,
          isSeries: isSeriesRow,
        );
        final rawSources = (r['video_sources'] as List<dynamic>?) ?? const [];
        final tracks = <AudioTrackSource>[];
        String primaryStream = '';
        String? primaryYtId;
        var downloadable = true;
        var isHls = false;

        for (final sRaw in rawSources) {
          final s = sRaw as Map<String, dynamic>;
          final sType = s['source_type'] as String? ?? 'r2_mp4';
          final sUrl = s['stream_url'] as String? ?? '';
          final ytId = s['youtube_video_id'] as String?;
          final langs = (s['audio_languages'] as List<dynamic>?) ?? const ['en'];
          downloadable = (s['is_downloadable'] as bool?) ?? (sType != 'youtube_official');
          if (sType == 'r2_hls' || sUrl.toLowerCase().contains('.m3u8')) {
            isHls = true;
          }
          if (sUrl.isNotEmpty) primaryStream = sUrl;
          if (ytId != null && ytId.isNotEmpty) primaryYtId ??= ytId;

          for (final l in langs) {
            final rawCode = l.toString().toLowerCase();
            // Enforce strict Hindi/Gujarati/English only (never Tamil/Kannada/Urdu/Telugu).
            final code = switch (rawCode) {
              'gu' => 'gu',
              'hi' => 'hi',
              'en' => category == MediaCategory.south ? 'hi' : 'en',
              'ta' || 'kn' || 'ur' || 'te' || 'ml' =>
                category == MediaCategory.south ? 'hi' : '',
              _ => '',
            };
            if (code.isEmpty) continue;
            final label = switch (code) {
              'hi' => (category == MediaCategory.hollywood ||
                      category == MediaCategory.south)
                  ? 'Hindi Dubbed'
                  : 'Hindi',
              'gu' => 'Gujarati',
              'en' => 'English',
              _ => 'Hindi',
            };
            if (tracks.any((t) => t.languageCode == code && t.streamUrl == sUrl)) {
              continue;
            }
            tracks.add(
              AudioTrackSource(
                languageCode: code,
                label: label,
                streamUrl: sUrl,
                youtubeVideoId: ytId,
                isDubbed: (category == MediaCategory.hollywood ||
                        category == MediaCategory.south) &&
                    code == 'hi',
              ),
            );
          }
        }

        // Gujarati movies stay strictly Gujarati; Bollywood strictly Hindi; South Hindi Dubbed
        final filteredTracks = switch (category) {
          MediaCategory.gujarati =>
            tracks.where((t) => t.languageCode == 'gu').toList(),
          MediaCategory.bollywood =>
            tracks.where((t) => t.languageCode == 'hi').toList(),
          MediaCategory.south =>
            tracks.where((t) => t.languageCode == 'hi').toList(),
          _ => tracks,
        };

        final rawReleaseAt = r['release_at'] as String?;
        final parsedDate =
            rawReleaseAt != null ? DateTime.tryParse(rawReleaseAt) : null;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final upcomingByDate = parsedDate != null
            ? DateTime(parsedDate.year, parsedDate.month, parsedDate.day)
                .isAfter(today)
            : (r['status'] == 'upcoming');

        final hasRealStream = rawSources.isNotEmpty &&
            (primaryStream.isNotEmpty ||
                (primaryYtId != null && primaryYtId.isNotEmpty));

        // Parse uploaded seasons & episodes when present on Supabase series
        final rawSeasons = (r['seasons'] as List<dynamic>?) ?? const [];
        final rawEpisodes = (r['episodes'] as List<dynamic>?) ?? const [];
        final seasonNumById = <String, int>{};
        for (final sRaw in rawSeasons) {
          final s = sRaw as Map<String, dynamic>;
          final sid = s['id'] as String?;
          final snum = (s['season_number'] as num?)?.toInt() ?? 1;
          if (sid != null) seasonNumById[sid] = snum;
        }
        final sourceByEpId = <String, Map<String, dynamic>>{};
        for (final sRaw in rawSources) {
          final s = sRaw as Map<String, dynamic>;
          final epId = s['episode_id'] as String?;
          if (epId != null && epId.isNotEmpty) sourceByEpId[epId] = s;
        }
        final sbEpisodes = rawEpisodes.whereType<Map<String, dynamic>>().map((ep) {
          final epId = ep['id'] as String? ?? '';
          final epSrc = sourceByEpId[epId];
          final epStream = (epSrc?['stream_url'] as String?) ?? '';
          final epSeason = seasonNumById[ep['season_id']] ?? 1;
          return EpisodeItem(
            id: epId,
            seasonNumber: epSeason,
            episodeNumber: (ep['episode_number'] as num?)?.toInt() ?? 1,
            title: (ep['name'] as String?) ?? 'Episode',
            overview: (ep['overview'] as String?) ?? '',
            stillUrl: (ep['still_url'] as String?) ?? '',
            runtimeMinutes: (ep['runtime_minutes'] as num?)?.toInt() ?? 45,
            streamUrl: epStream,
            introStartSec: (ep['intro_start_sec'] as num?)?.toInt() ?? 15,
            introEndSec: (ep['intro_end_sec'] as num?)?.toInt() ?? 75,
            fileSizeMb: (epSrc?['file_size_mb'] as num?)?.toInt() ?? 450,
            isDownloadable: (epSrc?['is_downloadable'] as bool?) ?? false,
          );
        }).toList()
          ..sort((a, b) {
            final sCmp = a.seasonNumber.compareTo(b.seasonNumber);
            return sCmp != 0 ? sCmp : a.episodeNumber.compareTo(b.episodeNumber);
          });
        final sbSeasons = rawSeasons.whereType<Map<String, dynamic>>().map((s) {
          final snum = (s['season_number'] as num?)?.toInt() ?? 1;
          final eps = sbEpisodes.where((e) => e.seasonNumber == snum).toList();
          final airStr = s['air_date'] as String?;
          return SeasonInfo(
            seasonNumber: snum,
            name: (s['name'] as String?) ?? 'Season $snum',
            airDate: airStr != null ? DateTime.tryParse(airStr) : null,
            episodeCount: eps.length,
            episodes: eps,
          );
        }).toList()
          ..sort((a, b) => a.seasonNumber.compareTo(b.seasonNumber));

        final origLang = ((r['original_language'] as String?) ?? 'hi').toLowerCase();
        final displayLang = switch (category) {
          MediaCategory.gujarati => 'Gujarati',
          MediaCategory.bollywood => 'Hindi',
          MediaCategory.south => 'Hindi Dubbed',
          MediaCategory.hollywood => 'Hindi Dubbed • English',
          MediaCategory.webSeries || MediaCategory.all => origLang == 'gu'
              ? 'Gujarati'
              : (origLang == 'en' ? 'English • Hindi' : 'Hindi'),
        };

        return MediaTitle(
          id: 'sb_${r['id']}',
          title: ((r['title'] as String?) ?? 'Untitled').toUpperCase(),
          tagline: (r['tagline'] as String?) ?? 'Live from Supabase',
          overview: (r['overview'] as String?) ?? '',
          category: category,
          languageLabel: displayLang,
          releaseYear: parsedDate?.year ?? 2026,
          rating: ((r['rating'] as num?)?.toDouble()) ?? 8.0,
          runtimeMinutes: (r['runtime_minutes'] as num?)?.toInt() ?? 120,
          posterUrl: ((r['poster_url'] as String?) ?? '').isNotEmpty
              ? r['poster_url'] as String
              : _curatedCatalog.first.posterUrl,
          backdropUrl: ((r['backdrop_url'] as String?) ?? '').isNotEmpty
              ? r['backdrop_url'] as String
              : (((r['poster_url'] as String?) ?? '').isNotEmpty
                  ? r['poster_url'] as String
                  : _curatedCatalog.first.backdropUrl),
          ambientColor: category == MediaCategory.gujarati
              ? const Color(0xFFF59E0B)
              : const Color(0xFF8B5CF6),
          genres: ((r['genres'] as List<dynamic>?) ?? [category.label])
              .map((g) => g.toString())
              .toList(),
          streamUrl: primaryStream,
          sourceType: primaryYtId != null
              ? VideoSourceType.officialStream
              : (isHls ? VideoSourceType.directHls : VideoSourceType.directMp4),
          hasFullMovieVideo: hasRealStream,
          tmdbId: (r['tmdb_id'] as num?)?.toInt(),
          youtubeFullVideoId: primaryYtId,
          trailerYoutubeKey: r['trailer_yt_key'] as String?,
          audioTracks: filteredTracks,
          seasons: sbSeasons,
          episodes: sbEpisodes,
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
    String? originCountry,
    String? withoutGenres,
    String? watchProviders,
    String? watchRegion,
    int? voteCountGte,
    String? maxReleaseDate,
    String? minReleaseDate,
    String sortBy = 'popularity.desc',
    int page = 1,
    int limit = 8,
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
              'with_origin_country': ?originCountry,
              'without_genres': ?withoutGenres,
              'with_watch_providers': ?watchProviders,
              'watch_region': ?watchRegion,
              'vote_count.gte': ?voteCountGte,
              'page': page,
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
          .take(limit)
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
        final langDisplay = switch (category) {
          MediaCategory.gujarati => 'Gujarati',
          MediaCategory.bollywood => 'Hindi',
          MediaCategory.south => 'Hindi Dubbed',
          MediaCategory.hollywood => 'Hindi Dubbed • English',
          MediaCategory.webSeries || MediaCategory.all => langCode == 'gu'
              ? 'Gujarati'
              : (langCode == 'en' ? 'Hindi • English' : 'Hindi'),
        };

        return MediaTitle(
          id: 'tmdb_${isSeries ? 'tv' : 'mv'}_${m['id']}',
          tmdbId: (m['id'] as num?)?.toInt(),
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
              ? '${AppConfig.tmdbBackdropBase}$backdrop'
              : (poster != null
                  ? '${AppConfig.tmdbImageBase}$poster'
                  : _curatedCatalog.first.backdropUrl),
          ambientColor: ambient,
          genres: [category.label, langDisplay],
          streamUrl: _sampleStreams[isSeries ? 2 : 1],
          hasFullMovieVideo: false,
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
        final poster = v.posterUrl.isNotEmpty ? v.posterUrl : '';
        return MediaTitle(
          id: 'gcore_${v.id}',
          title: cleanSearchTitle(v.name).toUpperCase(),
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

  /// Downgrades any deleted/404 or unready Gcore stream URL to `4K SOON`
  /// pending state so broken player errors are never shown to users.
  static void markDeadOrUnreadyStreamsAsPending(
    List<MediaTitle> items,
    GcoreStreamingService gcore,
  ) {
    for (var i = 0; i < items.length; i++) {
      final m = items[i];
      if (!m.hasFullMovieVideo && m.streamUrl.isEmpty) continue;
      final deadPrimary =
          m.streamUrl.isNotEmpty && gcore.isDeadOrUnreadyStream(m.streamUrl);
      final cleanedTracks = m.audioTracks
          .where(
            (t) =>
                t.isYoutube ||
                t.streamUrl.isEmpty ||
                !gcore.isDeadOrUnreadyStream(t.streamUrl),
          )
          .toList();
      if (!deadPrimary && cleanedTracks.length == m.audioTracks.length) {
        continue;
      }
      final nextPrimary = deadPrimary
          ? (cleanedTracks
                    .where((t) => t.streamUrl.isNotEmpty)
                    .map((t) => t.streamUrl)
                    .firstOrNull ??
                '')
          : m.streamUrl;
      final stillHasVideo =
          nextPrimary.isNotEmpty || m.hasOfficialYoutubeFull;
      items[i] = MediaTitle(
        id: m.id,
        title: m.title,
        tagline: m.tagline,
        overview: m.overview,
        category: m.category,
        languageLabel: m.languageLabel,
        releaseYear: m.releaseYear,
        rating: m.rating,
        runtimeMinutes: m.runtimeMinutes,
        posterUrl: m.posterUrl,
        backdropUrl: m.backdropUrl,
        ambientColor: m.ambientColor,
        genres: m.genres,
        streamUrl: nextPrimary,
        sourceType: m.sourceType,
        hasFullMovieVideo: stillHasVideo,
        isSeries: m.isSeries,
        isUpcoming: m.isUpcoming,
        isJustReleased: m.isJustReleased,
        isDownloadable: stillHasVideo ? m.isDownloadable : false,
        fileSizeMb: m.fileSizeMb,
        releaseCountdownLabel: m.releaseCountdownLabel,
        releaseDate: m.releaseDate,
        tmdbId: m.tmdbId,
        requestCount: m.requestCount,
        trailerYoutubeKey: m.trailerYoutubeKey,
        youtubeFullVideoId: m.youtubeFullVideoId,
        audioTracks: cleanedTracks,
        cast: m.cast,
        seasons: m.seasons,
        episodes: m.episodes,
        chapters: m.chapters,
      );
    }
  }

  /// Removes duplicate TMDB discovery cards AND collapses duplicate uploaded
  /// rows that resolved to the same `tmdbId`, preferring live full-video rows.
  static void deduplicateHydratedByTmdbId(List<MediaTitle> items) {
    final bestUploadByTmdb = <int, int>{};
    for (var i = 0; i < items.length; i++) {
      final m = items[i];
      if (m.id.startsWith('tmdb_') || m.tmdbId == null) continue;
      final tid = m.tmdbId!;
      final prevIdx = bestUploadByTmdb[tid];
      if (prevIdx == null) {
        bestUploadByTmdb[tid] = i;
      } else {
        final prev = items[prevIdx];
        if (!prev.hasFullMovieVideo && m.hasFullMovieVideo) {
          bestUploadByTmdb[tid] = i;
        }
      }
    }

    var idx = -1;
    items.removeWhere((m) {
      idx++;
      if (m.tmdbId == null) return false;
      final winner = bestUploadByTmdb[m.tmdbId!];
      if (winner == null) return false;
      if (m.id.startsWith('tmdb_')) return true;
      return idx != winner;
    });
  }

  /// Merges uploaded Supabase/Gcore lists ahead of discovery feeds while
  /// interleaving across all 4 categories and deduplicating by ID / TMDB ID / URL.
  static List<MediaTitle> mergeLiveResults(List<List<MediaTitle>> liveResults) {
    final combined = <MediaTitle>[];
    final seenIds = <String>{};
    final seenTmdbIds = <int>{};
    final seenSupabaseStreams = <String>{};

    void addUnique(MediaTitle item) {
      if (seenIds.contains(item.id)) return;
      if (item.tmdbId != null && seenTmdbIds.contains(item.tmdbId)) return;
      if (item.id.startsWith('gcore_') &&
          item.streamUrl.isNotEmpty &&
          seenSupabaseStreams.contains(item.streamUrl)) {
        return;
      }
      seenIds.add(item.id);
      if (item.tmdbId != null) seenTmdbIds.add(item.tmdbId!);
      if (item.id.startsWith('sb_') && item.streamUrl.isNotEmpty) {
        seenSupabaseStreams.add(item.streamUrl);
      }
      combined.add(item);
    }

    final uploadedByCategory = <MediaCategory, List<MediaTitle>>{
      MediaCategory.gujarati: [],
      MediaCategory.bollywood: [],
      MediaCategory.south: [],
      MediaCategory.hollywood: [],
      MediaCategory.webSeries: [],
    };
    final discoveryLists = <List<MediaTitle>>[];

    for (final list in liveResults) {
      final discovery = <MediaTitle>[];
      for (final item in list) {
        if (item.id.startsWith('sb_') || item.id.startsWith('gcore_')) {
          (uploadedByCategory[item.category] ??
                  uploadedByCategory[MediaCategory.hollywood]!)
              .add(item);
        } else {
          discovery.add(item);
        }
      }
      if (discovery.isNotEmpty) {
        discoveryLists.add(discovery);
      }
    }

    final uploadedBuckets = uploadedByCategory.values.toList();
    final maxUploaded = uploadedBuckets.fold<int>(
      0,
      (m, list) => list.length > m ? list.length : m,
    );
    for (var i = 0; i < maxUploaded; i++) {
      for (final bucket in uploadedBuckets) {
        if (i < bucket.length) addUnique(bucket[i]);
      }
    }

    final maxDiscovery = discoveryLists.fold<int>(
      0,
      (m, list) => list.length > m ? list.length : m,
    );
    for (var i = 0; i < maxDiscovery; i++) {
      for (final list in discoveryLists) {
        if (i < list.length) addUnique(list[i]);
      }
    }
    return combined;
  }

  /// Strips video extensions & scene release tags (e.g.
  /// "Melcow.Pondicherry.2026.1080p.JHS.WEB-DL.Hindi-Multi.DDP5.1.ESub.x264-HDHub4u.Ag"
  /// -> "Melcow Pondicherry 2026") so titles are clean & match TMDB reliably.
  static String cleanSearchTitle(String raw) {
    var s = raw.trim();
    s = s.replaceAll(
      RegExp(r'\.(mkv|mp4|mov|avi|webm|m3u8|ts)$', caseSensitive: false),
      '',
    );
    s = s.replaceAll(RegExp(r'[._]+'), ' ');
    s = s.replaceAll(
      RegExp(
        r'\s+\b(2160p|1080p|720p|480p|360p|4k|uhd|hdr|web-?dl|webrip|hdrip|bluray|brrip|bdrip|dvdrip|hdts|hdtc|camrip|hdcam|pre-?dvd|jhs|ds4k|amzn|nf|hs|jc|zee5|sonyliv|voot|mx|hindi(?:[\s-]*(?:dubbed|dub|multi))?|multi(?:[\s-]*audio)?|dual[\s-]*audio|ddp\d*|aac\d*|esub|msub|x264|x265|hevc|hdhub4u)\b.*$',
        caseSensitive: false,
      ),
      '',
    );
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Extracts a clean TMDB search query plus optional trailing release year.
  static ({String query, int? year}) splitTitleAndYear(String raw) {
    final cleaned = cleanSearchTitle(raw);
    final match = RegExp(r'^(.+?)\s+(19\d{2}|20\d{2})$').firstMatch(cleaned);
    if (match != null) {
      final base = match.group(1)!.trim();
      final yr = int.tryParse(match.group(2)!);
      if (base.isNotEmpty && yr != null) {
        return (query: base, year: yr);
      }
    }
    return (query: cleaned, year: null);
  }

  /// Ensures every uploaded Supabase or Gcore title uses its real TMDB poster & cover.
  Future<void> _hydrateMissingTmdbArtwork(List<MediaTitle> items) async {
    final targets = <int>[];
    for (var i = 0; i < items.length; i++) {
      final m = items[i];
      if (!m.id.startsWith('sb_') && !m.id.startsWith('gcore_')) continue;
      final hasTmdbPoster = m.posterUrl.contains('image.tmdb.org');
      final hasTmdbCover = m.backdropUrl.contains('image.tmdb.org');
      if (!hasTmdbPoster || !hasTmdbCover || m.tmdbId == null) {
        targets.add(i);
      }
    }
    if (targets.isEmpty) return;

    try {
      final client = await _getTmdbClient();
      const batchSize = 8;
      for (var start = 0; start < targets.length; start += batchSize) {
        final chunk = targets.sublist(
          start,
          start + batchSize > targets.length ? targets.length : start + batchSize,
        );
        await Future.wait(chunk.map((idx) async {
          final m = items[idx];
          final kind = m.isSeries ? 'tv' : 'movie';
          Map<String, dynamic>? match;
          try {
            if (m.tmdbId != null && m.tmdbId! > 0) {
              final resp = await client.get<Map<String, dynamic>>(
                '${AppConfig.tmdbBaseUrl}/$kind/${m.tmdbId}',
                queryParameters: {
                  if (AppConfig.tmdbApiKey.isNotEmpty)
                    'api_key': AppConfig.tmdbApiKey,
                },
              );
              match = resp.data;
            } else {
              final split = splitTitleAndYear(m.title);
              if (split.query.isEmpty) return;
              final yearParam = kind == 'tv' ? 'first_air_date_year' : 'year';
              var resp = await client.get<Map<String, dynamic>>(
                '${AppConfig.tmdbBaseUrl}/search/$kind',
                queryParameters: {
                  if (AppConfig.tmdbApiKey.isNotEmpty)
                    'api_key': AppConfig.tmdbApiKey,
                  'query': split.query,
                  yearParam: ?split.year,
                  'include_adult': false,
                },
              );
              var results =
                  (resp.data?['results'] as List<dynamic>?) ?? const [];
              if (results.isEmpty && split.year != null) {
                resp = await client.get<Map<String, dynamic>>(
                  '${AppConfig.tmdbBaseUrl}/search/$kind',
                  queryParameters: {
                    if (AppConfig.tmdbApiKey.isNotEmpty)
                      'api_key': AppConfig.tmdbApiKey,
                    'query': split.query,
                    'include_adult': false,
                  },
                );
                results =
                    (resp.data?['results'] as List<dynamic>?) ?? const [];
              }
              if (results.isNotEmpty) {
                match = results.first as Map<String, dynamic>;
              }
            }
          } catch (_) {}

          if (match == null) return;
          final posterPath = match['poster_path'] as String?;
          final backdropPath = match['backdrop_path'] as String?;
          final resolvedPoster = posterPath != null
              ? '${AppConfig.tmdbImageBase}$posterPath'
              : m.posterUrl;
          final resolvedCover = backdropPath != null
              ? '${AppConfig.tmdbBackdropBase}$backdropPath'
              : (posterPath != null
                  ? '${AppConfig.tmdbImageBase}$posterPath'
                  : m.backdropUrl);
          final rawTitle =
              ((match['title'] as String?) ?? (match['name'] as String?) ?? '')
                  .trim();
          final resolvedTitle = rawTitle.isNotEmpty
              ? rawTitle.toUpperCase()
              : cleanSearchTitle(m.title).toUpperCase();
          final rawDate = (match['release_date'] as String?) ??
              (match['first_air_date'] as String?) ??
              '';
          final parsedDate =
              rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : m.releaseDate;

          items[idx] = MediaTitle(
            id: m.id,
            title: resolvedTitle,
            tagline: m.tagline,
            overview: m.overview.isNotEmpty
                ? m.overview
                : ((match['overview'] as String?) ?? m.overview),
            category: m.category,
            languageLabel: m.languageLabel,
            releaseYear: parsedDate?.year ?? m.releaseYear,
            rating: m.rating > 0
                ? m.rating
                : (((match['vote_average'] as num?)?.toDouble()) ?? m.rating),
            runtimeMinutes: m.runtimeMinutes,
            posterUrl: resolvedPoster,
            backdropUrl: resolvedCover,
            ambientColor: m.ambientColor,
            genres: m.genres,
            streamUrl: m.streamUrl,
            sourceType: m.sourceType,
            hasFullMovieVideo: m.hasFullMovieVideo,
            isSeries: m.isSeries,
            isUpcoming: m.isUpcoming,
            isJustReleased: m.isJustReleased,
            isDownloadable: m.isDownloadable,
            fileSizeMb: m.fileSizeMb,
            releaseCountdownLabel: m.releaseCountdownLabel,
            releaseDate: parsedDate,
            tmdbId: (match['id'] as num?)?.toInt() ?? m.tmdbId,
            requestCount: m.requestCount,
            trailerYoutubeKey: m.trailerYoutubeKey,
            youtubeFullVideoId: m.youtubeFullVideoId,
            audioTracks: m.audioTracks,
            cast: m.cast,
            seasons: m.seasons,
            episodes: m.episodes,
            chapters: m.chapters,
          );
        }));
      }
    } catch (_) {}
  }

  Future<void> _attachUploadRequestCounts(List<MediaTitle> items) async {
    try {
      const pageSize = 250;
      final map = <String, int>{};
      var offset = 0;
      while (offset < 5000) {
        final batch = await Supabase.instance.client
            .from('upload_requests')
            .select('request_key, request_count')
            .range(offset, offset + pageSize - 1);
        final rows = batch as List<dynamic>;
        if (rows.isEmpty) break;
        for (final raw in rows) {
          final r = raw as Map<String, dynamic>;
          final key = r['request_key'] as String?;
          final cnt = (r['request_count'] as num?)?.toInt() ?? 0;
          if (key != null && cnt > 0) map[key] = cnt;
        }
        if (rows.length < pageSize) break;
        offset += pageSize;
      }
      if (map.isEmpty) return;
      for (var i = 0; i < items.length; i++) {
        final m = items[i];
        final reqKey = m.tmdbId != null ? 'tmdb_${m.tmdbId}' : m.id;
        final cnt = map[reqKey];
        if (cnt != null && cnt > 0) {
          items[i] = MediaTitle(
            id: m.id,
            title: m.title,
            tagline: m.tagline,
            overview: m.overview,
            category: m.category,
            languageLabel: m.languageLabel,
            releaseYear: m.releaseYear,
            rating: m.rating,
            runtimeMinutes: m.runtimeMinutes,
            posterUrl: m.posterUrl,
            backdropUrl: m.backdropUrl,
            ambientColor: m.ambientColor,
            genres: m.genres,
            streamUrl: m.streamUrl,
            sourceType: m.sourceType,
            hasFullMovieVideo: m.hasFullMovieVideo,
            isSeries: m.isSeries,
            isUpcoming: m.isUpcoming,
            isJustReleased: m.isJustReleased,
            isDownloadable: m.isDownloadable,
            fileSizeMb: m.fileSizeMb,
            releaseCountdownLabel: m.releaseCountdownLabel,
            releaseDate: m.releaseDate,
            tmdbId: m.tmdbId,
            requestCount: cnt,
            trailerYoutubeKey: m.trailerYoutubeKey,
            youtubeFullVideoId: m.youtubeFullVideoId,
            audioTracks: m.audioTracks,
            cast: m.cast,
            seasons: m.seasons,
            episodes: m.episodes,
            chapters: m.chapters,
          );
        }
      }
    } catch (_) {
      // Optional table; silently skip if upload_requests SQL hasn't been added.
    }
  }

  /// Records a fan "Request Priority 4K Upload" vote in Supabase when available.
  Future<void> incrementUploadRequest(MediaTitle title) async {
    if (!AppConfig.hasSupabase) return;
    try {
      final reqKey = title.tmdbId != null ? 'tmdb_${title.tmdbId}' : title.id;
      await Supabase.instance.client.rpc(
        'increment_upload_request',
        params: {
          'p_key': reqKey,
          'p_tmdb_id': title.tmdbId,
          'p_title': title.title,
          'p_category': title.category.slug,
        },
      );
    } catch (_) {
      // Optional RPC; local preference state still persists cleanly.
    }
  }

  static const List<StarProfile> _starRegistry = [
    // Gujarati Cinema Stars
    StarProfile(
      id: 'star_malhar',
      name: 'Malhar Thakar',
      roleLabel: 'Gujarati Star',
      category: MediaCategory.gujarati,
      accentColor: Color(0xFFF59E0B),
    ),
    StarProfile(
      id: 'star_puja',
      name: 'Puja Joshi',
      roleLabel: 'Gujarati Actress',
      category: MediaCategory.gujarati,
      accentColor: Color(0xFFEC4899),
    ),
    StarProfile(
      id: 'star_yash_soni',
      name: 'Yash Soni',
      roleLabel: 'Gujarati Star',
      category: MediaCategory.gujarati,
      accentColor: Color(0xFF06B6D4),
    ),
    StarProfile(
      id: 'star_janki',
      name: 'Janki Bodiwala',
      roleLabel: 'Gujarati Actress',
      category: MediaCategory.gujarati,
      accentColor: Color(0xFF8B5CF6),
    ),
    StarProfile(
      id: 'star_siddharth',
      name: 'Siddharth Randeria',
      roleLabel: 'Gujarati Legend',
      category: MediaCategory.gujarati,
      accentColor: Color(0xFFF59E0B),
    ),
    StarProfile(
      id: 'star_aarohi',
      name: 'Aarohi Patel',
      roleLabel: 'Gujarati Actress',
      category: MediaCategory.gujarati,
      accentColor: Color(0xFFEC4899),
    ),
    // Bollywood Stars
    StarProfile(
      id: 'star_srk',
      name: 'Shah Rukh Khan',
      roleLabel: 'Bollywood Icon',
      category: MediaCategory.bollywood,
      accentColor: Color(0xFFEF4444),
    ),
    StarProfile(
      id: 'star_shraddha',
      name: 'Shraddha Kapoor',
      roleLabel: 'Bollywood Actress',
      category: MediaCategory.bollywood,
      accentColor: Color(0xFFEC4899),
    ),
    StarProfile(
      id: 'star_kartik',
      name: 'Kartik Aaryan',
      roleLabel: 'Bollywood Star',
      category: MediaCategory.bollywood,
      accentColor: Color(0xFFF59E0B),
    ),
    StarProfile(
      id: 'star_vicky',
      name: 'Vicky Kaushal',
      roleLabel: 'Bollywood Star',
      category: MediaCategory.bollywood,
      accentColor: Color(0xFF10B981),
    ),
    StarProfile(
      id: 'star_deepika',
      name: 'Deepika Padukone',
      roleLabel: 'Bollywood Actress',
      category: MediaCategory.bollywood,
      accentColor: Color(0xFF8B5CF6),
    ),
    // South Movies Stars (Hindi Dubbed)
    StarProfile(
      id: 'star_allu',
      name: 'Allu Arjun',
      roleLabel: 'South • Hindi',
      category: MediaCategory.south,
      accentColor: Color(0xFF10B981),
    ),
    StarProfile(
      id: 'star_prabhas',
      name: 'Prabhas',
      roleLabel: 'South • Hindi',
      category: MediaCategory.south,
      accentColor: Color(0xFFF59E0B),
    ),
    StarProfile(
      id: 'star_yash_kgf',
      name: 'Yash',
      roleLabel: 'South • Hindi',
      category: MediaCategory.south,
      accentColor: Color(0xFFEF4444),
    ),
    StarProfile(
      id: 'star_rashmika',
      name: 'Rashmika Mandanna',
      roleLabel: 'South Actress',
      category: MediaCategory.south,
      accentColor: Color(0xFFEC4899),
    ),
    // Indian Web Series Stars
    StarProfile(
      id: 'star_pankaj',
      name: 'Pankaj Tripathi',
      roleLabel: 'Indian Series',
      category: MediaCategory.webSeries,
      accentColor: Color(0xFF06B6D4),
    ),
    StarProfile(
      id: 'star_jitendra',
      name: 'Jitendra Kumar',
      roleLabel: 'Indian Series',
      category: MediaCategory.webSeries,
      accentColor: Color(0xFF10B981),
    ),
    StarProfile(
      id: 'star_manoj',
      name: 'Manoj Bajpayee',
      roleLabel: 'Indian Series',
      category: MediaCategory.webSeries,
      accentColor: Color(0xFF8B5CF6),
    ),
    // Hollywood Stars
    StarProfile(
      id: 'star_tom',
      name: 'Tom Cruise',
      roleLabel: 'Hollywood Star',
      category: MediaCategory.hollywood,
      accentColor: Color(0xFF8B5CF6),
    ),
    StarProfile(
      id: 'star_rdj',
      name: 'Robert Downey Jr.',
      roleLabel: 'Hollywood Star',
      category: MediaCategory.hollywood,
      accentColor: Color(0xFFEF4444),
    ),
  ];

  final Map<String, ({int personId, String profileUrl})> _personProfileCache =
      {};
  final Map<String, List<MediaTitle>> _actorFilmographyCache = {};

  /// Returns popular stars ordered cleanly for [category] (interleaving all
  /// industries when `MediaCategory.all` is active).
  List<StarProfile> getSeededStars(MediaCategory category) {
    final base = category == MediaCategory.all
        ? _interleavedAllStars()
        : _starRegistry.where((s) => s.category == category).toList();
    return base.map((s) {
      final cached = _personProfileCache[s.name];
      return cached == null
          ? s
          : s.copyWith(
              tmdbPersonId: cached.personId,
              profileUrl: cached.profileUrl,
            );
    }).toList();
  }

  List<StarProfile> _interleavedAllStars() {
    const order = [
      MediaCategory.gujarati,
      MediaCategory.bollywood,
      MediaCategory.south,
      MediaCategory.webSeries,
      MediaCategory.hollywood,
    ];
    final buckets = {
      for (final c in order)
        c: _starRegistry.where((s) => s.category == c).toList(),
    };
    final out = <StarProfile>[];
    final maxLen = buckets.values.fold<int>(
      0,
      (m, list) => list.length > m ? list.length : m,
    );
    for (var i = 0; i < maxLen; i++) {
      for (final c in order) {
        final list = buckets[c]!;
        if (i < list.length) out.add(list[i]);
      }
    }
    return out;
  }

  /// Hydrates real TMDB portrait photos (`profileUrl`) for popular stars.
  Future<List<StarProfile>> fetchPopularStars(MediaCategory category) async {
    final seeded = getSeededStars(category);
    if (!AppConfig.hasTmdb) return seeded;

    final missing =
        seeded.where((s) => !_personProfileCache.containsKey(s.name)).toList();
    if (missing.isEmpty) return seeded;

    try {
      final client = await _getTmdbClient();
      const batchSize = 6;
      for (var i = 0; i < missing.length; i += batchSize) {
        final chunk = missing.sublist(
          i,
          i + batchSize > missing.length ? missing.length : i + batchSize,
        );
        await Future.wait(chunk.map((star) async {
          try {
            final resp = await client.get<Map<String, dynamic>>(
              '${AppConfig.tmdbBaseUrl}/search/person',
              queryParameters: {
                if (AppConfig.tmdbApiKey.isNotEmpty)
                  'api_key': AppConfig.tmdbApiKey,
                'query': star.name,
                'include_adult': false,
              },
            );
            final results =
                (resp.data?['results'] as List<dynamic>?) ?? const [];
            for (final raw in results) {
              final r = raw as Map<String, dynamic>;
              final profile = r['profile_path'] as String?;
              final pid = (r['id'] as num?)?.toInt() ?? 0;
              if (profile != null && profile.isNotEmpty) {
                _personProfileCache[star.name] = (
                  personId: pid,
                  profileUrl: '${AppConfig.tmdbProfileBase}$profile',
                );
                break;
              }
            }
          } catch (_) {}
        }));
      }
    } catch (_) {}

    return getSeededStars(category);
  }

  /// Fetches an actor/actress's movies & Indian web series from TMDB
  /// `combined_credits`, preferring live Supabase 4K entries when matched by `tmdbId`.
  Future<List<MediaTitle>> fetchActorFilmography(
    StarProfile star,
    List<MediaTitle> currentCatalog,
  ) async {
    final byTmdb = <int, MediaTitle>{};
    for (final m in currentCatalog) {
      if (m.tmdbId != null) {
        final prev = byTmdb[m.tmdbId!];
        if (prev == null || (!prev.hasFullMovieVideo && m.hasFullMovieVideo)) {
          byTmdb[m.tmdbId!] = m;
        }
      }
    }

    final cached = _actorFilmographyCache[star.name];
    if (cached != null && cached.isNotEmpty) {
      return cached
          .map((m) => (m.tmdbId != null ? byTmdb[m.tmdbId!] : null) ?? m)
          .toList();
    }

    final out = <MediaTitle>[];
    final seenTmdb = <int>{};

    if (AppConfig.hasTmdb) {
      try {
        final client = await _getTmdbClient();
        var pid = star.tmdbPersonId;
        if (pid <= 0) {
          final cachedPerson = _personProfileCache[star.name];
          if (cachedPerson != null && cachedPerson.personId > 0) {
            pid = cachedPerson.personId;
          } else {
            final sResp = await client.get<Map<String, dynamic>>(
              '${AppConfig.tmdbBaseUrl}/search/person',
              queryParameters: {
                if (AppConfig.tmdbApiKey.isNotEmpty)
                  'api_key': AppConfig.tmdbApiKey,
                'query': star.name,
                'include_adult': false,
              },
            );
            final hits = (sResp.data?['results'] as List<dynamic>?) ?? const [];
            if (hits.isNotEmpty) {
              final first = hits.first as Map<String, dynamic>;
              pid = (first['id'] as num?)?.toInt() ?? 0;
              final prof = first['profile_path'] as String?;
              if (pid > 0 && prof != null) {
                _personProfileCache[star.name] = (
                  personId: pid,
                  profileUrl: '${AppConfig.tmdbProfileBase}$prof',
                );
              }
            }
          }
        }

        if (pid > 0) {
          final cResp = await client.get<Map<String, dynamic>>(
            '${AppConfig.tmdbBaseUrl}/person/$pid/combined_credits',
            queryParameters: {
              if (AppConfig.tmdbApiKey.isNotEmpty)
                'api_key': AppConfig.tmdbApiKey,
            },
          );
          final rawCast =
              (cResp.data?['cast'] as List<dynamic>?) ?? const [];
          final filtered = rawCast
              .whereType<Map<String, dynamic>>()
              .where((c) {
                final poster = c['poster_path'] as String?;
                if (poster == null || poster.isEmpty) return false;
                if (c['adult'] == true) return false;
                final genres = (c['genre_ids'] as List<dynamic>?) ?? const [];
                if (genres.any(
                  (g) => const [10762, 10763, 10764, 10766, 10767].contains(g),
                )) {
                  return false;
                }
                final lang =
                    ((c['original_language'] as String?) ?? '').toLowerCase();
                return const {'gu', 'hi', 'en', 'te', 'ta', 'kn', 'ml'}
                    .contains(lang);
              })
              .toList()
            ..sort((a, b) {
              final popB = (b['popularity'] as num?)?.toDouble() ?? 0.0;
              final popA = (a['popularity'] as num?)?.toDouble() ?? 0.0;
              return popB.compareTo(popA);
            });

          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);

          for (final m in filtered) {
            final tid = (m['id'] as num?)?.toInt();
            if (tid == null || tid <= 0 || !seenTmdb.add(tid)) continue;

            final catalogMatch = byTmdb[tid];
            if (catalogMatch != null) {
              out.add(catalogMatch);
            } else {
              final isSeries = m['media_type'] == 'tv';
              final origLang =
                  ((m['original_language'] as String?) ?? 'hi').toLowerCase();
              final MediaCategory cat;
              final String langDisplay;
              if (isSeries) {
                cat = MediaCategory.webSeries;
                langDisplay =
                    origLang == 'gu'
                        ? 'Gujarati'
                        : (origLang == 'en' ? 'Hindi • English' : 'Hindi');
              } else if (origLang == 'gu') {
                cat = MediaCategory.gujarati;
                langDisplay = 'Gujarati';
              } else if (origLang == 'hi') {
                cat = MediaCategory.bollywood;
                langDisplay = 'Hindi';
              } else if (const {'te', 'ta', 'kn', 'ml'}.contains(origLang)) {
                cat = MediaCategory.south;
                langDisplay = 'Hindi Dubbed';
              } else {
                cat = MediaCategory.hollywood;
                langDisplay = 'Hindi Dubbed • English';
              }

              final poster = m['poster_path'] as String;
              final backdrop = m['backdrop_path'] as String?;
              final rawTitle =
                  (m['title'] as String?) ?? (m['name'] as String?) ?? '';
              if (rawTitle.trim().isEmpty) continue;
              final rawDate =
                  (m['release_date'] as String?) ??
                  (m['first_air_date'] as String?) ??
                  '';
              final parsedDate =
                  rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : null;
              final upcoming = parsedDate != null &&
                  DateTime(parsedDate.year, parsedDate.month, parsedDate.day)
                      .isAfter(today);

              out.add(
                MediaTitle(
                  id: 'tmdb_${isSeries ? 'tv' : 'mv'}_$tid',
                  tmdbId: tid,
                  title: rawTitle.toUpperCase(),
                  tagline: 'Starring ${star.name}',
                  overview: (m['overview'] as String?)?.isNotEmpty == true
                      ? m['overview'] as String
                      : '${star.name} featured title.',
                  category: cat,
                  languageLabel: langDisplay,
                  releaseYear: parsedDate?.year ?? 2025,
                  rating: ((m['vote_average'] as num?)?.toDouble()) ?? 0.0,
                  runtimeMinutes: isSeries ? 45 : 132,
                  posterUrl: '${AppConfig.tmdbImageBase}$poster',
                  backdropUrl: backdrop != null
                      ? '${AppConfig.tmdbBackdropBase}$backdrop'
                      : '${AppConfig.tmdbImageBase}$poster',
                  ambientColor: star.accentColor,
                  genres: [cat.label, langDisplay],
                  streamUrl: '',
                  hasFullMovieVideo: false,
                  isSeries: isSeries,
                  isUpcoming: upcoming,
                  isJustReleased: !upcoming,
                  releaseDate: parsedDate,
                ),
              );
            }
            if (out.length >= 16) break;
          }
        }
      } catch (_) {}
    }

    // Also include any offline/catalog match citing this actor in preloaded cast
    final lowerName = star.name.toLowerCase();
    for (final m in currentCatalog) {
      if (m.tmdbId != null && seenTmdb.contains(m.tmdbId)) continue;
      if (m.cast.any((c) => c.name.toLowerCase() == lowerName)) {
        if (m.tmdbId != null) seenTmdb.add(m.tmdbId!);
        out.add(m);
      }
    }

    if (out.isNotEmpty) {
      _actorFilmographyCache[star.name] = out;
    }
    return out;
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
      releaseYear: 2027,
      rating: 9.0,
      runtimeMinutes: 134,
      posterUrl:
          'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=1200',
      ambientColor: const Color(0xFFF59E0B),
      genres: const ['Gujarati', 'Mystery', 'Premiere'],
      streamUrl: '',
      hasFullMovieVideo: false,
      isUpcoming: true,
      releaseCountdownLabel: 'Upcoming Premiere',
      fileSizeMb: 690,
    ),
    MediaTitle(
      id: 'sitaare_bollywood',
      title: 'CHAKRAVYUH 2027',
      tagline: 'Upcoming Bollywood Heist Thriller',
      overview:
          'Two rival detectives join forces across Jaipur and Mumbai to stop a digital heist synchronized to the stock bell.',
      category: MediaCategory.bollywood,
      languageLabel: 'Hindi',
      releaseYear: 2027,
      rating: 8.5,
      runtimeMinutes: 138,
      posterUrl:
          'https://images.unsplash.com/photo-1485846234645-a62644f84728?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1485846234645-a62644f84728?w=1200',
      ambientColor: const Color(0xFFEC4899),
      genres: const ['Bollywood', 'Action', 'Thriller'],
      streamUrl: '',
      hasFullMovieVideo: false,
      isUpcoming: true,
      releaseCountdownLabel: 'Upcoming Premiere',
      fileSizeMb: 710,
    ),
    MediaTitle(
      id: 'neon_horizon_upcoming',
      title: 'ECLIPSE HORIZON',
      tagline: 'Upcoming Hollywood Sci-Fi Event',
      overview:
          'A lone navigator enters a collapsing star system to recover Earth’s final encrypted archive.',
      category: MediaCategory.hollywood,
      languageLabel: 'Hindi Dubbed • English',
      releaseYear: 2027,
      rating: 8.8,
      runtimeMinutes: 144,
      posterUrl:
          'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1518709268805-4e9042af9f23?w=1200',
      ambientColor: const Color(0xFF8B5CF6),
      genres: const ['Hollywood', 'Sci-Fi'],
      streamUrl: '',
      hasFullMovieVideo: false,
      isUpcoming: true,
      releaseCountdownLabel: 'Upcoming Premiere',
      fileSizeMb: 850,
    ),
    MediaTitle(
      id: 'dark_orbit_series_upcoming',
      title: 'SHADOW ORBIT S2',
      tagline: 'Upcoming Web Series Season 2',
      overview:
          'Season 2 returns with an encrypted deep-space signal threatening every orbital colony.',
      category: MediaCategory.webSeries,
      languageLabel: 'Hindi • English',
      releaseYear: 2027,
      rating: 8.7,
      runtimeMinutes: 48,
      posterUrl:
          'https://images.unsplash.com/photo-1451187580459-43490279c0fa?w=800',
      backdropUrl:
          'https://images.unsplash.com/photo-1451187580459-43490279c0fa?w=1200',
      ambientColor: const Color(0xFF06B6D4),
      genres: const ['Web Series', 'Sci-Fi'],
      streamUrl: '',
      hasFullMovieVideo: false,
      isSeries: true,
      isUpcoming: true,
      releaseCountdownLabel: 'Season 2 Upcoming',
      fileSizeMb: 420,
    ),
  ];

  /// Fetches the latest live stream URL from Supabase for a `sb_*` title
  /// so rotated tunnel URLs self-heal automatically during playback.
  Future<String?> fetchFreshStreamUrl(
    String titleId, {
    String? episodeId,
  }) async {
    if (!AppConfig.hasSupabase || !titleId.startsWith('sb_')) return null;
    try {
      final client = Supabase.instance.client;
      if (episodeId != null && episodeId.isNotEmpty) {
        final rows = await client
            .from('video_sources')
            .select('stream_url')
            .eq('episode_id', episodeId)
            .limit(1);
        for (final row in rows) {
          final u = (row['stream_url'] as String? ?? '').trim();
          if (u.isNotEmpty) return u;
        }
      }
      final rawTitleId = titleId.substring(3);
      final rows = await client
          .from('video_sources')
          .select('stream_url')
          .eq('title_id', rawTitleId)
          .limit(2);
      for (final row in rows) {
        final u = (row['stream_url'] as String? ?? '').trim();
        if (u.isNotEmpty) return u;
      }
    } catch (_) {}
    return null;
  }

  List<CinemaPartner>? _cachedPartners;
  List<CinemaPartner>? get cachedPartners => _cachedPartners;

  /// Fetches live Official Cinema Partners from Supabase (`cinema_partners`),
  /// gracefully returning showcase slots when none are published yet.
  Future<List<CinemaPartner>> fetchCinemaPartners() async {
    if (!AppConfig.hasSupabase) {
      return CinemaPartner.defaultShowcase;
    }
    try {
      final rows = await Supabase.instance.client
          .from('cinema_partners')
          .select()
          .eq('is_active', true)
          .order('sort_order', ascending: true);
      final list = (rows as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(CinemaPartner.fromSupabaseRow)
          .where((p) => p.name.isNotEmpty)
          .toList();
      _cachedPartners =
          list.isNotEmpty ? list : CinemaPartner.defaultShowcase;
      return _cachedPartners!;
    } catch (_) {
      return _cachedPartners ?? CinemaPartner.defaultShowcase;
    }
  }
}
