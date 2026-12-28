import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/media_title.dart';
import 'vault_crypto_service.dart';

/// Downloads streamable videos directly into CineAura's encrypted app-private
/// vault (`cineaura_vault`), tracks progress/pause/cancel, and exposes storage stats.
class DownloadVaultService extends ChangeNotifier {
  DownloadVaultService._();
  static final DownloadVaultService instance = DownloadVaultService._();

  static const _kManifestKey = 'cineaura_vault_manifest';

  final Dio _dio = Dio();
  final Map<String, VaultDownloadItem> _items = {};
  final Map<String, CancelToken> _cancelTokens = {};
  SharedPreferences? _prefs;

  List<VaultDownloadItem> get items =>
      _items.values.toList()..sort((a, b) => a.isCompleted ? 1 : -1);

  int get totalUsedBytes =>
      _items.values.fold<int>(0, (sum, item) => sum + item.downloadedBytes);

  String get formattedUsedStorage {
    final mb = totalUsedBytes / (1024 * 1024);
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(2)} GB';
    return '${mb.toStringAsFixed(1)} MB';
  }

  VaultDownloadItem? getById(String id) => _items[id];

  bool isDownloaded(String id) => _items[id]?.isCompleted ?? false;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs?.getString(_kManifestKey);
    if (raw != null && raw.isNotEmpty) {
      final list = jsonDecode(raw) as List<dynamic>;
      for (final entry in list) {
        final item = VaultDownloadItem.fromJson(entry as Map<String, dynamic>);
        // Interrupted in-progress downloads resume as paused on cold start.
        _items[item.id] = item.isCompleted ? item : item.copyWith(isPaused: true);
      }
    }
    notifyListeners();
  }

  Future<void> _saveManifest() async {
    final encoded = jsonEncode(_items.values.map((e) => e.toJson()).toList());
    await _prefs?.setString(_kManifestKey, encoded);
  }

  Future<void> startDownload({
    required MediaTitle title,
    EpisodeItem? episode,
    String quality = '1080p',
  }) async {
    final itemId = episode != null ? '${title.id}_ep_${episode.id}' : title.id;
    final url = episode?.streamUrl ?? title.streamUrl;
    final subtitle = episode != null
        ? 'S${episode.seasonNumber} E${episode.episodeNumber} • ${episode.title}'
        : '${title.languageLabel} • ${title.durationLabel}';
    final estimatedBytes = (episode?.fileSizeMb ?? title.fileSizeMb) * 1024 * 1024;
    final safeFileName = 'vault_$itemId.cva';

    _items[itemId] = VaultDownloadItem(
      id: itemId,
      titleId: title.id,
      title: title.title,
      subtitle: subtitle,
      posterUrl: title.posterUrl,
      localFileName: safeFileName,
      quality: quality,
      totalBytes: estimatedBytes,
      downloadedBytes: 0,
      isCompleted: false,
      isPaused: false,
      ambientColor: title.ambientColor,
    );
    notifyListeners();
    await _saveManifest();

    await _runEncryptedDownload(itemId: itemId, url: url, resumeFrom: 0);
  }

  Future<void> resumeDownload(MediaTitle title, {EpisodeItem? episode}) async {
    final itemId = episode != null ? '${title.id}_ep_${episode.id}' : title.id;
    final existing = _items[itemId];
    if (existing == null || existing.isCompleted) return;
    _items[itemId] = existing.copyWith(isPaused: false);
    notifyListeners();
    await _runEncryptedDownload(
      itemId: itemId,
      url: episode?.streamUrl ?? title.streamUrl,
      resumeFrom: existing.downloadedBytes,
    );
  }

  Future<void> pauseDownload(String itemId) async {
    _cancelTokens[itemId]?.cancel('paused');
    final existing = _items[itemId];
    if (existing != null && !existing.isCompleted) {
      _items[itemId] = existing.copyWith(isPaused: true);
      notifyListeners();
      await _saveManifest();
    }
  }

  Future<void> deleteItem(String itemId) async {
    _cancelTokens[itemId]?.cancel('deleted');
    final existing = _items.remove(itemId);
    if (existing != null) {
      final dir = await VaultCryptoService.instance.getVaultDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}${existing.localFileName}');
      if (await file.exists()) {
        await file.delete();
      }
      await VaultCryptoService.instance.deleteKeyPair(itemId);
    }
    await _saveManifest();
    notifyListeners();
  }

  Future<Uri?> getOfflinePlaybackUri(String itemId) async {
    final item = _items[itemId];
    if (item == null || !item.isCompleted) return null;
    final dir = await VaultCryptoService.instance.getVaultDirectory();
    final filePath = '${dir.path}${Platform.pathSeparator}${item.localFileName}';
    if (!await File(filePath).exists()) return null;
    return VaultCryptoService.instance.getPlaybackUri(
      itemId: itemId,
      encryptedFilePath: filePath,
    );
  }

  Future<void> _runEncryptedDownload({
    required String itemId,
    required String url,
    required int resumeFrom,
  }) async {
    final cancelToken = CancelToken();
    _cancelTokens[itemId] = cancelToken;

    try {
      final dir = await VaultCryptoService.instance.getVaultDirectory();
      final filePath =
          '${dir.path}${Platform.pathSeparator}${_items[itemId]!.localFileName}';
      final kp = await VaultCryptoService.instance.createOrLoadKeyPair(itemId);
      final file = File(filePath);
      final raf = await file.open(
        mode: resumeFrom > 0 ? FileMode.writeOnlyAppend : FileMode.write,
      );

      try {
        final response = await _dio.get<ResponseBody>(
          url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            headers: resumeFrom > 0 ? {'Range': 'bytes=$resumeFrom-'} : null,
          ),
        );

        final headerLen = int.tryParse(
          response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
        );
        final totalBytes =
            headerLen != null ? resumeFrom + headerLen : _items[itemId]!.totalBytes;

        var offset = resumeFrom;
        var lastNotify = DateTime.now();

        await for (final chunk in response.data!.stream) {
          final encrypted = VaultCryptoService.instance.transformCtrBytes(
            chunk: Uint8List.fromList(chunk),
            fileOffset: offset,
            keyBytes: kp.key,
            baseIv: kp.iv,
          );
          await raf.writeFrom(encrypted);
          offset += chunk.length;

          final now = DateTime.now();
          if (now.difference(lastNotify).inMilliseconds > 140) {
            lastNotify = now;
            final cur = _items[itemId];
            if (cur != null) {
              _items[itemId] = cur.copyWith(
                totalBytes: totalBytes,
                downloadedBytes: offset,
              );
              notifyListeners();
            }
          }
        }

        final finished = _items[itemId];
        if (finished != null) {
          _items[itemId] = finished.copyWith(
            totalBytes: offset,
            downloadedBytes: offset,
            isCompleted: true,
            isPaused: false,
          );
          await _saveManifest();
          notifyListeners();
        }
      } finally {
        await raf.close();
      }
    } on DioException catch (e) {
      if (!CancelToken.isCancel(e)) {
        final cur = _items[itemId];
        if (cur != null) {
          _items[itemId] = cur.copyWith(isPaused: true);
          await _saveManifest();
          notifyListeners();
        }
      }
    } finally {
      _cancelTokens.remove(itemId);
    }
  }
}
