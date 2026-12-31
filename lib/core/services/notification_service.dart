import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/media_title.dart';
import 'local_media_service.dart';
import 'preferences_service.dart';

enum NotificationCategory {
  releases('Releases'),
  watchlist('Watchlist'),
  local('Local');

  const NotificationCategory(this.label);
  final String label;
}

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.timeLabel,
    required this.groupLabel,
    required this.ctaLabel,
    required this.isRead,
    this.mediaTitle,
    this.localVideo,
  });

  final String id;
  final NotificationCategory category;
  final String title;
  final String subtitle;
  final String timeLabel;
  final String groupLabel;
  final String ctaLabel;
  final bool isRead;
  final MediaTitle? mediaTitle;
  final LocalVideoItem? localVideo;
}

/// Manages live, non-dummy app notifications derived dynamically from:
/// 1) Real catalog movie drops & newly synced releases
/// 2) User's Watchlist & Remind-Me release alerts
/// 3) Real downloaded video files scanned on-device
/// Plus optional Android OS status-bar notifications for fresh events.
class NotificationService extends ChangeNotifier {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _channel = MethodChannel('cineaura/notifications');
  static const _kReadIdsKey = 'cineaura_notif_read_ids';
  static const _kDismissedIdsKey = 'cineaura_notif_dismissed_ids';
  static const _kKnownCatalogIdsKey = 'cineaura_notif_known_catalog_ids';
  static const _kKnownLocalIdsKey = 'cineaura_notif_known_local_ids';

  SharedPreferences? _prefs;
  Set<String> _readIds = {};
  Set<String> _dismissedIds = {};
  Set<String> _knownCatalogIds = {};
  Set<String> _knownLocalIds = {};
  bool _hasOsPermission = true;
  bool _initialized = false;

  bool get hasOsPermission => _hasOsPermission;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _prefs = await SharedPreferences.getInstance();
    _readIds = (_prefs?.getStringList(_kReadIdsKey) ?? []).toSet();
    _dismissedIds = (_prefs?.getStringList(_kDismissedIdsKey) ?? []).toSet();
    _knownCatalogIds =
        (_prefs?.getStringList(_kKnownCatalogIdsKey) ?? []).toSet();
    _knownLocalIds = (_prefs?.getStringList(_kKnownLocalIdsKey) ?? []).toSet();

    try {
      _hasOsPermission =
          await _channel.invokeMethod<bool>('hasPermission') ?? true;
    } catch (_) {
      _hasOsPermission = true;
    }
    notifyListeners();
  }

  Future<bool> requestOsNotificationPermission() async {
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestPermission') ?? false;
      _hasOsPermission = granted;
      notifyListeners();
      if (granted) {
        await showSystemAlert(
          id: 901,
          title: 'Cimora. Alerts Active',
          body: 'You will get instant alerts for new movie drops and downloads.',
        );
      }
      return granted;
    } catch (_) {
      return false;
    }
  }

  Future<void> showSystemAlert({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!_hasOsPermission) return;
    try {
      await _channel.invokeMethod<bool>('showNotification', {
        'id': id,
        'title': title,
        'body': body,
      });
    } catch (_) {}
  }

  /// Syncs catalog against previously seen IDs and fires live OS alerts when
  /// genuinely new movies appear after initial install.
  Future<void> syncCatalogUpdates(List<MediaTitle> catalog) async {
    await init();
    if (catalog.isEmpty) return;

    final currentIds = catalog.map((e) => e.id).toSet();
    if (_knownCatalogIds.isEmpty) {
      _knownCatalogIds = currentIds;
      await _prefs?.setStringList(
        _kKnownCatalogIdsKey,
        _knownCatalogIds.toList(),
      );
      return;
    }

    final newMovies = catalog
        .where((m) => !_knownCatalogIds.contains(m.id))
        .toList();
    if (newMovies.isNotEmpty) {
      _knownCatalogIds.addAll(currentIds);
      await _prefs?.setStringList(
        _kKnownCatalogIdsKey,
        _knownCatalogIds.toList(),
      );
      final top = newMovies.first;
      await showSystemAlert(
        id: top.id.hashCode & 0x7fffffff,
        title: newMovies.length == 1
            ? '${top.title} (${top.releaseYear}) Added'
            : '${newMovies.length} New Movies Added on Cimora.',
        body: top.hasFullMovieVideo
            ? 'Tap to watch ${top.languageLabel} stream now.'
            : 'Now live in your Cimora. catalog.',
      );
      notifyListeners();
    }
  }

  /// Syncs local downloads and fires a live OS notification when a new video
  /// file appears on device after the initial scan.
  Future<void> syncLocalVideoUpdates(List<LocalVideoItem> localVideos) async {
    await init();
    if (localVideos.isEmpty) return;

    final currentIds = localVideos.map((e) => e.id).toSet();
    if (_knownLocalIds.isEmpty) {
      _knownLocalIds = currentIds;
      await _prefs?.setStringList(
        _kKnownLocalIdsKey,
        _knownLocalIds.toList(),
      );
      return;
    }

    final added = localVideos
        .where((v) => !_knownLocalIds.contains(v.id))
        .toList();
    if (added.isNotEmpty) {
      _knownLocalIds.addAll(currentIds);
      await _prefs?.setStringList(
        _kKnownLocalIdsKey,
        _knownLocalIds.toList(),
      );
      final newest = added.first;
      await showSystemAlert(
        id: newest.id.hashCode & 0x7fffffff,
        title: 'Downloaded Movie Ready',
        body: '${newest.fileName} found in /${newest.folder}',
      );
      notifyListeners();
    }
  }

  /// Builds real, non-dummy notifications from live app state.
  List<AppNotificationItem> buildNotifications({
    required List<MediaTitle> catalog,
    required PreferencesService prefs,
    required LocalMediaService localMedia,
  }) {
    final items = <AppNotificationItem>[];
    final seenIds = <String>{};

    void addIfVisible(AppNotificationItem item) {
      if (_dismissedIds.contains(item.id)) return;
      if (!seenIds.add(item.id)) return;
      items.add(item);
    }

    // 1) Local device downloaded movies (most recent first)
    for (final v in localMedia.videos.take(8)) {
      final id = 'local_alert_${v.id}';
      addIfVisible(
        AppNotificationItem(
          id: id,
          category: NotificationCategory.local,
          title: '${v.displayTitle.isNotEmpty ? v.displayTitle : v.fileName} ready in /${v.folder}',
          subtitle: '${v.formatBadge} • ${v.formattedSize}',
          timeLabel: _relativeTimeFromEpochSec(v.dateModifiedSec),
          groupLabel: _groupFromEpochSec(v.dateModifiedSec),
          ctaLabel: 'Play',
          isRead: _readIds.contains(id),
          localVideo: v,
        ),
      );
    }

    // 2) Watchlist & Remind-Me live alerts
    final alertOrSavedIds = <String>{
      ...prefs.releaseAlertIds,
      ...prefs.watchlistIds,
    };
    for (final m in catalog) {
      if (!alertOrSavedIds.contains(m.id)) continue;
      final hasAlert = prefs.hasReleaseAlert(m.id);
      final id = 'watch_alert_${m.id}';
      final readyNow = !m.isComingSoon && m.hasFullMovieVideo;
      addIfVisible(
        AppNotificationItem(
          id: id,
          category: NotificationCategory.watchlist,
          title: readyNow
              ? '${m.title} is Ready to Watch'
              : hasAlert
                  ? 'Reminder Active • ${m.title}'
                  : 'Saved in Watchlist • ${m.title}',
          subtitle: m.isComingSoon
              ? 'Release ${_formatReleaseLabel(m)} • ${m.languageLabel}'
              : '${m.languageLabel} • ${m.runtimeMinutes} min',
          timeLabel: hasAlert ? 'Alert' : 'Saved',
          groupLabel: 'TODAY',
          ctaLabel: readyNow ? 'Watch' : 'Open',
          isRead: _readIds.contains(id),
          mediaTitle: m,
        ),
      );
    }

    // 3) Live Catalog Movie Releases (prioritize full streamable titles & new drops first)
    final releaseCandidates = catalog
        .where((m) => m.isReleasedNow || m.daysUntilRelease <= 14)
        .toList()
      ..sort((a, b) {
        final aStream = a.isFullVideoReady ? 1 : 0;
        final bStream = b.isFullVideoReady ? 1 : 0;
        if (aStream != bStream) return bStream.compareTo(aStream);
        final aDate = a.releaseDate ?? DateTime(a.releaseYear);
        final bDate = b.releaseDate ?? DateTime(b.releaseYear);
        return bDate.compareTo(aDate);
      });

    for (final m in releaseCandidates.take(10)) {
      final id = 'release_alert_${m.id}';
      final isFresh = !_knownCatalogIds.contains(m.id);
      addIfVisible(
        AppNotificationItem(
          id: id,
          category: NotificationCategory.releases,
          title: m.isFullVideoReady
              ? '${m.title} (${m.releaseYear}) Now Streaming'
              : '${m.title} (${m.releaseYear}) Premiere',
          subtitle:
              '${m.languageLabel} • ${m.genres.take(2).join(' • ')}',
          timeLabel: isFresh ? 'New' : _formatReleaseLabel(m),
          groupLabel: m.isFullVideoReady ? 'TODAY' : 'EARLIER',
          ctaLabel: m.isFullVideoReady ? 'Watch' : 'Open',
          isRead: _readIds.contains(id),
          mediaTitle: m,
        ),
      );
    }

    return items;
  }

  int unreadCount({
    required List<MediaTitle> catalog,
    required PreferencesService prefs,
    required LocalMediaService localMedia,
  }) {
    final all = buildNotifications(
      catalog: catalog,
      prefs: prefs,
      localMedia: localMedia,
    );
    return all.where((e) => !e.isRead).length;
  }

  Future<void> markAsRead(String id) async {
    if (_readIds.add(id)) {
      await _prefs?.setStringList(_kReadIdsKey, _readIds.toList());
      notifyListeners();
    }
  }

  Future<void> markAllAsRead(Iterable<String> ids) async {
    final before = _readIds.length;
    _readIds.addAll(ids);
    if (_readIds.length != before) {
      await _prefs?.setStringList(_kReadIdsKey, _readIds.toList());
      notifyListeners();
    }
  }

  Future<void> dismiss(String id) async {
    _dismissedIds.add(id);
    _readIds.add(id);
    await Future.wait([
      _prefs?.setStringList(_kDismissedIdsKey, _dismissedIds.toList()) ??
          Future.value(),
      _prefs?.setStringList(_kReadIdsKey, _readIds.toList()) ?? Future.value(),
    ]);
    notifyListeners();
  }

  String _formatReleaseLabel(MediaTitle m) {
    if (m.releaseCountdownLabel.isNotEmpty) return m.releaseCountdownLabel;
    final d = m.releaseDate;
    if (d != null) {
      return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    }
    return '${m.releaseYear}';
  }

  String _relativeTimeFromEpochSec(int sec) {
    if (sec <= 0) return 'Ready';
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final diff = (nowSec - sec).clamp(0, 99999999);
    if (diff < 3600) return '${(diff ~/ 60).clamp(1, 59)}m ago';
    if (diff < 86400) return '${diff ~/ 3600}h ago';
    return '${diff ~/ 86400}d ago';
  }

  String _groupFromEpochSec(int sec) {
    if (sec <= 0) return 'TODAY';
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return (nowSec - sec) < 86400 ? 'TODAY' : 'EARLIER';
  }

  @visibleForTesting
  void seedForTest({
    Set<String>? readIds,
    Set<String>? dismissedIds,
    bool hasOsPermission = true,
  }) {
    _initialized = true;
    _hasOsPermission = hasOsPermission;
    _readIds = readIds ?? {};
    _dismissedIds = dismissedIds ?? {};
    notifyListeners();
  }
}
