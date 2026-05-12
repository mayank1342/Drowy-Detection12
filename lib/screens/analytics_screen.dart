import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/session_model.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _totalSessions = 0;
  int _totalAlerts = 0;
  List<SessionModel> _history = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _totalSessions = prefs.getInt('session_count') ?? 0;
      _totalAlerts = prefs.getInt('total_alerts') ?? 0;
      
      final historyStrings = prefs.getStringList('history_sessions') ?? [];
      _history = historyStrings.map((str) => SessionModel.fromJson(jsonDecode(str))).toList();
      _history = _history.reversed.toList(); // Newest first
    });
  }

  @override
  Widget build(BuildContext context) {
    double avgAlerts = _totalSessions > 0 ? (_totalAlerts / _totalSessions) : 0;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text("Analytics", style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildMetricTile("Sessions", "$_totalSessions"),
                _buildMetricTile("Total Alerts", "$_totalAlerts"),
                _buildMetricTile("Avg Alerts", avgAlerts.toStringAsFixed(1)),
              ],
            ),
            const SizedBox(height: 24),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text("History", style: TextStyle(color: Color(0xFF00E5C0), fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: _history.length,
                itemBuilder: (context, index) {
                  final session = _history[index];
                  return Card(
                    color: Colors.grey.shade900,
                    child: ListTile(
                      title: Text(session.date, style: const TextStyle(color: Colors.white)),
                      subtitle: Text("Duration: ${session.durationSeconds}s", style: const TextStyle(color: Colors.white70)),
                      trailing: Text("${session.alerts} Alerts", style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(String label, String value) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14)),
      ],
    );
  }
}
