import 'package:flutter/material.dart';

enum MediaCategory {
  all('All', 'all'),
  webSeries('Web Series', 'web_series'),
  south('South Movies', 'south'),
  hollywood('Hollywood', 'hollywood'),
  bollywood('Bollywood', 'bollywood'),
  gujarati('Gujarati', 'gujarati');

  const MediaCategory(this.label, this.slug);
  final String label;
  final String slug;
}

enum ReleaseStatusFilter {
  all('All'),
  released('Released'),
  comingSoon('Coming Soon');

  const ReleaseStatusFilter(this.label);
  final String label;
}

enum VideoSourceType { directMp4, directHls, officialStream }

/// Represents a playable audio track (e.g. Hindi Dubbed, English, or Gujarati).
class AudioTrackSource {
  const AudioTrackSource({
    required this.languageCode,
    required this.label,
    required this.streamUrl,
    this.youtubeVideoId,
    this.isDubbed = false,
  });

  final String languageCode;
  final String label;
  final String streamUrl;
  final String? youtubeVideoId;
  final bool isDubbed;

  bool get isYoutube => youtubeVideoId != null && youtubeVideoId!.isNotEmpty;
}

class CastMember {
  const CastMember({
    required this.name,
    required this.character,
    required this.profileUrl,
  });

  final String name;
  final String character;
  final String profileUrl;
}

class VideoChapter {
  const VideoChapter({
    required this.title,
    required this.startSeconds,
    required this.sceneColor,
  });

  final String title;
  final int startSeconds;
  final Color sceneColor;
}

class EpisodeItem {
  const EpisodeItem({
    required this.id,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.title,
    required this.overview,
    required this.stillUrl,
    required this.runtimeMinutes,
    required this.streamUrl,
    this.introStartSec = 10,
    this.introEndSec = 45,
    this.fileSizeMb = 320,
    this.isDownloadable = true,
  });

  final String id;
  final int seasonNumber;
  final int episodeNumber;
  final String title;
  final String overview;
  final String stillUrl;
  final int runtimeMinutes;
  final String streamUrl;
  final int introStartSec;
  final int introEndSec;
  final int fileSizeMb;
  final bool isDownloadable;
}

class SeasonInfo {
  const SeasonInfo({
    required this.seasonNumber,
    required this.name,
    this.overview = '',
    this.posterUrl = '',
    this.airDate,
    this.episodeCount = 0,
    this.trailerYoutubeKey,
    this.episodes = const [],
  });

  final int seasonNumber;
  final String name;
  final String overview;
  final String posterUrl;
  final DateTime? airDate;
  final int episodeCount;
  final String? trailerYoutubeKey;
  final List<EpisodeItem> episodes;

  bool get isUpcoming {
    if (airDate == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final air = DateTime(airDate!.year, airDate!.month, airDate!.day);
    return air.isAfter(today);
  }

  String seasonTrailerSearchQuery(MediaTitle series) =>
      '${series.title} Season $seasonNumber ${series.trailerLanguageHint} official trailer';
}

class WatchProviderItem {
  const WatchProviderItem({
    required this.name,
    required this.logoUrl,
    required this.accessType,
  });

  final String name;
  final String logoUrl;
  final String accessType;
}

class WatchProvidersResult {
  const WatchProvidersResult({
    this.watchLink = '',
    this.regionCode = 'IN',
    this.providers = const [],
  });

  final String watchLink;
  final String regionCode;
  final List<WatchProviderItem> providers;

  bool get hasAny => providers.isNotEmpty || watchLink.isNotEmpty;
}

class MediaTitle {
  const MediaTitle({
    required this.id,
    required this.title,
    required this.tagline,
    required this.overview,
    required this.category,
    required this.languageLabel,
    required this.releaseYear,
    required this.rating,
    required this.runtimeMinutes,
    required this.posterUrl,
    required this.backdropUrl,
    required this.ambientColor,
    required this.genres,
    required this.streamUrl,
    this.sourceType = VideoSourceType.directMp4,
    this.hasFullMovieVideo = true,
    this.isSeries = false,
    this.isUpcoming = false,
    this.isJustReleased = false,
    this.isDownloadable = true,
    this.fileSizeMb = 450,
    this.releaseCountdownLabel = '',
    this.releaseDate,
    this.tmdbId,
    this.requestCount = 0,
    this.trailerYoutubeKey,
    this.youtubeFullVideoId,
    this.audioTracks = const [],
    this.cast = const [],
    this.seasons = const [],
    this.episodes = const [],
    this.chapters = const [],
  });

  final String id;
  final String title;
  final String tagline;
  final String overview;
  final MediaCategory category;
  final String languageLabel;
  final int releaseYear;
  final double rating;
  final int runtimeMinutes;
  final String posterUrl;
  final String backdropUrl;
  final Color ambientColor;
  final List<String> genres;
  final String streamUrl;
  final VideoSourceType sourceType;
  final bool hasFullMovieVideo;
  final bool isSeries;
  final bool isUpcoming;
  final bool isJustReleased;
  final bool isDownloadable;
  final int fileSizeMb;
  final String releaseCountdownLabel;
  final DateTime? releaseDate;
  final int? tmdbId;
  final int requestCount;
  final String? trailerYoutubeKey;
  final String? youtubeFullVideoId;
  final List<AudioTrackSource> audioTracks;
  final List<CastMember> cast;
  final List<SeasonInfo> seasons;
  final List<EpisodeItem> episodes;
  final List<VideoChapter> chapters;

  static const _months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];

  bool get isReleasedNow {
    if (releaseDate != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final rel = DateTime(
        releaseDate!.year,
        releaseDate!.month,
        releaseDate!.day,
      );
      return !rel.isAfter(today);
    }
    return !isUpcoming;
  }

  bool get isComingSoon => !isReleasedNow;

  bool get isFullVideoReady => isReleasedNow && hasFullMovieVideo;
  bool get isFullVideoPending => !isFullVideoReady;

  int get daysUntilRelease {
    if (releaseDate == null) return isUpcoming ? 30 : 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final rel = DateTime(
      releaseDate!.year,
      releaseDate!.month,
      releaseDate!.day,
    );
    return rel.difference(today).inDays;
  }

  String get formattedReleaseDate {
    if (releaseDate == null) return '$releaseYear';
    return '${releaseDate!.day} ${_months[releaseDate!.month - 1]} ${releaseDate!.year}';
  }

  String get smartReleaseBadge {
    if (isComingSoon) {
      if (releaseDate == null) return 'COMING SOON';
      final days = daysUntilRelease;
      if (days <= 0) return 'TODAY';
      if (days == 1) return 'TOMORROW';
      if (days <= 30) return 'IN $days DAYS';
      return formattedReleaseDate;
    }
    if (!hasFullMovieVideo) {
      return '4K SOON';
    }
    return rating > 0 ? '${rating.toStringAsFixed(1)} ★' : '4K LIVE';
  }

  String get releaseMonthBucket {
    if (releaseDate == null) return 'UPCOMING';
    final days = daysUntilRelease;
    if (days <= 7) return 'This Week';
    return '${_months[releaseDate!.month - 1]} ${releaseDate!.year}';
  }

  bool get hasDirectFullVideo => streamUrl.isNotEmpty;
  bool get hasOfficialYoutubeFull =>
      youtubeFullVideoId != null && youtubeFullVideoId!.isNotEmpty;

  String get trailerLanguageHint => switch (category) {
        MediaCategory.gujarati => 'Gujarati',
        MediaCategory.bollywood => 'Hindi',
        MediaCategory.south => 'Hindi dubbed',
        MediaCategory.hollywood => 'Hindi dubbed',
        MediaCategory.webSeries => 'Hindi',
        MediaCategory.all => 'Hindi',
      };

  String get officialTrailerSearchQuery =>
      '$title $releaseYear $trailerLanguageHint official trailer';

  static const Set<String> allowedAudioCodes = {'gu', 'hi', 'en'};

  /// Returns audio options enforced by language rules (NO Tamil/Kannada/Urdu):
  /// - Gujarati movies strictly stay in Gujarati
  /// - South & Hollywood movies expose Hindi Dubbed (plus English for Hollywood)
  /// - Bollywood movies strictly offer Hindi
  List<AudioTrackSource> get effectiveAudioTracks {
    final allowed = audioTracks
        .where((t) => allowedAudioCodes.contains(t.languageCode.toLowerCase()))
        .toList();
    if (category == MediaCategory.gujarati) {
      final guOnly = allowed.where((t) => t.languageCode == 'gu').toList();
      if (guOnly.isNotEmpty) return guOnly;
    } else if (category == MediaCategory.bollywood) {
      final hiOnly = allowed.where((t) => t.languageCode == 'hi').toList();
      if (hiOnly.isNotEmpty) return hiOnly;
    } else if (category == MediaCategory.south) {
      final hiOnly = allowed.where((t) => t.languageCode == 'hi').toList();
      if (hiOnly.isNotEmpty) return hiOnly;
    } else if (allowed.isNotEmpty) {
      return allowed;
    }

    if (category == MediaCategory.gujarati) {
      return [
        AudioTrackSource(
          languageCode: 'gu',
          label: 'Gujarati',
          streamUrl: streamUrl,
          youtubeVideoId: youtubeFullVideoId,
        ),
      ];
    }
    if (category == MediaCategory.south) {
      return [
        AudioTrackSource(
          languageCode: 'hi',
          label: 'Hindi Dubbed',
          streamUrl: streamUrl,
          youtubeVideoId: youtubeFullVideoId,
          isDubbed: true,
        ),
      ];
    }
    if (category == MediaCategory.hollywood) {
      return [
        AudioTrackSource(
          languageCode: 'hi',
          label: 'Hindi Dubbed',
          streamUrl: streamUrl,
          youtubeVideoId: youtubeFullVideoId,
          isDubbed: true,
        ),
        AudioTrackSource(
          languageCode: 'en',
          label: 'English',
          streamUrl: streamUrl,
          youtubeVideoId: youtubeFullVideoId,
        ),
      ];
    }
    if (category == MediaCategory.bollywood) {
      return [
        AudioTrackSource(
          languageCode: 'hi',
          label: 'Hindi',
          streamUrl: streamUrl,
          youtubeVideoId: youtubeFullVideoId,
        ),
      ];
    }
    return [
      AudioTrackSource(
        languageCode: 'hi',
        label: 'Hindi',
        streamUrl: streamUrl,
        youtubeVideoId: youtubeFullVideoId,
      ),
      AudioTrackSource(
        languageCode: 'en',
        label: 'English',
        streamUrl: streamUrl,
        youtubeVideoId: youtubeFullVideoId,
      ),
    ];
  }

  String get durationLabel {
    if (isSeries) {
      final count = episodes.isEmpty ? 6 : episodes.length;
      return '$count Episodes';
    }
    final h = runtimeMinutes ~/ 60;
    final m = runtimeMinutes % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }
}

class StarProfile {
  const StarProfile({
    required this.id,
    required this.name,
    required this.roleLabel,
    required this.category,
    required this.accentColor,
    this.tmdbPersonId = 0,
    this.profileUrl = '',
  });

  final String id;
  final String name;
  final String roleLabel;
  final MediaCategory category;
  final Color accentColor;
  final int tmdbPersonId;
  final String profileUrl;

  StarProfile copyWith({int? tmdbPersonId, String? profileUrl}) {
    return StarProfile(
      id: id,
      name: name,
      roleLabel: roleLabel,
      category: category,
      accentColor: accentColor,
      tmdbPersonId: tmdbPersonId ?? this.tmdbPersonId,
      profileUrl: profileUrl ?? this.profileUrl,
    );
  }
}

class VaultDownloadItem {
  const VaultDownloadItem({
    required this.id,
    required this.titleId,
    required this.title,
    required this.subtitle,
    required this.posterUrl,
    required this.localFileName,
    required this.quality,
    required this.totalBytes,
    required this.downloadedBytes,
    required this.isCompleted,
    required this.isPaused,
    required this.ambientColor,
    this.watchedCompleted = false,
  });

  final String id;
  final String titleId;
  final String title;
  final String subtitle;
  final String posterUrl;
  final String localFileName;
  final String quality;
  final int totalBytes;
  final int downloadedBytes;
  final bool isCompleted;
  final bool isPaused;
  final Color ambientColor;
  final bool watchedCompleted;

  double get progress =>
      totalBytes <= 0 ? 0.0 : (downloadedBytes / totalBytes).clamp(0.0, 1.0);

  String get sizeLabel {
    final mb = totalBytes / (1024 * 1024);
    if (mb >= 1024) {
      return '${(mb / 1024).toStringAsFixed(1)} GB';
    }
    return '${mb.toStringAsFixed(0)} MB';
  }

  VaultDownloadItem copyWith({
    int? totalBytes,
    int? downloadedBytes,
    bool? isCompleted,
    bool? isPaused,
    bool? watchedCompleted,
  }) {
    return VaultDownloadItem(
      id: id,
      titleId: titleId,
      title: title,
      subtitle: subtitle,
      posterUrl: posterUrl,
      localFileName: localFileName,
      quality: quality,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      isCompleted: isCompleted ?? this.isCompleted,
      isPaused: isPaused ?? this.isPaused,
      ambientColor: ambientColor,
      watchedCompleted: watchedCompleted ?? this.watchedCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'titleId': titleId,
        'title': title,
        'subtitle': subtitle,
        'posterUrl': posterUrl,
        'localFileName': localFileName,
        'quality': quality,
        'totalBytes': totalBytes,
        'downloadedBytes': downloadedBytes,
        'isCompleted': isCompleted,
        'isPaused': isPaused,
        'ambientColor': ambientColor.toARGB32(),
        'watchedCompleted': watchedCompleted,
      };

  factory VaultDownloadItem.fromJson(Map<String, dynamic> json) {
    return VaultDownloadItem(
      id: json['id'] as String,
      titleId: json['titleId'] as String,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String,
      posterUrl: json['posterUrl'] as String,
      localFileName: json['localFileName'] as String,
      quality: json['quality'] as String? ?? '1080p',
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      isCompleted: json['isCompleted'] as bool? ?? false,
      isPaused: json['isPaused'] as bool? ?? false,
      ambientColor: Color((json['ambientColor'] as num?)?.toInt() ?? 0xFF8B5CF6),
      watchedCompleted: json['watchedCompleted'] as bool? ?? false,
    );
  }
}
