import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../core/config/app_config.dart';
import '../core/services/admob_service.dart';

/// Clean dark-styled Google AdMob Adaptive Banner card that collapses to zero
/// height while loading, offline, or inside widget tests / unsupported targets.
class AdaptiveBannerSlot extends StatefulWidget {
  const AdaptiveBannerSlot({
    super.key,
    this.margin = const EdgeInsets.symmetric(vertical: 12),
  });

  final EdgeInsetsGeometry margin;

  @override
  State<AdaptiveBannerSlot> createState() => _AdaptiveBannerSlotState();
}

class _AdaptiveBannerSlotState extends State<AdaptiveBannerSlot> {
  BannerAd? _bannerAd;
  AdSize? _adSize;
  bool _loaded = false;
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_requested && AdMobService.instance.isSupportedPlatform) {
      _requested = true;
      _loadBanner();
    }
  }

  Future<void> _loadBanner() async {
    try {
      final screenWidth = MediaQuery.sizeOf(context).width;
      final availableWidth = (screenWidth - 36).clamp(280.0, 640.0).truncate();
      final size = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(
        availableWidth,
      );
      if (!mounted || size == null) return;

      final ad = BannerAd(
        adUnitId: AppConfig.admobBannerUnitId,
        size: size,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (loadedAd) {
            if (!mounted) {
              loadedAd.dispose();
              return;
            }
            setState(() {
              _bannerAd = loadedAd as BannerAd;
              _adSize = size;
              _loaded = true;
            });
          },
          onAdFailedToLoad: (failedAd, _) {
            failedAd.dispose();
          },
        ),
      );
      await ad.load();
    } catch (_) {}
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _bannerAd == null || _adSize == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: widget.margin,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
        decoration: BoxDecoration(
          color: const Color(0xFF10151F),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text(
                'SPONSORED',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: Color(0xFF6B7280),
                ),
              ),
            ),
            SizedBox(
              width: _adSize!.width.toDouble(),
              height: _adSize!.height.toDouble(),
              child: AdWidget(ad: _bannerAd!),
            ),
          ],
        ),
      ),
    );
  }
}
