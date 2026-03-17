import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../ble/ble_controller.dart';
import '../utils/bluetooth_support_export.dart';
import '../services/localization_service.dart';

Future<void> showDevicePicker(BuildContext context) async {
  final l10n = LocalizationService.instance;
  
  // Check if Bluetooth is supported on this platform
  if (!BluetoothSupport.isSupported) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.tr('bluetooth_not_available_browser'),
          ),
          backgroundColor: Colors.orange.shade800,
          duration: const Duration(seconds: 4),
        ),
      );
    }
    return;
  }

  // On web: use the browser's chooser and do NOT show our in-app picker.
  if (kIsWeb) {
    await BleController.I.startScanningForPicker();
    return;
  }

  // Add haptic feedback
  await HapticFeedback.mediumImpact();

  await BleController.I.startScanningForPicker();

  await showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: false,
    barrierColor: Colors.black.withValues(alpha:0.6),
    isDismissible: true,
    enableDrag: true,
    builder: (_) {
      final color = Theme.of(context).colorScheme;
      final l10n = LocalizationService.instance;
      return _GlassPanel(
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20, top: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha:0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Title section
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        color.primary.withValues(alpha:0.3),
                        color.primary.withValues(alpha:0.15),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.bluetooth_searching_rounded,
                    color: color.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('select_device'),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.tr('scanning_for_devices'),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha:0.6),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: StreamBuilder<List<BleDeviceItem>>(
                stream: BleController.I.devicesStream,
                initialData: const [],
                builder: (context, snap) {
                  final items = snap.data ?? const [];
                  if (items.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 48,
                            height: 48,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(color.primary),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            l10n.tr('searching_for_devices'),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha:0.7),
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.tr('make_sure_bluetooth_enabled'),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha:0.5),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => Divider(
                      color: Colors.white.withValues(alpha:0.06),
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                    ),
                    itemBuilder: (context, i) {
                      final d = items[i];
                      return _DeviceTile(
                        name: d.name,
                        id: d.id,
                        rssi: d.rssi ?? 0,
                        onTap: () async {
                          await HapticFeedback.lightImpact();
                          Navigator.of(context).pop();
                          await BleController.I.connectToId(d.id);
                        },
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
              },
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                side: BorderSide(color: Colors.white.withValues(alpha:0.2)),
              ),
              child: Text(
                l10n.tr('cancel'),
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  await BleController.I.stopScanningForPicker();
}

class _GlassPanel extends StatelessWidget {
  final Widget child;
  final double height;
  const _GlassPanel({required this.child, required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF1A1A1C).withValues(alpha:0.95),
            const Color(0xFF0F0F11).withValues(alpha:0.98),
          ],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(
          color: Colors.white.withValues(alpha:0.1),
          width: 1,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: child,
    );
  }
}

class _DeviceTile extends StatefulWidget {
  final String name;
  final String id;
  final int rssi;
  final VoidCallback onTap;

  const _DeviceTile({
    required this.name,
    required this.id,
    required this.rssi,
    required this.onTap,
  });

  @override
  State<_DeviceTile> createState() => _DeviceTileState();
}

class _DeviceTileState extends State<_DeviceTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final level = (widget.rssi <= -90)
        ? 0
        : (widget.rssi <= -75)
            ? 1
            : (widget.rssi <= -60)
                ? 2
                : 3;

    final signalStrength = switch (level) {
      3 => l10n.tr('signal_excellent'),
      2 => l10n.tr('signal_good'),
      1 => l10n.tr('signal_fair'),
      _ => l10n.tr('signal_weak'),
    };

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        decoration: BoxDecoration(
          color: _isHovered
              ? Colors.white.withValues(alpha:0.06)
              : Colors.white.withValues(alpha:0.03),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _isHovered
                ? const Color(0xFF4A90FF).withValues(alpha:0.3)
                : Colors.white.withValues(alpha:0.08),
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4A90FF).withValues(alpha:0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.bluetooth_rounded,
                      color: Color(0xFF4A90FF),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Text(
                              signalStrength,
                              style: TextStyle(
                                color: level >= 2
                                    ? const Color(0xFF4CAF50)
                                    : level == 1
                                        ? Colors.orange
                                        : Colors.red.shade300,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              ' • ${widget.rssi} dBm',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha:0.5),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(4, (i) {
                      final active = i <= level;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                          height: 10 + i * 4.5,
                          width: 5,
                          decoration: BoxDecoration(
                            gradient: active
                                ? LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      const Color(0xFF4A90FF).withValues(alpha:0.8),
                                      const Color(0xFF4A90FF),
                                    ],
                                  )
                                : null,
                            color:
                                active ? null : Colors.white.withValues(alpha:0.15),
                            borderRadius: BorderRadius.circular(2.5),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
