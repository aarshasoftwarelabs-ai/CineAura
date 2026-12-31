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
  static const _kLoggedInKey = 'cineaura_logged_in';
  static const _kFirstNameKey = 'cineaura_profile_first_name';
  static const _kLastNameKey = 'cineaura_profile_last_name';
  static const _kBirthdateKey = 'cineaura_profile_birthdate';
  static const _kEmailKey = 'cineaura_profile_email';
  static const _kGenderKey = 'cineaura_profile_gender';
  static const _kAvatarIndexKey = 'cineaura_profile_avatar_index';
  static const _kDefaultStartupTabKey = 'cineaura_default_startup_tab';
  static const _kAutoResumeKey = 'cineaura_auto_resume_playback';
  static const _kSwipeGesturesKey = 'cineaura_swipe_gestures';
  static const _kDefaultScreenFitKey = 'cineaura_default_screen_fit';

  SharedPreferences? _prefs;

  bool _hasCompletedOnboarding = false;
  bool _hasCompletedLogin = false;
  Set<String> _selectedVibes = {'Gujarati', 'Bollywood', 'Web Series'};
  Set<String> _watchlistIds = {};
  Set<String> _releaseAlertIds = {};
  Set<String> _unlockedTicketIds = {};
  Set<String> _requested4kIds = {};
  Map<String, double> _watchProgress = {};
  bool _autoDeleteWatched = false;
  String _firstName = '';
  String _lastName = '';
  String _birthdate = '';
  String _email = '';
  String _gender = 'Male';
  int _avatarIndex = 0;
  int _defaultStartupTab = 0;
  bool _autoResumePlayback = true;
  bool _swipeGesturesEnabled = true;
  String _defaultScreenFit = 'fit';

  bool get hasCompletedOnboarding => _hasCompletedOnboarding;
  bool get hasCompletedLogin => _hasCompletedLogin;
  Set<String> get selectedVibes => Set.unmodifiable(_selectedVibes);
  Set<String> get watchlistIds => Set.unmodifiable(_watchlistIds);
  Set<String> get releaseAlertIds => Set.unmodifiable(_releaseAlertIds);
  Set<String> get unlockedTicketIds => Set.unmodifiable(_unlockedTicketIds);
  Set<String> get requested4kIds => Set.unmodifiable(_requested4kIds);
  Map<String, double> get watchProgress => Map.unmodifiable(_watchProgress);
  bool get autoDeleteWatched => _autoDeleteWatched;
  String get firstName => _firstName;
  String get lastName => _lastName;
  String get fullName => '$_firstName $_lastName'.trim();
  String get birthdate => _birthdate;
  String get email => _email;
  String get gender => _gender;
  int get avatarIndex => _avatarIndex;
  int get defaultStartupTab => _defaultStartupTab;
  bool get autoResumePlayback => _autoResumePlayback;
  bool get swipeGesturesEnabled => _swipeGesturesEnabled;
  String get defaultScreenFit => _defaultScreenFit;

  /// Resolves the 3D Pixar-style cartoon avatar asset path for [gender] and [avatarIndex].
  static String resolveAvatarAsset({
    required String gender,
    required int avatarIndex,
  }) {
    final prefix = gender.toLowerCase() == 'female' ? 'female' : 'male';
    final idx = (avatarIndex.abs() % 3) + 1;
    return 'assets/avatars/${prefix}_$idx.jpg';
  }

  /// Computes a deterministic 0..2 look index from user profile details.
  static int computeAvatarSeed({
    required String firstName,
    required String lastName,
    required String birthdate,
    required String gender,
  }) {
    final seed = '${firstName.trim().toLowerCase()}|'
        '${lastName.trim().toLowerCase()}|'
        '${birthdate.trim()}|'
        '${gender.toLowerCase()}';
    var hash = 17;
    for (var i = 0; i < seed.length; i++) {
      hash = (hash * 31 + seed.codeUnitAt(i)) & 0x7fffffff;
    }
    return hash % 3;
  }

  String get avatarAssetPath =>
      resolveAvatarAsset(gender: _gender, avatarIndex: _avatarIndex);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _hasCompletedOnboarding = _prefs?.getBool(_kOnboardedKey) ?? false;
    _hasCompletedLogin = _prefs?.getBool(_kLoggedInKey) ?? false;
    _firstName = _prefs?.getString(_kFirstNameKey) ?? '';
    _lastName = _prefs?.getString(_kLastNameKey) ?? '';
    _birthdate = _prefs?.getString(_kBirthdateKey) ?? '';
    _email = _prefs?.getString(_kEmailKey) ?? '';
    _gender = _prefs?.getString(_kGenderKey) ?? 'Male';
    _avatarIndex = _prefs?.getInt(_kAvatarIndexKey) ?? 0;
    _defaultStartupTab = (_prefs?.getInt(_kDefaultStartupTabKey) ?? 0).clamp(0, 1);
    _autoResumePlayback = _prefs?.getBool(_kAutoResumeKey) ?? true;
    _swipeGesturesEnabled = _prefs?.getBool(_kSwipeGesturesKey) ?? true;
    _defaultScreenFit = _prefs?.getString(_kDefaultScreenFitKey) ?? 'fit';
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

  Future<void> updateVibes(Set<String> vibes) async {
    _selectedVibes = vibes.isEmpty ? {'Gujarati', 'Bollywood'} : Set.from(vibes);
    await _prefs?.setStringList(_kVibesKey, _selectedVibes.toList());
    notifyListeners();
  }

  Future<void> setDefaultStartupTab(int tabIndex) async {
    _defaultStartupTab = tabIndex.clamp(0, 1);
    await _prefs?.setInt(_kDefaultStartupTabKey, _defaultStartupTab);
    notifyListeners();
  }

  Future<void> setAutoResumePlayback(bool enabled) async {
    _autoResumePlayback = enabled;
    await _prefs?.setBool(_kAutoResumeKey, enabled);
    notifyListeners();
  }

  Future<void> setSwipeGesturesEnabled(bool enabled) async {
    _swipeGesturesEnabled = enabled;
    await _prefs?.setBool(_kSwipeGesturesKey, enabled);
    notifyListeners();
  }

  Future<void> setDefaultScreenFit(String mode) async {
    _defaultScreenFit = mode;
    await _prefs?.setString(_kDefaultScreenFitKey, mode);
    notifyListeners();
  }

  /// Saves passwordless Spotlight Studio login details and AI 3D Avatar selection.
  Future<void> saveUserProfile({
    required String firstName,
    required String lastName,
    required String birthdate,
    required String email,
    required String gender,
    required int avatarIndex,
  }) async {
    _firstName = firstName.trim();
    _lastName = lastName.trim();
    _birthdate = birthdate.trim();
    _email = email.trim();
    _gender = gender;
    _avatarIndex = avatarIndex % 3;
    _hasCompletedLogin = true;

    await Future.wait([
      _prefs?.setString(_kFirstNameKey, _firstName) ?? Future.value(),
      _prefs?.setString(_kLastNameKey, _lastName) ?? Future.value(),
      _prefs?.setString(_kBirthdateKey, _birthdate) ?? Future.value(),
      _prefs?.setString(_kEmailKey, _email) ?? Future.value(),
      _prefs?.setString(_kGenderKey, _gender) ?? Future.value(),
      _prefs?.setInt(_kAvatarIndexKey, _avatarIndex) ?? Future.value(),
      _prefs?.setBool(_kLoggedInKey, true) ?? Future.value(),
    ]);
    notifyListeners();
  }
}
