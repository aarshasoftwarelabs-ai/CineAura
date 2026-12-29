import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config/app_config.dart';
import '../../core/services/catalog_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';
import '../../widgets/ticket_tear_dialog.dart';

/// Explore & Simultaneous Releases tab featuring live release countdowns,
/// "Notify Me" alert toggles, 3D Ticket Tear premiere unlocks, and API sync status.
class ExploreScreen extends StatelessWidget {
  const ExploreScreen({
    super.key,
    required this.catalog,
    required this.onOpenDetail,
    required this.onPlayTitle,
  });

  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;
  final void Function(MediaTitle title) onPlayTitle;

  @override
  Widget build(BuildContext context) {
    final upcoming = catalog.where((m) => m.isUpcoming).toList();
    final released = catalog.where((m) => !m.isUpcoming).toList();
    final prefs = PreferencesService.instance;

    return AnimatedBuilder(
      animation: prefs,
      builder: (context, _) {
        return ListView(
          padding: EdgeInsets.fromLTRB(
            18,
            MediaQuery.paddingOf(context).top + 16,
            18,
            120,
          ),
          children: [
            const Text(
              'Explore & Premieres',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Simultaneous platform releases & live free API feeds.',
              style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _statusChip('Internet Archive MP4', active: true),
                _statusChip('TVMaze Series API', active: true),
                _statusChip(
                  CatalogService.instance.tmdbLoadedCount > 0
                      ? 'TMDB (${CatalogService.instance.tmdbLoadedCount} Live)'
                      : (AppConfig.hasTmdb
                          ? 'TMDB (Check DNS/Network)'
                          : 'TMDB Sync'),
                  active: CatalogService.instance.tmdbLoadedCount > 0,
                ),
                _statusChip('Supabase Live', active: AppConfig.hasSupabase),
              ],
            ),
            const SizedBox(height: 22),
            const Text(
              'Simultaneous Releases (Tear Ticket to Unlock)',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            ...upcoming.map((title) {
              final unlocked = prefs.isTicketUnlocked(title.id);
              final alerted = prefs.hasReleaseAlert(title.id);
              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: CineAuraTheme.smokedCharcoal,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: title.ambientColor.withValues(alpha: 0.35),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 148,
                      width: double.infinity,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PosterImage(
                            url: title.backdropUrl,
                            memCacheWidth: 700,
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Color(0xDD12141D),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: CineAuraTheme.accentAmber.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                              child: Text(
                                title.releaseCountdownLabel.isNotEmpty
                                    ? title.releaseCountdownLabel
                                    : 'Upcoming Premiere',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: CineAuraTheme.goldHighlight,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            title.overview,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFB8BECB),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () async {
                                    if (!unlocked) {
                                      final ok = await showTicketTearDialog(
                                        context: context,
                                        title: title,
                                      );
                                      if (!ok) return;
                                      await prefs.unlockTicket(title.id);
                                    }
                                    onPlayTitle(title);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: unlocked
                                          ? CineAuraTheme.primaryCtaGradient
                                          : null,
                                      color: unlocked
                                          ? null
                                          : Colors.white.withValues(
                                              alpha: 0.12,
                                            ),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      unlocked
                                          ? '▶ Watch Premiere Now'
                                          : '🎟️ Tear Ticket & Watch',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: unlocked
                                            ? Colors.black
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  prefs.toggleReleaseAlert(title.id);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: alerted
                                        ? CineAuraTheme.accentAmber.withValues(
                                            alpha: 0.22,
                                          )
                                        : Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: alerted
                                          ? CineAuraTheme.accentAmber
                                          : Colors.white.withValues(
                                              alpha: 0.16,
                                            ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        alerted
                                            ? Icons.notifications_active_rounded
                                            : Icons.notifications_none_rounded,
                                        size: 17,
                                        color: alerted
                                            ? CineAuraTheme.goldHighlight
                                            : Colors.white,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        alerted ? 'Alert Set' : 'Notify Me',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 10),
            const Text(
              'Now Streaming Across All 4 Worlds',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            ...released.map(
              (m) => ListTile(
                onTap: () => onOpenDetail(m),
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: PosterImage(
                    url: m.posterUrl,
                    width: 54,
                    height: 76,
                    memCacheWidth: 200,
                  ),
                ),
                title: Text(
                  m.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  '${m.category.label} • ${m.languageLabel} • ${m.rating > 0 ? '${m.rating.toStringAsFixed(1)} ★' : 'NEW'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white54,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _statusChip(String label, {required bool active}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: active
            ? CineAuraTheme.successGreen.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: active
              ? CineAuraTheme.successGreen.withValues(alpha: 0.5)
              : Colors.white.withValues(alpha: 0.14),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.check_circle_rounded : Icons.settings_outlined,
            size: 13,
            color: active ? CineAuraTheme.successGreen : Colors.white54,
          ),
          const SizedBox(width: 5),
          Text(
            active ? '$label: Live' : '$label: Ready (Add Key)',
            style: const TextStyle(fontSize: 11, color: Colors.white),
          ),
        ],
      ),
    );
  }
}
