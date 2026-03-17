# steamflow

Interactive STEAM learning app that transforms distance measurements into music through Bluetooth-connected sensors.

## Bluetooth Support

### ✅ Supported Platforms

**Mobile (Native Apps)**
- Android 5.0+ (API 21+) - Full Bluetooth LE support
- iOS 10.0+ - Full Bluetooth LE support

**Web Browsers**
- Chrome 56+ (Desktop & Android)
- Edge 79+ (Desktop & Android)
- Opera 43+ (Desktop & Android)
- Samsung Internet 6.0+

### ❌ Not Supported

**Web Browsers**
- Safari (macOS & iOS) - Web Bluetooth not implemented by Apple
- Firefox (all platforms) - Web Bluetooth not implemented
- All browsers on iOS (Chrome, Edge, Firefox) - Required to use Safari's WebKit engine
- Internet Explorer

**Note:** On unsupported browsers, the app will display a warning banner explaining the limitation and suggesting alternatives.

### Technical Implementation

The app uses:
- `flutter_reactive_ble` for native mobile platforms
- `flutter_web_bluetooth` for web platforms (where supported)
- Automatic platform detection with user-friendly warnings for unsupported environments

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
