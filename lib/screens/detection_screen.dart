import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../services/camera_service.dart';
import '../services/detection_service.dart';
import '../services/seatbelt_service.dart';
import '../services/alert_service.dart';
import '../services/location_service.dart';
import '../services/sms_service.dart';
import '../services/call_service.dart';
import '../widgets/eye_indicator.dart';
import '../widgets/status_banner.dart';
import '../models/session_model.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_tts/flutter_tts.dart';

class DetectionScreen extends StatefulWidget {
  const DetectionScreen({super.key});

  @override
  State<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends State<DetectionScreen> {
  final CameraService _cameraService = CameraService();
  final DetectionService _detectionService = DetectionService();
  final SeatbeltService _seatbeltService = SeatbeltService();
  final AlertService _alertService = AlertService();
  final LocationService _locationService = LocationService();
  final SmsService _smsService = SmsService();
  final CallService _callService = CallService();
  final FlutterTts _flutterTts = FlutterTts();

  bool _isProcessing = false;
  bool _isDrowsy = false;
  bool _hasCameraPermission = false;
  bool _isSeatbeltSystemOn = true;
  bool _isWearingSeatbelt = false;
  bool _isPoseReady = false;  // true once pose detector has processed first frame
  int _seatbeltFrameCount = 0;
  double _currentSpeed = 0.0;
  bool _isOverSpeedLimit = false;
  int _lastSeatbeltCheckMs = 0;
  String _statusMessage = "System Active";
  
  double _leftEyeProb = 1.0;
  double _rightEyeProb = 1.0;
  int _lastSeatbeltSpeakTime = 0;
  
  int _alertCount = 0;
  int _sessionSeconds = 0;
  bool _isSessionSaved = false;
  
  Timer? _sessionTimer;
  Timer? _drowsyTimer;
  Timer? _emergencySmsTimer;
  String? _emergencyNumber;
  bool _smsSentThisIncident = false;
  
  @override
  void initState() {
    super.initState();
    _initSystem();
  }

  Future<void> _initSystem() async {
    // 1. Request Camera Permission first
    final status = await Permission.camera.request();
    
    if (status.isGranted) {
      if (mounted) setState(() => _hasCameraPermission = true);
      
      // Start camera initialization immediately
      _cameraService.initialize().then((_) {
        if (mounted) {
          setState(() {});
          _cameraService.startImageStream(_processFrame);
        }
      }).catchError((e) { debugPrint("Camera error: $e"); return null; });

      // Start session timer
      _sessionTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (mounted) setState(() => _sessionSeconds++);
      });
    } else {
      _showPermissionDialog();
      return;
    }

    // 2. Load other services in the background WITHOUT blocking the UI
    Future.microtask(() async {
      try {
        _locationService.requestPermission().then((_) => _locationService.startTracking());
        
        _locationService.speedStream.listen((speed) {
          if (mounted) {
            setState(() {
              _currentSpeed = speed;
              if (_currentSpeed >= 80.0 && !_isOverSpeedLimit) {
                _isOverSpeedLimit = true;
                _alertService.playSpeedAlert();
              } else if (_currentSpeed < 75.0) {
                _isOverSpeedLimit = false;
              }
            });
          }
        });
      } catch (e) {
        debugPrint("Location service error: $e");
      }

      try {
        await _flutterTts.setLanguage("en-US");
        await _flutterTts.setSpeechRate(0.5);
        await _flutterTts.setVolume(1.0);
        await _flutterTts.setPitch(1.0);
      } catch (e) {
        debugPrint("TTS error: $e");
      }

      // Request CALL_PHONE permission early
      try {
        await _callService.requestPermission();
      } catch (e) {
        debugPrint("Call permission error: $e");
      }

      try {
        final prefs = await SharedPreferences.getInstance();
        _emergencyNumber = prefs.getString('emergency_phone');
        // Pose detector is always ready (no model file loading needed)
        if (mounted) setState(() => _isPoseReady = true);
      } catch (e) {
        debugPrint("Background init error: $e");
      }
    });
  }

  void _showPermissionDialog() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          backgroundColor: Colors.grey.shade900,
          title: const Text("Camera Required", style: TextStyle(color: Colors.white)),
          content: const Text("This app requires the camera to detect drowsiness in real-time.", style: TextStyle(color: Colors.white70)),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context);
              },
              child: const Text("OK", style: TextStyle(color: Colors.redAccent)),
            )
          ],
        )
      );
    });
  }

  Future<void> _processFrame(CameraImage image) async {
    if (_isProcessing) return;
    _isProcessing = true;

    // ── Seatbelt detection via Pose Detection (every 700ms) ──────────────
    final now2 = DateTime.now().millisecondsSinceEpoch;
    if (_isPoseReady && _isSeatbeltSystemOn && now2 - _lastSeatbeltCheckMs > 700) {
      _lastSeatbeltCheckMs = now2;
      try {
        final sensorOrientation =
            _cameraService.controller?.description.sensorOrientation ?? 270;
        final beltOn = await _seatbeltService.isSeatbeltOn(image, sensorOrientation);
        _seatbeltFrameCount++;
        if (_seatbeltFrameCount >= 3) {
          // Only update state after a few frames to avoid flicker
          if (mounted && _isWearingSeatbelt != beltOn) {
            final ts = DateTime.now().millisecondsSinceEpoch;
            if (ts - _lastSeatbeltSpeakTime > 6000) {
              _flutterTts.speak(
                  beltOn ? "Seatbelt detected. Thank you." : "Please wear your seatbelt");
              _lastSeatbeltSpeakTime = ts;
            }
            setState(() => _isWearingSeatbelt = beltOn);
          }
        }
      } catch (e) {
        debugPrint("Seatbelt pose error: $e");
      }
    }

    try {
      final sensorOrientation = _cameraService.controller?.description.sensorOrientation ?? 270;
      final faces = await _detectionService.processCameraImage(image, sensorOrientation);
      if (faces.isEmpty) {
        if (mounted) {
          setState(() {
            _leftEyeProb = 1.0;
            _rightEyeProb = 1.0;
          });
          _resetDrowsyState();
        }
      } else {
        final face = faces.first;
        final left = face.leftEyeOpenProbability ?? 1.0;
        final right = face.rightEyeOpenProbability ?? 1.0;

        if (mounted) {
          setState(() {
            _leftEyeProb = left;
            _rightEyeProb = right;
          });
        }

        if (left < 0.5 && right < 0.5) {
          // Increase drowsy duration
          _drowsyTimer ??= Timer(const Duration(milliseconds: 400), () {
            if (mounted && !_isDrowsy) {
              setState(() {
                _isDrowsy = true;
                _alertCount++; // Count only once per incident
              });
              _alertService.triggerAlert();
              
              // Start emergency SMS + Call timer if not already sent
              if (!_smsSentThisIncident && _emergencyNumber != null && _emergencyNumber!.isNotEmpty) {
                _emergencySmsTimer ??= Timer(const Duration(seconds: 8), () async {
                  if (mounted) setState(() => _statusMessage = "Sending SMS & Calling...");

                  // Send trilingual SMS
                  final smsResult = await _smsService.sendEmergencySms(_emergencyNumber!);

                  // Make direct emergency call (runs parallel to SMS)
                  _callService.makeEmergencyCall(_emergencyNumber!);

                  _smsSentThisIncident = true;
                  if (mounted) {
                    setState(() => _statusMessage = "SMS: $smsResult | Call placed");
                    // Capture messenger before async gap to avoid context warning
                    final messenger = ScaffoldMessenger.of(context);
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text("SMS: $smsResult  |  Emergency call placed!"),
                        backgroundColor: smsResult == "Sent" ? Colors.green : Colors.red,
                        duration: const Duration(seconds: 10),
                      ),
                    );
                  }
                });
              }
            }
          });
        } else if (left > 0.7 || right > 0.7) {
          // Eyes clearly open, reset state
          _resetDrowsyState();
        }
      }
    } catch (e) {
      // Ignored for frame skipping
    } finally {
      if (mounted) {
        _isProcessing = false;
      }
    }
  }

  void _resetDrowsyState() {
    _drowsyTimer?.cancel();
    _drowsyTimer = null;
    _emergencySmsTimer?.cancel();
    _emergencySmsTimer = null;
    _smsSentThisIncident = false; // Reset for next incident
    if (_isDrowsy) {
      if (mounted) setState(() => _isDrowsy = false);
      _alertService.stopAlert();
    }
  }

  Future<void> _saveSession() async {
    if (_isSessionSaved) return;
    _isSessionSaved = true;
    
    final prefs = await SharedPreferences.getInstance();
    
    int sessionCount = prefs.getInt('session_count') ?? 0;
    int totalAlerts = prefs.getInt('total_alerts') ?? 0;
    
    sessionCount++;
    totalAlerts += _alertCount;
    
    final dateStr = DateTime.now().toIso8601String().split('T').first;
    
    await prefs.setInt('session_count', sessionCount);
    await prefs.setInt('total_alerts', totalAlerts);
    await prefs.setString('last_session_date', dateStr);
    await prefs.setInt('last_session_duration', _sessionSeconds);
    await prefs.setInt('last_session_alerts', _alertCount);
    
    List<String> history = prefs.getStringList('history_sessions') ?? [];
    final session = SessionModel(date: dateStr, durationSeconds: _sessionSeconds, alerts: _alertCount);
    history.add(jsonEncode(session.toJson()));
    await prefs.setStringList('history_sessions', history);
  }

  @override
  void dispose() {
    _sessionTimer?.cancel();
    _drowsyTimer?.cancel();
    _cameraService.stopImageStream();
    _cameraService.dispose();
    _detectionService.dispose();
    _seatbeltService.dispose();
    _alertService.dispose();
    _locationService.dispose();
    _callService.dispose();
    _flutterTts.stop();
    _saveSession();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasCameraPermission) {
      return const Scaffold(
        backgroundColor: Color(0xFF0B0F19),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Color(0xFF00E5C0)),
              SizedBox(height: 16),
              Text("Awaiting Camera Permission...", style: TextStyle(color: Colors.white54)),
            ],
          ),
        ),
      );
    }

    String timeStr = '${(_sessionSeconds ~/ 60).toString().padLeft(2, '0')}:${(_sessionSeconds % 60).toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: const Color(0xFF0B0F19),
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.8),
            radius: 1.5,
            colors: [
              Color(0xFF152A38),
              Color(0xFF0B0F19),
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // 1. Top Status Banner
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                child: StatusBanner(isDrowsy: _isDrowsy),
              ),
              
              // 2. Camera HUD View
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Camera Frame
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _isDrowsy ? Colors.redAccent : const Color(0xFF00E5C0).withValues(alpha: 0.3),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _isDrowsy 
                                  ? Colors.red.withValues(alpha: 0.2) 
                                  : const Color(0xFF00E5C0).withValues(alpha: 0.05),
                              blurRadius: 20,
                              spreadRadius: 5,
                            )
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: _cameraService.controller != null && _cameraService.controller!.value.isInitialized
                              ? AspectRatio(
                                  aspectRatio: 1 / _cameraService.controller!.value.aspectRatio,
                                  child: CameraPreview(_cameraService.controller!),
                                )
                              : const Center(child: CircularProgressIndicator(color: Color(0xFF00E5C0))),
                        ),
                      ),
                      
                      // Status Message Overlay
                      Positioned(
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.info_outline, color: Colors.white70, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                _statusMessage,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                      ),
                      
                      // WAKE UP Overlay (Full screen red tint)
                      if (_isDrowsy)
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 80),
                                const SizedBox(height: 16),
                                Text(
                                  "WAKE UP!",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 56,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 4.0,
                                    shadows: [
                                      Shadow(blurRadius: 20, color: Colors.red.shade900, offset: const Offset(0, 0)),
                                      const Shadow(blurRadius: 10, color: Colors.black, offset: Offset(2, 4)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        
                      // Seatbelt Warning Overlay — only show after pose ready
                      if (_isPoseReady && _isSeatbeltSystemOn && !_isWearingSeatbelt && !_isDrowsy && _seatbeltFrameCount >= 3)
                        Positioned(
                          bottom: 20,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade900.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(30),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.orange.withValues(alpha: 0.5),
                                  blurRadius: 15,
                                )
                              ],
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.airline_seat_recline_normal_rounded, color: Colors.white),
                                SizedBox(width: 8),
                                Text(
                                  "WEAR SEATBELT",
                                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              
              // 3. Bottom Dashboard
              Expanded(
                flex: 4,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                    child: Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.15), width: 1.5)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white.withValues(alpha: 0.1),
                            Colors.white.withValues(alpha: 0.02),
                          ],
                        ),
                      ),
                      child: Column(
                        children: [
                      // Header: Session Time & Seatbelt Toggle
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.timer_rounded, color: Color(0xFF00E5C0), size: 18),
                                const SizedBox(width: 8),
                                Text(timeStr, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          // Seatbelt Detection Status + Toggle
                          Row(
                            children: [
                              // Detection status badge
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: (_isSeatbeltSystemOn && _isWearingSeatbelt)
                                      ? const Color(0xFF00E5C0).withValues(alpha: 0.15)
                                      : Colors.orange.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: (_isSeatbeltSystemOn && _isWearingSeatbelt)
                                        ? const Color(0xFF00E5C0)
                                        : Colors.orange,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      (_isSeatbeltSystemOn && _isWearingSeatbelt)
                                          ? Icons.check_circle_rounded
                                          : Icons.warning_amber_rounded,
                                      color: (_isSeatbeltSystemOn && _isWearingSeatbelt)
                                          ? const Color(0xFF00E5C0)
                                          : Colors.orange,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      (_isSeatbeltSystemOn && _isWearingSeatbelt)
                                          ? "BELT ON" 
                                          : "NO BELT",
                                      style: TextStyle(
                                        color: (_isSeatbeltSystemOn && _isWearingSeatbelt)
                                            ? const Color(0xFF00E5C0)
                                            : Colors.orange,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              // System toggle
                              GestureDetector(
                                onTap: () => setState(() => _isSeatbeltSystemOn = !_isSeatbeltSystemOn),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 300),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: _isSeatbeltSystemOn
                                        ? Colors.white.withValues(alpha: 0.07)
                                        : Colors.white.withValues(alpha: 0.03),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: _isSeatbeltSystemOn ? Colors.white38 : Colors.white12,
                                    ),
                                  ),
                                  child: Icon(
                                    _isSeatbeltSystemOn ? Icons.toggle_on_rounded : Icons.toggle_off_rounded,
                                    color: _isSeatbeltSystemOn ? Colors.white70 : Colors.white24,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      
                      // Metrics Row (Speed, Eyes, Alerts)
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            // Speed & Alert Column
                            Expanded(
                              flex: 3,
                              child: Column(
                                children: [
                                  Expanded(child: _buildSpeedTile()),
                                  const SizedBox(height: 8),
                                  Expanded(child: _buildAlertTile()),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Left Eye
                            Expanded(flex: 3, child: EyeIndicator(label: "LEFT EYE", probability: _leftEyeProb)),
                            const SizedBox(width: 8),
                            // Right Eye
                            Expanded(flex: 3, child: EyeIndicator(label: "RIGHT EYE", probability: _rightEyeProb)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      
                      // Stop Button
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent.shade700,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          minimumSize: const Size(double.infinity, 45),
                        ),
                        onPressed: () async {
                          final nav = Navigator.of(context);
                          await _saveSession();
                          if (mounted) nav.pop();
                        },
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.stop_circle_rounded, color: Colors.white, size: 24),
                            SizedBox(width: 8),
                            Text("STOP SESSION", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpeedTile() {
    bool isSpeeding = _currentSpeed >= 80;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: isSpeeding ? Colors.redAccent.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isSpeeding ? Colors.redAccent : Colors.white12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.speed_rounded, color: isSpeeding ? Colors.redAccent : Colors.white54, size: 18),
          const SizedBox(height: 4),
          Text(
            "${_currentSpeed.toStringAsFixed(0)} km/h",
            style: TextStyle(
              color: isSpeeding ? Colors.redAccent : Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertTile() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.notifications_active_rounded, color: Colors.white54, size: 18),
          const SizedBox(height: 2),
          Text(
            "$_alertCount",
            style: const TextStyle(
              color: Colors.orangeAccent,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
