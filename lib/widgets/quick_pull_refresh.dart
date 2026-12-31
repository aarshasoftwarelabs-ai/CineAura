import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/cineaura_theme.dart';

/// Fast, short-pull refresh wrapper requiring only ~44 px of downward drag
/// (instead of Material RefreshIndicator's ~200+ px / 25% viewport drag),
/// so users can refresh effortlessly with a short flick at the top edge.
class QuickPullRefresh extends StatefulWidget {
  const QuickPullRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.triggerDistance = 44.0,
    this.topOffset = 72.0,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double triggerDistance;
  final double topOffset;

  @override
  State<QuickPullRefresh> createState() => _QuickPullRefreshState();
}

class _QuickPullRefreshState extends State<QuickPullRefresh> {
  double _pull = 0.0;
  bool _refreshing = false;
  bool _armedThisDrag = false;

  Future<void> _triggerRefresh() async {
    if (_refreshing) return;
    _armedThisDrag = true;
    HapticFeedback.mediumImpact();
    setState(() {
      _refreshing = true;
      _pull = widget.triggerDistance;
    });
    Timer? safetyTimer;
    try {
      final refreshFuture = widget.onRefresh();
      final completer = Completer<void>();
      safetyTimer = Timer(const Duration(seconds: 12), () {
        if (!completer.isCompleted) completer.complete();
      });
      unawaited(
        refreshFuture.whenComplete(() {
          if (!completer.isCompleted) completer.complete();
        }),
      );
      await completer.future;
    } finally {
      safetyTimer?.cancel();
      if (mounted) {
        setState(() {
          _refreshing = false;
          _pull = 0.0;
        });
      }
    }
  }

  bool _onNotification(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if (notification is ScrollStartNotification) {
      if (notification.dragDetails != null) {
        _armedThisDrag = false;
      }
    } else if (notification is OverscrollNotification) {
      if (!_refreshing &&
          !_armedThisDrag &&
          notification.overscroll < 0 &&
          notification.dragDetails != null &&
          notification.metrics.pixels <= 1.0) {
        final nextPull = (_pull + (-notification.overscroll)).clamp(
          0.0,
          widget.triggerDistance * 1.4,
        );
        if (nextPull >= widget.triggerDistance) {
          unawaited(_triggerRefresh());
        } else if ((nextPull - _pull).abs() > 2.0) {
          setState(() => _pull = nextPull);
        }
      }
    } else if (notification is ScrollUpdateNotification) {
      if (!_refreshing &&
          !_armedThisDrag &&
          notification.dragDetails != null &&
          notification.metrics.pixels < 0) {
        final nextPull = (-notification.metrics.pixels).clamp(
          0.0,
          widget.triggerDistance * 1.4,
        );
        if (nextPull >= widget.triggerDistance) {
          unawaited(_triggerRefresh());
        } else if ((nextPull - _pull).abs() > 2.0) {
          setState(() => _pull = nextPull);
        }
      } else if (!_refreshing &&
          _pull > 0 &&
          notification.metrics.pixels > 4.0) {
        setState(() => _pull = 0.0);
      }
    } else if (notification is ScrollEndNotification) {
      _armedThisDrag = false;
      if (!_refreshing && _pull > 0) {
        setState(() => _pull = 0.0);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_pull / widget.triggerDistance).clamp(0.0, 1.0);
    final showPill = _refreshing || progress > 0.12;

    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onNotification,
          child: widget.child,
        ),
        if (showPill)
          Positioned(
            top: widget.topOffset + (progress * 14),
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: _refreshing ? 1.0 : progress.clamp(0.3, 1.0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E1D24),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: CineAuraTheme.brandMorpichTint.withValues(
                          alpha: 0.6,
                        ),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 15,
                          height: 15,
                          child: _refreshing
                              ? const CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Color(0xFF00B4D8),
                                )
                              : CircularProgressIndicator(
                                  value: progress,
                                  strokeWidth: 2.2,
                                  color: const Color(0xFF00B4D8),
                                ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _refreshing ? 'Refreshing...' : 'Release / Keep pulling',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
