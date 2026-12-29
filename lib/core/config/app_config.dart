/// Central API and backend configuration for CineAura.
///
/// Public endpoints (Internet Archive & TVMaze) work out of the box with no keys.
/// Optional TMDB and Supabase keys can be passed at build time via `--dart-define`.
class AppConfig {
  const AppConfig._();

  static const String appName = 'CineAura';
  static const String tagline = 'EXPERIENCE THE THEATER';

  static const String tmdbApiKey = String.fromEnvironment('TMDB_API_KEY');
  static const String tmdbReadToken = String.fromEnvironment('TMDB_READ_TOKEN');
  static const String tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const String tmdbImageBase = 'https://image.tmdb.org/t/p/w780';
  static const String tmdbProfileBase = 'https://image.tmdb.org/t/p/w185';

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  static const String archiveSearchUrl =
      'https://archive.org/advancedsearch.php';
  static const String archiveMetadataBase = 'https://archive.org/metadata';
  static const String tvMazeBaseUrl = 'https://api.tvmaze.com';

  static bool get hasTmdb => tmdbApiKey.isNotEmpty || tmdbReadToken.isNotEmpty;
  static bool get hasSupabase =>
      supabaseUrl.startsWith('https://') &&
      !supabaseUrl.contains('YOUR_PROJECT_REF') &&
      supabaseAnonKey.isNotEmpty;
}
