import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'dart:async';

class SmsService {
  static const platform = MethodChannel('com.example.drowsy_guard/sms');

  Future<bool> requestPermission() async {
    final status = await Permission.sms.request();
    return status.isGranted;
  }

  Future<String> sendEmergencySms(String phoneNumber) async {
    try {
      final String trimmedNumber = phoneNumber.replaceAll(RegExp(r'\s+'), '');
      if (trimmedNumber.isEmpty) return "Phone number is empty";

      String locationPart = "(Location unknown)";
      Position? position;

      try {
        // 1. Try High Accuracy (3s)
        position = await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 3),
          ),
        );
      } catch (_) {
        try {
          // 2. Fallback to Medium Accuracy (Wi-Fi/Towers) (2s)
          position = await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: const Duration(seconds: 2),
            ),
          );
        } catch (_) {
          try {
            // 3. Fallback to Last Known Position
            position = await Geolocator.getLastKnownPosition();
          } catch (_) {}
        }
      }

      if (position != null) {
        final String mapsLink =
            "https://www.google.com/maps/search/?api=1&query=${position.latitude},${position.longitude}";
        locationPart = mapsLink;
      }

      // ── Trilingual SMS message ──────────────────────────────────────────
      final String message = """🚨 EMERGENCY ALERT 🚨
Driver is drowsy and needs urgent help!
📍 Location: $locationPart

🚨 आपातकाल सूचना 🚨
ड्राइवर को नींद आ रही है, तुरंत मदद करें!
📍 स्थान: $locationPart

🚨 ਐਮਰਜੈਂਸੀ ਸੂਚਨਾ 🚨
ਡਰਾਈਵਰ ਨੂੰ ਨੀਂਦ ਆ ਰਹੀ ਹੈ, ਤੁਰੰਤ ਮਦਦ ਕਰੋ!
📍 ਸਥਾਨ: $locationPart""";
      // ────────────────────────────────────────────────────────────────────

      final String result = await platform.invokeMethod('sendSMS', {
        "phone": trimmedNumber,
        "message": message,
      });

      return result;
    } catch (e) {
      debugPrint("SmsService error: $e");
      return "Error: $e";
    }
  }
}
