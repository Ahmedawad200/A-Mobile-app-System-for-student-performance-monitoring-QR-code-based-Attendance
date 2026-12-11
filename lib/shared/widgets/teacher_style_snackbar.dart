import 'package:flutter/material.dart';

/// Styled snackbar for teacher app messages.
/// - Success (isError=false, isSuccess=true): green gradient + check icon
/// - Error   (isError=true):                  red gradient + error icon
/// - Warning (default):                       orange gradient + cloud_off icon
///
/// Note: [isError] takes priority over [isSuccess] if both are mistakenly passed.
/// An [ArgumentError] is thrown at runtime in both debug and release builds.
class TeacherStyleSnackBarContent extends StatelessWidget {
  final String message;
  final String? subtitle;
  final bool isError;
  final bool isSuccess;

  const TeacherStyleSnackBarContent({
    super.key,
    required this.message,
    this.subtitle,
    this.isError = false,
    this.isSuccess = false,
  });

  static const _orangeGradient = [Color(0xFFFB8C00), Color(0xFFE65100)];
  static const _greenGradient  = [Color(0xFF43A047), Color(0xFF2E7D32)];
  static const _redGradient    = [Color(0xFFE53935), Color(0xFFB71C1C)];

  @override
  Widget build(BuildContext context) {
    // Runtime guard — fires in both debug AND release builds.
    if (isError && isSuccess) {
      throw ArgumentError(
        'TeacherStyleSnackBarContent: isError and isSuccess cannot both be true.',
      );
    }

    // isError takes explicit priority over isSuccess.
    final bool effectiveSuccess = isSuccess && !isError;

    final colors = effectiveSuccess
        ? _greenGradient
        : isError
        ? _redGradient
        : _orangeGradient;

    final shadowColor = effectiveSuccess
        ? Colors.green
        : isError
        ? Colors.red
        : Colors.orange;

    final icon = effectiveSuccess
        ? Icons.check_circle_outline_rounded
        : isError
        ? Icons.error_outline_rounded
        : Icons.cloud_off_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: shadowColor.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withOpacity(0.9),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows a SnackBar in teacher app style.
/// Pass [isSuccess]=true for green, [isError]=true for red, neither for orange.
///
/// Throws [ArgumentError] at runtime if both [isError] and [isSuccess] are true.
void showTeacherStyleSnackBar(
    BuildContext context,
    String message, {
      String? subtitle,
      bool isError = false,
      bool isSuccess = false,
      Duration duration = const Duration(seconds: 3),
    }) {
  // Runtime guard — fires in both debug AND release builds.
  if (isError && isSuccess) {
    throw ArgumentError(
      'showTeacherStyleSnackBar: isError and isSuccess cannot both be true.',
    );
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: TeacherStyleSnackBarContent(
        message: message,
        subtitle: subtitle,
        isError: isError,
        isSuccess: isSuccess,
      ),
      backgroundColor: Colors.transparent,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.all(16),
      duration: duration,
      padding: EdgeInsets.zero,
    ),
  );
}