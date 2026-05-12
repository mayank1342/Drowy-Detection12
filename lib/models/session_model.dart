class SessionModel {
  final String date;
  final int durationSeconds;
  final int alerts;

  SessionModel({
    required this.date,
    required this.durationSeconds,
    required this.alerts,
  });

  Map<String, dynamic> toJson() => {
    'date': date,
    'durationSeconds': durationSeconds,
    'alerts': alerts,
  };

  factory SessionModel.fromJson(Map<String, dynamic> json) => SessionModel(
    date: json['date'] as String,
    durationSeconds: json['durationSeconds'] as int,
    alerts: json['alerts'] as int,
  );
}
