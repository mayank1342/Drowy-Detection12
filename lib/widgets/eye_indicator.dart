import 'package:flutter/material.dart';

class EyeIndicator extends StatelessWidget {
  final String label;
  final double probability;

  const EyeIndicator({super.key, required this.label, required this.probability});

  @override
  Widget build(BuildContext context) {
    bool isOpen = probability >= 0.4;
    Color statusColor = isOpen ? const Color(0xFF00E5C0) : Colors.redAccent;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                label.contains("LEFT") ? Icons.remove_red_eye_outlined : Icons.remove_red_eye, 
                color: Colors.white54, 
                size: 16
              ),
              const SizedBox(width: 6),
              Text(
                label, 
                style: const TextStyle(
                  color: Colors.white54, 
                  fontSize: 12, 
                  fontWeight: FontWeight.w600, 
                  letterSpacing: 1.0
                )
              ),
            ],
          ),
          const SizedBox(height: 8),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 50,
                height: 50,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: probability),
                  duration: const Duration(milliseconds: 300),
                  builder: (context, value, _) => CircularProgressIndicator(
                    value: value,
                    strokeWidth: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                    color: statusColor,
                    strokeCap: StrokeCap.round,
                  ),
                ),
              ),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 300),
                style: TextStyle(
                  color: statusColor,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
                child: Text("${(probability * 100).toStringAsFixed(0)}%"),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              isOpen ? "OPEN" : "CLOSED",
              style: TextStyle(
                color: statusColor,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
              ),
            ),
          )
        ],
      ),
    );
  }
}
