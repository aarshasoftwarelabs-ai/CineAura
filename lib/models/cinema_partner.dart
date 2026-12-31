import 'package:flutter/material.dart';

/// Represents an official Instagram / YouTube Cinema Partner displayed on
/// CineAura's Home Walk-of-Fame Brushed-Brass showcase.
class CinemaPartner {
  const CinemaPartner({
    required this.id,
    required this.name,
    required this.platform,
    required this.followersLabel,
    required this.tagline,
    required this.profileUrl,
    this.initials = '',
    this.accentColor = const Color(0xFFF59E0B),
    this.isInviteSlot = false,
  });

  final String id;
  final String name;
  final String platform;
  final String followersLabel;
  final String tagline;
  final String profileUrl;
  final String initials;
  final Color accentColor;
  final bool isInviteSlot;

  String get displayInitials {
    if (initials.trim().isNotEmpty) return initials.trim().toUpperCase();
    final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9\s]'), ' ').trim();
    final parts = cleaned
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (parts.isNotEmpty && parts.first.length >= 2) {
      return parts.first.substring(0, 2).toUpperCase();
    }
    return 'CA';
  }

  factory CinemaPartner.fromSupabaseRow(Map<String, dynamic> row) {
    final name = (row['name'] as String? ?? 'Cinema Partner').trim();
    final platform = (row['platform'] as String? ?? 'Instagram').trim();
    final followers = (row['followers_label'] as String? ?? 'Partner').trim();
    final tagline = (row['tagline'] as String? ??
            'Official Gujarati & Indian Cinema Partner')
        .trim();
    final url = (row['profile_url'] as String? ?? '').trim();
    final isYt = platform.toLowerCase().contains('youtube');
    return CinemaPartner(
      id: '${row['id'] ?? name}',
      name: name,
      platform: platform,
      followersLabel: followers,
      tagline: tagline,
      profileUrl: url,
      accentColor: isYt ? const Color(0xFF8B5CF6) : const Color(0xFFF59E0B),
    );
  }

  static const List<CinemaPartner> defaultShowcase = [
    CinemaPartner(
      id: 'invite_ig',
      name: '@YourMoviePage',
      platform: 'Instagram',
      followersLabel: 'Free Spotlight',
      tagline: 'Feature your Dhollywood news or review page in CineAura!',
      profileUrl: '',
      initials: 'IG',
      accentColor: Color(0xFFF59E0B),
      isInviteSlot: true,
    ),
    CinemaPartner(
      id: 'invite_yt',
      name: 'Your Film Club',
      platform: 'YouTube',
      followersLabel: '30%–40% Ad Share',
      tagline: 'Release indie Gujarati short films & series on Walk of Fame.',
      profileUrl: '',
      initials: 'YT',
      accentColor: Color(0xFF8B5CF6),
      isInviteSlot: true,
    ),
    CinemaPartner(
      id: 'invite_star',
      name: 'Creator Star',
      platform: 'Cross-Promo',
      followersLabel: '0 Cost Growth',
      tagline: 'Tap to learn how to claim your Brushed-Brass Partner Star.',
      profileUrl: '',
      initials: '★',
      accentColor: Color(0xFFEC4899),
      isInviteSlot: true,
    ),
  ];
}
