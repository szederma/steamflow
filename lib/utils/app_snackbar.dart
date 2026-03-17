// lib/utils/app_snackbar.dart
import 'package:flutter/material.dart';
import 'constants.dart';

/// Professional snackbar utility for consistent notifications
class AppSnackBar {
  AppSnackBar._();

  static void show(
    BuildContext context,
    String message, {
    SnackBarType type = SnackBarType.info,
    Duration? duration,
    SnackBarAction? action,
  }) {
    final color = _getColorForType(type);
    final icon = _getIconForType(type);

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: color,
        duration: duration ?? const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(16),
        action: action,
        elevation: 8,
      ),
    );
  }

  static void success(BuildContext context, String message,
      {SnackBarAction? action}) {
    show(context, message, type: SnackBarType.success, action: action);
  }

  static void error(BuildContext context, String message,
      {SnackBarAction? action}) {
    show(context, message, type: SnackBarType.error, action: action);
  }

  static void warning(BuildContext context, String message,
      {SnackBarAction? action}) {
    show(context, message, type: SnackBarType.warning, action: action);
  }

  static void info(BuildContext context, String message,
      {SnackBarAction? action}) {
    show(context, message, type: SnackBarType.info, action: action);
  }

  static Color _getColorForType(SnackBarType type) {
    return switch (type) {
      SnackBarType.success => AppColors.successGreen,
      SnackBarType.error => AppColors.error,
      SnackBarType.warning => AppColors.warningOrange,
      SnackBarType.info => AppColors.infoBlue,
    };
  }

  static IconData _getIconForType(SnackBarType type) {
    return switch (type) {
      SnackBarType.success => Icons.check_circle_rounded,
      SnackBarType.error => Icons.error_rounded,
      SnackBarType.warning => Icons.warning_rounded,
      SnackBarType.info => Icons.info_rounded,
    };
  }
}

enum SnackBarType {
  success,
  error,
  warning,
  info,
}
