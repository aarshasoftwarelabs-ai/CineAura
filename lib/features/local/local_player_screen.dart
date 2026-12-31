import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/local_media_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../widgets/adaptive_banner_slot.dart';
import '../../widgets/quick_pull_refresh.dart';

/// MX Player–style clean Local Folders & Video Browser.
/// Root view displays clean vertical device folders (Download, Movies, Telegram).
/// Tapping any folder opens its video files cleanly inside the same view.
class LocalPlayerScreen extends StatefulWidget {
  const LocalPlayerScreen({
    super.key,
    required this.onPlayLocal,
    this.showBackButton = true,
  });

  final Future<void> Function(LocalVideoItem item) onPlayLocal;
  final bool showBackButton;

  @override
  State<LocalPlayerScreen> createState() => _LocalPlayerScreenState();
}

class _LocalPlayerScreenState extends State<LocalPlayerScreen>
    with WidgetsBindingObserver {
  String? _openFolder;
  bool _searching = false;
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final service = LocalMediaService.instance;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!service.hasPermission) {
        service.promptOnceOnFirstInstall();
      } else {
        service.rescanDeviceVideos();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final service = LocalMediaService.instance;
      if (service.hasPermission) {
        service.rescanDeviceVideos();
      }
    }
  }

  Future<void> _pickFile() async {
    HapticFeedback.selectionClick();
    final item = await LocalMediaService.instance.pickMovieFile();
    if (item != null && mounted) {
      await widget.onPlayLocal(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = LocalMediaService.instance;

    return PopScope(
      canPop: _openFolder == null && !_searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          if (_searching) {
            _searching = false;
            _query = '';
            _searchCtrl.clear();
          } else if (_openFolder != null) {
            _openFolder = null;
          }
        });
      },
      child: Scaffold(
        backgroundColor: CineAuraTheme.obsidian,
        body: AnimatedBuilder(
          animation: service,
          builder: (context, _) {
            final folders = service.folders;
            final activeFolder =
                (_openFolder != null &&
                    folders.any((f) => f.name == _openFolder))
                ? _openFolder
                : null;

            final trimmedQuery = _query.trim().toLowerCase();
            final visibleVideos = service.videos.where((v) {
              if (activeFolder != null && v.folder != activeFolder) {
                return false;
              }
              if (trimmedQuery.isNotEmpty) {
                return v.fileName.toLowerCase().contains(trimmedQuery) ||
                    v.folder.toLowerCase().contains(trimmedQuery);
              }
              return true;
            }).toList();

            final showVideoList =
                activeFolder != null || trimmedQuery.isNotEmpty;

            return QuickPullRefresh(
              topOffset: MediaQuery.paddingOf(context).top + 52,
              onRefresh: () async {
                if (service.hasPermission) {
                  await service.rescanDeviceVideos();
                } else {
                  await service.requestPermissionAndScan();
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: ClampingScrollPhysics(),
                ),
                padding: EdgeInsets.fromLTRB(
                  18,
                  MediaQuery.paddingOf(context).top + 14,
                  18,
                  widget.showBackButton ? 40 : 120,
                ),
              children: [
                // Clean MX-Style Top Header
                Row(
                  children: [
                    if (activeFolder != null || widget.showBackButton) ...[
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          if (activeFolder != null) {
                            setState(() => _openFolder = null);
                          } else {
                            Navigator.of(context).pop();
                          }
                        },
                        child: const Padding(
                          padding: EdgeInsets.only(right: 12),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                    Expanded(
                      child: Text(
                        activeFolder ?? 'Folders',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Search videos',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _searching = !_searching;
                          if (!_searching) {
                            _query = '';
                            _searchCtrl.clear();
                          }
                        });
                      },
                      icon: Icon(
                        _searching ? Icons.close_rounded : Icons.search_rounded,
                        size: 23,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Rescan folders',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        if (service.hasPermission) {
                          service.rescanDeviceVideos();
                        } else {
                          service.requestPermissionAndScan();
                        }
                      },
                      icon: Icon(
                        service.isScanning
                            ? Icons.sync_rounded
                            : Icons.refresh_rounded,
                        size: 23,
                        color: service.isScanning
                            ? CineAuraTheme.brandMorpichTint
                            : Colors.white,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Pick File',
                      onPressed: _pickFile,
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 23,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),

                if (_searching) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141923),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Search downloaded movies...',
                        hintStyle: TextStyle(color: Color(0xFF6B7280)),
                        icon: Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                      onChanged: (val) => setState(() => _query = val),
                    ),
                  ),
                ],

                if (!service.hasPermission) ...[
                  const SizedBox(height: 14),
                  _buildPermissionCard(service),
                ],

                const AdaptiveBannerSlot(
                  margin: EdgeInsets.only(top: 12, bottom: 2),
                ),

                const SizedBox(height: 14),

                if (showVideoList) ...[
                  if (visibleVideos.isEmpty)
                    _buildEmptyState(service, inFolder: activeFolder != null)
                  else
                    ...visibleVideos.map(
                      (item) => _buildVideoRow(item, service),
                    ),
                ] else if (folders.isEmpty) ...[
                  _buildEmptyState(service, inFolder: false),
                ] else ...[
                  ...folders.map(
                    (f) => _buildFolderRow(
                      name: f.name,
                      count: f.count,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _openFolder = f.name);
                      },
                    ),
                  ),
                ],
              ],
            ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildFolderRow({
    required String name,
    required int count,
    required VoidCallback onTap,
  }) {
    final unit = count == 1 ? 'video' : 'videos';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 54,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Icon(
                      Icons.folder_rounded,
                      size: 56,
                      color: Color(0xFF5C6672),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: CineAuraTheme.brandMorpich,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$count $unit',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF4B5563),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionCard(LocalMediaService service) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF121621),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: CineAuraTheme.brandMorpich.withValues(alpha: 0.65),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.folder_open_rounded,
            color: CineAuraTheme.brandMorpichTint,
            size: 22,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Allow video access once to auto-load downloaded folders',
              style: TextStyle(fontSize: 12.5, color: Color(0xFFD1D5DB)),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => service.requestPermissionAndScan(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: CineAuraTheme.brandMorpich,
                borderRadius: BorderRadius.circular(99),
              ),
              child: const Text(
                'Allow',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(LocalMediaService service, {required bool inFolder}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        children: [
          const Icon(
            Icons.folder_off_outlined,
            color: Color(0xFF6B7280),
            size: 42,
          ),
          const SizedBox(height: 10),
          Text(
            inFolder ? 'No matching videos in this folder' : 'No video folders found',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            service.hasPermission
                ? 'Download any movie or tap + above to open a video file.'
                : 'Tap Allow above to scan Download & Movies automatically.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF9CA3AF),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoRow(LocalVideoItem item, LocalMediaService service) {
    final frac = service.resumeFractionFor(item);
    return InkWell(
      onTap: () => widget.onPlayLocal(item),
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 88,
              height: 56,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: const Color(0xFF171D28),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Stack(
                children: [
                  const Center(
                    child: Icon(
                      Icons.play_circle_filled_rounded,
                      size: 24,
                      color: Colors.white70,
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        item.formattedDuration,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.formatBadge} • ${item.formattedSize}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                  if (frac > 0.01) ...[
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: 2.5,
                        backgroundColor: Colors.white.withValues(alpha: 0.1),
                        valueColor: const AlwaysStoppedAnimation(
                          CineAuraTheme.brandMorpichTint,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
