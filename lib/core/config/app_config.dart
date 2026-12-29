import 'dart:convert';
import 'package:flutter/services.dart';

/// Central API and backend configuration for CineAura.
///
/// Reads `--dart-define` / `--dart-define-from-file` first, and automatically
/// falls back to the local untracked `assets/env.json` bundle so running via
/// Android Studio's Run button works with zero extra flags.
class AppConfig {
  const AppConfig._();

  static const String appName = 'CineAura';
  static const String tagline = 'EXPERIENCE THE THEATER';

  static const String _envTmdbApiKey = String.fromEnvironment('TMDB_API_KEY');
  static const String _envTmdbReadToken =
      String.fromEnvironment('TMDB_READ_TOKEN');
  static const String _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envSupabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  static String _fileTmdbApiKey = '';
  static String _fileTmdbReadToken = '';
  static String _fileSupabaseUrl = '';
  static String _fileSupabaseAnonKey = '';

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

  static const String tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const String tmdbImageBase = 'https://image.tmdb.org/t/p/w780';
  static const String tmdbProfileBase = 'https://image.tmdb.org/t/p/w185';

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
    } catch (_) {
      // Optional local asset; ignore cleanly in tests or clean clones.
    }
  }

  static bool get hasTmdb => tmdbApiKey.isNotEmpty || tmdbReadToken.isNotEmpty;
  static bool get hasSupabase =>
      supabaseUrl.startsWith('https://') &&
      !supabaseUrl.contains('YOUR_PROJECT_REF') &&
      supabaseAnonKey.isNotEmpty;
}
