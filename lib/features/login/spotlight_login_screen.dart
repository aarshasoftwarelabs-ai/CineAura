import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/services/preferences_service.dart';
import '../../core/theme/cineaura_theme.dart';
import '../../widgets/ambient_glow_background.dart';

/// Design 1 — Spotlight Studio passwordless login screen.
/// Collects First Name, Last Name, Birthdate, Email ID, and Gender (Male/Female)
/// while automatically generating a 3D Pixar-style AI avatar synced to profile details.
class SpotlightLoginScreen extends StatefulWidget {
  const SpotlightLoginScreen({
    super.key,
    required this.onLoginSuccess,
  });

  final VoidCallback onLoginSuccess;

  @override
  State<SpotlightLoginScreen> createState() => _SpotlightLoginScreenState();
}

class _SpotlightLoginScreenState extends State<SpotlightLoginScreen>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _emailCtrl;
  late final AnimationController _haloCtrl;

  DateTime? _pickedBirthdate;
  String _birthdateLabel = '';
  String _gender = 'Male';
  int _manualOffset = 0;
  bool _submitting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final prefs = PreferencesService.instance;
    _firstNameCtrl = TextEditingController(text: prefs.firstName);
    _lastNameCtrl = TextEditingController(text: prefs.lastName);
    _emailCtrl = TextEditingController(text: prefs.email);
    _birthdateLabel = prefs.birthdate;
    _gender = prefs.gender == 'Female' ? 'Female' : 'Male';
    _manualOffset = prefs.hasCompletedLogin ? prefs.avatarIndex : 0;

    _haloCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _haloCtrl.dispose();
    super.dispose();
  }

  int get _effectiveAvatarIndex {
    final seed = PreferencesService.computeAvatarSeed(
      firstName: _firstNameCtrl.text,
      lastName: _lastNameCtrl.text,
      birthdate: _birthdateLabel,
      gender: _gender,
    );
    return (seed + _manualOffset) % 3;
  }

  String get _avatarAssetPath => PreferencesService.resolveAvatarAsset(
        gender: _gender,
        avatarIndex: _effectiveAvatarIndex,
      );

  String get _alternateGenderAssetPath => PreferencesService.resolveAvatarAsset(
        gender: _gender == 'Male' ? 'Female' : 'Male',
        avatarIndex: _effectiveAvatarIndex,
      );

  Future<void> _pickBirthdate() async {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final initial = _pickedBirthdate ?? DateTime(now.year - 22, 8, 15);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1940),
      lastDate: DateTime(now.year - 8, 12, 31),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: CineAuraTheme.accentAmber,
              onPrimary: Colors.black,
              surface: Color(0xFF151722),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null || !mounted) return;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    setState(() {
      _pickedBirthdate = picked;
      _birthdateLabel =
          '${picked.day.toString().padLeft(2, '0')} ${months[picked.month - 1]} ${picked.year}';
      _errorText = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();

    final first = _firstNameCtrl.text.trim();
    final last = _lastNameCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    if (first.isEmpty || last.isEmpty) {
      HapticFeedback.lightImpact();
      setState(() => _errorText = 'Please enter both First Name & Last Name.');
      return;
    }
    if (_birthdateLabel.isEmpty) {
      HapticFeedback.lightImpact();
      setState(() => _errorText = 'Please select your Birthdate.');
      return;
    }
    final emailValid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    if (!emailValid) {
      HapticFeedback.lightImpact();
      setState(() => _errorText = 'Please enter a valid Email ID.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    HapticFeedback.mediumImpact();
    await PreferencesService.instance.saveUserProfile(
      firstName: first,
      lastName: last,
      birthdate: _birthdateLabel,
      email: email,
      gender: _gender,
      avatarIndex: _effectiveAvatarIndex,
    );

    if (!mounted) return;
    widget.onLoginSuccess();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CineAuraTheme.obsidian,
      body: Stack(
        fit: StackFit.expand,
        children: [
          AmbientGlowBackground(
            ambientColor: _gender == 'Male'
                ? CineAuraTheme.primaryViolet
                : CineAuraTheme.accentAmber,
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand Studio Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: CineAuraTheme.primaryCtaGradient,
                            ),
                            child: const Icon(
                              Icons.camera_rounded,
                              color: Colors.black,
                              size: 17,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'CINEAURA STUDIO',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2.8,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Design 1 Spotlight 3D Pixar Avatar Showcase
                      Center(
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            // Subtle opposite-gender 3D preview orb behind right shoulder
                            Positioned(
                              right: -46,
                              top: 22,
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _gender =
                                        _gender == 'Male' ? 'Female' : 'Male';
                                  });
                                },
                                child: Opacity(
                                  opacity: 0.72,
                                  child: Container(
                                    width: 52,
                                    height: 52,
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: ClipOval(
                                      child: Image.asset(
                                        _alternateGenderAssetPath,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            AnimatedBuilder(
                              animation: _haloCtrl,
                              builder: (context, child) {
                                final glow = 0.35 + (_haloCtrl.value * 0.25);
                                return Container(
                                  width: 122,
                                  height: 122,
                                  padding: const EdgeInsets.all(3.5),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: const LinearGradient(
                                      begin: Alignment.topRight,
                                      end: Alignment.bottomLeft,
                                      colors: [
                                        CineAuraTheme.primaryViolet,
                                        CineAuraTheme.goldHighlight,
                                        CineAuraTheme.accentAmber,
                                      ],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: CineAuraTheme.primaryViolet
                                            .withValues(alpha: glow),
                                        blurRadius: 30,
                                        spreadRadius: 2,
                                      ),
                                      BoxShadow(
                                        color: CineAuraTheme.accentAmber
                                            .withValues(alpha: glow * 0.55),
                                        blurRadius: 22,
                                      ),
                                    ],
                                  ),
                                  child: child,
                                );
                              },
                              child: ClipOval(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 340),
                                  switchInCurve: Curves.easeOutBack,
                                  transitionBuilder: (child, anim) =>
                                      FadeTransition(
                                    opacity: anim,
                                    child: ScaleTransition(
                                      scale: Tween(begin: 0.86, end: 1.0)
                                          .animate(anim),
                                      child: child,
                                    ),
                                  ),
                                  child: Image.asset(
                                    _avatarAssetPath,
                                    key: ValueKey(_avatarAssetPath),
                                    fit: BoxFit.cover,
                                    width: 116,
                                    height: 116,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // AI 3D Avatar + Shuffle pill
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF161926),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: const Text(
                              '✨ AI 3D Avatar',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: CineAuraTheme.goldHighlight,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _manualOffset = (_manualOffset + 1) % 3);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 12.5,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Shuffle 3D Look',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      const Text(
                        'Your Spotlight Pass',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Instant studio entry — your 3D character builds automatically',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // First Name & Last Name
                      Row(
                        children: [
                          Expanded(
                            child: _glassInput(
                              controller: _firstNameCtrl,
                              label: 'First Name',
                              hint: 'Aarav',
                              icon: Icons.person_outline_rounded,
                              onChanged: (_) => setState(() => _errorText = null),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _glassInput(
                              controller: _lastNameCtrl,
                              label: 'Last Name',
                              hint: 'Patel',
                              icon: Icons.badge_outlined,
                              onChanged: (_) => setState(() => _errorText = null),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),

                      // Birthdate Picker Card
                      GestureDetector(
                        onTap: _pickBirthdate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF131622),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _birthdateLabel.isNotEmpty
                                  ? CineAuraTheme.primaryViolet.withValues(
                                      alpha: 0.45,
                                    )
                                  : Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cake_outlined,
                                size: 19,
                                color: CineAuraTheme.goldHighlight,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Birthdate',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF9CA3AF),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _birthdateLabel.isNotEmpty
                                          ? _birthdateLabel
                                          : 'Select your date of birth',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: _birthdateLabel.isNotEmpty
                                            ? Colors.white
                                            : const Color(0xFF6B7280),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.calendar_month_rounded,
                                size: 18,
                                color: Colors.white54,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 11),

                      // Email ID
                      _glassInput(
                        controller: _emailCtrl,
                        label: 'Email ID',
                        hint: 'aarav@gmail.com',
                        icon: Icons.alternate_email_rounded,
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (_) => setState(() => _errorText = null),
                      ),
                      const SizedBox(height: 12),

                      // Male | Female Pill Switcher
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF131622),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          children: ['Male', 'Female'].map((g) {
                            final active = _gender == g;
                            return Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  if (_gender == g) return;
                                  HapticFeedback.selectionClick();
                                  setState(() => _gender = g);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(99),
                                    gradient: active
                                        ? const LinearGradient(
                                            colors: [
                                              CineAuraTheme.accentAmber,
                                              CineAuraTheme.goldHighlight,
                                            ],
                                          )
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        g == 'Male'
                                            ? Icons.male_rounded
                                            : Icons.female_rounded,
                                        size: 17,
                                        color: active
                                            ? Colors.black
                                            : Colors.white60,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        g,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: active
                                              ? Colors.black
                                              : Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),

                      if (_errorText != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _errorText!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFFCA5A5),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),

                      // Enter CineAura CTA
                      GestureDetector(
                        onTap: _submit,
                        child: Container(
                          height: 54,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(99),
                            gradient: const LinearGradient(
                              colors: [
                                CineAuraTheme.primaryViolet,
                                CineAuraTheme.accentAmber,
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: CineAuraTheme.primaryViolet.withValues(
                                  alpha: 0.4,
                                ),
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Center(
                            child: _submitting
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: Colors.black,
                                    ),
                                  )
                                : const Text(
                                    'Enter CineAura →',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.black,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassInput({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType keyboardType = TextInputType.name,
    ValueChanged<String>? onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF131622),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF9CA3AF),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(icon, size: 17, color: Colors.white54),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: controller,
                  keyboardType: keyboardType,
                  onChanged: onChanged,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: const TextStyle(
                      color: Color(0xFF6B7280),
                      fontWeight: FontWeight.w500,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
