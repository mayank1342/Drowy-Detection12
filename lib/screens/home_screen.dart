import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'detection_screen.dart';
import 'analytics_screen.dart';
import '../services/sms_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _lastDuration = 0;
  int _lastAlerts = 0;
  String _lastDate = "Never";
  final TextEditingController _phoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _lastDuration = prefs.getInt('last_session_duration') ?? 0;
      _lastAlerts = prefs.getInt('last_session_alerts') ?? 0;
      _lastDate = prefs.getString('last_session_date') ?? "Never";
      _phoneController.text = prefs.getString('emergency_phone') ?? "";
    });
  }

  Future<void> _savePhone(String val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('emergency_phone', val);
    if (val.length >= 10) {
      await SmsService().requestPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0F19), // Deep dark premium background
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.shield_moon_rounded, color: const Color(0xFF00E5C0)),
            const SizedBox(width: 10),
            const Text(
              "DrowsyGuard",
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, letterSpacing: 1.2),
            ),
          ],
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.analytics_rounded, size: 28),
            onPressed: () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen()));
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-0.8, -0.6),
            radius: 1.5,
            colors: [
              Color(0xFF152A38), // Soft teal-dark blend
              Color(0xFF0B0F19), // Deep background
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 40),
                  // App Branding
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF00E5C0).withValues(alpha: 0.1),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF00E5C0).withValues(alpha: 0.2),
                            blurRadius: 40,
                            spreadRadius: 10,
                          ),
                        ],
                      ),
                      child: const Icon(Icons.visibility_rounded, size: 80, color: Color(0xFF00E5C0)),
                    ),
                  ),
                  const SizedBox(height: 32),
                  
                  // Summary Card (Glassmorphism style)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 1.5),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white.withValues(alpha: 0.1),
                              Colors.white.withValues(alpha: 0.02),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 30,
                              offset: const Offset(0, 15),
                            )
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.history_rounded, color: Colors.white70, size: 20),
                            const SizedBox(width: 8),
                            const Text(
                              "LAST DRIVING SESSION",
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        _buildSummaryRow(Icons.calendar_today_rounded, "Date", _lastDate),
                        const Divider(color: Colors.white12, height: 24),
                        _buildSummaryRow(Icons.timer_rounded, "Duration", "${_lastDuration}s"),
                        const Divider(color: Colors.white12, height: 24),
                        _buildSummaryRow(
                          Icons.warning_rounded,
                          "Alerts",
                          "$_lastAlerts",
                          valueColor: _lastAlerts > 0 ? Colors.redAccent : const Color(0xFF00E5C0),
                        ),
                        ],
                      ),
                    ),
                  ),
                  ),
                  const SizedBox(height: 32),

                  // Emergency Number Input
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white.withValues(alpha: 0.08),
                              Colors.white.withValues(alpha: 0.01),
                            ],
                          ),
                        ),
                        child: TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                      onChanged: _savePhone,
                      decoration: InputDecoration(
                        icon: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.emergency_rounded, color: Colors.redAccent, size: 20),
                        ),
                        labelText: "Emergency Number",
                        labelStyle: const TextStyle(color: Colors.white54, fontSize: 14),
                        border: InputBorder.none,
                        hintText: "+91 9876543210",
                        hintStyle: const TextStyle(color: Colors.white24),
                      ),
                      ),
                    ),
                  ),
                  ),
                  const SizedBox(height: 48),

                  // Start Button
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF00E5C0).withValues(alpha: 0.3),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        )
                      ],
                    ),
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF00E5C0),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      onPressed: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => const DetectionScreen()));
                        _loadSummary();
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.power_settings_new_rounded, size: 24),
                          const SizedBox(width: 12),
                          const Text(
                            "START DETECTION",
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(IconData icon, String label, String value, {Color valueColor = Colors.white}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, color: Colors.white54, size: 18),
            const SizedBox(width: 12),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 16)),
          ],
        ),
        Text(value, style: TextStyle(color: valueColor, fontSize: 16, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
