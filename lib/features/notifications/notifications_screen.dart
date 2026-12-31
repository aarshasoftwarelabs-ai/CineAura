import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/local_media_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/poster_image.dart';

/// Option 1 — Filter Timeline Notifications Screen.
/// Live, non-dummy alerts derived from catalog releases, Watchlist/Remind-Me,
/// and newly detected local video downloads, with Filter Pills, Mark all read,
/// unread cyan indicator dots, movie poster thumbs, and direct Watch/Play CTAs.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.catalog,
    required this.onOpenDetail,
    required this.onPlayTitle,
    required this.onPlayLocal,
  });

  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;
  final void Function(MediaTitle title) onPlayTitle;
  final Future<void> Function(LocalVideoItem item) onPlayLocal;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  NotificationCategory? _activeFilter; // null = All

  Future<void> _handleItemCta(AppNotificationItem item) async {
    HapticFeedback.selectionClick();
    await NotificationService.instance.markAsRead(item.id);
    if (!mounted) return;

    if (item.localVideo != null) {
      await widget.onPlayLocal(item.localVideo!);
      return;
    }
    final title = item.mediaTitle;
    if (title == null) return;
    if (title.hasFullMovieVideo && !title.isComingSoon) {
      widget.onPlayTitle(title);
    } else {
      widget.onOpenDetail(title);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifService = NotificationService.instance;
    final prefs = PreferencesService.instance;
    final localMedia = LocalMediaService.instance;

    return Scaffold(
      backgroundColor: CineAuraTheme.obsidian,
      body: AnimatedBuilder(
        animation: Listenable.merge([notifService, prefs, localMedia]),
        builder: (context, _) {
          final allItems = notifService.buildNotifications(
            catalog: widget.catalog,
            prefs: prefs,
            localMedia: localMedia,
          );
          final unreadTotal = allItems.where((e) => !e.isRead).length;
          final filtered = _activeFilter == null
              ? allItems
              : allItems.where((e) => e.category == _activeFilter).toList();

          final todayItems =
              filtered.where((e) => e.groupLabel == 'TODAY').toList();
          final earlierItems =
              filtered.where((e) => e.groupLabel != 'TODAY').toList();

          return SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header: Back + Notifications + Mark all read
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Notifications',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: unreadTotal > 0
                            ? () {
                                HapticFeedback.selectionClick();
                                notifService.markAllAsRead(
                                  allItems.map((e) => e.id),
                                );
                              }
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          child: Text(
                            unreadTotal > 0 ? 'Mark all read' : 'All read',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: unreadTotal > 0
                                  ? const Color(0xFF00B4D8)
                                  : const Color(0xFF6B7280),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Filter Pills Row: All, Releases, Watchlist, Local
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _filterPill(
                        label: 'All (${allItems.length})',
                        selected: _activeFilter == null,
                        onTap: () => setState(() => _activeFilter = null),
                      ),
                      const SizedBox(width: 8),
                      for (final cat in NotificationCategory.values) ...[
                        _filterPill(
                          label: cat.label,
                          selected: _activeFilter == cat,
                          onTap: () => setState(() => _activeFilter = cat),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // Optional OS Push Permission Banner (only when not granted)
                if (!notifService.hasOsPermission)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1D24),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: CineAuraTheme.brandMorpich.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.notifications_active_outlined,
                            size: 19,
                            color: Color(0xFF00B4D8),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Allow phone alerts for new movie drops & downloads',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFFD1D5DB),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              notifService.requestOsNotificationPermission();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: CineAuraTheme.brandMorpich,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: const Text(
                                'Enable',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Grouped Timeline Feed
                Expanded(
                  child: filtered.isEmpty
                      ? _buildEmptyState()
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
                          children: [
                            if (todayItems.isNotEmpty) ...[
                              _groupHeader('TODAY'),
                              const SizedBox(height: 8),
                              ...todayItems.map(
                                (item) => _buildAlertCard(item, notifService),
                              ),
                            ],
                            if (earlierItems.isNotEmpty) ...[
                              if (todayItems.isNotEmpty)
                                const SizedBox(height: 12),
                              _groupHeader('EARLIER'),
                              const SizedBox(height: 8),
                              ...earlierItems.map(
                                (item) => _buildAlertCard(item, notifService),
                              ),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _filterPill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? CineAuraTheme.brandMorpich : const Color(0xFF121621),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected
                ? CineAuraTheme.brandMorpichTint.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : const Color(0xFF9CA3AF),
          ),
        ),
      ),
    );
  }

  Widget _groupHeader(String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
          color: Color(0xFF9CA3AF),
        ),
      ),
    );
  }

  Widget _buildAlertCard(
    AppNotificationItem item,
    NotificationService notifService,
  ) {
    final unread = !item.isRead;
    return Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => notifService.dismiss(item.id),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.only(right: 20),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: CineAuraTheme.crimsonCurtain.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
      ),
      child: GestureDetector(
        onTap: () => _handleItemCta(item),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: unread ? const Color(0xFF0C1C23) : const Color(0xFF121621),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unread
                  ? CineAuraTheme.brandMorpich.withValues(alpha: 0.72)
                  : Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            children: [
              _buildThumb(item),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (unread) ...[
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF00B4D8),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: unread
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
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
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '${item.category.label} • ${item.timeLabel}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: Color(0xFF6B7280),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: CineAuraTheme.brandMorpich,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            item.ctaLabel,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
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
        ),
      ),
    );
  }

  Widget _buildThumb(AppNotificationItem item) {
    if (item.mediaTitle != null && item.mediaTitle!.posterUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: PosterImage(
          url: item.mediaTitle!.posterUrl,
          width: 48,
          height: 64,
          memCacheWidth: 160,
        ),
      );
    }

    final isLocal = item.localVideo != null;
    return Container(
      width: 48,
      height: 64,
      decoration: BoxDecoration(
        color: isLocal ? const Color(0xFF17222D) : const Color(0xFF14242E),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: CineAuraTheme.brandMorpich.withValues(alpha: 0.45),
        ),
      ),
      child: Icon(
        isLocal ? Icons.folder_rounded : Icons.movie_creation_rounded,
        color: const Color(0xFF00B4D8),
        size: 22,
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.notifications_none_rounded,
              size: 44,
              color: Color(0xFF6B7280),
            ),
            const SizedBox(height: 10),
            const Text(
              'No notifications right now',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _activeFilter == null
                  ? 'New movie drops, Watchlist reminders, and local downloads will appear here.'
                  : 'No alerts in ${_activeFilter!.label} yet.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
          ],
        ),
      ),
    );
  }
}
