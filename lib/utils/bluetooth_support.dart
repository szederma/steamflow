// lib/utils/bluetooth_support.dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:html' as html show window;

/// Checks if the current platform/browser supports Bluetooth
class BluetoothSupport {
  static bool _isSupported = true;
  static String _unsupportedReason = '';

  /// Check if Bluetooth is supported on the current platform
  static bool get isSupported {
    _checkSupport();
    return _isSupported;
  }

  /// Get the reason why Bluetooth is not supported
  static String get unsupportedReason => _unsupportedReason;

  /// Detailed message about unsupported platform
  static String get unsupportedMessage {
    if (_isSupported) return '';
    return 'Bluetooth connection is not available on $_unsupportedReason. '
        'Please use a supported platform:\n\n'
        '✅ Native App: iOS, Android\n'
        '✅ Web: Chrome, Edge, Opera (Desktop & Android)\n\n'
        '❌ Not supported: Safari, Firefox, iOS browsers';
  }

  static void _checkSupport() {
    // Reset state before checking
    _isSupported = true;
    _unsupportedReason = '';

    if (!kIsWeb) {
      // Native mobile/desktop - always supported
      return;
    }

    // Web platform - check browser support
    try {
      final userAgent = html.window.navigator.userAgent.toLowerCase();

      // Check for iOS (iPhone, iPad, iPod)
      if (userAgent.contains('iphone') ||
          userAgent.contains('ipad') ||
          userAgent.contains('ipod')) {
        _isSupported = false;
        _unsupportedReason = 'iOS browsers (Safari, Chrome, etc.)';
        return;
      }

      // Check for Firefox
      if (userAgent.contains('firefox')) {
        _isSupported = false;
        _unsupportedReason = 'Firefox';
        return;
      }

      // Check for Safari (but not Chrome on Mac)
      if (userAgent.contains('safari') &&
          !userAgent.contains('chrome') &&
          !userAgent.contains('chromium')) {
        _isSupported = false;
        _unsupportedReason = 'Safari';
        return;
      }

      // If we get here, it's likely a supported browser (Chrome, Edge, Opera)
      _isSupported = true;
      _unsupportedReason = '';
    } catch (e) {
      // If we can't detect, assume it's supported (Chrome/Edge on desktop should work)
      _isSupported = true;
      _unsupportedReason = '';
    }
  }

  /// Get browser name for display
  static String getBrowserName() {
    if (!kIsWeb) return 'Native App';

    try {
      final userAgent = html.window.navigator.userAgent.toLowerCase();

      if (userAgent.contains('edg')) return 'Edge';
      if (userAgent.contains('chrome')) return 'Chrome';
      if (userAgent.contains('firefox')) return 'Firefox';
      if (userAgent.contains('safari')) return 'Safari';
      if (userAgent.contains('opera')) return 'Opera';

      return 'Unknown Browser';
    } catch (e) {
      return 'Unknown';
    }
  }
}
