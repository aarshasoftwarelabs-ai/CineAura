import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import '../config/app_config.dart';

/// Policy-safe Google AdMob manager for Cimora.
/// - Defaults to Google official test IDs until live IDs are placed in assets/env.json.
/// - Enforces a strict 10-minute cooldown between pre-play interstitials.
/// - Safely degrades to no-op in widget tests, web, and desktop environments.
class AdMobService {
  AdMobService._();
  static final AdMobService instance = AdMobService._();

  static const Duration interstitialCooldown = Duration(minutes: 10);

  bool _initialized = false;
  bool _disabled = false;
  InterstitialAd? _interstitial;
  RewardedAd? _rewarded;
  bool _loadingInterstitial = false;
  bool _loadingRewarded = false;
  DateTime? _lastInterstitialShownAt;

  bool get isSupportedPlatform =>
      !_disabled && !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  bool get canShowInterstitial {
    if (!isSupportedPlatform || _interstitial == null) return false;
    final last = _lastInterstitialShownAt;
    if (last == null) return true;
    return DateTime.now().difference(last) >= interstitialCooldown;
  }

  Future<void> init() async {
    if (_initialized || !isSupportedPlatform) return;
    _initialized = true;
    try {
      await MobileAds.instance.initialize();
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          ageRestrictedTreatment: AgeRestrictedTreatment.unspecified,
        ),
      );
      _preloadInterstitial();
      _preloadRewarded();
    } catch (_) {}
  }

  void _preloadInterstitial() {
    if (!isSupportedPlatform || _loadingInterstitial || _interstitial != null) {
      return;
    }
    _loadingInterstitial = true;
    try {
      InterstitialAd.load(
        adUnitId: AppConfig.admobInterstitialUnitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingInterstitial = false;
            _interstitial = ad;
          },
          onAdFailedToLoad: (_) {
            _loadingInterstitial = false;
            _interstitial = null;
          },
        ),
      );
    } catch (_) {
      _loadingInterstitial = false;
    }
  }

  void _preloadRewarded() {
    if (!isSupportedPlatform || _loadingRewarded || _rewarded != null) {
      return;
    }
    _loadingRewarded = true;
    try {
      RewardedAd.load(
        adUnitId: AppConfig.admobRewardedUnitId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            _loadingRewarded = false;
            _rewarded = ad;
          },
          onAdFailedToLoad: (_) {
            _loadingRewarded = false;
            _rewarded = null;
          },
        ),
      );
    } catch (_) {
      _loadingRewarded = false;
    }
  }

  /// Displays a pre-roll interstitial right before launching video playback,
  /// strictly gated by [interstitialCooldown] (max once per 10 minutes).
  Future<void> showPrePlayInterstitialIfReady() async {
    if (!canShowInterstitial) {
      _preloadInterstitial();
      return;
    }
    final ad = _interstitial;
    if (ad == null) return;
    _interstitial = null;

    final completer = Completer<void>();
    final safety = Timer(const Duration(seconds: 25), () {
      if (!completer.isCompleted) completer.complete();
    });

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        _lastInterstitialShownAt = DateTime.now();
      },
      onAdDismissedFullScreenContent: (shownAd) {
        shownAd.dispose();
        _lastInterstitialShownAt = DateTime.now();
        _preloadInterstitial();
        if (!completer.isCompleted) completer.complete();
      },
      onAdFailedToShowFullScreenContent: (failedAd, _) {
        failedAd.dispose();
        _preloadInterstitial();
        if (!completer.isCompleted) completer.complete();
      },
    );

    try {
      await ad.show();
      await completer.future;
    } catch (_) {
      try {
        await ad.dispose();
      } catch (_) {}
      _preloadInterstitial();
    } finally {
      safety.cancel();
    }
  }

  /// Shows a Rewarded Video Ad (used for optional VIP/4K unlocks) and returns
  /// true when user earned the reward (or true fallback when ad unavailable).
  Future<bool> showRewardedAdIfReady({bool grantFallbackIfUnavailable = true}) async {
    if (!isSupportedPlatform) return grantFallbackIfUnavailable;
    final ad = _rewarded;
    if (ad == null) {
      _preloadRewarded();
      return grantFallbackIfUnavailable;
    }
    _rewarded = null;

    var earned = false;
    final completer = Completer<bool>();
    final safety = Timer(const Duration(seconds: 45), () {
      if (!completer.isCompleted) completer.complete(earned);
    });

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (shownAd) {
        shownAd.dispose();
        _preloadRewarded();
        if (!completer.isCompleted) completer.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (failedAd, _) {
        failedAd.dispose();
        _preloadRewarded();
        if (!completer.isCompleted) {
          completer.complete(grantFallbackIfUnavailable);
        }
      },
    );

    try {
      await ad.show(
        onUserEarnedReward: (_, _) {
          earned = true;
        },
      );
      return await completer.future;
    } catch (_) {
      try {
        await ad.dispose();
      } catch (_) {}
      _preloadRewarded();
      return grantFallbackIfUnavailable;
    } finally {
      safety.cancel();
    }
  }

  @visibleForTesting
  void disableForTest() {
    _disabled = true;
  }
}
