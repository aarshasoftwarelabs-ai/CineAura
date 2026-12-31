import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/local_media_service.dart';
import '../../core/theme/cineaura_theme.dart';

/// Design 1 — MX-Style Local Player Folder & Video Browser.
/// Shows Resume Local Playback bar, Device Folders (Download, Movies, Telegram),
/// and plays any local .mkv/.mp4 inside CineAura's HD player.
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
  String _selectedFolder = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final service = LocalMediaService.instance;
    if (service.folders.isNotEmpty) {
      _selectedFolder = service.folders.first.name;
    }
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

  IconData _folderIcon(String name) {
    final l = name.toLowerCase();
    if (l.contains('download')) return Icons.download_done_rounded;
    if (l.contains('movie')) return Icons.movie_creation_rounded;
    if (l.contains('telegram')) return Icons.send_rounded;
    if (l == 'all') return Icons.video_library_rounded;
    return Icons.folder_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final service = LocalMediaService.instance;

    return Scaffold(
      backgroundColor: CineAuraTheme.obsidian,
      body: AnimatedBuilder(
        animation: service,
        builder: (context, _) {
          final folders = service.folders;
          final effectiveFolder = (_selectedFolder != 'All' &&
                  folders.every((f) => f.name != _selectedFolder))
              ? (folders.isNotEmpty ? folders.first.name : 'All')
              : _selectedFolder;
          final videos = service.videos.where((v) {
            if (effectiveFolder == 'All') return true;
            return v.folder == effectiveFolder;
          }).toList();
          final resume = service.resumeCandidate;

          return ListView(
            padding: EdgeInsets.fromLTRB(
              18,
              MediaQuery.paddingOf(context).top + 12,
              18,
              widget.showBackButton ? 40 : 120,
            ),
            children: [
              // Top Header
              Row(
                children: [
                  if (widget.showBackButton)
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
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
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: CineAuraTheme.brandMorpich.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: CineAuraTheme.brandMorpichTint.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                      child: const Icon(
                        Icons.folder_rounded,
                        size: 20,
                        color: CineAuraTheme.brandMorpichTint,
                      ),
                    ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Local Player',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Play phone downloads inside CineAura HD Player',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _pickFile,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: CineAuraTheme.brandMorpich,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                          SizedBox(width: 3),
                          Text(
                            'Pick File',
                            style: TextStyle(
                              fontSize: 12,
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

              if (resume != null) ...[
                const SizedBox(height: 16),
                _buildResumeBanner(resume, service),
              ],

              if (!service.hasPermission) ...[
                const SizedBox(height: 16),
                _buildPermissionCard(service),
              ],

              if (folders.isNotEmpty) ...[
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'DEVICE FOLDERS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: Color(0xFF9CA3AF),
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        service.requestPermissionAndScan();
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            service.isScanning
                                ? Icons.sync_rounded
                                : Icons.refresh_rounded,
                            size: 14,
                            color: CineAuraTheme.brandMorpichTint,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            service.isScanning ? 'Scanning...' : 'Rescan',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: CineAuraTheme.brandMorpichTint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 86,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: folders.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, idx) {
                      final isAll = idx == folders.length;
                      final folderName = isAll ? 'All' : folders[idx].name;
                      final count = isAll
                          ? service.videos.length
                          : folders[idx].count;
                      final active = effectiveFolder == folderName;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedFolder = folderName);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: 112,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: active
                                ? CineAuraTheme.brandMorpich.withValues(
                                    alpha: 0.25,
                                  )
                                : const Color(0xFF121621),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: active
                                  ? CineAuraTheme.brandMorpich
                                  : Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(
                                _folderIcon(folderName),
                                size: 19,
                                color: active
                                    ? CineAuraTheme.brandMorpichTint
                                    : Colors.white70,
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    folderName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  Text(
                                    '$count videos',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: active
                                          ? CineAuraTheme.brandMorpichTint
                                          : const Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    effectiveFolder == 'All'
                        ? 'All Local Videos (${videos.length})'
                        : '/$effectiveFolder (${videos.length})',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const Text(
                    'MKV • MP4 • HDR',
                    style: TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              if (videos.isEmpty)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121621),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.video_file_outlined,
                        color: CineAuraTheme.brandMorpichTint,
                        size: 36,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'No local video files loaded yet',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Tap "+ Pick File" above to open any downloaded movie, or allow video folder access to scan Downloads automatically.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                      const SizedBox(height: 12),
                      GestureDetector(
                        onTap: _pickFile,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: CineAuraTheme.brandMorpich,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'Browse Phone Files',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...videos.map((item) => _buildVideoRow(item, service)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildResumeBanner(LocalVideoItem resume, LocalMediaService service) {
    final frac = service.resumeFractionFor(resume);
    return GestureDetector(
      onTap: () => widget.onPlayLocal(resume),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF0C1D24),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: CineAuraTheme.brandMorpich),
        ),
        child: Row(
          children: [
            Container(
              width: 70,
              height: 48,
              decoration: BoxDecoration(
                color: CineAuraTheme.brandMorpich.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: CineAuraTheme.brandMorpich.withValues(alpha: 0.7),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                resume.resolutionLabel,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RESUME LOCAL PLAYBACK',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: CineAuraTheme.brandMorpichTint,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    resume.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: frac > 0 ? frac : 0.08,
                      minHeight: 4,
                      backgroundColor: Colors.white.withValues(alpha: 0.14),
                      valueColor: const AlwaysStoppedAnimation(
                        CineAuraTheme.brandMorpichTint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: CineAuraTheme.brandMorpich,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionCard(LocalMediaService service) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF121621),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: CineAuraTheme.brandMorpich.withValues(alpha: 0.65),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.folder_special_rounded,
            color: CineAuraTheme.brandMorpichTint,
            size: 24,
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Scan & Play Device Movies',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Allow once like MX Player / VLC to auto-list all downloaded movies across Download, Movies & Telegram.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => service.requestPermissionAndScan(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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

  Widget _buildVideoRow(LocalVideoItem item, LocalMediaService service) {
    final frac = service.resumeFractionFor(item);
    return GestureDetector(
      onTap: () => widget.onPlayLocal(item),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF121621),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            Container(
              width: 78,
              height: 54,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                color: CineAuraTheme.brandMorpich.withValues(alpha: 0.24),
                border: Border.all(
                  color: CineAuraTheme.brandMorpich.withValues(alpha: 0.45),
                ),
              ),
              alignment: Alignment.bottomLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  item.formattedDuration,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: CineAuraTheme.brandMorpich,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          item.formatBadge,
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.formattedSize,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (frac > 0.01) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: 3,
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
            const SizedBox(width: 8),
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: CineAuraTheme.brandMorpich,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
