package com.aarsha.cineaura

import android.content.Context
import android.media.AudioManager
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val DEVICE_CHANNEL = "cineaura/device_controls"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DEVICE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getBrightness" -> {
                    result.success(readCurrentBrightness())
                }
                "setBrightness" -> {
                    val value = (call.argument<Number>("value")?.toDouble() ?: 0.5)
                        .toFloat()
                        .coerceIn(0.01f, 1.0f)
                    runOnUiThread {
                        val lp = window.attributes
                        lp.screenBrightness = value
                        window.attributes = lp
                        result.success(true)
                    }
                }
                "resetBrightness" -> {
                    runOnUiThread {
                        val lp = window.attributes
                        lp.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                        window.attributes = lp
                        result.success(true)
                    }
                }
                "getVolume" -> {
                    val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    if (audio == null) {
                        result.success(0.8)
                    } else {
                        val cur = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        result.success(cur.toDouble() / max.toDouble())
                    }
                }
                "setVolume" -> {
                    val value = (call.argument<Number>("value")?.toDouble() ?: 0.8)
                        .toDouble()
                        .coerceIn(0.0, 1.0)
                    val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    if (audio != null) {
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
                        val target = (value * max).toInt().coerceIn(0, max)
                        audio.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
                    }
                    result.success(true)
                }
                "setCutoutMode" -> {
                    val full = call.argument<Boolean>("full") ?: false
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        runOnUiThread {
                            val lp = window.attributes
                            lp.layoutInDisplayCutoutMode = if (full) {
                                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                            } else {
                                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT
                            }
                            window.attributes = lp
                            result.success(true)
                        }
                    } else {
                        result.success(false)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun readCurrentBrightness(): Double {
        val overrideVal = window.attributes.screenBrightness
        if (overrideVal >= 0f) {
            return overrideVal.toDouble().coerceIn(0.01, 1.0)
        }
        // Android 12+ / many OEM devices expose exact normalized 0..1 brightness via screen_brightness_float.
        try {
            val floatBright = Settings.System.getFloat(
                contentResolver,
                "screen_brightness_float",
                -1f
            )
            if (floatBright in 0f..1f) {
                return floatBright.toDouble().coerceIn(0.01, 1.0)
            }
        } catch (_: Exception) {
        }

        return try {
            val raw = Settings.System.getInt(
                contentResolver,
                Settings.System.SCREEN_BRIGHTNESS,
                128
            )
            val maxGuess = when {
                raw <= 255 -> 255.0
                raw <= 1023 -> 1023.0
                raw <= 2047 -> 2047.0
                else -> 4095.0
            }
            (raw.toDouble() / maxGuess).coerceIn(0.01, 1.0)
        } catch (_: Exception) {
            0.5
        }
    }
}
