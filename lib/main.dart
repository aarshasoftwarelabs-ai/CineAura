import 'dart:async';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';
import 'core/config/app_config.dart';
import 'core/services/admob_service.dart';
import 'core/services/local_media_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/preferences_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    MediaKit.ensureInitialized();
  } catch (_) {}
  await AppConfig.load();

  await Future.wait([
    PreferencesService.instance.init(),
    LocalMediaService.instance.init(),
    NotificationService.instance.init(),
  ]);
  unawaited(AdMobService.instance.init());

  if (AppConfig.hasSupabase) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabaseAnonKey,
      );
    } catch (_) {}
  }

  runApp(const CineAuraApp());
}
