import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class CallService {
  static const platform = MethodChannel('com.example.drowsy_guard/sms');

  Future<bool> requestPermission() async {
    final status = await Permission.phone.request();
    return status.isGranted;
  }

  /// Places the emergency call. The native EmergencyCallService automatically
  /// starts in the background, waits 9 seconds for pickup, then enables
  /// speakerphone and speaks English + Hindi alert — all independent of Flutter.
  Future<String> makeEmergencyCall(String phoneNumber) async {
    try {
      final String trimmed = phoneNumber.replaceAll(RegExp(r'\s+'), '');
      if (trimmed.isEmpty) return "Phone number is empty";

      final String result = await platform.invokeMethod('makeCall', {
        "phone": trimmed,
      });
      return result;
    } catch (e) {
      return "Call Error: $e";
    }
  }

  void dispose() {}
}
