// lib/utils/web_lifecycle.dart
// Web-specific lifecycle handling for unverified account cleanup

import 'package:flutter/foundation.dart';

/// Stub for non-web platforms
void registerWebBeforeUnload(Future<void> Function() onBeforeUnload) {
  // No-op on non-web platforms
  debugPrint('Web lifecycle: Not on web platform, skipping beforeunload registration');
}

void unregisterWebBeforeUnload() {
  // No-op on non-web platforms
}
