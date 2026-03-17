// lib/utils/bluetooth_support_stub.dart

/// Checks if the current platform/browser supports Bluetooth
class BluetoothSupport {
  /// Check if Bluetooth is supported on the current platform
  static bool get isSupported => true; // Native platforms always support BLE

  /// Get the reason why Bluetooth is not supported
  static String get unsupportedReason => '';

  /// Detailed message about unsupported platform
  static String get unsupportedMessage => '';

  /// Get browser name for display
  static String getBrowserName() => 'Native App';
}
