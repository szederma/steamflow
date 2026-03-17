// lib/ble/ble_controller.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart' as frb;
import 'package:permission_handler/permission_handler.dart';

/// Filter for the device picker
const String kDeviceNamePrefix = 'STEAMflow';

/// Custom STEAMflow BLE Service UUID (optimized for low-latency streaming)
const String kSteamflowServiceUuid = '12340000-1234-1234-1234-123456789abc';
const String kSteamflowCharUuid = '12340001-1234-1234-1234-123456789abc';
const String kBatteryCharUuid = '12340002-1234-1234-1234-123456789abc';

/// App-level BLE status (avoid name clash with plugin)
enum AppBleStatus { idle, poweredOff, scanning, connecting, connected, error }

class BleReading {
  final double? leftCm; // from D1
  final double? rightCm; // from D2
  final String raw; // the full raw line received
  const BleReading({this.leftCm, this.rightCm, required this.raw});

  /// Alias for leftCm as int (for backward compatibility)
  int? get d1 => leftCm?.round();

  /// Alias for rightCm as int (for backward compatibility)
  int? get d2 => rightCm?.round();
}

class BleDeviceItem {
  final String id;
  final String name;
  final int? rssi;
  const BleDeviceItem(this.id, this.name, this.rssi);
}

class BleController {
  BleController._();
  static final BleController I = BleController._();

  final frb.FlutterReactiveBle _ble = frb.FlutterReactiveBle();

  AppBleStatus _status = AppBleStatus.idle;
  AppBleStatus get status => _status;
  final _statusC = StreamController<AppBleStatus>.broadcast();
  Stream<AppBleStatus> get statusStream => _statusC.stream;

  final _readingsC = StreamController<BleReading>.broadcast();
  Stream<BleReading> get readings => _readingsC.stream;

  /// Alias for readings stream (for backward compatibility)
  Stream<BleReading> get readingStream => _readingsC.stream;

  /// Store the last reading for synchronous access
  BleReading? _lastReading;
  BleReading? get lastReading => _lastReading;

  // Battery level stream (0-100%)
  int _batteryLevel = -1;  // -1 = unknown
  int get batteryLevel => _batteryLevel;
  final _batteryC = StreamController<int>.broadcast();
  Stream<int> get batteryStream => _batteryC.stream;

  final _devicesC = StreamController<List<BleDeviceItem>>.broadcast();
  Stream<List<BleDeviceItem>> get devicesStream => _devicesC.stream;

  // Subscriptions / state
  StreamSubscription<frb.BleStatus>? _adapterSub;
  StreamSubscription<frb.DiscoveredDevice>? _scanSub;
  StreamSubscription<frb.ConnectionStateUpdate>? _connSub;
  final List<StreamSubscription<List<int>>> _notifySubs = [];

  // We’ll keep a line buffer per characteristic ID to handle fragmented packets.
  final Map<String, StringBuffer> _buffers = {};

  // ---------- Adapter & permissions ----------
  Future<bool> _ensureReady() async {
    // Watch adapter power state once
    _adapterSub ??= _ble.statusStream.listen((s) {
      if (s == frb.BleStatus.poweredOff) {
        _setStatus(AppBleStatus.poweredOff);
      } else if (_status == AppBleStatus.poweredOff) {
        _setStatus(AppBleStatus.idle);
      }
    });

    // Android runtime permissions
    final req = <Permission>[];
    if (await Permission.bluetoothScan.isDenied) {
      req.add(Permission.bluetoothScan);
    }
    if (await Permission.bluetoothConnect.isDenied) {
      req.add(Permission.bluetoothConnect);
    }
    if (await Permission.location.isDenied) {
      req.add(Permission.location); // older Android
    }
    if (req.isNotEmpty) {
      await req.request();
    }

    // Check adapter ready
    final s = await _ble.statusStream.first;
    if (s != frb.BleStatus.ready) {
      _setStatus(AppBleStatus.poweredOff);
      return false;
    }
    return true;
  }

  // ---------- Scanning for the picker ----------
  Future<void> startScanningForPicker() async {
    if (!await _ensureReady()) return;
    _setStatus(AppBleStatus.scanning);

    final Map<String, BleDeviceItem> found = {};
    await _scanSub?.cancel();
    _scanSub = _ble.scanForDevices(
        withServices: const [], scanMode: frb.ScanMode.lowLatency).listen((d) {
      if (d.name.isEmpty) return;
      if (!d.name.startsWith(kDeviceNamePrefix)) return;
      found[d.id] = BleDeviceItem(d.id, d.name, d.rssi);
      _devicesC.add(found.values.toList()
        ..sort((a, b) => (b.rssi ?? -999).compareTo(a.rssi ?? -999)));
    }, onError: (_) {
      _setStatus(AppBleStatus.error);
      _devicesC.add(const []);
    });
  }

  Future<void> stopScanningForPicker() async {
    await _scanSub?.cancel();
    _scanSub = null;
    if (_status == AppBleStatus.scanning) _setStatus(AppBleStatus.idle);
  }

  // ---------- Connect (called by picker) ----------
  Future<void> connectToId(String deviceId) async {
    await stopScanningForPicker();
    if (!await _ensureReady()) return;

    _setStatus(AppBleStatus.connecting);

    // Cleanup previous state
    for (final s in _notifySubs) {
      await s.cancel();
    }
    _notifySubs.clear();
    await _connSub?.cancel();
    _buffers.clear();

    _connSub = _ble
        .connectToDevice(
            id: deviceId, connectionTimeout: const Duration(seconds: 12))
        .listen((update) async {
      switch (update.connectionState) {
        case frb.DeviceConnectionState.connected:
          // Ask for larger MTU (Android). Safe no-op on iOS.
          try {
            await _ble.requestMtu(deviceId: deviceId, mtu: 247);
          } catch (_) {}

          // Discover all services / characteristics and subscribe to any NOTIFY char
          await _subscribeToAllNotifies(deviceId);

          _setStatus(AppBleStatus.connected);
          break;

        case frb.DeviceConnectionState.disconnected:
          // Go idle so user can reconnect
          _setStatus(AppBleStatus.idle);
          break;

        default:
          break;
      }
    }, onError: (_) => _setStatus(AppBleStatus.error));
  }

  Future<void> disconnect() async {
    for (final s in _notifySubs) {
      await s.cancel();
    }
    _notifySubs.clear();
    await _connSub?.cancel();
    _connSub = null;
    _buffers.clear();
    _setStatus(AppBleStatus.idle);
  }

  // ---------- Subscribe to every NOTIFY characteristic ----------
  Future<void> _subscribeToAllNotifies(String deviceId) async {
    final services = await _ble.discoverServices(deviceId);
    for (final svc in services) {
      for (final ch in svc.characteristics) {
        if (ch.isNotifiable) {
          final q = frb.QualifiedCharacteristic(
            deviceId: deviceId,
            serviceId: svc.serviceId,
            characteristicId: ch.characteristicId,
          );
          // buffer key
          final key = '${svc.serviceId}_${ch.characteristicId}';
          _buffers[key] = StringBuffer();
          final sub = _ble.subscribeToCharacteristic(q).listen(
                (data) => _onChunk(key, data),
                onError: (_) => _setStatus(AppBleStatus.error),
              );
          _notifySubs.add(sub);
        }
      }
    }
  }

  // ---------- Parsing ----------
  void _onChunk(String key, List<int> bytes) {
    final chunk = const Utf8Decoder().convert(bytes);
    final buf = _buffers[key]!;
    buf.write(chunk);

    // Normalize EOLs and split; keep last partial
    final text = buf.toString().replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final parts = text.split('\n');
    buf.clear();
    if (parts.isNotEmpty && text.isNotEmpty && !text.endsWith('\n')) {
      buf.write(parts.removeLast());
    }

    for (final raw in parts) {
      final t = raw.trim();
      if (t.isEmpty) continue;
      _emitParsed(t);
    }
  }

  void _emitParsed(String line) {
    // Check for battery reading first: "BAT:xx"
    if (line.toUpperCase().startsWith('BAT:')) {
      final batValue = int.tryParse(line.substring(4).trim());
      if (batValue != null && batValue >= 0 && batValue <= 100) {
        _batteryLevel = batValue;
        _batteryC.add(batValue);
        print('BLE Battery: $batValue%');
      }
      return;
    }

    // Accept formats:
    // - "D1:123 D2:456" (space-separated, preferred - both values in one line)
    // - "D1:123, D2:456" (comma-separated)
    // - "D1:123" or "D2:456" (single value lines)
    // Arduino sends values in millimeters (mm)
    double? left, right;

    // Replace common separators with space for uniform parsing
    final normalized =
        line.replaceAll(',', ' ').replaceAll(';', ' ').replaceAll('\t', ' ');

    // Split by whitespace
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
    }

    // Debug output
    print('BLE Received: "$line" -> Left: ${left?.toStringAsFixed(1)}cm, Right: ${right?.toStringAsFixed(1)}cm');

    final reading = BleReading(leftCm: left, rightCm: right, raw: line);
    _lastReading = reading;
    _readingsC.add(reading);
  }

  // ---------- helpers ----------
  void _setStatus(AppBleStatus s) {
    _status = s;
    _statusC.add(s);
  }
}
