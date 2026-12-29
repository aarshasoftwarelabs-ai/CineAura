import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists lightweight user preferences, watchlist, release alerts, and watch progress.
class PreferencesService extends ChangeNotifier {
  PreferencesService._();
  static final PreferencesService instance = PreferencesService._();

  static const _kOnboardedKey = 'cineaura_onboarded';
  static const _kVibesKey = 'cineaura_vibes';
  static const _kWatchlistKey = 'cineaura_watchlist';
  static const _kAlertsKey = 'cineaura_release_alerts';
  static const _kProgressKey = 'cineaura_watch_progress';
  static const _kAutoDeleteKey = 'cineaura_auto_delete_watched';
  static const _kUnlockedTicketsKey = 'cineaura_unlocked_tickets';
  static const _kRequested4kKey = 'cineaura_requested_4k';

  SharedPreferences? _prefs;

  bool _hasCompletedOnboarding = false;
  Set<String> _selectedVibes = {'Gujarati', 'Bollywood', 'Web Series'};
  Set<String> _watchlistIds = {};
  Set<String> _releaseAlertIds = {};
  Set<String> _unlockedTicketIds = {};
  Set<String> _requested4kIds = {};
  Map<String, double> _watchProgress = {};
  bool _autoDeleteWatched = false;

  bool get hasCompletedOnboarding => _hasCompletedOnboarding;
  Set<String> get selectedVibes => Set.unmodifiable(_selectedVibes);
  Set<String> get watchlistIds => Set.unmodifiable(_watchlistIds);
  Set<String> get releaseAlertIds => Set.unmodifiable(_releaseAlertIds);
  Set<String> get unlockedTicketIds => Set.unmodifiable(_unlockedTicketIds);
  Set<String> get requested4kIds => Set.unmodifiable(_requested4kIds);
  Map<String, double> get watchProgress => Map.unmodifiable(_watchProgress);
  bool get autoDeleteWatched => _autoDeleteWatched;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _hasCompletedOnboarding = _prefs?.getBool(_kOnboardedKey) ?? false;
    final vibes = _prefs?.getStringList(_kVibesKey);
    if (vibes != null && vibes.isNotEmpty) {
      _selectedVibes = vibes.toSet();
    }
    _watchlistIds = (_prefs?.getStringList(_kWatchlistKey) ?? []).toSet();
    _releaseAlertIds = (_prefs?.getStringList(_kAlertsKey) ?? []).toSet();
    _unlockedTicketIds =
        (_prefs?.getStringList(_kUnlockedTicketsKey) ?? []).toSet();
    _requested4kIds =
        (_prefs?.getStringList(_kRequested4kKey) ?? []).toSet();
    _autoDeleteWatched = _prefs?.getBool(_kAutoDeleteKey) ?? false;

    final rawProgress = _prefs?.getString(_kProgressKey);
    if (rawProgress != null && rawProgress.isNotEmpty) {
      final decoded = jsonDecode(rawProgress) as Map<String, dynamic>;
      _watchProgress = decoded.map(
        (key, value) => MapEntry(key, (value as num).toDouble()),
      );
    }
    notifyListeners();
  }

  Future<void> completeOnboarding(Set<String> vibes) async {
    _hasCompletedOnboarding = true;
    _selectedVibes = vibes.isEmpty ? {'All'} : Set.from(vibes);
    await _prefs?.setBool(_kOnboardedKey, true);
    await _prefs?.setStringList(_kVibesKey, _selectedVibes.toList());
    notifyListeners();
  }

  bool isInWatchlist(String id) => _watchlistIds.contains(id);

  Future<void> toggleWatchlist(String id) async {
    if (_watchlistIds.contains(id)) {
      _watchlistIds.remove(id);
    } else {
      _watchlistIds.add(id);
    }
    await _prefs?.setStringList(_kWatchlistKey, _watchlistIds.toList());
    notifyListeners();
  }

  bool hasReleaseAlert(String id) => _releaseAlertIds.contains(id);

  Future<void> toggleReleaseAlert(String id) async {
    if (_releaseAlertIds.contains(id)) {
      _releaseAlertIds.remove(id);
    } else {
      _releaseAlertIds.add(id);
    }
    await _prefs?.setStringList(_kAlertsKey, _releaseAlertIds.toList());
    notifyListeners();
  }

  bool isTicketUnlocked(String id) => _unlockedTicketIds.contains(id);

  Future<void> unlockTicket(String id) async {
    _unlockedTicketIds.add(id);
    await _prefs?.setStringList(
      _kUnlockedTicketsKey,
      _unlockedTicketIds.toList(),
    );
    notifyListeners();
  }

  bool hasRequested4k(String id) => _requested4kIds.contains(id);

  Future<bool> toggle4kRequest(String id) async {
    final added = !_requested4kIds.contains(id);
    if (added) {
      _requested4kIds.add(id);
    } else {
      _requested4kIds.remove(id);
    }
    await _prefs?.setStringList(
      _kRequested4kKey,
      _requested4kIds.toList(),
    );
    notifyListeners();
    return added;
  }

  double progressFor(String id) => _watchProgress[id] ?? 0.0;

  Future<void> saveProgress(String id, double fraction) async {
    _watchProgress[id] = fraction.clamp(0.0, 1.0);
    await _prefs?.setString(_kProgressKey, jsonEncode(_watchProgress));
    notifyListeners();
  }

  Future<void> setAutoDeleteWatched(bool enabled) async {
    _autoDeleteWatched = enabled;
    await _prefs?.setBool(_kAutoDeleteKey, enabled);
    notifyListeners();
  }
}
