// lib/utils/constants.dart
import 'package:flutter/material.dart';

/// App-wide constants and configuration values
class AppConstants {
  AppConstants._();

  // App Information
  static const String appName = 'STEAMflow';
  static const String appVersion = '1.0.0';
  static const String appDescription =
      'Interactive STEAM learning app that transforms distance measurements into music through Bluetooth-connected sensors';

  // BLE Configuration
  static const String bleDeviceName = 'STEAMflow';
  static const Duration scanTimeout = Duration(seconds: 15);
  static const Duration connectionTimeout = Duration(seconds: 10);

  // Animation Durations
  static const Duration splashDuration = Duration(milliseconds: 800);
  static const Duration pageFadeDuration = Duration(milliseconds: 500);
  static const Duration buttonPressDuration = Duration(milliseconds: 150);
  static const Duration shortAnimation = Duration(milliseconds: 250);
  static const Duration mediumAnimation = Duration(milliseconds: 400);
  static const Duration longAnimation = Duration(milliseconds: 600);

  // Layout Constants
  static const double maxContentWidth = 900.0;
  static const double defaultPadding = 20.0;
  static const double cardPadding = 18.0;
  static const double smallPadding = 12.0;
  static const double tinyPadding = 8.0;

  static const double defaultBorderRadius = 16.0;
  static const double smallBorderRadius = 12.0;
  static const double largeBorderRadius = 20.0;

  // Spacing
  static const double spacingXS = 4.0;
  static const double spacingS = 8.0;
  static const double spacingM = 16.0;
  static const double spacingL = 24.0;
  static const double spacingXL = 32.0;

  // Icon Sizes
  static const double iconSizeSmall = 20.0;
  static const double iconSizeMedium = 24.0;
  static const double iconSizeLarge = 32.0;
  static const double iconSizeXLarge = 48.0;

  // App Bar
  static const double appBarHeight = 70.0;

  // Messages
  static const String connectionSuccess = 'Successfully connected to device';
  static const String connectionFailed = 'Failed to connect. Please try again.';
  static const String disconnectionSuccess = 'Device disconnected';
  static const String scanningMessage = 'Scanning for devices...';
  static const String noDevicesFound = 'No devices found nearby';

  // Error Messages
  static const String errorGeneric = 'An unexpected error occurred';
  static const String errorBluetooth = 'Bluetooth is not available';
  static const String errorPermission = 'Required permissions not granted';
  static const String errorNetwork = 'Network connection error';

  // Authentication
  static const String signInPrompt =
      'Sign in to save your data and access advanced features';
  static const String signInSuccess = 'Successfully signed in';
  static const String signOutSuccess = 'Successfully signed out';
}

/// Color constants for consistent theming
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF4A90FF); // Pure blue
  static const Color secondary = Color(0xFF8B9FFF); // Light blue accent
  static const Color surface = Color(0xFF121212); // Dark background
  static const Color background = Color(0xFF0A0A0A); // Slightly darker
  static const Color error = Color(0xFFFF5252);

  static const Color successGreen = Color(0xFF4CAF50);
  static const Color warningOrange = Color(0xFFFF9800);
  static const Color infoBlue = Color(0xFF5B9EFF);

  static const Color cardBackground = Color(0xFF1E1E1E);
  static const Color divider = Color(0xFF2A2A2A);

  // Gradients
  static const List<Color> primaryGradient = [
    Color(0xFF4A90FF), // Pure blue
    Color(0xFF8B9FFF), // Light blue accent
  ];

  static const List<Color> surfaceGradient = [
    Color(0xFF1E1E1E),
    Color(0xFF121212),
  ];
}

/// Text style constants
class AppTextStyles {
  AppTextStyles._();

  static const TextStyle splashTitle = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w900,
    letterSpacing: -0.5,
    color: Colors.white,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w700,
    color: Colors.white,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  static TextStyle bodySecondary = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: Colors.white.withValues(alpha:0.7),
    height: 1.5,
  );
}

/// Route names for navigation
class AppRoutes {
  AppRoutes._();

  static const String home = '/';
  static const String control = '/control';
  static const String learn = '/learn';
  static const String settings = '/settings';
}

/// Asset paths
class AppAssets {
  AppAssets._();

  static const String logo = 'assets/images/logo.png';
  static const String logo2 = 'assets/images/logo2.png';
  static const String appIcon = 'assets/images/app_icon.png';
  static const String logoIcon = 'assets/images/logo_icon.png';
}
