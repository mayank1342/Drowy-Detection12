import 'package:flutter/material.dart';

class StatusBanner extends StatelessWidget {
  final bool isDrowsy;

  const StatusBanner({super.key, required this.isDrowsy});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
      decoration: BoxDecoration(
        color: isDrowsy 
            ? Colors.redAccent.withValues(alpha: 0.15)
            : const Color(0xFF00E5C0).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDrowsy ? Colors.redAccent.withValues(alpha: 0.6) : const Color(0xFF00E5C0).withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDrowsy ? Colors.red : const Color(0xFF00E5C0)).withValues(alpha: isDrowsy ? 0.3 : 0.15),
            blurRadius: 20,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (Widget child, Animation<double> animation) {
          return FadeTransition(
            opacity: animation, 
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(animation),
              child: child,
            ),
          );
        },
        child: Row(
          key: ValueKey<bool>(isDrowsy),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isDrowsy ? Icons.warning_rounded : Icons.check_circle_outline_rounded,
              color: isDrowsy ? Colors.redAccent : const Color(0xFF00E5C0),
              size: 24,
            ),
            const SizedBox(width: 12),
            Text(
              isDrowsy ? "ALERT: DROWSINESS DETECTED" : "SYSTEM ACTIVE: SAFE",
              style: TextStyle(
                color: isDrowsy ? Colors.redAccent : const Color(0xFF00E5C0),
                fontWeight: FontWeight.w800,
                fontSize: 16,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
