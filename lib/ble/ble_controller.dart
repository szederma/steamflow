// lib/ble/ble_controller.dart
export 'ble_controller_mobile.dart'
    if (dart.library.html) 'ble_controller_web.dart';
