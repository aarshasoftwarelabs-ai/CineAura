import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_app/app.dart';
import 'package:movie_app/core/config/app_config.dart';
import 'package:movie_app/core/services/admob_service.dart';
import 'package:movie_app/core/services/catalog_service.dart';
import 'package:movie_app/core/services/device_controls_service.dart';
import 'package:movie_app/core/services/gcore_streaming_service.dart';
import 'package:movie_app/core/services/local_media_service.dart';
import 'package:movie_app/core/services/notification_service.dart';
import 'package:movie_app/core/services/preferences_service.dart';
import 'package:movie_app/core/services/vault_crypto_service.dart';
import 'package:movie_app/features/detail/detail_screen.dart';
import 'package:movie_app/features/explore/explore_screen.dart';
import 'package:movie_app/features/home/home_screen.dart';
import 'package:movie_app/features/local/local_player_screen.dart';
import 'package:movie_app/features/notifications/notifications_screen.dart';
import 'package:movie_app/features/player/custom_video_player_screen.dart';
import 'package:movie_app/features/shell/main_shell.dart';
import 'package:movie_app/features/splash/cimora_splash_screen.dart';
import 'package:movie_app/features/vault/vault_screen.dart';
import 'package:movie_app/models/cinema_partner.dart';
import 'package:movie_app/models/media_title.dart';
import 'package:movie_app/widgets/ambient_glow_background.dart';
import 'package:movie_app/widgets/cimora_wordmark.dart';
import 'package:movie_app/widgets/cinema_peek_overlay.dart';
import 'package:movie_app/widgets/walk_of_fame_partners_section.dart';
import 'package:movie_app/widgets/card_deal_poster_rail.dart';
import 'package:movie_app/widgets/star_film_reel_section.dart';
import 'package:movie_app/widgets/vip_drop_radar_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AES-256-CTR encrypts and decrypts arbitrary byte offsets cleanly', () {
    final key = Uint8List.fromList(List.generate(32, (i) => i + 1));
    final iv = Uint8List.fromList(List.generate(16, (i) => 16 - i));
    final plain = Uint8List.fromList(List.generate(120, (i) => (i * 7) & 0xFF));

    final encrypted = VaultCryptoService.instance.transformCtrBytes(
      chunk: plain,
      fileOffset: 0,
      keyBytes: key,
      baseIv: iv,
    );
    expect(encrypted, isNot(equals(plain)));

    // Simulate range-seek decryption starting at byte offset 37
    final slice = Uint8List.sublistView(encrypted, 37, 90);
    final decryptedSlice = VaultCryptoService.instance.transformCtrBytes(
      chunk: slice,
      fileOffset: 37,
      keyBytes: key,
      baseIv: iv,
    );
    expect(decryptedSlice, equals(Uint8List.sublistView(plain, 37, 90)));
  });

  test('Hollywood exposes Hindi Dubbed & English while Gujarati stays strictly Gujarati', () {
    const hollywood = MediaTitle(
      id: 'hw_1',
      title: 'NEON',
      tagline: '',
      overview: '',
      category: MediaCategory.hollywood,
      languageLabel: 'Hindi Dubbed • English',
      releaseYear: 2026,
      rating: 8.5,
      runtimeMinutes: 120,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: Color(0xFF8B5CF6),
      genres: ['Action'],
      streamUrl: '',
    );
    expect(
      hollywood.effectiveAudioTracks.map((t) => t.label).toList(),
      equals(['Hindi Dubbed', 'English']),
    );

    const gujarati = MediaTitle(
      id: 'gu_1',
      title: 'AGANTUK',
      tagline: '',
      overview: '',
      category: MediaCategory.gujarati,
      languageLabel: 'Gujarati',
      releaseYear: 2026,
      rating: 8.9,
      runtimeMinutes: 130,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: Color(0xFFF59E0B),
      genres: ['Drama'],
      streamUrl: '',
    );
    expect(
      gujarati.effectiveAudioTracks.map((t) => t.label).toList(),
      equals(['Gujarati']),
    );
  });

  testWidgets(
    'CineAura onboarding flows to Home Arc Fan and Frosted Glass Nav Bar',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.instance.init();

      const sampleCatalog = [
        MediaTitle(
          id: 'test_1',
          title: 'RANN OF SHADOWS',
          tagline: 'Test tagline',
          overview: 'Test overview',
          category: MediaCategory.gujarati,
          languageLabel: 'Gujarati',
          releaseYear: 2026,
          rating: 8.7,
          runtimeMinutes: 120,
          posterUrl: '',
          backdropUrl: '',
          ambientColor: Color(0xFFF59E0B),
          genres: ['Gujarati'],
          streamUrl: '',
        ),
      ];

      await tester.pumpWidget(
        const CineAuraApp(initialCatalog: sampleCatalog),
      );
      await tester.pump();

      expect(find.text('Pick Your Vibe'), findsOneWidget);
      await tester.tap(find.text('Start Exploring'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Spotlight Studio Login (First Name, Last Name, Birthdate, Email ID, Male/Female, no password)
      expect(find.text('Your Spotlight Pass'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.obscureText),
        findsNothing,
      );
      expect(find.textContaining('AI 3D Avatar'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Aarav'), 'Karan');
      await tester.enterText(find.widgetWithText(TextField, 'Patel'), 'Shah');
      await tester.tap(find.text('Select your date of birth'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.enterText(
        find.widgetWithText(TextField, 'aarav@gmail.com'),
        'karan@cineaura.app',
      );
      await tester.ensureVisible(find.text('Female'));
      await tester.tap(find.text('Female'));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.ensureVisible(find.text('Enter Cimora →'));
      await tester.tap(find.text('Enter Cimora →'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Option B 35mm Filmstrip Vertical Gate Roll finishes cleanly in 760ms
      await tester.pump(const Duration(milliseconds: 850));
      await tester.pump();

      // Verify Frosted Glass Nav Bar tabs and that Local Player opens by default
      expect(find.byTooltip('Local'), findsOneWidget);
      expect(find.byTooltip('Movies'), findsOneWidget);
      expect(find.byTooltip('Explore'), findsOneWidget);
      expect(find.byTooltip('Search'), findsOneWidget);
      expect(find.byTooltip('Profile'), findsOneWidget);
      expect(find.byTooltip('Home'), findsNothing);
      expect(find.text('Folders'), findsOneWidget);

      // Tap Movies custom icon tab to open HomeScreen catalog with Cimora. wordmark
      await tester.tap(find.byTooltip('Movies'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('RANN OF SHADOWS'), findsWidgets);
      expect(find.byType(CimoraWordmark), findsOneWidget);
      expect(find.byIcon(Icons.camera_rounded), findsNothing);

      // Verify tab navigation across Explore and Profile by nav icons
      await tester.tap(find.byTooltip('Explore'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Release Calendar'), findsOneWidget);

      await tester.tap(find.byTooltip('Profile'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Karan Shah'), findsOneWidget);
      expect(find.text('karan@cineaura.app'), findsOneWidget);
      expect(find.text('Play Downloaded Movies'), findsNothing);
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Monthly Watch Story'), findsOneWidget);

      // Switch to Settings segment and verify real controls + Privacy link
      await tester.tap(find.text('Settings'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Default Startup Screen'), findsOneWidget);
      expect(find.text('Auto-Resume Playback'), findsOneWidget);
      expect(find.text('Swipe Brightness & Volume'), findsOneWidget);

      await tester.tap(find.text('Movies').last);
      await tester.pump(const Duration(milliseconds: 200));
      expect(PreferencesService.instance.defaultStartupTab, equals(1));

      await tester.scrollUntilVisible(
        find.text('Privacy Policy, Copyright & TMDB Attribution'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.text('Privacy Policy, Copyright & TMDB Attribution'),
        findsOneWidget,
      );
    },
  );

  test('GcoreVideoItem parses ready HLS manifest and prefers hls_url', () {
    final item = GcoreVideoItem.fromJson(const {
      'id': 98765,
      'name': 'Demo 4K Film',
      'status': 'ready',
      'hls_url': 'https://video.gcore.live/hls/98765/master.m3u8',
      'hls_cmaf_url': 'https://video.gcore.live/hls-cmaf/98765/master.m3u8',
      'duration': 7200,
    });
    expect(item.isReady, isTrue);
    expect(
      item.bestStreamUrl,
      equals('https://video.gcore.live/hls/98765/master.m3u8'),
    );
    expect(item.durationSeconds, equals(7200));
  });

  test('MediaTitle auto-splits Released vs Coming Soon by releaseDate', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pastDate = today.subtract(const Duration(days: 15));
    final futureSoon = today.add(const Duration(days: 5));
    final futureFar = DateTime(today.year + 1, 2, 12);

    final releasedTitle = MediaTitle(
      id: 'rel_1',
      title: 'RELEASED HIT',
      tagline: '',
      overview: '',
      category: MediaCategory.bollywood,
      languageLabel: 'Hindi',
      releaseYear: pastDate.year,
      releaseDate: pastDate,
      rating: 8.43,
      runtimeMinutes: 140,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFFF59E0B),
      genres: const ['Drama'],
      streamUrl: '',
      isUpcoming: true, // releaseDate <= today should override or verify date rule
    );
    expect(releasedTitle.isReleasedNow, isTrue);
    expect(releasedTitle.isComingSoon, isFalse);
    expect(releasedTitle.smartReleaseBadge, equals('8.4 ★'));

    final soonTitle = MediaTitle(
      id: 'soon_1',
      title: 'COMING THIS WEEK',
      tagline: '',
      overview: '',
      category: MediaCategory.hollywood,
      languageLabel: 'Hindi Dubbed • English',
      releaseYear: futureSoon.year,
      releaseDate: futureSoon,
      rating: 0,
      runtimeMinutes: 125,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFF8B5CF6),
      genres: const ['Sci-Fi'],
      streamUrl: '',
      isUpcoming: true,
    );
    expect(soonTitle.isComingSoon, isTrue);
    expect(soonTitle.isReleasedNow, isFalse);
    expect(soonTitle.daysUntilRelease, equals(5));
    expect(soonTitle.smartReleaseBadge, equals('IN 5 DAYS'));
    expect(soonTitle.releaseMonthBucket, equals('This Week'));

    final farTitle = MediaTitle(
      id: 'far_1',
      title: 'NEXT YEAR EPIC',
      tagline: '',
      overview: '',
      category: MediaCategory.gujarati,
      languageLabel: 'Gujarati',
      releaseYear: futureFar.year,
      releaseDate: futureFar,
      rating: 0,
      runtimeMinutes: 130,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFFF59E0B),
      genres: const ['Action'],
      streamUrl: '',
      isUpcoming: true,
    );
    expect(farTitle.isComingSoon, isTrue);
    expect(farTitle.formattedReleaseDate, equals('12 FEB ${futureFar.year}'));
    expect(farTitle.releaseMonthBucket, equals('FEB ${futureFar.year}'));
  });

  test('Supabase-uploaded MediaTitle retains tmdbId and HLS sourceType', () {
    const uploaded = MediaTitle(
      id: 'sb_uuid_123',
      tmdbId: 550,
      title: 'FIGHT CLUB',
      tagline: 'Mischief. Mayhem. Soap.',
      overview: 'Overview',
      category: MediaCategory.hollywood,
      languageLabel: 'Hindi Dubbed • English',
      releaseYear: 1999,
      rating: 8.4,
      runtimeMinutes: 139,
      posterUrl: 'https://image.tmdb.org/t/p/w780/poster.jpg',
      backdropUrl: 'https://image.tmdb.org/t/p/w780/backdrop.jpg',
      ambientColor: Color(0xFF8B5CF6),
      genres: ['Drama'],
      streamUrl: 'https://video.gcore.live/hls/123/master.m3u8',
      sourceType: VideoSourceType.directHls,
      cast: [
        CastMember(
          name: 'Brad Pitt',
          character: 'Tyler Durden',
          profileUrl: 'https://image.tmdb.org/t/p/w185/brad.jpg',
        ),
      ],
    );
    expect(uploaded.tmdbId, equals(550));
    expect(uploaded.sourceType, equals(VideoSourceType.directHls));
    expect(uploaded.cast.first.profileUrl, contains('w185'));
  });

  testWidgets(
    'VipDropRadarBanner renders Stage 1 pending radar and Stage 2 VIP unlocked',
    (WidgetTester tester) async {
      final futureDate = DateTime.now().add(const Duration(days: 6));
      final pendingTitle = MediaTitle(
        id: 'pending_1',
        title: 'VIP TEST MOVIE',
        tagline: '',
        overview: '',
        category: MediaCategory.hollywood,
        languageLabel: 'Hindi Dubbed • English',
        releaseYear: futureDate.year,
        releaseDate: futureDate,
        rating: 8.5,
        runtimeMinutes: 130,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: const Color(0xFF8B5CF6),
        genres: const ['Sci-Fi'],
        streamUrl: '',
        hasFullMovieVideo: false,
        isUpcoming: true,
        requestCount: 41,
      );
      expect(pendingTitle.isFullVideoPending, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VipDropRadarBanner(
              title: pendingTitle,
              hasAlert: true,
              hasRequested4k: false,
              isTicketUnlocked: false,
              onRequest4k: () {},
            ),
          ),
        ),
      );

      expect(find.textContaining('FULL MOVIE COMING SOON'), findsOneWidget);
      expect(find.text('Listed ✓'), findsOneWidget);
      expect(find.text('Trailer Live ✓'), findsOneWidget);
      expect(find.text('4K Soon ⏳'), findsOneWidget);
      expect(find.text('41 Fans Waiting'), findsOneWidget);
      expect(find.text('DAYS'), findsOneWidget);
      expect(find.textContaining('Request Priority 4K'), findsOneWidget);

      final liveTitle = MediaTitle(
        id: 'live_1',
        title: 'VIP TEST MOVIE',
        tagline: '',
        overview: '',
        category: MediaCategory.hollywood,
        languageLabel: 'Hindi Dubbed • English',
        releaseYear: 2025,
        releaseDate: DateTime(2025, 1, 1),
        rating: 8.9,
        runtimeMinutes: 130,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: const Color(0xFF8B5CF6),
        genres: const ['Sci-Fi'],
        streamUrl: 'https://video.gcore.live/hls/1/master.m3u8',
        hasFullMovieVideo: true,
      );
      expect(liveTitle.isFullVideoReady, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VipDropRadarBanner(
              title: liveTitle,
              hasAlert: true,
              hasRequested4k: true,
              isTicketUnlocked: false,
              onRequest4k: () {},
            ),
          ),
        ),
      );
      expect(find.text('VIP PREMIERE UNLOCKED • 4K LIVE!'), findsOneWidget);
    },
  );

  test('cleanSearchTitle and splitTitleAndYear handle scene release filenames', () {
    expect(
      CatalogService.cleanSearchTitle('Aaram_Hindi_Dubbed.mkv'),
      equals('Aaram'),
    );
    expect(
      CatalogService.cleanSearchTitle('Dune.Part.Three.2160p.4K.WEB-DL.mp4'),
      equals('Dune Part Three'),
    );
    const sceneName =
        'Melcow.Pondicherry.2026.1080p.JHS.WEB-DL.Hindi-Multi.DDP5.1.ESub.x264-HDHub4u.Ag';
    expect(
      CatalogService.cleanSearchTitle(sceneName),
      equals('Melcow Pondicherry 2026'),
    );
    final split = CatalogService.splitTitleAndYear(sceneName);
    expect(split.query, equals('Melcow Pondicherry'));
    expect(split.year, equals(2026));

    final numericTitle = CatalogService.splitTitleAndYear('1917');
    expect(numericTitle.query, equals('1917'));
    expect(numericTitle.year, isNull);

    const noResScene =
        'Melcow Pondicherry 2026 JHS Hindi-Multi DDP5 1 ESub -HDHub4u Ag';
    expect(
      CatalogService.cleanSearchTitle(noResScene),
      equals('Melcow Pondicherry 2026'),
    );
  });

  test('mergeLiveResults keeps all 100+ uploaded Gujarati and Bollywood movies visible', () {
    MediaTitle makeItem({
      required String id,
      required String title,
      required MediaCategory category,
      int? tmdbId,
      String streamUrl = 'https://cdn.example.com/v.m3u8',
    }) {
      return MediaTitle(
        id: id,
        title: title,
        tagline: '',
        overview: '',
        category: category,
        languageLabel: category.label,
        releaseYear: 2025,
        rating: 8.2,
        runtimeMinutes: 130,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: const Color(0xFF8B5CF6),
        genres: [category.label],
        streamUrl: streamUrl,
        tmdbId: tmdbId,
      );
    }

    final supabaseRows = <MediaTitle>[
      for (var i = 0; i < 85; i++)
        makeItem(
          id: 'sb_bolly_$i',
          title: 'BOLLY $i',
          category: MediaCategory.bollywood,
          tmdbId: 1000 + i,
          streamUrl: 'https://cdn.example.com/bolly_$i.m3u8',
        ),
      for (var i = 0; i < 25; i++)
        makeItem(
          id: 'sb_guj_$i',
          title: 'GUJ $i',
          category: MediaCategory.gujarati,
          tmdbId: 2000 + i,
          streamUrl: 'https://cdn.example.com/guj_$i.m3u8',
        ),
    ];

    final tmdbGuj = [
      makeItem(
        id: 'tmdb_mv_9999',
        title: 'TMDB PREVIEW',
        category: MediaCategory.gujarati,
        tmdbId: 9999,
        streamUrl: '',
      ),
    ];

    final merged = CatalogService.mergeLiveResults([supabaseRows, tmdbGuj]);
    final gujItems =
        merged.where((m) => m.category == MediaCategory.gujarati).toList();
    final bollyItems =
        merged.where((m) => m.category == MediaCategory.bollywood).toList();

    expect(bollyItems.length, equals(85));
    expect(gujItems.length, equals(26));
    expect(gujItems.first.id, equals('sb_guj_0'));
  });

  testWidgets(
    'DeviceControlsService syncs native brightness/volume and CustomVideoPlayerScreen switches screen adjust modes',
    (WidgetTester tester) async {
      final calls = <String>[];
      double mockBrightness = 0.42;
      double mockVolume = 0.65;
      const channel = MethodChannel('cineaura/device_controls');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'getBrightness':
              return mockBrightness;
            case 'setBrightness':
              mockBrightness =
                  (call.arguments as Map)['value'] as double;
              return true;
            case 'getVolume':
              return mockVolume;
            case 'setVolume':
              mockVolume = (call.arguments as Map)['value'] as double;
              return true;
            case 'resetBrightness':
            case 'setCutoutMode':
              return true;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      expect(await DeviceControlsService.getBrightness(), closeTo(0.42, 0.01));
      await DeviceControlsService.setBrightness(0.9);
      expect(mockBrightness, closeTo(0.9, 0.01));
      await DeviceControlsService.setVolume(0.5);
      expect(mockVolume, closeTo(0.5, 0.01));

      final dummyTitle = MediaTitle(
        id: 'test_player_1',
        title: 'PLAYER SCREEN TEST',
        tagline: '',
        overview: '',
        category: MediaCategory.hollywood,
        languageLabel: 'Hindi Dubbed • English',
        releaseYear: 2026,
        rating: 8.5,
        runtimeMinutes: 120,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: const Color(0xFF8B5CF6),
        genres: const ['Action'],
        streamUrl: '',
      );

      await tester.pumpWidget(
        MaterialApp(home: CustomVideoPlayerScreen(title: dummyTitle)),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(calls, contains('setCutoutMode'));
      expect(calls, contains('getBrightness'));
      expect(calls, contains('getVolume'));

      expect(find.text('Screen • Fit'), findsOneWidget);
      expect(find.text('1080p HD'), findsNothing);
      expect(find.text('-10s'), findsNothing);
      expect(find.text('+10s'), findsNothing);

      await tester.tap(find.text('Screen • Fit'));
      await tester.pump(const Duration(milliseconds: 150));

      for (final mode in VideoFitMode.values) {
        expect(find.text(mode.label), findsOneWidget);
      }

      await tester.tap(find.text('Fill'));
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Screen • Fill'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(calls, contains('resetBrightness'));
    },
  );

  test('markDeadOrUnreadyStreamsAsPending downgrades deleted Gcore 404 streams cleanly', () {
    final gcore = GcoreStreamingService.instance;
    gcore.loadedSuccessfully = true;
    gcore.readyStreamUrls = {
      'https://1129026.gvideo.io/videos/1129026_live/master.m3u8',
    };
    gcore.unreadyStreamUrls = {};

    final deadMelcow = MediaTitle(
      id: 'sb_dead_melcow',
      title: 'MELCOW PONDICHERRY',
      tagline: '',
      overview: '',
      category: MediaCategory.hollywood,
      languageLabel: 'Hindi Dubbed • English',
      releaseYear: 2026,
      rating: 8.0,
      runtimeMinutes: 120,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFF8B5CF6),
      genres: const ['Comedy'],
      streamUrl: 'https://1129026.gvideo.io/videos/1129026_qm3EG0wwRl1nvg2x/master.m3u8',
      hasFullMovieVideo: true,
      tmdbId: 1434462,
    );
    final liveMovie = MediaTitle(
      id: 'sb_live_1',
      title: 'LIVE MOVIE',
      tagline: '',
      overview: '',
      category: MediaCategory.hollywood,
      languageLabel: 'English',
      releaseYear: 2026,
      rating: 8.5,
      runtimeMinutes: 130,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFF8B5CF6),
      genres: const ['Action'],
      streamUrl: 'https://1129026.gvideo.io/videos/1129026_live/master.m3u8',
      hasFullMovieVideo: true,
      tmdbId: 99901,
    );

    final list = [deadMelcow, liveMovie];
    CatalogService.markDeadOrUnreadyStreamsAsPending(list, gcore);
    expect(list[0].hasFullMovieVideo, isFalse);
    expect(list[0].isFullVideoPending, isTrue);
    expect(list[0].streamUrl, isEmpty);
    expect(list[1].hasFullMovieVideo, isTrue);
    expect(list[1].isFullVideoReady, isTrue);

    final dupList = [
      list[0],
      MediaTitle(
        id: 'sb_dup_melcow',
        title: 'MELCOW PONDICHERRY',
        tagline: '',
        overview: '',
        category: MediaCategory.hollywood,
        languageLabel: 'Hindi Dubbed • English',
        releaseYear: 2026,
        rating: 8.0,
        runtimeMinutes: 120,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: const Color(0xFF8B5CF6),
        genres: const ['Comedy'],
        streamUrl: '',
        hasFullMovieVideo: false,
        tmdbId: 1434462,
      ),
    ];
    CatalogService.deduplicateHydratedByTmdbId(dupList);
    expect(dupList.length, equals(1));
  });

  test('South Movies strictly exposes Hindi Dubbed and rejects Tamil/Kannada/Urdu trailers', () {
    final southMovie = MediaTitle(
      id: 'sb_south_1',
      title: 'VRUSHAKARMA',
      tagline: '',
      overview: '',
      category: MediaCategory.south,
      languageLabel: 'Hindi Dubbed',
      releaseYear: 2026,
      rating: 8.5,
      runtimeMinutes: 162,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFF10B981),
      genres: const ['Action'],
      streamUrl: 'https://cdn.example.com/south.m3u8',
      audioTracks: const [
        AudioTrackSource(languageCode: 'ta', label: 'Tamil', streamUrl: 'bad'),
        AudioTrackSource(languageCode: 'kn', label: 'Kannada', streamUrl: 'bad'),
        AudioTrackSource(languageCode: 'ur', label: 'Urdu', streamUrl: 'bad'),
        AudioTrackSource(
          languageCode: 'hi',
          label: 'Hindi Dubbed',
          streamUrl: 'https://cdn.example.com/south.m3u8',
          isDubbed: true,
        ),
      ],
    );
    expect(southMovie.category.label, equals('South Movies'));
    expect(southMovie.effectiveAudioTracks.length, equals(1));
    expect(southMovie.effectiveAudioTracks.first.languageCode, equals('hi'));
    expect(
      southMovie.effectiveAudioTracks.first.label,
      equals('Hindi Dubbed'),
    );

    final pati = MediaTitle(
      id: 'sb_pati',
      title: 'PATI PATNI AUR WOH DO',
      tagline: '',
      overview: '',
      category: MediaCategory.bollywood,
      languageLabel: 'Hindi',
      releaseYear: 2026,
      rating: 8.0,
      runtimeMinutes: 135,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: const Color(0xFFEF4444),
      genres: const ['Comedy'],
      streamUrl: '',
      hasFullMovieVideo: false,
    );
    expect(
      pati.officialTrailerSearchQuery,
      equals('PATI PATNI AUR WOH DO 2026 Hindi official trailer'),
    );

    expect(
      CatalogService.isAllowedAndMatchingTrailerTitle(
        'Parimala and Co | Official Trailer | Jayaram | Urvasi | Tamil ZEE5 | Premieres 10th July',
        'PATI PATNI AUR WOH DO',
      ),
      isFalse,
    );
    expect(
      CatalogService.isAllowedAndMatchingTrailerTitle(
        'Vrushakarma Official Kannada Trailer',
        'VRUSHAKARMA',
      ),
      isFalse,
    );
    expect(
      CatalogService.isAllowedAndMatchingTrailerTitle(
        'Pati Patni Aur Woh Do | Official Trailer | Hindi',
        'PATI PATNI AUR WOH DO',
      ),
      isTrue,
    );
  });

  testWidgets(
    'Web Series DetailScreen displays Seasons, Episodes, and New Season Trailers',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.instance.init();

      final futureAir = DateTime.now().add(const Duration(days: 15));
      final series = MediaTitle(
        id: 'ws_season_test',
        title: 'CRUSHED',
        tagline: '',
        overview: 'School romance comedy series.',
        category: MediaCategory.webSeries,
        languageLabel: 'Hindi',
        releaseYear: 2025,
        rating: 8.4,
        runtimeMinutes: 30,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: const Color(0xFF06B6D4),
        genres: const ['Web Series', 'Drama'],
        streamUrl: '',
        hasFullMovieVideo: false,
        isSeries: true,
        seasons: [
          const SeasonInfo(
            seasonNumber: 1,
            name: 'Season 1',
            overview: 'First chapter of Crushed.',
            episodeCount: 1,
            episodes: [
              EpisodeItem(
                id: 's1_e1',
                seasonNumber: 1,
                episodeNumber: 1,
                title: 'First Day',
                overview: 'Opening episode.',
                stillUrl: '',
                runtimeMinutes: 28,
                streamUrl: 'https://cdn.example.com/s1e1.m3u8',
              ),
            ],
          ),
          SeasonInfo(
            seasonNumber: 2,
            name: 'Season 2',
            overview: 'New season brings new twists.',
            airDate: futureAir,
            episodeCount: 1,
            episodes: const [
              EpisodeItem(
                id: 's2_e1',
                seasonNumber: 2,
                episodeNumber: 1,
                title: 'New Beginnings',
                overview: 'Season 2 premiere.',
                stillUrl: '',
                runtimeMinutes: 32,
                streamUrl: '',
              ),
            ],
          ),
        ],
        episodes: const [
          EpisodeItem(
            id: 's1_e1',
            seasonNumber: 1,
            episodeNumber: 1,
            title: 'First Day',
            overview: 'Opening episode.',
            stillUrl: '',
            runtimeMinutes: 28,
            streamUrl: 'https://cdn.example.com/s1e1.m3u8',
          ),
          EpisodeItem(
            id: 's2_e1',
            seasonNumber: 2,
            episodeNumber: 1,
            title: 'New Beginnings',
            overview: 'Season 2 premiere.',
            stillUrl: '',
            runtimeMinutes: 32,
            streamUrl: '',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DetailScreen(title: series, onPlay: (_, {episode, audioTrack}) {}),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));

      await tester.scrollUntilVisible(
        find.text('Season 1 Trailer'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Seasons & Trailers'), findsOneWidget);
      expect(find.text('2 Seasons'), findsOneWidget);
      expect(find.text('Season 1 Trailer'), findsOneWidget);
      expect(find.text('Season 1 Episodes (1)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('1. First Day'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1. First Day'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Season 2'),
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Season 2'));
      await tester.pump(const Duration(milliseconds: 250));

      await tester.scrollUntilVisible(
        find.text('New Season 2 Trailer'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('New Season 2 Trailer'), findsOneWidget);
      expect(find.text('Season 2 Episodes (1)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('1. New Beginnings'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1. New Beginnings'), findsOneWidget);
      expect(find.text('COMING SOON'), findsOneWidget);
    },
  );

  test('Curated Indian Web Series fallback includes Indian seasons cleanly', () {
    const seasonInfo = SeasonInfo(
      seasonNumber: 3,
      name: 'Mirzapur Season 3',
      episodeCount: 10,
    );
    const mirzapur = MediaTitle(
      id: 'tmdb_tv_84105',
      title: 'MIRZAPUR',
      tagline: '',
      overview: '',
      category: MediaCategory.webSeries,
      languageLabel: 'Hindi',
      releaseYear: 2018,
      rating: 8.5,
      runtimeMinutes: 50,
      posterUrl: '',
      backdropUrl: '',
      ambientColor: Color(0xFF06B6D4),
      genres: ['Web Series', 'Crime'],
      streamUrl: '',
      hasFullMovieVideo: false,
      isSeries: true,
      seasons: [seasonInfo],
    );
    expect(
      seasonInfo.seasonTrailerSearchQuery(mirzapur),
      equals('MIRZAPUR Season 3 Hindi official trailer'),
    );
    expect(
      CatalogService.instance.cachedSeasonsFor(mirzapur).first.seasonNumber,
      equals(3),
    );
  });

  testWidgets(
    'StarFilmReelSection replaces Continue Watching and deals actor movies on tap',
    (WidgetTester tester) async {
      const vash = MediaTitle(
        id: 'guj_vash',
        title: 'VASH',
        tagline: '',
        overview: '',
        category: MediaCategory.gujarati,
        languageLabel: 'Gujarati',
        releaseYear: 2023,
        rating: 8.5,
        runtimeMinutes: 116,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: Color(0xFFF59E0B),
        genres: ['Gujarati', 'Thriller'],
        streamUrl: 'https://cdn.example.com/vash.m3u8',
        cast: [
          CastMember(
            name: 'Malhar Thakar',
            character: 'Dev',
            profileUrl: '',
          ),
        ],
      );

      MediaTitle? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StarFilmReelSection(
                selectedCategory: MediaCategory.gujarati,
                catalog: const [vash],
                onOpenDetail: (t) => opened = t,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Continue Watching'), findsNothing);
      expect(find.text('Popular Gujarati Stars'), findsOneWidget);
      expect(find.text('Malhar Thakar'), findsOneWidget);
      expect(find.text('Puja Joshi'), findsOneWidget);

      await tester.tap(find.text('Malhar Thakar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Malhar Thakar • Movies & Series'), findsOneWidget);
      expect(find.text('VASH'), findsOneWidget);

      await tester.ensureVisible(find.text('VASH'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('VASH'));
      await tester.pump();
      expect(opened?.id, equals('guj_vash'));
    },
  );

  testWidgets(
    'CardDealPosterRail deals poster cards and shuffles on Deal tap',
    (WidgetTester tester) async {
      final movies = List.generate(4, (i) {
        return MediaTitle(
          id: 'deal_$i',
          title: 'Movie $i',
          tagline: 'Tag $i',
          overview: 'Test movie $i',
          category: MediaCategory.gujarati,
          languageLabel: 'Gujarati',
          releaseYear: 2024,
          releaseDate: DateTime(2024, 1, 1 + i),
          runtimeMinutes: 130,
          posterUrl: '',
          backdropUrl: '',
          cast: const [
            CastMember(name: 'Malhar Thakar', character: 'Lead', profileUrl: ''),
          ],
          genres: const ['Drama'],
          rating: 8.2,
          ambientColor: const Color(0xFF7C3AED),
          streamUrl: 'https://example.com/$i.m3u8',
        );
      });
      MediaTitle? tapped;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CardDealPosterRail(
              title: 'Gujarati Cinema',
              badge: 'GUJARATI',
              items: movies,
              dealTriggerKey: 'all_all',
              onTapTitle: (t) => tapped = t,
              onLongPressTitle: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Gujarati Cinema'), findsOneWidget);
      expect(find.text('Deal'), findsOneWidget);
      expect(find.text('Movie 0'), findsOneWidget);

      await tester.tap(find.text('Deal'));
      await tester.pumpAndSettle();

      // After shuffle + deal, Movie 0 is moved from index 0 and all items remain interactive.
      await tester.tap(find.text('Movie 1'));
      await tester.pump();
      expect(tapped?.id, equals('deal_1'));
    },
  );

  testWidgets(
    'ExploreScreen 3D desk calendar flips smoothly without ParentData errors',
    (WidgetTester tester) async {
      final upcoming = [
        MediaTitle(
          id: 'up_1',
          title: 'Upcoming One',
          tagline: '',
          overview: 'First upcoming release',
          category: MediaCategory.bollywood,
          languageLabel: 'Hindi',
          releaseYear: 2027,
          releaseDate: DateTime.now().add(const Duration(days: 5)),
          runtimeMinutes: 120,
          posterUrl: '',
          backdropUrl: '',
          genres: const ['Action'],
          rating: 0.0,
          ambientColor: const Color(0xFF7C3AED),
          streamUrl: '',
        ),
        MediaTitle(
          id: 'up_2',
          title: 'Upcoming Two',
          tagline: '',
          overview: 'Second upcoming release',
          category: MediaCategory.gujarati,
          languageLabel: 'Gujarati',
          releaseYear: 2027,
          releaseDate: DateTime.now().add(const Duration(days: 15)),
          runtimeMinutes: 118,
          posterUrl: '',
          backdropUrl: '',
          genres: const ['Drama'],
          rating: 0.0,
          ambientColor: const Color(0xFFF59E0B),
          streamUrl: '',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExploreScreen(
              catalog: upcoming,
              onOpenDetail: (_) {},
              onPlayTitle: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Upcoming One'), findsOneWidget);
      await tester.tap(find.text('Upcoming Two'));
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();
      expect(find.text('Upcoming Two'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeScreen keeps Hero separated from release pills and un-tilted on scroll up',
    (WidgetTester tester) async {
      final movies = List.generate(4, (i) {
        return MediaTitle(
          id: 'home_hero_$i',
          title: 'Hero Title $i',
          tagline: '',
          overview: 'Overview $i',
          category: MediaCategory.gujarati,
          languageLabel: 'Gujarati',
          releaseYear: 2025,
          releaseDate: DateTime(2025, 1, 1 + i),
          runtimeMinutes: 120,
          posterUrl: '',
          backdropUrl: '',
          genres: const ['Comedy'],
          rating: 8.1,
          ambientColor: const Color(0xFF8B5CF6),
          streamUrl: '',
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              catalog: movies,
              isLoading: false,
              onOpenDetail: (_) {},
              onPlayTitle: (_, {episode}) {},
              onOpenNotifications: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final heroBox = tester.getRect(find.byType(PageView));
      expect(find.text('Released'), findsNothing);
      expect(find.text('Web Series'), findsNothing);
      final sheetTop = tester.getTopLeft(find.byType(StarFilmReelSection)).dy;
      expect(heroBox.bottom, lessThanOrEqualTo(sheetTop));

      // Scroll down past Hero and then scroll back up to top.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 520));
      await tester.pumpAndSettle();

      final activeHeroFinder = find
          .byWidgetPredicate((w) => w is Hero && w.tag == 'poster_home_hero_0')
          .first;
      final activeHeroRect = tester.getRect(activeHeroFinder);
      expect(activeHeroRect.width, greaterThan(100));
      // Active Hero card 0 must be upright (no Transform ancestor tilting it).
      expect(tester.getTopLeft(activeHeroFinder).dy, lessThan(heroBox.top + 30));
    },
  );

  test('parseHlsQualityVariants sorts highest resolution first to avoid 360p blur', () {
    const master = '''#EXTM3U
#EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=514000,RESOLUTION=640x360
low/index.m3u8
#EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=928000,RESOLUTION=832x468
med/index.m3u8
#EXT-X-STREAM-INF:PROGRAM-ID=1,BANDWIDTH=4800000,RESOLUTION=1920x1080
high/index.m3u8
''';
    final variants = parseHlsQualityVariants(
      master,
      Uri.parse('https://cdn.example.com/videos/123/master.m3u8'),
    );
    expect(variants.length, equals(3));
    expect(variants.first.height, equals(1080));
    expect(variants.first.label, equals('1080p'));
    expect(
      variants.first.url,
      equals('https://cdn.example.com/videos/123/high/index.m3u8'),
    );
    expect(variants.last.height, equals(360));
  });

  test(
    'strictCategoryFor isolates South movies (te/ta/kn/ml) from Hollywood (en)',
    () {
      for (final southLang in ['te', 'ta', 'kn', 'ml']) {
        expect(
          CatalogService.strictCategoryFor(
            rawCategory: MediaCategory.hollywood,
            originalLanguage: southLang,
            isSeries: false,
          ),
          equals(MediaCategory.south),
        );
      }
      expect(
        CatalogService.strictCategoryFor(
          rawCategory: MediaCategory.south,
          originalLanguage: 'en',
          isSeries: false,
        ),
        equals(MediaCategory.hollywood),
      );
      expect(
        CatalogService.strictCategoryFor(
          rawCategory: MediaCategory.hollywood,
          originalLanguage: 'gu',
          isSeries: false,
        ),
        equals(MediaCategory.gujarati),
      );
      expect(
        CatalogService.strictCategoryFor(
          rawCategory: MediaCategory.south,
          originalLanguage: 'te',
          isSeries: true,
        ),
        equals(MediaCategory.webSeries),
      );
    },
  );

  test(
    'parseWatchProvidersResponse extracts India OTT providers and official link',
    () {
      final parsed = CatalogService.parseWatchProvidersResponse({
        'results': {
          'IN': {
            'link': 'https://www.themoviedb.org/movie/123/watch?locale=IN',
            'flatrate': [
              {'provider_name': 'Netflix', 'logo_path': '/nf.jpg'},
              {'provider_name': 'SonyLIV', 'logo_path': '/sony.jpg'},
            ],
            'rent': [
              {'provider_name': 'Netflix', 'logo_path': '/nf.jpg'},
              {'provider_name': 'Apple TV', 'logo_path': '/apple.jpg'},
            ],
          },
        },
      });
      expect(parsed.regionCode, equals('IN'));
      expect(
        parsed.watchLink,
        equals('https://www.themoviedb.org/movie/123/watch?locale=IN'),
      );
      expect(parsed.providers.map((p) => p.name).toList(), [
        'Netflix',
        'SonyLIV',
        'Apple TV',
      ]);
      expect(parsed.providers.first.accessType, equals('Stream'));
      expect(parsed.providers.last.accessType, equals('Rent'));
    },
  );

  testWidgets(
    'WalkOfFamePartnersSection renders Brushed-Brass stars and switches Partner Pass on tap',
    (WidgetTester tester) async {
      const partners = [
        CinemaPartner(
          id: 'p1',
          name: '@GujjuCinemaLive',
          platform: 'Instagram',
          followersLabel: '28K Followers',
          tagline: 'Daily Dhollywood News',
          profileUrl: 'https://instagram.com/gujjucinemalive',
        ),
        CinemaPartner(
          id: 'p2',
          name: 'Amdavad Film Club',
          platform: 'YouTube',
          followersLabel: '44K Subscribers',
          tagline: 'Gujarati Short Films & Series',
          profileUrl: 'https://youtube.com/@amdavadfilmclub',
        ),
      ];

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WalkOfFamePartnersSection(partners: partners),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('★ WALK OF FAME'), findsOneWidget);
      expect(find.text('28K Followers'), findsOneWidget);

      await tester.tap(find.text('Amdavad Film Club').first);
      await tester.pumpAndSettle();

      expect(find.text('44K Subscribers'), findsOneWidget);
      expect(find.text('Gujarati Short Films & Series'), findsOneWidget);
    },
  );

  testWidgets(
    'HomeScreen Hero auto-scrolls and updates backside glow color per movie card',
    (WidgetTester tester) async {
      final movies = List.generate(3, (i) {
        return MediaTitle(
          id: 'glow_movie_$i',
          title: 'Glow Movie $i',
          tagline: '',
          overview: 'Overview $i',
          category: MediaCategory.gujarati,
          languageLabel: 'Gujarati',
          releaseYear: 2026,
          releaseDate: DateTime(2026, 1, 1 + i),
          runtimeMinutes: 120,
          posterUrl: '',
          backdropUrl: '',
          genres: const ['Drama'],
          rating: 8.5,
          ambientColor: const Color(0xFF00697D),
          streamUrl: '',
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              catalog: movies,
              isLoading: false,
              onOpenDetail: (_) {},
              onPlayTitle: (_, {episode}) {},
              onOpenNotifications: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      final glow0 = tester
          .widget<AmbientGlowBackground>(find.byType(AmbientGlowBackground))
          .ambientColor;

      // Advance past 4200ms auto-scroll interval + 780ms slide duration
      await tester.pump(const Duration(milliseconds: 4250));
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump();

      final glow1 = tester
          .widget<AmbientGlowBackground>(find.byType(AmbientGlowBackground))
          .ambientColor;
      expect(glow1, isNot(equals(glow0)));
    },
  );

  testWidgets(
    'CinemaPeekOverlay clips scaled image cleanly and omits Mute badge',
    (WidgetTester tester) async {
      const sample = MediaTitle(
        id: 'peek_1',
        title: 'Tamne Nahi Samjaay',
        tagline: '',
        overview: 'Generation gap comedy-drama.',
        category: MediaCategory.gujarati,
        languageLabel: 'Gujarati',
        releaseYear: 2025,
        rating: 9.0,
        runtimeMinutes: 134,
        posterUrl: '',
        backdropUrl: '',
        ambientColor: Color(0xFF00697D),
        genres: ['Comedy'],
        streamUrl: '',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showCinemaPeekOverlay(
                    context: ctx,
                    title: sample,
                    onWatch: () {},
                    onToggleWatchlist: () {},
                    isInWatchlist: false,
                  ),
                  child: const Text('Open Peek'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Peek'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Tamne Nahi Samjaay'), findsOneWidget);
      expect(find.text('Watch Now'), findsOneWidget);
      expect(find.textContaining('Mute'), findsNothing);
      expect(find.byType(ClipRect), findsWidgets);
    },
  );

  testWidgets(
    'Local Downloaded Movie Player opens by default in MainShell, switches Download & Movies folders, and triggers playback',
    (WidgetTester tester) async {
      LocalMediaService.instance.seedForTest(
        videos: const [
          LocalVideoItem(
            id: 'local_1',
            fileName: 'Udta.Teer.2026.1080p.mkv',
            folder: 'Download',
            playUri: 'file:///storage/emulated/0/Download/Udta.Teer.2026.1080p.mkv',
            sizeBytes: 3145728000,
            durationMs: 8320000,
            width: 1920,
            height: 1080,
          ),
          LocalVideoItem(
            id: 'local_2',
            fileName: 'Kasoombo.2024.4K.mp4',
            folder: 'Movies',
            playUri: 'file:///storage/emulated/0/Movies/Kasoombo.2024.4K.mp4',
            sizeBytes: 2147483648,
            durationMs: 7400000,
            width: 3840,
            height: 2160,
          ),
        ],
        resumeMs: const {'local_1': 2400000},
        lastPlayedId: 'local_1',
      );

      // Verify Profile no longer embeds Play Downloaded Movies
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: VaultScreen(
              catalog: const [],
              onOpenDetail: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Play Downloaded Movies'), findsNothing);

      // Verify MainShell starts directly on LocalPlayerScreen as default tab
      await tester.pumpWidget(
        const MaterialApp(
          home: MainShell(initialCatalog: []),
        ),
      );
      await tester.pump();

      expect(find.byTooltip('Local'), findsOneWidget);
      expect(find.byTooltip('Movies'), findsOneWidget);
      expect(find.text('Folders'), findsOneWidget);
      expect(find.text('Download'), findsOneWidget);
      expect(find.text('Movies'), findsOneWidget);
      expect(find.text('1 video'), findsNWidgets(2));
      expect(find.text('RESUME LOCAL PLAYBACK'), findsNothing);

      // Tap Movies folder & play Kasoombo file inside folder view
      LocalVideoItem? played;
      await tester.pumpWidget(
        MaterialApp(
          home: LocalPlayerScreen(
            showBackButton: false,
            onPlayLocal: (item) async {
              played = item;
            },
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Movies'));
      await tester.pumpAndSettle();
      expect(find.text('Kasoombo.2024.4K.mp4'), findsOneWidget);
      expect(find.text('MP4 • 4K • 2.00 GB'), findsOneWidget);

      await tester.tap(find.text('Kasoombo.2024.4K.mp4'));
      await tester.pump();
      expect(played?.id, equals('local_2'));
    },
  );

  testWidgets(
    'Option 1 NotificationsScreen builds live release, watchlist, and local download alerts with Mark all read',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await PreferencesService.instance.init();
      await PreferencesService.instance.toggleReleaseAlert('rel_1');

      NotificationService.instance.seedForTest();
      LocalMediaService.instance.seedForTest(
        videos: const [
          LocalVideoItem(
            id: 'loc_1',
            fileName: 'Chaal.Jeevi.Laiye.1080p.mkv',
            folder: 'Download',
            playUri: 'file:///storage/emulated/0/Download/Chaal.Jeevi.Laiye.1080p.mkv',
            sizeBytes: 2147483648,
            durationMs: 7800000,
            width: 1920,
            height: 1080,
          ),
        ],
      );

      const liveCatalog = [
        MediaTitle(
          id: 'rel_1',
          title: 'Udta Teer',
          tagline: 'Live Comedy',
          overview: 'Live test',
          category: MediaCategory.bollywood,
          languageLabel: 'Hindi',
          releaseYear: 2026,
          rating: 8.8,
          runtimeMinutes: 132,
          posterUrl: '',
          backdropUrl: '',
          ambientColor: Color(0xFF00697D),
          genres: ['Comedy'],
          streamUrl: 'https://cdn.example.com/udta.mp4',
          hasFullMovieVideo: true,
        ),
      ];

      LocalVideoItem? playedLocal;
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(
            catalog: liveCatalog,
            onOpenDetail: (_) {},
            onPlayTitle: (_) {},
            onPlayLocal: (v) async {
              playedLocal = v;
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Mark all read'), findsOneWidget);
      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('Chaal Jeevi Laiye 1080p ready in /Download'), findsOneWidget);
      expect(find.text('Udta Teer is Ready to Watch'), findsOneWidget);
      expect(find.text('Udta Teer (2026) Now Streaming'), findsOneWidget);

      // Filter by Local & Play directly
      await tester.tap(find.text('Local'));
      await tester.pumpAndSettle();
      expect(find.text('Udta Teer (2026) Now Streaming'), findsNothing);
      expect(find.text('Play'), findsOneWidget);

      await tester.tap(find.text('Play'));
      await tester.pump();
      expect(playedLocal?.id, equals('loc_1'));

      // Mark all remaining read
      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();
      expect(find.text('All read'), findsOneWidget);
      expect(
        NotificationService.instance.unreadCount(
          catalog: liveCatalog,
          prefs: PreferencesService.instance,
          localMedia: LocalMediaService.instance,
        ),
        equals(0),
      );
    },
  );

  testWidgets(
    'HomeScreen triggers onRefresh cleanly on short 65px downward pull',
    (WidgetTester tester) async {
      var refreshed = false;
      const sample = [
        MediaTitle(
          id: 'ref_1',
          title: 'Short Pull Test Movie',
          tagline: 'Quick refresh',
          overview: 'Verify short swipe refresh',
          category: MediaCategory.gujarati,
          languageLabel: 'Gujarati',
          releaseYear: 2026,
          rating: 8.5,
          runtimeMinutes: 120,
          posterUrl: '',
          backdropUrl: '',
          ambientColor: Color(0xFF00697D),
          genres: ['Drama'],
          streamUrl: '',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              catalog: sample,
              isLoading: false,
              isActiveTab: false,
              onOpenDetail: (_) {},
              onPlayTitle: (_, {episode}) {},
              onOpenNotifications: () {},
              onRefresh: () async {
                refreshed = true;
              },
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 65));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(refreshed, isTrue);
    },
  );

  testWidgets(
    'Director Slate Clapper Snap Splash plays 1.5s on #00697D and completes cleanly',
    (WidgetTester tester) async {
      var done = false;
      await tester.pumpWidget(
        MaterialApp(
          home: CimoraSplashScreen(
            onComplete: () {
              done = true;
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('cimora'), findsOneWidget);
      expect(done, isFalse);

      await tester.pump(const Duration(milliseconds: 1550));
      expect(done, isTrue);
    },
  );

  test('AdMob config defaults to official Google Test IDs and respects test mode', () async {
    expect(AppConfig.admobBannerUnitId, equals(AppConfig.testBannerUnitId));
    expect(
      AppConfig.admobInterstitialUnitId,
      equals(AppConfig.testInterstitialUnitId),
    );
    expect(AppConfig.admobRewardedUnitId, equals(AppConfig.testRewardedUnitId));
    expect(AppConfig.usingTestAds, isTrue);

    AdMobService.instance.disableForTest();
    expect(AdMobService.instance.isSupportedPlatform, isFalse);
    await AdMobService.instance.showPrePlayInterstitialIfReady();
    expect(await AdMobService.instance.showRewardedAdIfReady(), isTrue);
  });
}
