import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/cineaura_theme.dart';
import '../models/media_title.dart';
import 'poster_image.dart';

/// Combines three lightweight 60fps playing-card deal mechanics for Home rails:
/// 1. Staggered Deck-to-Rail Deal when entering viewport or switching category/filter.
/// 2. Horizontal Swipe Fan-In perspective tilt as cards enter from the right edge.
/// 3. Interactive "Deal" shuffle chip on the section header to re-shuffle & re-deal.
class CardDealPosterRail extends StatefulWidget {
  const CardDealPosterRail({
    super.key,
    required this.title,
    required this.items,
    required this.onTapTitle,
    required this.onLongPressTitle,
    this.badge,
    this.subtitle,
    this.showRank = false,
    this.dealTriggerKey = '',
  });

  final String title;
  final String? badge;
  final String? subtitle;
  final List<MediaTitle> items;
  final bool showRank;
  final String dealTriggerKey;
  final ValueChanged<MediaTitle> onTapTitle;
  final ValueChanged<MediaTitle> onLongPressTitle;

  @override
  State<CardDealPosterRail> createState() => _CardDealPosterRailState();
}

class _CardDealPosterRailState extends State<CardDealPosterRail>
    with SingleTickerProviderStateMixin {
  static const double _cardWidth = 126.0;
  static const double _cardGap = 12.0;
  static const double _horizontalPad = 18.0;
  static const double _stride = _cardWidth + _cardGap;
  static const int _maxStaggerCards = 6;

  final GlobalKey _sectionKey = GlobalKey();
  late final AnimationController _dealCtrl;
  final ScrollController _railCtrl = ScrollController();

  ScrollPosition? _outerScrollPos;
  late List<MediaTitle> _displayItems;
  bool _hasDealt = false;
  bool _isShuffled = false;
  int _shuffleSeed = 1;

  @override
  void initState() {
    super.initState();
    _displayItems = List<MediaTitle>.of(widget.items);
    _dealCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVisibilityAndDeal();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPos = Scrollable.maybeOf(context)?.position;
    if (_outerScrollPos != nextPos) {
      _outerScrollPos?.removeListener(_checkVisibilityAndDeal);
      _outerScrollPos = nextPos;
      _outerScrollPos?.addListener(_checkVisibilityAndDeal);
    }
  }

  @override
  void didUpdateWidget(covariant CardDealPosterRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final triggerChanged = oldWidget.dealTriggerKey != widget.dealTriggerKey;
    final itemsChanged = _didItemsChange(oldWidget.items, widget.items);
    if (triggerChanged || itemsChanged) {
      _displayItems = List<MediaTitle>.of(widget.items);
      _isShuffled = false;
    }
    if (triggerChanged) {
      _hasDealt = false;
      if (_railCtrl.hasClients && _railCtrl.offset > 0) {
        _railCtrl.jumpTo(0);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkVisibilityAndDeal();
      });
    }
  }

  @override
  void dispose() {
    _outerScrollPos?.removeListener(_checkVisibilityAndDeal);
    _dealCtrl.dispose();
    _railCtrl.dispose();
    super.dispose();
  }

  bool _didItemsChange(List<MediaTitle> a, List<MediaTitle> b) {
    if (identical(a, b)) return false;
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return true;
    }
    return false;
  }

  void _checkVisibilityAndDeal() {
    if (!mounted || _hasDealt) return;
    if (_outerScrollPos == null) {
      _startDeal();
      return;
    }
    final ro = _sectionKey.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.hasSize && ro.attached) {
      final dy = ro.localToGlobal(Offset.zero).dy;
      final viewportH = MediaQuery.sizeOf(context).height;
      if (dy <= viewportH + 40) {
        _startDeal();
      }
    }
  }

  void _startDeal() {
    if (_hasDealt) return;
    _hasDealt = true;
    _dealCtrl.forward(from: 0);
  }

  void _onTapDealShuffle() {
    if (_displayItems.length <= 1) {
      HapticFeedback.selectionClick();
      _hasDealt = true;
      _dealCtrl.forward(from: 0);
      return;
    }
    HapticFeedback.selectionClick();
    final rng = math.Random(
      DateTime.now().microsecondsSinceEpoch ^ (_shuffleSeed++ * 997),
    );
    final shuffled = List<MediaTitle>.of(widget.items)..shuffle(rng);
    // Guarantee the visible front card changes when shuffling a small rail.
    if (shuffled.first.id == _displayItems.first.id && shuffled.length > 1) {
      final moved = shuffled.removeAt(0);
      shuffled.add(moved);
    }
    setState(() {
      _displayItems = shuffled;
      _isShuffled = true;
      _hasDealt = true;
    });
    if (_railCtrl.hasClients && _railCtrl.offset > 0) {
      _railCtrl.jumpTo(0);
    }
    _dealCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (_displayItems.isEmpty) return const SizedBox.shrink();
    final viewportW = MediaQuery.sizeOf(context).width;

    return Column(
      key: _sectionKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(),
        const SizedBox(height: 12),
        SizedBox(
          height: 196,
          child: ListView.separated(
            controller: _railCtrl,
            padding: const EdgeInsets.symmetric(horizontal: _horizontalPad),
            scrollDirection: Axis.horizontal,
            itemCount: _displayItems.length,
            separatorBuilder: (_, _) => const SizedBox(width: _cardGap),
            itemBuilder: (context, index) {
              final title = _displayItems[index];
              final cardWidget = _PosterCardTile(
                title: title,
                index: index,
                showRank: widget.showRank,
                onTap: () => widget.onTapTitle(title),
                onLongPress: () => widget.onLongPressTitle(title),
              );

              return AnimatedBuilder(
                animation: Listenable.merge([_dealCtrl, _railCtrl]),
                child: cardWidget,
                builder: (context, child) {
                  // 1. Staggered Deck-to-Rail Deal (first 6 cards only for 60fps).
                  double dealProgress = 1.0;
                  if (_hasDealt &&
                      _dealCtrl.status != AnimationStatus.completed &&
                      index < _maxStaggerCards) {
                    final start = (index * 0.085).clamp(0.0, 0.44);
                    final end = (start + 0.54).clamp(0.56, 1.0);
                    final raw =
                        ((_dealCtrl.value - start) / (end - start)).clamp(0.0, 1.0);
                    dealProgress = Curves.easeOutBack.transform(raw);
                  } else if (!_hasDealt && index < _maxStaggerCards) {
                    // Subtle resting deck hint before rail enters viewport.
                    dealProgress = 0.0;
                  }
                  final dealRem = (1.0 - dealProgress);
                  final dealOpacity = _hasDealt
                      ? dealProgress.clamp(0.0, 1.0)
                      : 0.92;

                  // 2. Horizontal Swipe Fan-In perspective tilt near viewport edges.
                  final scrollOffset =
                      _railCtrl.hasClients ? _railCtrl.offset : 0.0;
                  final cardCenter =
                      _horizontalPad + index * _stride + (_cardWidth * 0.5) - scrollOffset;
                  final enterZone = (viewportW - 88.0).clamp(180.0, viewportW);
                  final enterRatio = cardCenter > enterZone
                      ? ((cardCenter - enterZone) / 135.0).clamp(0.0, 1.0)
                      : 0.0;
                  final exitRatio = cardCenter < 42.0
                      ? ((42.0 - cardCenter) / 110.0).clamp(0.0, 1.0)
                      : 0.0;

                  final tx = -index * 24.0 * dealRem;
                  final ty = (-14.0 * dealRem) + (enterRatio * 12.0);
                  final rz = (-0.11 + (index % 3) * 0.02) * dealRem +
                      (enterRatio * 0.13) -
                      (exitRatio * 0.08);
                  final ry = (0.22 * dealRem) - (enterRatio * 0.22);
                  final sc =
                      (1.0 - 0.16 * dealRem.clamp(0.0, 1.0) - enterRatio * 0.07 - exitRatio * 0.05)
                          .clamp(0.75, 1.04);

                  final matrix = Matrix4.identity()
                    ..setEntry(3, 2, 0.0011)
                    ..translateByDouble(tx, ty, 0.0, 1.0)
                    ..rotateY(ry)
                    ..rotateZ(rz)
                    ..scaleByDouble(sc, sc, 1.0, 1.0);

                  return Opacity(
                    opacity: dealOpacity.clamp(0.0, 1.0),
                    child: Transform(
                      alignment: Alignment.center,
                      transform: matrix,
                      child: child,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          Flexible(
            child: Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          if (widget.badge != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: CineAuraTheme.primaryViolet.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: CineAuraTheme.primaryViolet.withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                widget.badge!,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFD8B4FE),
                ),
              ),
            ),
          ],
          if (widget.subtitle != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                widget.subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
              ),
            ),
          ],
          const Spacer(),
          GestureDetector(
            onTap: _onTapDealShuffle,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: _isShuffled
                    ? CineAuraTheme.goldHighlight.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: _isShuffled
                      ? CineAuraTheme.goldHighlight.withValues(alpha: 0.55)
                      : Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _dealCtrl,
                    builder: (_, child) => Transform.rotate(
                      angle: _dealCtrl.isAnimating
                          ? _dealCtrl.value * math.pi * 0.5
                          : 0.0,
                      child: child,
                    ),
                    child: Icon(
                      Icons.style_rounded,
                      size: 13,
                      color: _isShuffled
                          ? CineAuraTheme.goldHighlight
                          : const Color(0xFFD8B4FE),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Deal',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: _isShuffled
                          ? CineAuraTheme.goldHighlight
                          : Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PosterCardTile extends StatelessWidget {
  const _PosterCardTile({
    required this.title,
    required this.index,
    required this.showRank,
    required this.onTap,
    required this.onLongPress,
  });

  final MediaTitle title;
  final int index;
  final bool showRank;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: 126,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PosterImage(
                      url: title.posterUrl,
                      memCacheWidth: 360,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Color(0xAA090A0F),
                          ],
                        ),
                      ),
                    ),
                    if (showRank)
                      Positioned(
                        left: 8,
                        bottom: 4,
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            color: Colors.white.withValues(alpha: 0.72),
                            height: 0.9,
                          ),
                        ),
                      ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: title.isFullVideoPending
                              ? CineAuraTheme.accentAmber.withValues(alpha: 0.92)
                              : Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          title.smartReleaseBadge,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: title.isFullVideoPending
                                ? Colors.black
                                : CineAuraTheme.goldHighlight,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
