// lib/utils/web_lifecycle_web.dart
// Web-specific implementation using dart:html
// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;
import 'dart:async';
import 'package:flutter/foundation.dart';

html.EventListener? _beforeUnloadListener;
Future<void> Function()? _onBeforeUnloadCallback;

/// Register a callback to be called when the browser window is about to close
void registerWebBeforeUnload(Future<void> Function() onBeforeUnload) {
  if (!kIsWeb) return;
  
  _onBeforeUnloadCallback = onBeforeUnload;
  
  // Remove any existing listener first
  unregisterWebBeforeUnload();
  
  _beforeUnloadListener = (html.Event event) {
    debugPrint('Web lifecycle: beforeunload triggered');
    
    // Call the cleanup function synchronously to try to complete before page closes
    // Note: This is best-effort - browser may not wait for async operations
    _onBeforeUnloadCallback?.call();
    
    // For extra safety, also use sendBeacon if available to notify server
    // But since we don't have a server endpoint, we rely on client-side deletion
  };
  
  html.window.addEventListener('beforeunload', _beforeUnloadListener!);
  
  // Also listen for visibility change to hidden (tab close, navigation away)
  html.document.addEventListener('visibilitychange', (event) {
    if (html.document.visibilityState == 'hidden') {
      debugPrint('Web lifecycle: visibility changed to hidden');
      _onBeforeUnloadCallback?.call();
    }
  });
  
  // Also listen for pagehide which fires when navigating away
  html.window.addEventListener('pagehide', (event) {
    debugPrint('Web lifecycle: pagehide triggered');
    _onBeforeUnloadCallback?.call();
  });
  
  debugPrint('Web lifecycle: beforeunload listener registered');
}

void unregisterWebBeforeUnload() {
  if (_beforeUnloadListener != null) {
    html.window.removeEventListener('beforeunload', _beforeUnloadListener!);
    _beforeUnloadListener = null;
  }
  _onBeforeUnloadCallback = null;
}
