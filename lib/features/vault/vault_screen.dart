import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/app_config.dart';
import '../../core/services/download_vault_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';
import '../admin/admin_studio_screen.dart';

/// My Vault: Encrypted In-App Offline Downloads, Storage Meter, Watchlist,
/// and Kinetic Monthly Watch Story cards.
class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.catalog,
    required this.onPlayOffline,
    required this.onOpenDetail,
    this.onRefreshCatalog,
  });

  final List<MediaTitle> catalog;
  final Future<void> Function(VaultDownloadItem item, MediaTitle? title)
      onPlayOffline;
  final ValueChanged<MediaTitle> onOpenDetail;
  final Future<void> Function()? onRefreshCatalog;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  int _storyIndex = 0;

  Future<void> _openAdminStudio(BuildContext context) async {
    final pinCtrl = TextEditingController();
    final unlocked = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: CineAuraTheme.smokedCharcoal,
        title: const Text(
          'Unlock CineAura Studio',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter Admin PIN to manage Gcore/R2 streams & publish movies.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Admin PIN (default: 2026)',
                hintStyle: const TextStyle(color: Color(0xFF6B7280)),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: CineAuraTheme.primaryViolet,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(
              pinCtrl.text.trim() == AppConfig.adminPin,
            ),
            child: const Text('Open Studio'),
          ),
        ],
      ),
    );
    pinCtrl.dispose();
    if (unlocked != true || !context.mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminStudioScreen(
          onCatalogPublished: () async {
            if (widget.onRefreshCatalog != null) {
              await widget.onRefreshCatalog!();
            }
          },
        ),
      ),
    );
  }

  List<({String badge, String value, String unit, String sub})> _buildLiveStories(
    DownloadVaultService vault,
    PreferencesService prefs,
  ) {
    final completedCount = vault.items.where((i) => i.isCompleted).length;
    final watchedCount = prefs.watchProgress.length;
    final watchlistCount = prefs.watchlistIds.length;
    final liveCatalogCount = widget.catalog.length;

    return [
      (
        badge: 'LIVE PLATFORM STATS',
        value: '$liveCatalogCount',
        unit: 'Live Movies & Series',
        sub: 'Real-time synced across Gujarati, Bollywood, Hollywood & Web Series',
      ),
      (
        badge: 'YOUR ACTIVITY',
        value: '$watchedCount',
        unit: 'Titles Started • $watchlistCount Saved',
        sub: 'Your personal watchlist & watch progress sync live',
      ),
      (
        badge: 'OFFLINE VAULT',
        value: '$completedCount',
        unit: 'Downloaded (${vault.formattedUsedStorage})',
        sub: 'AES-256 encrypted inside CineAura for Airplane Mode playback',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final vault = DownloadVaultService.instance;
    final prefs = PreferencesService.instance;

    return AnimatedBuilder(
      animation: Listenable.merge([vault, prefs]),
      builder: (context, _) {
        final downloads = vault.items;
        final watchlist = widget.catalog
            .where((m) => prefs.isInWatchlist(m.id))
            .toList();
        final stories = _buildLiveStories(vault, prefs);
        final story = stories[_storyIndex % stories.length];

        return ListView(
          padding: EdgeInsets.fromLTRB(
            18,
            MediaQuery.paddingOf(context).top + 16,
            18,
            120,
          ),
          children: [
            Row(
              children: [
                const Flexible(
                  child: Text(
                    'My Vault',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => _openAdminStudio(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: CineAuraTheme.accentAmber.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: CineAuraTheme.accentAmber.withValues(alpha: 0.55),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.admin_panel_settings_rounded,
                          size: 13,
                          color: CineAuraTheme.goldHighlight,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Studio',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: CineAuraTheme.goldHighlight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: CineAuraTheme.primaryViolet.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: CineAuraTheme.primaryViolet.withValues(alpha: 0.45),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_user_rounded,
                        size: 13,
                        color: Color(0xFFD8B4FE),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Encrypted',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE9D5FF),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Storage Meter Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: CineAuraTheme.smokedCharcoal,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Storage',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (vault.totalUsedBytes / (4 * 1024 * 1024 * 1024))
                          .clamp(0.06, 1.0),
                      minHeight: 8,
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                      valueColor: const AlwaysStoppedAnimation(
                        CineAuraTheme.primaryViolet,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${vault.formattedUsedStorage} Used in AES-256 Vault • Invisible to Gallery',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                  const Divider(height: 22, color: Color(0x1FFFFFFF)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Auto-delete watched',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      Switch(
                        value: prefs.autoDeleteWatched,
                        activeTrackColor: CineAuraTheme.primaryViolet,
                        onChanged: (v) => prefs.setAutoDeleteWatched(v),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            const Text(
              'Downloads',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            if (downloads.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: const Text(
                  'No offline movies yet. Open any title and tap Download to save it encrypted inside CineAura!',
                  style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
                ),
              )
            else
              ...downloads.map((item) {
                MediaTitle? matched;
                for (final m in widget.catalog) {
                  if (m.id == item.titleId) {
                    matched = m;
                    break;
                  }
                }
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: CineAuraTheme.smokedCharcoal,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: PosterImage(
                          url: item.posterUrl,
                          width: 56,
                          height: 76,
                          memCacheWidth: 220,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF9CA3AF),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: item.isCompleted
                                        ? CineAuraTheme.successGreen.withValues(
                                            alpha: 0.18,
                                          )
                                        : CineAuraTheme.primaryViolet
                                            .withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    item.isCompleted
                                        ? 'Offline Ready'
                                        : (item.isPaused
                                            ? 'Paused'
                                            : 'Downloading ${(item.progress * 100).round()}%'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: item.isCompleted
                                          ? const Color(0xFF86EFAC)
                                          : const Color(0xFFD8B4FE),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${item.quality} • ${item.sizeLabel}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF9CA3AF),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (item.isCompleted)
                        IconButton(
                          onPressed: () => widget.onPlayOffline(item, matched),
                          icon: const Icon(
                            Icons.play_circle_fill_rounded,
                            size: 34,
                            color: Colors.white,
                          ),
                        )
                      else
                        IconButton(
                          onPressed: () {
                            if (item.isPaused && matched != null) {
                              vault.resumeDownload(matched);
                            } else {
                              vault.pauseDownload(item.id);
                            }
                          },
                          icon: Icon(
                            item.isPaused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            color: Colors.white,
                          ),
                        ),
                      IconButton(
                        onPressed: () => vault.deleteItem(item.id),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                );
              }),

            const SizedBox(height: 20),
            const Text(
              'Monthly Watch Story',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _storyIndex = (_storyIndex + 1) % stories.length);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF2E1065), Color(0xFF1E1B2E), Color(0xFF451A03)],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: List.generate(stories.length, (i) {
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
                        fontSize: 16,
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

            if (watchlist.isNotEmpty) ...[
              const SizedBox(height: 22),
              const Text(
                'My Watchlist',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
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
            ],
          ],
        );
      },
    );
  }
}
