import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config/app_config.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/gcore_streaming_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';

/// In-App Admin Studio for searching TMDB metadata, picking 4K/HLS streams
/// directly from Gcore Video Streaming or Cloudflare R2, and publishing live
/// movies/series into Supabase.
class AdminStudioScreen extends StatefulWidget {
  const AdminStudioScreen({
    super.key,
    required this.onCatalogPublished,
  });

  final Future<void> Function() onCatalogPublished;

  @override
  State<AdminStudioScreen> createState() => _AdminStudioScreenState();
}

class _AdminStudioScreenState extends State<AdminStudioScreen> {
  final _tmdbSearchCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _overviewCtrl = TextEditingController();
  final _posterCtrl = TextEditingController();
  final _backdropCtrl = TextEditingController();
  final _streamUrlCtrl = TextEditingController();
  final _hindiDubUrlCtrl = TextEditingController();
  final _youtubeIdCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _searchSeries = false;
  bool _searchingTmdb = false;
  List<TmdbSearchHit> _tmdbHits = const [];
  int? _selectedTmdbId;
  String _originalLanguage = 'en';
  double _rating = 8.4;
  int _runtimeMinutes = 132;
  MediaCategory _category = MediaCategory.hollywood;
  DateTime _releaseDate = DateTime.now();

  bool _loadingGcore = false;
  List<GcoreVideoItem> _gcoreVideos = const [];
  String? _gcoreStatusNote;

  String _sourceType = 'r2_hls';
  String _quality = '4K';
  bool _isDownloadable = true;

  bool _publishing = false;
  bool _signingIn = false;
  bool _showRlsHelper = false;
  String? _feedbackMessage;
  bool _feedbackSuccess = false;

  static const String _adminRlsSql = '''
create policy "Authenticated admins can write titles"
  on public.titles for all to authenticated
  using (true) with check (true);

create policy "Authenticated admins can write video_sources"
  on public.video_sources for all to authenticated
  using (true) with check (true);

grant insert, update, delete on public.titles, public.video_sources to authenticated;''';

  @override
  void initState() {
    super.initState();
    _loadGcoreVideos();
  }

  @override
  void dispose() {
    _tmdbSearchCtrl.dispose();
    _titleCtrl.dispose();
    _overviewCtrl.dispose();
    _posterCtrl.dispose();
    _backdropCtrl.dispose();
    _streamUrlCtrl.dispose();
    _hindiDubUrlCtrl.dispose();
    _youtubeIdCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadGcoreVideos() async {
    setState(() {
      _loadingGcore = true;
      _gcoreStatusNote = null;
    });
    final list = await GcoreStreamingService.instance.fetchVideos();
    if (!mounted) return;
    setState(() {
      _gcoreVideos = list;
      _loadingGcore = false;
      _gcoreStatusNote = GcoreStreamingService.instance.lastError;
    });
  }

  Future<void> _runTmdbSearch() async {
    final q = _tmdbSearchCtrl.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _searchingTmdb = true);
    final hits = await CatalogService.instance.searchTmdb(
      q,
      isSeries: _searchSeries,
    );
    if (!mounted) return;
    setState(() {
      _tmdbHits = hits;
      _searchingTmdb = false;
    });
  }

  void _applyTmdbHit(TmdbSearchHit hit) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedTmdbId = hit.tmdbId;
      _titleCtrl.text = hit.title;
      _overviewCtrl.text = hit.overview;
      _posterCtrl.text = hit.posterUrl;
      _backdropCtrl.text = hit.backdropUrl;
      _originalLanguage = hit.originalLanguage;
      _rating = hit.rating > 0 ? hit.rating : 8.0;
      _runtimeMinutes = hit.runtimeMinutes;
      _category = hit.inferredCategory;
      _searchSeries = hit.isSeries;
      if (hit.releaseDate != null) {
        _releaseDate = hit.releaseDate!;
      }
    });
  }

  void _applyGcoreVideo(GcoreVideoItem video) {
    HapticFeedback.selectionClick();
    setState(() {
      _sourceType = 'r2_hls';
      _quality = '4K';
      _isDownloadable = false;
      _streamUrlCtrl.text = video.bestStreamUrl;
      if (_titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = video.name;
      }
      if (_posterCtrl.text.trim().isEmpty && video.posterUrl.isNotEmpty) {
        _posterCtrl.text = video.posterUrl;
        _backdropCtrl.text = video.posterUrl;
      }
    });
  }

  Future<void> _pickReleaseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _releaseDate,
      firstDate: DateTime(1950),
      lastDate: DateTime(2035),
      builder: (ctx, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: CineAuraTheme.primaryViolet,
            onPrimary: Colors.white,
            surface: CineAuraTheme.smokedCharcoal,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _releaseDate = picked);
    }
  }

  Future<void> _signInSupabase() async {
    if (!AppConfig.hasSupabase) return;
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text.trim();
    if (email.isEmpty || pass.isEmpty) {
      setState(() {
        _feedbackSuccess = false;
        _feedbackMessage = 'Enter your Supabase Admin email & password.';
      });
      return;
    }
    setState(() => _signingIn = true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: pass,
      );
      if (!mounted) return;
      setState(() {
        _signingIn = false;
        _feedbackSuccess = true;
        _feedbackMessage = 'Signed in to Supabase as $email';
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _signingIn = false;
        _feedbackSuccess = false;
        _feedbackMessage = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _signingIn = false;
        _feedbackSuccess = false;
        _feedbackMessage = 'Auth failed: $e';
      });
    }
  }

  Future<void> _publish() async {
    if (_publishing) return;
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() {
        _feedbackSuccess = false;
        _feedbackMessage = 'Please search TMDB or enter a movie title.';
      });
      return;
    }
    if (_sourceType == 'youtube_official' &&
        _youtubeIdCtrl.text.trim().isEmpty) {
      setState(() {
        _feedbackSuccess = false;
        _feedbackMessage = 'Enter a 11-character YouTube full movie ID.';
      });
      return;
    }
    if (_sourceType != 'youtube_official' &&
        _streamUrlCtrl.text.trim().isEmpty) {
      setState(() {
        _feedbackSuccess = false;
        _feedbackMessage =
            'Pick a Gcore video or paste an .m3u8 / .mp4 stream URL.';
      });
      return;
    }

    setState(() {
      _publishing = true;
      _feedbackMessage = null;
      _showRlsHelper = false;
    });

    final result = await CatalogService.instance.publishTitleToSupabase(
      tmdbId: _selectedTmdbId,
      title: _titleCtrl.text,
      category: _category,
      isSeries: _category == MediaCategory.webSeries || _searchSeries,
      originalLanguage: _originalLanguage,
      overview: _overviewCtrl.text,
      posterUrl: _posterCtrl.text,
      backdropUrl: _backdropCtrl.text,
      rating: _rating,
      runtimeMinutes: _runtimeMinutes,
      releaseDate: _releaseDate,
      sourceType: _sourceType,
      primaryStreamUrl: _streamUrlCtrl.text,
      secondaryHindiOrEnglishUrl: _hindiDubUrlCtrl.text,
      youtubeVideoId: _youtubeIdCtrl.text,
      quality: _quality,
      isDownloadable: _isDownloadable,
    );

    if (!mounted) return;
    if (result.ok) {
      await widget.onCatalogPublished();
    }
    if (!mounted) return;
    setState(() {
      _publishing = false;
      _feedbackSuccess = result.ok;
      _feedbackMessage = result.message;
      _showRlsHelper = result.needsRlsPolicy;
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final relDay =
        DateTime(_releaseDate.year, _releaseDate.month, _releaseDate.day);
    final isComingSoon = relDay.isAfter(today);
    final user =
        AppConfig.hasSupabase ? Supabase.instance.client.auth.currentUser : null;

    return Scaffold(
      backgroundColor: CineAuraTheme.obsidian,
      appBar: AppBar(
        backgroundColor: CineAuraTheme.obsidian,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'CineAura Studio',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppConfig.hasGcore
                      ? CineAuraTheme.successGreen.withValues(alpha: 0.16)
                      : CineAuraTheme.accentAmber.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: AppConfig.hasGcore
                        ? CineAuraTheme.successGreen
                        : CineAuraTheme.accentAmber,
                  ),
                ),
                child: Text(
                  AppConfig.hasGcore
                      ? 'Gcore: ${_gcoreVideos.length}'
                      : 'Add Gcore Key',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // 1. TMDB Search Section
          _sectionCard(
            title: '1. Search TMDB (Name or TMDB ID)',
            trailing: GestureDetector(
              onTap: () => setState(() => _searchSeries = !_searchSeries),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: CineAuraTheme.primaryViolet.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  _searchSeries ? 'TV Series' : 'Movies',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: CineAuraTheme.goldHighlight,
                  ),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _darkField(
                        controller: _tmdbSearchCtrl,
                        hint: 'Movie name or ID (e.g. Goldhaana, 550)',
                        onSubmitted: (_) => _runTmdbSearch(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _searchingTmdb ? null : _runTmdbSearch,
                      child: Container(
                        height: 46,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          gradient: CineAuraTheme.primaryCtaGradient,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: _searchingTmdb
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : const Text(
                                'Search',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
                if (_tmdbHits.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 142,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _tmdbHits.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (ctx, idx) {
                        final hit = _tmdbHits[idx];
                        final selected = hit.tmdbId == _selectedTmdbId;
                        return GestureDetector(
                          onTap: () => _applyTmdbHit(hit),
                          child: Container(
                            width: 96,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? CineAuraTheme.goldHighlight
                                    : Colors.white.withValues(alpha: 0.14),
                                width: selected ? 2 : 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: PosterImage(
                                    url: hit.posterUrl,
                                    width: 96,
                                    memCacheWidth: 200,
                                  ),
                                ),
                                Container(
                                  width: double.infinity,
                                  color: Colors.black.withValues(alpha: 0.75),
                                  padding: const EdgeInsets.all(5),
                                  child: Text(
                                    hit.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 2. Gcore Video Hosting / Cloudflare R2 Stream Source
          _sectionCard(
            title: '2. Video Source (Gcore VOD / R2 / MP4)',
            trailing: GestureDetector(
              onTap: _loadingGcore ? null : _loadGcoreVideos,
              child: Icon(
                Icons.refresh_rounded,
                size: 20,
                color: _loadingGcore
                    ? Colors.white38
                    : CineAuraTheme.goldHighlight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_gcoreStatusNote != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      _gcoreStatusNote!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: CineAuraTheme.goldHighlight,
                      ),
                    ),
                  ),
                if (_gcoreVideos.isNotEmpty) ...[
                  SizedBox(
                    height: 68,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _gcoreVideos.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (ctx, i) {
                        final v = _gcoreVideos[i];
                        return GestureDetector(
                          onTap: v.isReady && v.bestStreamUrl.isNotEmpty
                              ? () => _applyGcoreVideo(v)
                              : null,
                          child: Container(
                            width: 175,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: v.isReady
                                    ? CineAuraTheme.successGreen
                                        .withValues(alpha: 0.55)
                                    : Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  v.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  v.isReady
                                      ? 'READY • Tap to select .m3u8'
                                      : 'Status: ${v.status}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: v.isReady
                                        ? CineAuraTheme.successGreen
                                        : CineAuraTheme.goldHighlight,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _choiceChip(
                      'HLS (.m3u8)',
                      _sourceType == 'r2_hls',
                      () => setState(() {
                        _sourceType = 'r2_hls';
                        _isDownloadable = false;
                      }),
                    ),
                    _choiceChip(
                      'Direct MP4',
                      _sourceType == 'r2_mp4',
                      () => setState(() {
                        _sourceType = 'r2_mp4';
                        _isDownloadable = true;
                      }),
                    ),
                    _choiceChip(
                      'YouTube Full ID',
                      _sourceType == 'youtube_official',
                      () => setState(() {
                        _sourceType = 'youtube_official';
                        _isDownloadable = false;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_sourceType == 'youtube_official')
                  _darkField(
                    controller: _youtubeIdCtrl,
                    hint: 'YouTube Video ID (11 chars)',
                  )
                else ...[
                  _darkField(
                    controller: _streamUrlCtrl,
                    hint: AppConfig.hasR2
                        ? '${AppConfig.r2PublicBaseUrl}/movie.mp4'
                        : 'https://video.gcore.live/hls/.../master.m3u8 or R2 .mp4',
                  ),
                  if (_category == MediaCategory.hollywood) ...[
                    const SizedBox(height: 8),
                    _darkField(
                      controller: _hindiDubUrlCtrl,
                      hint: 'Optional: Hindi Dubbed 4K/HD Stream URL',
                    ),
                  ],
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 3. Metadata & Release Date Split Preview
          _sectionCard(
            title: '3. Category, Release Date & Quality',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _darkField(controller: _titleCtrl, hint: 'Movie / Series Title'),
                const SizedBox(height: 8),
                _darkField(
                  controller: _overviewCtrl,
                  hint: 'Short description...',
                  maxLines: 2,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MediaCategory.gujarati,
                    MediaCategory.bollywood,
                    MediaCategory.hollywood,
                    MediaCategory.webSeries,
                  ].map((cat) {
                    return _choiceChip(
                      cat.label,
                      _category == cat,
                      () => setState(() => _category = cat),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _pickReleaseDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_month_rounded,
                                size: 17,
                                color: CineAuraTheme.goldHighlight,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${_releaseDate.day.toString().padLeft(2, '0')}-${_releaseDate.month.toString().padLeft(2, '0')}-${_releaseDate.year}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isComingSoon
                                      ? CineAuraTheme.accentAmber
                                          .withValues(alpha: 0.2)
                                      : CineAuraTheme.successGreen
                                          .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isComingSoon ? 'COMING SOON' : 'RELEASED',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: isComingSoon
                                        ? CineAuraTheme.goldHighlight
                                        : CineAuraTheme.successGreen,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _choiceChip(
                      '4K',
                      _quality == '4K',
                      () => setState(() => _quality = '4K'),
                    ),
                    const SizedBox(width: 6),
                    _choiceChip(
                      '1080p',
                      _quality == '1080p',
                      () => setState(() => _quality = '1080p'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. Supabase Auth & 1-Click Publish
          _sectionCard(
            title: '4. Publish to Live Supabase Catalog',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (user != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Authenticated: ${user.email ?? user.id}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: CineAuraTheme.successGreen,
                      ),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: _darkField(
                          controller: _emailCtrl,
                          hint: 'Supabase Admin Email',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _darkField(
                          controller: _passwordCtrl,
                          hint: 'Password',
                          obscure: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _signingIn ? null : _signInSupabase,
                      child: Text(
                        _signingIn ? 'Signing in...' : 'Sign In (Optional)',
                        style: const TextStyle(
                          color: CineAuraTheme.goldHighlight,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
                GestureDetector(
                  onTap: _publishing ? null : _publish,
                  child: Container(
                    height: 50,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: CineAuraTheme.primaryCtaGradient,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: _publishing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.black,
                            ),
                          )
                        : const Text(
                            '🚀 Publish Live to CineAura',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                              color: Colors.black,
                            ),
                          ),
                  ),
                ),
                if (_feedbackMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _feedbackMessage!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _feedbackSuccess
                          ? CineAuraTheme.successGreen
                          : const Color(0xFFFCA5A5),
                    ),
                  ),
                ],
                if (_showRlsHelper) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: CineAuraTheme.accentAmber.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Run this once in Supabase SQL Editor:',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          _adminRlsSql,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontFamily: 'monospace',
                            color: Colors.white70,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              Clipboard.setData(
                                const ClipboardData(text: _adminRlsSql),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Admin SQL copied!'),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 15,
                              color: CineAuraTheme.goldHighlight,
                            ),
                            label: const Text(
                              'Copy SQL',
                              style: TextStyle(
                                color: CineAuraTheme.goldHighlight,
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _sectionCard({
    required String title,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: CineAuraTheme.smokedCharcoal,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _darkField({
    required TextEditingController controller,
    required String hint,
    int maxLines = 1,
    bool obscure = false,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      obscureText: obscure,
      onSubmitted: onSubmitted,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF6B7280), fontSize: 12),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: CineAuraTheme.primaryViolet),
        ),
      ),
    );
  }

  Widget _choiceChip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? CineAuraTheme.primaryViolet.withValues(alpha: 0.28)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? CineAuraTheme.goldHighlight
                : Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w800 : FontWeight.w500,
            color: active ? CineAuraTheme.goldHighlight : Colors.white70,
          ),
        ),
      ),
    );
  }
}
