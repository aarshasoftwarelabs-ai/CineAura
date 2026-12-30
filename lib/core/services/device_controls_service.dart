import 'package:flutter/services.dart';

/// Bridges Flutter OTT player gestures to native Android display brightness,
/// hardware media stream volume, and display-cutout edge-to-edge mode.
class DeviceControlsService {
  DeviceControlsService._();

  static const MethodChannel _channel = MethodChannel('cineaura/device_controls');

  static Future<double> getBrightness() async {
    try {
      final res = await _channel.invokeMethod<num>('getBrightness');
      return (res?.toDouble() ?? 0.6).clamp(0.01, 1.0);
    } catch (_) {
      return 0.6;
    }
  }

  static Future<void> setBrightness(double value) async {
    try {
      await _channel.invokeMethod<void>(
        'setBrightness',
        {'value': value.clamp(0.01, 1.0)},
      );
    } catch (_) {}
  }

  static Future<void> resetBrightness() async {
    try {
      await _channel.invokeMethod<void>('resetBrightness');
    } catch (_) {}
  }

  static Future<double> getVolume() async {
    try {
      final res = await _channel.invokeMethod<num>('getVolume');
      return (res?.toDouble() ?? 0.8).clamp(0.0, 1.0);
    } catch (_) {
      return 0.8;
    }
  }

  static Future<void> setVolume(double value) async {
    try {
      await _channel.invokeMethod<void>(
        'setVolume',
        {'value': value.clamp(0.0, 1.0)},
      );
    } catch (_) {}
  }

  static Future<void> setCutoutMode(bool full) async {
    try {
      await _channel.invokeMethod<void>('setCutoutMode', {'full': full});
    } catch (_) {}
  }
}
