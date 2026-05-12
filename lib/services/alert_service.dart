import 'package:audioplayers/audioplayers.dart';
import 'package:vibration/vibration.dart';
import 'package:flutter/foundation.dart';

class AlertService {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isAlerting = false;
  String _currentSource = '';

  AlertService() {
    _init();
  }

  Future<void> _init() async {
    try {
      // Pre-load the primary alert source
      await _audioPlayer.setSource(AssetSource('alert.mp3'));
      await _audioPlayer.setVolume(1.0);
    } catch (e) {
      debugPrint("AlertService init error: $e");
    }
  }

  /// Triggers the drowsiness alert (looping)
  Future<void> triggerAlert() async {
    if (_isAlerting && _currentSource == 'alert.mp3') return;
    
    _isAlerting = true;
    _currentSource = 'alert.mp3';
    
    try {
      if (await Vibration.hasVibrator() == true) {
        Vibration.vibrate(pattern: [0, 500, 200, 500], repeat: 0); // Looping vibration
      }
      
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.play(AssetSource('alert.mp3'));
    } catch (e) {
      debugPrint("Drowsiness alert error: $e");
    }
  }

  /// Plays a short speed alert sound using the specialized speed sound
  Future<void> playSpeedAlert() async {
    try {
      // If already alerting for drowsiness, don't interrupt
      if (_isAlerting) return;

      await _audioPlayer.setReleaseMode(ReleaseMode.release);
      await _audioPlayer.play(AssetSource('speed.mp3'));
    } catch (e) {
      debugPrint("Speed alert error: $e");
    }
  }

  Future<void> stopAlert() async {
    _isAlerting = false;
    _currentSource = '';
    
    try {
      await _audioPlayer.stop();
      Vibration.cancel();
    } catch (_) {}
  }

  void dispose() {
    _audioPlayer.dispose();
  }
}
