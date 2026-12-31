import 'dart:convert';
import 'package:flutter/services.dart';

/// Central API and backend configuration for CineAura.
///
/// Reads `--dart-define` / `--dart-define-from-file` first, and automatically
/// falls back to the local untracked `assets/env.json` bundle so running via
/// Android Studio's Run button works with zero extra flags.
class AppConfig {
  const AppConfig._();

  static const String appName = 'Cimora';
  static const String tagline = 'EXPERIENCE THE THEATER';

  static const String _envTmdbApiKey = String.fromEnvironment('TMDB_API_KEY');
  static const String _envTmdbReadToken =
      String.fromEnvironment('TMDB_READ_TOKEN');
  static const String _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envSupabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String _envGcoreApiKey = String.fromEnvironment('GCORE_API_KEY');
  static const String _envR2PublicBaseUrl =
      String.fromEnvironment('R2_PUBLIC_BASE_URL');
  static const String _envAdmobBannerId =
      String.fromEnvironment('ADMOB_BANNER_UNIT_ID');
  static const String _envAdmobInterstitialId =
      String.fromEnvironment('ADMOB_INTERSTITIAL_UNIT_ID');
  static const String _envAdmobRewardedId =
      String.fromEnvironment('ADMOB_REWARDED_UNIT_ID');

  static String _fileTmdbApiKey = '';
  static String _fileTmdbReadToken = '';
  static String _fileSupabaseUrl = '';
  static String _fileSupabaseAnonKey = '';
  static String _fileGcoreApiKey = '';
  static String _fileR2PublicBaseUrl = '';
  static String _fileAdmobBannerId = '';
  static String _fileAdmobInterstitialId = '';
  static String _fileAdmobRewardedId = '';

  static const String testBannerUnitId =
      'ca-app-pub-3940256099942544/9214589741';
  static const String testInterstitialUnitId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String testRewardedUnitId =
      'ca-app-pub-3940256099942544/5224354917';

  static String get tmdbApiKey =>
      _envTmdbApiKey.isNotEmpty ? _envTmdbApiKey : _fileTmdbApiKey;
  static String get tmdbReadToken =>
      _envTmdbReadToken.isNotEmpty ? _envTmdbReadToken : _fileTmdbReadToken;
  static String get supabaseUrl =>
      _envSupabaseUrl.isNotEmpty ? _envSupabaseUrl : _fileSupabaseUrl;
  static String get supabaseAnonKey =>
      _envSupabaseAnonKey.isNotEmpty
          ? _envSupabaseAnonKey
          : _fileSupabaseAnonKey;
  static String get gcoreApiKey =>
      _envGcoreApiKey.isNotEmpty ? _envGcoreApiKey : _fileGcoreApiKey;
  static String get r2PublicBaseUrl =>
      _envR2PublicBaseUrl.isNotEmpty
          ? _envR2PublicBaseUrl
          : _fileR2PublicBaseUrl;

  static String get admobBannerUnitId {
    if (_envAdmobBannerId.isNotEmpty) return _envAdmobBannerId;
    if (_fileAdmobBannerId.isNotEmpty) return _fileAdmobBannerId;
    return testBannerUnitId;
  }

  static String get admobInterstitialUnitId {
    if (_envAdmobInterstitialId.isNotEmpty) return _envAdmobInterstitialId;
    if (_fileAdmobInterstitialId.isNotEmpty) return _fileAdmobInterstitialId;
    return testInterstitialUnitId;
  }

  static String get admobRewardedUnitId {
    if (_envAdmobRewardedId.isNotEmpty) return _envAdmobRewardedId;
    if (_fileAdmobRewardedId.isNotEmpty) return _fileAdmobRewardedId;
    return testRewardedUnitId;
  }

  static bool get usingTestAds =>
      admobBannerUnitId == testBannerUnitId &&
      admobInterstitialUnitId == testInterstitialUnitId;

  static const String tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const String tmdbImageBase = 'https://image.tmdb.org/t/p/w780';
  static const String tmdbBackdropBase = 'https://image.tmdb.org/t/p/w1280';
  static const String tmdbProfileBase = 'https://image.tmdb.org/t/p/w185';
  static const String gcoreStreamingBaseUrl = 'https://api.gcore.com/streaming';

  static const String archiveSearchUrl =
      'https://archive.org/advancedsearch.php';
  static const String archiveMetadataBase = 'https://archive.org/metadata';
  static const String tvMazeBaseUrl = 'https://api.tvmaze.com';

  static Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('assets/env.json');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _fileTmdbApiKey = (map['TMDB_API_KEY'] as String? ?? '').trim();
      _fileTmdbReadToken = (map['TMDB_READ_TOKEN'] as String? ?? '').trim();
      _fileSupabaseUrl = (map['SUPABASE_URL'] as String? ?? '').trim();
      _fileSupabaseAnonKey = (map['SUPABASE_ANON_KEY'] as String? ?? '').trim();
      _fileGcoreApiKey = (map['GCORE_API_KEY'] as String? ?? '').trim();
      _fileR2PublicBaseUrl =
          (map['R2_PUBLIC_BASE_URL'] as String? ?? '').trim();
      _fileAdmobBannerId =
          (map['ADMOB_BANNER_UNIT_ID'] as String? ?? '').trim();
      _fileAdmobInterstitialId =
          (map['ADMOB_INTERSTITIAL_UNIT_ID'] as String? ?? '').trim();
      _fileAdmobRewardedId =
          (map['ADMOB_REWARDED_UNIT_ID'] as String? ?? '').trim();
    } catch (_) {
      // Optional local asset; ignore cleanly in tests or clean clones.
    }
  }

  static bool get hasTmdb => tmdbApiKey.isNotEmpty || tmdbReadToken.isNotEmpty;
  static bool get hasSupabase =>
      supabaseUrl.startsWith('https://') &&
      !supabaseUrl.contains('YOUR_PROJECT_REF') &&
      supabaseAnonKey.isNotEmpty;
  static bool get hasGcore => gcoreApiKey.isNotEmpty;
  static bool get hasR2 => r2PublicBaseUrl.startsWith('https://');
}
