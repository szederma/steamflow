// lib/ble/ble_controller_web.dart
// Works with flutter_web_bluetooth: ^1.1.0
// HM-10 style UUIDs + no in-app picker on web + robust reconnects.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_web_bluetooth/flutter_web_bluetooth.dart' as wb;

/// Optional: filter chooser by name
const String kDeviceNamePrefix = 'STEAMflow';

/// ---- STEAMflow Custom UUIDs (optimized for low-latency streaming) ----
const String kServiceUuid = '12340000-1234-1234-1234-123456789ABC';
const String kNotifyCharUuid = '12340001-1234-1234-1234-123456789ABC';
const String kBatteryCharUuid = '12340002-1234-1234-1234-123456789ABC';

/// Buffer safety limits
const int _kMaxBufferLenForFlush = 1024;
const int _kHardBufferCap = 4096;

enum AppBleStatus { idle, poweredOff, scanning, connecting, connected, error }

class BleReading {
  final double? leftCm;
  final double? rightCm;
  final String raw;
  const BleReading({this.leftCm, this.rightCm, this.raw = ''});

  /// Alias for leftCm as int (for backward compatibility)
  int? get d1 => leftCm?.round();

  /// Alias for rightCm as int (for backward compatibility)
  int? get d2 => rightCm?.round();
}

class BleDeviceItem {
  final String id;
  final String name;
  final int? rssi; // Not available on web
  const BleDeviceItem(this.id, this.name, this.rssi);
}

class BleController {
  BleController._();
  static final BleController I = BleController._();

  final _statusC = StreamController<AppBleStatus>.broadcast();
  AppBleStatus _status = AppBleStatus.idle;
  Stream<AppBleStatus> get statusStream => _statusC.stream;
  AppBleStatus get status => _status;

  // NOTE: On web we won't emit non-empty lists to _devicesC to avoid your in-app picker
  final _devicesC = StreamController<List<BleDeviceItem>>.broadcast();
  Stream<List<BleDeviceItem>> get devicesStream => _devicesC.stream;

  final _readingsC = StreamController<BleReading>.broadcast();
  Stream<BleReading> get readings => _readingsC.stream;

  /// Alias for readings stream (for backward compatibility)
  Stream<BleReading> get readingStream => _readingsC.stream;

  /// Store the last reading for synchronous access
  BleReading? _lastReading;
  BleReading? get lastReading => _lastReading;

  // Battery level support
  final _batteryC = StreamController<int>.broadcast();
  Stream<int> get batteryStream => _batteryC.stream;
  int _batteryLevel = -1; // -1 = unknown
  int get batteryLevel => _batteryLevel;

  final Map<String, StringBuffer> _buffers = {};

  wb.BluetoothDevice? _pickedDevice;
  wb.BluetoothCharacteristic? _notifyChar;
  wb.BluetoothCharacteristic? _batteryChar;
  StreamSubscription<ByteData>? _notifySub;
  StreamSubscription<ByteData>? _batterySub;
  StreamSubscription<bool>? _connectedSub; // Monitor device connection state
  bool _isConnecting = false;

  // ---------- Show browser chooser and AUTO-CONNECT (no in-app list) ----------
  Future<void> startScanningForPicker() async {
    // Ensure any UI that listens for "scanning" can react, but keep list empty
    _setStatus(AppBleStatus.scanning);
    _devicesC.add(const []); // keep your in-app picker hidden on web

    if (!wb.FlutterWebBluetooth.instance.isBluetoothApiSupported) {
      _setStatus(AppBleStatus.error);
      return;
    }

    try {
      final options = wb.RequestOptionsBuilder(
        [
          wb.RequestFilterBuilder(
            namePrefix: kDeviceNamePrefix, // optional
            services: [kServiceUuid], // include targeted service
          ),
        ],
        optionalServices: [kServiceUuid],
      );

      final device =
          await wb.FlutterWebBluetooth.instance.requestDevice(options);

      _pickedDevice = device;

      // Immediately connect after chooser (prevents your app picker from reopening)
      await _connectPickedDevice();
    } catch (e) {
      final msg = e.toString().toLowerCase();
      final cancelled = msg.contains('user cancelled') ||
          msg.contains('user_cancelled') ||
          msg.contains('notfounderror');

      _setStatus(cancelled ? AppBleStatus.idle : AppBleStatus.error);
      _devicesC.add(const []); // keep empty so your picker doesn't show
    }
  }

  Future<void> stopScanningForPicker() async {
    if (_status == AppBleStatus.scanning) {
      _setStatus(AppBleStatus.idle);
    }
    _devicesC.add(const []); // ensure hidden
  }

  // ---------- Explicit connect from your UI (kept for API parity) ----------
  Future<void> connectToId(String deviceId) async {
    // On web: if no device was chosen, open chooser; otherwise connect.
    if (_pickedDevice == null) {
      await startScanningForPicker();
      return;
    }
    await _connectPickedDevice();
  }

  Future<void> _connectPickedDevice() async {
    if (_pickedDevice == null) return;
    if (_isConnecting || _status == AppBleStatus.connected) return;
    _isConnecting = true;
    _setStatus(AppBleStatus.connecting);

    try {
      await _pickedDevice!.connect();

      // Subscribe to device connection state for real-time disconnect detection
      await _connectedSub?.cancel();
      _connectedSub = _pickedDevice!.connected.listen((isConnected) {
        if (!isConnected && _status == AppBleStatus.connected) {
          // Device disconnected unexpectedly - update status immediately
          print('BLE: Device disconnected unexpectedly');
          _cleanupNotification();
          _setStatus(AppBleStatus.idle);
        }
      });

      final services = await _pickedDevice!.discoverServices();
      final service = services.firstWhere(
        (s) => s.uuid.toLowerCase() == kServiceUuid.toLowerCase(),
        orElse: () => throw StateError('Service $kServiceUuid not found'),
      );

      final ch = await service.getCharacteristic(kNotifyCharUuid);
      await ch.startNotifications();

      // Cancel previous sub if any
      await _notifySub?.cancel();
      _notifyChar = ch;
      _notifySub = _notifyChar!.value.listen(
        _onValue,
        onError: (_) => _setStatus(AppBleStatus.error),
        onDone: () {
          // If the device disconnects unexpectedly, drop back to idle so user can reconnect
          _cleanupNotification();
          _setStatus(AppBleStatus.idle);
        },
      );

      // Subscribe to battery characteristic
      try {
        print('BLE: Looking for battery characteristic: $kBatteryCharUuid');
        final batCh = await service.getCharacteristic(kBatteryCharUuid);
        print('BLE: Found battery characteristic, starting notifications...');
        await batCh.startNotifications();
        await _batterySub?.cancel();
        _batteryChar = batCh;
        _batterySub = _batteryChar!.value.listen(
          _onBatteryValue,
          onError: (e) {
            print('BLE: Battery notification error: $e');
          },
        );
        print('BLE: Subscribed to battery characteristic successfully!');
      } catch (e) {
        print('BLE: Battery characteristic not available: $e');
      }

      // Keep devices list empty so your in-app picker stays hidden
      _devicesC.add(const []);
      _setStatus(AppBleStatus.connected);
    } catch (_) {
      _setStatus(AppBleStatus.error);
    } finally {
      _isConnecting = false;
    }
  }

  Future<void> disconnect() async {
    await _cleanupNotification();
    await _cleanupConnectionSub();
    try {
      _pickedDevice?.disconnect();
    } catch (_) {}

    // Clear picked device so next connect triggers chooser again (most reliable on web)
    _pickedDevice = null;
    _buffers.clear();

    _devicesC.add(const []); // keep hidden
    _setStatus(AppBleStatus.idle);
  }

  Future<void> _cleanupConnectionSub() async {
    try {
      await _connectedSub?.cancel();
    } catch (_) {}
    _connectedSub = null;
  }

  Future<void> _cleanupNotification() async {
    try {
      await _notifySub?.cancel();
    } catch (_) {}
    _notifySub = null;

    try {
      await _notifyChar?.stopNotifications();
    } catch (_) {}
    _notifyChar = null;

    // Cleanup battery subscription
    try {
      await _batterySub?.cancel();
    } catch (_) {}
    _batterySub = null;

    try {
      await _batteryChar?.stopNotifications();
    } catch (_) {}
    _batteryChar = null;
  }

  // ---------- Battery value handler ----------
  void _onBatteryValue(ByteData data) {
    final bytes = data.buffer.asUint8List();
    final chunk = utf8.decode(bytes, allowMalformed: true).trim();
    
    // Parse "BAT:percent" format
    if (chunk.toUpperCase().startsWith('BAT:')) {
      final parts = chunk.substring(4).split(':');
      if (parts.isNotEmpty) {
        final batValue = int.tryParse(parts[0].trim());
        if (batValue != null && batValue >= 0 && batValue <= 100) {
          _batteryLevel = batValue;
          _batteryC.add(batValue);
          print('BLE Battery: $batValue%');
        }
      }
    }
  }

  // ---------- Non-blocking, robust parsing ----------
  void _onValue(ByteData data) {
    final bytes = data.buffer.asUint8List();
    final chunk = utf8.decode(bytes, allowMalformed: true);

    final cid = kNotifyCharUuid.toLowerCase();
    final buf = _buffers.putIfAbsent(cid, () => StringBuffer());
    buf.write(chunk);

    // Hard cap
    if (buf.length > _kHardBufferCap) {
      final s = buf.toString();
      final tail = s.substring(s.length - _kHardBufferCap);
      _buffers[cid] = StringBuffer(tail);
    }

    _drainLines(cid);

    final curLen = _buffers[cid]!.length;
    if (curLen >= _kMaxBufferLenForFlush &&
        !_buffers[cid]!.toString().contains(RegExp(r'[\r\n]'))) {
      final raw = _buffers[cid]!.toString();
      _buffers[cid] = StringBuffer();
      _emitReadingFromLine(raw);
    }
  }

  void _drainLines(String cid) {
    while (true) {
      final s = _buffers[cid]!.toString();
      int idxN = s.indexOf('\n');
      int idxR = s.indexOf('\r');
      int idx;
      if (idxN == -1 && idxR == -1) break;
      if (idxN == -1) {
        idx = idxR;
      } else if (idxR == -1) {
        idx = idxN;
      } else {
        idx = (idxN < idxR) ? idxN : idxR;
      }

      final line = s.substring(0, idx).trim();
      final rest = s.substring(idx + 1);
      _buffers[cid] = StringBuffer(rest);
      if (line.isNotEmpty) _emitReadingFromLine(line);
    }
  }

  void _emitReadingFromLine(String line) {
    double? left;
    double? right;
    int? battery;

    // Handle both "D1:xxx D2:yyy" (space-separated) and "D1:xxx, D2:yyy" (comma-separated)
    final normalized = line.replaceAll(',', ' ').replaceAll(';', ' ').replaceAll('\t', ' ');
    final tokens = normalized.split(RegExp(r'\s+'));

    for (final tok in tokens) {
      if (tok.isEmpty) continue;
      final kv = tok.split(RegExp(r'[:=]'));
      if (kv.length != 2) continue;
      final k = kv[0].trim().toUpperCase();
      final v = double.tryParse(kv[1].trim());
      if (v == null) continue;
      // Convert mm to cm (divide by 10)
      if (k == 'D1') left = v / 10.0;
      if (k == 'D2') right = v / 10.0;
      // Battery level (BAT:xx format, value is percentage 0-100)
      if (k == 'BAT') battery = v.toInt().clamp(0, 100);
    }

    // Update battery level if received
    if (battery != null) {
      _batteryLevel = battery;
      _batteryC.add(battery);
      print('BLE Battery (Web): $battery%');
      return; // Battery-only message, don't emit as reading
    }

    // Debug output
    print('BLE Received (Web): "$line" -> Left: ${left?.toStringAsFixed(1)}cm, Right: ${right?.toStringAsFixed(1)}cm');

    final reading = BleReading(leftCm: left, rightCm: right, raw: line);
    _lastReading = reading;
    _readingsC.add(reading);
  }

  void _setStatus(AppBleStatus s) {
    _status = s;
    _statusC.add(s);
  }
}
