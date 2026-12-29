import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/download_vault_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../models/media_title.dart';
import '../../widgets/cinema_peek_overlay.dart';
import '../../widgets/poster_image.dart';

/// Instant Search & Discovery across Hollywood, Bollywood, Gujarati, and Web Series.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.catalog,
    required this.onOpenDetail,
    required this.onPlayTitle,
  });

  final List<MediaTitle> catalog;
  final ValueChanged<MediaTitle> onOpenDetail;
  final void Function(MediaTitle title) onPlayTitle;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _queryCtrl = TextEditingController();
  MediaCategory _category = MediaCategory.all;
  ReleaseStatusFilter _releaseFilter = ReleaseStatusFilter.all;
  bool _offlineOnly = false;

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<MediaTitle> get _results {
    final q = _queryCtrl.text.trim().toLowerCase();
    return widget.catalog.where((m) {
      if (_category != MediaCategory.all && m.category != _category) {
        return false;
      }
      if (_releaseFilter == ReleaseStatusFilter.released && !m.isReleasedNow) {
        return false;
      }
      if (_releaseFilter == ReleaseStatusFilter.comingSoon && !m.isComingSoon) {
        return false;
      }
      if (_offlineOnly && !DownloadVaultService.instance.isDownloaded(m.id)) {
        return false;
      }
      if (q.isEmpty) return true;
      return m.title.toLowerCase().contains(q) ||
          m.languageLabel.toLowerCase().contains(q) ||
          m.genres.any((g) => g.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final list = _results;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: CineAuraTheme.primaryViolet.withValues(alpha: 0.45),
                ),
              ),
              child: TextField(
                controller: _queryCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  icon: const Icon(Icons.search_rounded, color: Colors.white70),
                  hintText: 'Search Gujarati, Bollywood, Hollywood, Series...',
                  hintStyle: const TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontSize: 13.5,
                  ),
                  border: InputBorder.none,
                  suffixIcon: _queryCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                          ),
                          onPressed: () {
                            _queryCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 36,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              children: [
                ...MediaCategory.values.map((c) {
                  final active = c == _category;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.label),
                      selected: active,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _category = c);
                      },
                      selectedColor: CineAuraTheme.primaryViolet,
                      backgroundColor: Colors.white.withValues(alpha: 0.07),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: active ? Colors.white : Colors.white70,
                      ),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                  );
                }),
                ...ReleaseStatusFilter.values.map((r) {
                  final active = r == _releaseFilter;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(r.label),
                      selected: active,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _releaseFilter = r);
                      },
                      selectedColor: r == ReleaseStatusFilter.comingSoon
                          ? CineAuraTheme.accentAmber.withValues(alpha: 0.85)
                          : CineAuraTheme.primaryViolet,
                      backgroundColor: Colors.white.withValues(alpha: 0.07),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active && r == ReleaseStatusFilter.comingSoon
                            ? Colors.black
                            : (active ? Colors.white : Colors.white70),
                      ),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                  );
                }),
                FilterChip(
                  label: const Text('Offline Saved'),
                  selected: _offlineOnly,
                  onSelected: (v) => setState(() => _offlineOnly = v),
                  selectedColor: CineAuraTheme.successGreen.withValues(
                    alpha: 0.35,
                  ),
                  backgroundColor: Colors.white.withValues(alpha: 0.07),
                  labelStyle: const TextStyle(fontSize: 12, color: Colors.white),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
            child: Text(
              '${list.length} titles found (hold poster for Cinema Peek)',
              style: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 118),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 12,
                childAspectRatio: 0.72,
              ),
              itemCount: list.length,
              itemBuilder: (context, idx) {
                final title = list[idx];
                return GestureDetector(
                  onTap: () => widget.onOpenDetail(title),
                  onLongPress: () {
                    final prefs = PreferencesService.instance;
                    showCinemaPeekOverlay(
                      context: context,
                      title: title,
                      isInWatchlist: prefs.isInWatchlist(title.id),
                      onWatch: () => widget.onPlayTitle(title),
                      onToggleWatchlist: () => prefs.toggleWatchlist(title.id),
                    );
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PosterImage(
                          url: title.posterUrl,
                          memCacheWidth: 420,
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Color(0xEE090A0F),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: title.isFullVideoPending
                                  ? CineAuraTheme.accentAmber
                                      .withValues(alpha: 0.92)
                                  : Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              title.smartReleaseBadge,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: title.isFullVideoPending
                                    ? Colors.black
                                    : CineAuraTheme.goldHighlight,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 10,
                          right: 10,
                          bottom: 10,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                '${title.category.label} • ${title.languageLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFFB8BECB),
                                ),
                              ),
                            ],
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
      ),
    );
  }
}
