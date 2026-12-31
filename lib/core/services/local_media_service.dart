import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/media_title.dart';

/// Represents a local downloaded video file on the user's device playable
/// via CineAura's MX-style hardware-accelerated video player.
class LocalVideoItem {
  const LocalVideoItem({
    required this.id,
    required this.fileName,
    required this.folder,
    this.contentUri = '',
    required this.playUri,
    required this.sizeBytes,
    required this.durationMs,
    required this.width,
    required this.height,
    this.dateModifiedSec = 0,
  });

  final String id;
  final String fileName;
  final String folder;
  final String contentUri;
  final String playUri;
  final int sizeBytes;
  final int durationMs;
  final int width;
  final int height;
  final int dateModifiedSec;

  String get displayTitle {
    final withoutExt = fileName.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return withoutExt.replaceAll(RegExp(r'[._]+'), ' ').trim();
  }

  String get extensionLabel {
    final match = RegExp(r'\.([A-Za-z0-9]+)$').firstMatch(fileName);
    return (match?.group(1) ?? 'VIDEO').toUpperCase();
  }

  String get resolutionLabel {
    final lower = fileName.toLowerCase();
    if (height >= 2160 || width >= 3840 || lower.contains('2160p') || lower.contains('4k')) {
      return '4K';
    }
    if (height >= 1080 || width >= 1920 || lower.contains('1080p')) {
      return '1080p';
    }
    if (height >= 720 || width >= 1280 || lower.contains('720p')) {
      return '720p';
    }
    return 'HD';
  }

  String get formatBadge => '$extensionLabel • $resolutionLabel';

  String get formattedSize {
    if (sizeBytes <= 0) return 'Local File';
    if (sizeBytes >= 1024 * 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    return '${(sizeBytes / (1024 * 1024)).round()} MB';
  }

  String get formattedDuration {
    if (durationMs <= 0) return 'LOCAL';
    final d = Duration(milliseconds: durationMs);
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
  }

  /// Wraps this local file as a [MediaTitle] so [CustomVideoPlayerScreen]
  /// plays it with gestures, audio tracks, speed, and fit controls.
  MediaTitle toMediaTitle() {
    return MediaTitle(
      id: id,
      title: displayTitle.isNotEmpty ? displayTitle : fileName,
      tagline: 'Local Device HD • $folder',
      overview: 'Playing locally from your device folder ($fileName).',
      category: MediaCategory.bollywood,
      languageLabel: formatBadge,
      releaseYear: 2026,
      rating: 0.0,
      runtimeMinutes: durationMs > 0 ? (durationMs / 60000).round().clamp(1, 999) : 120,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFF00697D),
      genres: [folder, formatBadge],
      streamUrl: playUri,
      hasFullMovieVideo: true,
      sourceType: VideoSourceType.directMp4,
      isDownloadable: false,
      audioTracks: [
        AudioTrackSource(
          languageCode: 'local',
          label: formatBadge,
          streamUrl: playUri,
        ),
      ],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'folder': folder,
        'contentUri': contentUri,
        'playUri': playUri,
        'sizeBytes': sizeBytes,
        'durationMs': durationMs,
        'width': width,
        'height': height,
        'dateModifiedSec': dateModifiedSec,
      };

  factory LocalVideoItem.fromMap(Map<dynamic, dynamic> map) {
    return LocalVideoItem(
      id: (map['id'] ?? '').toString(),
      fileName: (map['fileName'] ?? 'Video.mp4').toString(),
      folder: (map['folder'] ?? 'Download').toString(),
      contentUri: (map['contentUri'] ?? '').toString(),
      playUri: (map['playUri'] ?? '').toString(),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      dateModifiedSec: (map['dateModifiedSec'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Manages scanning device video folders (Download, Movies, Telegram) via Android
/// MediaStore, SAF file picking, and local playback resume timestamps.
class LocalMediaService extends ChangeNotifier {
  LocalMediaService._();
  static final LocalMediaService instance = LocalMediaService._();

  static const _channel = MethodChannel('cineaura/local_media');
  static const _kPickedKey = 'cineaura_local_picked_videos';
  static const _kResumeMsKey = 'cineaura_local_resume_ms';
  static const _kLastPlayedIdKey = 'cineaura_local_last_id';
  static const _kPromptedOnceKey = 'cineaura_local_permission_prompted_once';

  SharedPreferences? _prefs;
  List<LocalVideoItem> _scannedVideos = [];
  List<LocalVideoItem> _pickedVideos = [];
  Map<String, int> _resumePositionMs = {};
  String? _lastPlayedId;
  bool _hasPermission = false;
  bool _promptedOnce = false;
  bool _scanning = false;
  bool _initialized = false;

  bool get hasPermission => _hasPermission;
  bool get isScanning => _scanning;
  String? get lastPlayedId => _lastPlayedId;

  List<LocalVideoItem> get videos {
    final seen = <String>{};
    final combined = <LocalVideoItem>[];
    for (final v in [..._pickedVideos, ..._scannedVideos]) {
      final key = v.playUri.isNotEmpty ? v.playUri : v.id;
      if (seen.add(key)) {
        combined.add(v);
      }
    }
    return combined;
  }

  /// Grouped folder summaries sorted so 'Download' & 'Movies' appear first.
  List<({String name, int count})> get folders {
    final counts = <String, int>{};
    for (final v in videos) {
      counts[v.folder] = (counts[v.folder] ?? 0) + 1;
    }
    final entries = counts.entries
        .map((e) => (name: e.key, count: e.value))
        .toList();
    int rank(String n) {
      final l = n.toLowerCase();
      if (l.contains('download')) return 0;
      if (l.contains('movie')) return 1;
      if (l.contains('telegram')) return 2;
      if (l.contains('picked')) return 3;
      return 4;
    }

    entries.sort((a, b) {
      final ra = rank(a.name);
      final rb = rank(b.name);
      if (ra != rb) return ra.compareTo(rb);
      return b.count.compareTo(a.count);
    });
    return entries;
  }

  LocalVideoItem? get resumeCandidate {
    final all = videos;
    if (all.isEmpty) return null;
    if (_lastPlayedId != null) {
      for (final v in all) {
        if (v.id == _lastPlayedId) return v;
      }
    }
    return all.first;
  }

  Duration resumePositionFor(String id) =>
      Duration(milliseconds: _resumePositionMs[id] ?? 0);

  double resumeFractionFor(LocalVideoItem item) {
    final pos = _resumePositionMs[item.id] ?? 0;
    if (item.durationMs <= 0 || pos <= 0) return 0.0;
    return (pos / item.durationMs).clamp(0.0, 1.0);
  }

  String remainingLabelFor(LocalVideoItem item) {
    final posMs = _resumePositionMs[item.id] ?? 0;
    if (item.durationMs > 0 && posMs > 0) {
      final leftMs = (item.durationMs - posMs).clamp(0, item.durationMs);
      final d = Duration(milliseconds: leftMs);
      final h = d.inHours;
      final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
      final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
      return h > 0 ? '$h:${m}h left' : '$m:$s left';
    }
    return '${item.formattedSize} • ${item.resolutionLabel}';
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _prefs = await SharedPreferences.getInstance();
    _lastPlayedId = _prefs?.getString(_kLastPlayedIdKey);
    _promptedOnce = _prefs?.getBool(_kPromptedOnceKey) ?? false;

    final rawPicked = _prefs?.getString(_kPickedKey);
    if (rawPicked != null && rawPicked.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPicked) as List<dynamic>;
        _pickedVideos = decoded
            .map((e) => LocalVideoItem.fromMap(e as Map<dynamic, dynamic>))
            .where((v) => v.playUri.isNotEmpty || v.contentUri.isNotEmpty)
            .toList();
      } catch (_) {}
    }

    for (var i = 0; i < _pickedVideos.length; i++) {
      final item = _pickedVideos[i];
      if (item.contentUri.isNotEmpty) {
        try {
          final liveUrl = await _channel.invokeMethod<String>(
            'resolvePlayableUri',
            {'id': item.id, 'contentUri': item.contentUri},
          );
          if (liveUrl != null && liveUrl.isNotEmpty) {
            _pickedVideos[i] = LocalVideoItem(
              id: item.id,
              fileName: item.fileName,
              folder: item.folder,
              contentUri: item.contentUri,
              playUri: liveUrl,
              sizeBytes: item.sizeBytes,
              durationMs: item.durationMs,
              width: item.width,
              height: item.height,
              dateModifiedSec: item.dateModifiedSec,
            );
          }
        } catch (_) {}
      }
    }

    final rawResume = _prefs?.getString(_kResumeMsKey);
    if (rawResume != null && rawResume.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawResume) as Map<String, dynamic>;
        _resumePositionMs = decoded.map(
          (k, v) => MapEntry(k, (v as num).toInt()),
        );
      } catch (_) {}
    }

    try {
      _hasPermission =
          await _channel.invokeMethod<bool>('hasPermission') ?? false;
      if (_hasPermission) {
        await rescanDeviceVideos();
      } else {
        notifyListeners();
      }
    } catch (_) {
      notifyListeners();
    }
  }

  /// Prompts the user ONCE on first fresh install (MX Player / VLC flow)
  /// so they tap Allow once and every future download auto-appears.
  Future<void> promptOnceOnFirstInstall() async {
    await init();
    if (_hasPermission || _promptedOnce) return;
    _promptedOnce = true;
    await _prefs?.setBool(_kPromptedOnceKey, true);
    await requestPermissionAndScan();
  }

  Future<bool> requestPermissionAndScan() async {
    _promptedOnce = true;
    await _prefs?.setBool(_kPromptedOnceKey, true);
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestPermission') ?? false;
      _hasPermission = granted;
      if (granted) {
        await rescanDeviceVideos();
      } else {
        notifyListeners();
      }
      return granted;
    } catch (_) {
      return false;
    }
  }

  Future<void> rescanDeviceVideos() async {
    if (_scanning) return;
    _scanning = true;
    notifyListeners();
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('scanVideos');
      if (raw != null) {
        _scannedVideos = raw
            .whereType<Map<dynamic, dynamic>>()
            .map(LocalVideoItem.fromMap)
            .where((v) => v.playUri.isNotEmpty)
            .toList();
      }
    } catch (_) {
    } finally {
      _scanning = false;
      notifyListeners();
    }
  }

  Future<LocalVideoItem?> pickMovieFile() async {
    try {
      final raw =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('pickVideoFile');
      if (raw == null) return null;
      final item = LocalVideoItem.fromMap(raw);
      if (item.playUri.isEmpty) return null;
      _pickedVideos.removeWhere((e) => e.playUri == item.playUri);
      _pickedVideos.insert(0, item);
      await _prefs?.setString(
        _kPickedKey,
        jsonEncode(_pickedVideos.map((e) => e.toJson()).toList()),
      );
      notifyListeners();
      return item;
    } catch (_) {
      return null;
    }
  }

  Future<void> savePlaybackPosition(
    String itemId,
    Duration position,
  ) async {
    _lastPlayedId = itemId;
    _resumePositionMs[itemId] = position.inMilliseconds;
    await Future.wait([
      _prefs?.setString(_kLastPlayedIdKey, itemId) ?? Future.value(),
      _prefs?.setString(_kResumeMsKey, jsonEncode(_resumePositionMs)) ??
          Future.value(),
    ]);
    notifyListeners();
  }

  /// Helper strictly for deterministic unit tests.
  @visibleForTesting
  void seedForTest({
    List<LocalVideoItem>? videos,
    Map<String, int>? resumeMs,
    String? lastPlayedId,
    bool hasPermission = true,
  }) {
    _initialized = true;
    _hasPermission = hasPermission;
    _promptedOnce = true;
    _scannedVideos = videos ?? [];
    _pickedVideos = [];
    _resumePositionMs = resumeMs ?? {};
    _lastPlayedId = lastPlayedId;
    notifyListeners();
  }
}
