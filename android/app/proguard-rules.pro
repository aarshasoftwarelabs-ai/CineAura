# Flutter & Plugin R8 / ProGuard keep rules for CineAura Release APK
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.embedding.engine.FlutterJNI { *; }
-keepclassmembers class io.flutter.embedding.engine.FlutterJNI { *; }

# Keep AndroidX Media3 / ExoPlayer & media_kit / libmpv classes
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**
-keep class com.alexmercerind.** { *; }
-dontwarn com.alexmercerind.**

# Keep WebView & JS bridge classes used by webview_flutter / youtube_player_flutter
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class com.pichillilorenzo.** { *; }

# Keep FlutterSecureStorage / Tink cryptography classes
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**

# Ignore optional Play Store deferred component warnings for Flutter embedding under R8
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# Keep Cimora MainActivity channels and Google Mobile Ads plugin bridges
-keep class com.aarsha.cineaura.** { *; }
-keep class io.flutter.plugins.googlemobileads.** { *; }

# Ignore optional annotation/platform warnings during R8 minification
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
-dontwarn org.codehaus.mojo.animal_sniffer.**
