import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/app_config.dart';
import '../../core/services/local_media_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/legal_privacy_sheet.dart';
import '../../widgets/poster_image.dart';
import '../player/custom_video_player_screen.dart';

/// Option 4 — Segmented Split Profile & Settings Hub.
/// Compact 3D Pixar Avatar pass at the top paired with a Morpich pill switcher
/// cleanly separating Overview (Watch Story & Watchlist) from Settings.
class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.catalog,
    required this.onOpenDetail,
    this.onEditProfile,
  });

  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;
  final VoidCallback? onEditProfile;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  int _segmentIndex = 0; // 0 = Overview, 1 = Settings
  int _storyIndex = 0;
  bool _cacheCleared = false;

  static const _allVibeOptions = [
    'Gujarati',
    'Bollywood',
    'South',
    'Hollywood',
    'Web Series',
    'Thriller',
    'Sci-Fi',
    'Comedy',
    'Mystery',
  ];

  List<({String badge, String value, String unit, String sub})> _buildLiveStories(
    PreferencesService prefs,
  ) {
    final watchedCount = prefs.watchProgress.length;
    final watchlistCount = prefs.watchlistIds.length;
    final liveCatalogCount = widget.catalog.length;

    return [
      (
        badge: 'LIVE PLATFORM STATS',
        value: '$liveCatalogCount',
        unit: 'Live Movies & Series',
        sub:
            'Real-time synced across Gujarati, Bollywood, South, Hollywood & Web Series',
      ),
      (
        badge: 'YOUR ACTIVITY',
        value: '$watchedCount',
        unit: 'Titles Started • $watchlistCount Saved',
        sub: 'Your personal watchlist & watch progress sync live',
      ),
    ];
  }

  VideoFitMode _fitFromName(String raw) {
    for (final m in VideoFitMode.values) {
      if (m.name == raw) return m;
    }
    return VideoFitMode.fit;
  }

  Future<void> _cycleScreenFit(PreferencesService prefs) async {
    HapticFeedback.selectionClick();
    final cur = _fitFromName(prefs.defaultScreenFit);
    final nextIdx = (cur.index + 1) % VideoFitMode.values.length;
    await prefs.setDefaultScreenFit(VideoFitMode.values[nextIdx].name);
  }

  Future<void> _openVibesSheet(
    BuildContext context,
    PreferencesService prefs,
  ) async {
    HapticFeedback.selectionClick();
    final draft = Set<String>.from(prefs.selectedVibes);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF12141D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Preferred Moods & Languages',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Select the genres and languages you want prioritized.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _allVibeOptions.map((vibe) {
                        final selected = draft.contains(vibe);
                        return FilterChip(
                          label: Text(vibe),
                          selected: selected,
                          selectedColor: CineAuraTheme.brandMorpich,
                          checkmarkColor: Colors.white,
                          backgroundColor: const Color(0xFF1A1F2B),
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : Colors.white70,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                          side: BorderSide(
                            color: selected
                                ? CineAuraTheme.brandMorpichTint
                                : Colors.white.withValues(alpha: 0.12),
                          ),
                          onSelected: (isOn) {
                            setSheetState(() {
                              if (isOn) {
                                draft.add(vibe);
                              } else if (draft.length > 1) {
                                draft.remove(vibe);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: () async {
                        await prefs.updateVibes(draft);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CineAuraTheme.brandMorpich,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Save Tastes',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _clearPosterCache(BuildContext context) {
    HapticFeedback.selectionClick();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    setState(() => _cacheCleared = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Poster & thumbnail cache cleared'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = PreferencesService.instance;
    final localMedia = LocalMediaService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([prefs, localMedia]),
      builder: (context, _) {
        final watchlist =
            widget.catalog.where((m) => prefs.isInWatchlist(m.id)).toList();
        final stories = _buildLiveStories(prefs);
        final story = stories[_storyIndex % stories.length];
        final displayName = prefs.fullName.isNotEmpty
            ? prefs.fullName
            : '${AppConfig.appName} Member';

        return ListView(
          padding: EdgeInsets.fromLTRB(
            18,
            MediaQuery.paddingOf(context).top + 16,
            18,
            120,
          ),
          children: [
            // Header
            Row(
              children: [
                const Flexible(
                  child: Text(
                    'My Profile',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => showLegalPrivacySheet(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: const Icon(
                      Icons.policy_outlined,
                      size: 16,
                      color: CineAuraTheme.goldHighlight,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Compact 3D Pixar Avatar Identity Banner (zero monogram initials)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: const Color(0xFF0C1A20),
                border: Border.all(
                  color: CineAuraTheme.brandMorpich.withValues(alpha: 0.7),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: CineAuraTheme.brandMorpich,
                      boxShadow: [
                        BoxShadow(
                          color: CineAuraTheme.brandMorpich.withValues(
                            alpha: 0.45,
                          ),
                          blurRadius: 16,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        prefs.avatarAssetPath,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '3D STUDIO PASS • ${prefs.gender.toUpperCase()}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        if (prefs.email.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            prefs.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFFB8BECB),
                            ),
                          ),
                        ],
                        if (prefs.birthdate.isNotEmpty) ...[
                          const SizedBox(height: 1),
                          Text(
                            'DOB: ${prefs.birthdate}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (widget.onEditProfile != null)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onEditProfile!();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_rounded,
                              size: 13.5,
                              color: CineAuraTheme.goldHighlight,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Edit',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Option 4: Sleek Morpich Segmented Pill Switcher (Overview | Settings)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFF121621),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.1),
                ),
              ),
              child: Row(
                children: [
                  _buildSegmentTab(index: 0, label: 'Overview'),
                  _buildSegmentTab(index: 1, label: 'Settings'),
                ],
              ),
            ),

            const SizedBox(height: 18),

            if (_segmentIndex == 0)
              ..._buildOverviewContent(context, story, stories.length, watchlist)
            else
              ..._buildSettingsContent(context, prefs, localMedia),
          ],
        );
      },
    );
  }

  Widget _buildSegmentTab({required int index, required String label}) {
    final active = _segmentIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (active) return;
          HapticFeedback.selectionClick();
          setState(() => _segmentIndex = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? CineAuraTheme.brandMorpich : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: CineAuraTheme.brandMorpich.withValues(alpha: 0.45),
                      blurRadius: 12,
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : const Color(0xFF9CA3AF),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildOverviewContent(
    BuildContext context,
    ({String badge, String value, String unit, String sub}) story,
    int storyCount,
    List<MediaTitle> watchlist,
  ) {
    return [
      const Text(
        'Monthly Watch Story',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
      const SizedBox(height: 10),
      GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _storyIndex = (_storyIndex + 1) % storyCount);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: const Color(0xFF0A1D24),
            border: Border.all(
              color: CineAuraTheme.brandMorpich.withValues(alpha: 0.65),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: List.generate(storyCount, (i) {
                  return Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: i <= _storyIndex
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),
              Text(
                story.badge,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: CineAuraTheme.goldHighlight,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                story.value,
                style: const TextStyle(
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              Text(
                story.unit,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                story.sub,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFD1D5DB),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Tap card for next story →',
                style: TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 22),
      const Text(
        'My Watchlist',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
      const SizedBox(height: 10),
      if (watchlist.isEmpty)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF121621),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.bookmark_border_rounded,
                color: CineAuraTheme.goldHighlight,
                size: 20,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Tap Save / Watchlist on any movie to build your personal list.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
                ),
              ),
            ],
          ),
        )
      else
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: watchlist.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, idx) {
              final m = watchlist[idx];
              return GestureDetector(
                onTap: () => widget.onOpenDetail(m),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: PosterImage(
                    url: m.posterUrl,
                    width: 104,
                    memCacheWidth: 280,
                  ),
                ),
              );
            },
          ),
        ),
    ];
  }

  List<Widget> _buildSettingsContent(
    BuildContext context,
    PreferencesService prefs,
    LocalMediaService localMedia,
  ) {
    final fitMode = _fitFromName(prefs.defaultScreenFit);
    final vibesLabel = prefs.selectedVibes.take(3).join(', ');

    return [
      _sectionLabel('STARTUP & PREFERENCES'),
      const SizedBox(height: 8),
      _settingsCard([
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(
                Icons.home_max_rounded,
                size: 20,
                color: CineAuraTheme.goldHighlight,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Default Startup Screen',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'First tab opened when launching app',
                      style: TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _startupChip(prefs, 0, 'Folders'),
                    _startupChip(prefs, 1, 'Movies'),
                  ],
                ),
              ),
            ],
          ),
        ),
        _actionTile(
          icon: Icons.tune_rounded,
          title: 'Preferred Moods & Languages',
          subtitle: vibesLabel.isNotEmpty ? vibesLabel : 'Select tastes',
          trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white54),
          onTap: () => _openVibesSheet(context, prefs),
        ),
      ]),
      const SizedBox(height: 16),

      _sectionLabel('VIDEO PLAYER'),
      const SizedBox(height: 8),
      _settingsCard([
        _switchTile(
          icon: Icons.play_circle_outline_rounded,
          title: 'Auto-Resume Playback',
          subtitle: 'Continue local movies from saved position',
          value: prefs.autoResumePlayback,
          onChanged: (v) {
            HapticFeedback.selectionClick();
            prefs.setAutoResumePlayback(v);
          },
        ),
        _switchTile(
          icon: Icons.touch_app_outlined,
          title: 'Swipe Brightness & Volume',
          subtitle: 'Vertical edge drag controls in player',
          value: prefs.swipeGesturesEnabled,
          onChanged: (v) {
            HapticFeedback.selectionClick();
            prefs.setSwipeGesturesEnabled(v);
          },
        ),
        _actionTile(
          icon: Icons.aspect_ratio_rounded,
          title: 'Default Screen Fit',
          subtitle: fitMode.description,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: CineAuraTheme.brandMorpich.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: CineAuraTheme.brandMorpichTint.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              fitMode.label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: CineAuraTheme.goldHighlight,
              ),
            ),
          ),
          onTap: () => _cycleScreenFit(prefs),
        ),
      ]),
      const SizedBox(height: 16),

      _sectionLabel('STORAGE & CACHE'),
      const SizedBox(height: 8),
      _settingsCard([
        _actionTile(
          icon: Icons.folder_open_rounded,
          title: 'Device Video Folders',
          subtitle: localMedia.hasPermission
              ? '${localMedia.videos.length} local videos indexed • Tap to rescan'
              : 'Tap to allow auto-scanning Download & Movies',
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
            decoration: BoxDecoration(
              color: localMedia.hasPermission
                  ? CineAuraTheme.successGreen.withValues(alpha: 0.16)
                  : CineAuraTheme.brandMorpich,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              localMedia.isScanning
                  ? 'Scanning'
                  : (localMedia.hasPermission ? 'Allowed' : 'Allow'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: localMedia.hasPermission
                    ? CineAuraTheme.successGreen
                    : Colors.white,
              ),
            ),
          ),
          onTap: () {
            HapticFeedback.selectionClick();
            if (localMedia.hasPermission) {
              localMedia.rescanDeviceVideos();
            } else {
              localMedia.requestPermissionAndScan();
            }
          },
        ),
        _actionTile(
          icon: Icons.cleaning_services_outlined,
          title: 'Clear Poster Cache',
          subtitle: _cacheCleared
              ? 'Cache freshly cleared'
              : 'Free temporary poster image memory',
          trailing: const Text(
            'Clear',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: CineAuraTheme.goldHighlight,
            ),
          ),
          onTap: () => _clearPosterCache(context),
        ),
      ]),
      const SizedBox(height: 16),

      _sectionLabel('PRIVACY & ABOUT'),
      const SizedBox(height: 8),
      _settingsCard([
        _actionTile(
          icon: Icons.policy_outlined,
          title: 'Privacy Policy, Copyright & TMDB Attribution',
          subtitle:
              'This product uses the TMDB API but is not endorsed or certified by TMDB.',
          trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white54),
          onTap: () => showLegalPrivacySheet(context),
        ),
        _actionTile(
          icon: Icons.info_outline_rounded,
          title: '${AppConfig.appName}. App Version',
          subtitle: 'Release v1.0.2 • Build 5000',
          trailing: const SizedBox.shrink(),
          onTap: () {},
        ),
      ]),
    ];
  }

  Widget _startupChip(PreferencesService prefs, int idx, String label) {
    final active = prefs.defaultStartupTab == idx;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        prefs.setDefaultStartupTab(idx);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? CineAuraTheme.brandMorpich : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: active ? Colors.white : Colors.white60,
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: Color(0xFF9CA3AF),
        ),
      ),
    );
  }

  Widget _settingsCard(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(
          Divider(
            height: 1,
            thickness: 1,
            color: Colors.white.withValues(alpha: 0.06),
            indent: 46,
          ),
        );
      }
      children.add(rows[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF121621),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(children: children),
    );
  }

  Widget _switchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: CineAuraTheme.goldHighlight),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: CineAuraTheme.brandMorpich,
            activeThumbColor: Colors.white,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: CineAuraTheme.goldHighlight),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }
}
