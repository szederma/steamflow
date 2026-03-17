import 'dart:async';
import 'package:flutter/material.dart';
import '../ble/ble_controller.dart';

/// A widget that displays the current battery level from the ESP32 device.
class BatteryIndicator extends StatefulWidget {
  final double iconSize;
  final bool showPercentage;
  
  const BatteryIndicator({
    super.key,
    this.iconSize = 24,
    this.showPercentage = true,
  });

  @override
  State<BatteryIndicator> createState() => _BatteryIndicatorState();
}

class _BatteryIndicatorState extends State<BatteryIndicator> {
  StreamSubscription<int>? _batterySub;
  int _batteryLevel = -1; // -1 = unknown/disabled

  @override
  void initState() {
    super.initState();
    _batteryLevel = BleController.I.batteryLevel;
    _batterySub = BleController.I.batteryStream.listen((level) {
      if (mounted) {
        setState(() => _batteryLevel = level);
      }
    });
  }

  @override
  void dispose() {
    _batterySub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Hide indicator if battery monitoring is disabled (-1)
    if (_batteryLevel < 0) {
      return const SizedBox.shrink();
    }
    
    // Handle USB/unknown (255)
    if (_batteryLevel > 100) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.power,
            size: widget.iconSize,
            color: Colors.blue,
          ),
          if (widget.showPercentage) ...[
            const SizedBox(width: 4),
            Text(
              'USB',
              style: TextStyle(
                fontSize: widget.iconSize * 0.6,
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
          ],
        ],
      );
    }
    
    final color = _getBatteryColor();
    
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          _getBatteryIcon(),
          size: widget.iconSize,
          color: color,
        ),
        if (widget.showPercentage) ...[
          const SizedBox(width: 4),
          Text(
            '$_batteryLevel%',
            style: TextStyle(
              fontSize: widget.iconSize * 0.6,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ],
    );
  }

  IconData _getBatteryIcon() {
    if (_batteryLevel < 0 || _batteryLevel > 100) return Icons.battery_unknown;
    if (_batteryLevel <= 10) return Icons.battery_alert;
    if (_batteryLevel <= 20) return Icons.battery_1_bar;
    if (_batteryLevel <= 35) return Icons.battery_2_bar;
    if (_batteryLevel <= 50) return Icons.battery_3_bar;
    if (_batteryLevel <= 65) return Icons.battery_4_bar;
    if (_batteryLevel <= 80) return Icons.battery_5_bar;
    if (_batteryLevel <= 95) return Icons.battery_6_bar;
    return Icons.battery_full;
  }

  Color _getBatteryColor() {
    if (_batteryLevel <= 10) return Colors.red;
    if (_batteryLevel <= 25) return Colors.orange;
    return Colors.green;
  }
}
