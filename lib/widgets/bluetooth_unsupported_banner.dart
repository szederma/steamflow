// lib/widgets/bluetooth_unsupported_banner.dart
import 'package:flutter/material.dart';
import '../utils/bluetooth_support_export.dart';
import '../theme/app_theme.dart';
import '../services/localization_service.dart';

/// Banner that displays when Bluetooth is not supported on the current platform
class BluetoothUnsupportedBanner extends StatelessWidget {
  const BluetoothUnsupportedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (BluetoothSupport.isSupported) {
      return const SizedBox.shrink();
    }

    final l10n = LocalizationService.instance;
    
    return Container(
      margin: const EdgeInsets.all(AppTheme.spacing16),
      padding: const EdgeInsets.all(AppTheme.spacing16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.orange.shade800.withValues(alpha:0.9),
            Colors.deepOrange.shade900.withValues(alpha:0.9),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withValues(alpha:0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha:0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.bluetooth_disabled,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.tr('bluetooth_not_available'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'LeagueSpartan',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            BluetoothSupport.unsupportedMessage,
            style: TextStyle(
              color: Colors.white.withValues(alpha:0.95),
              fontSize: 15,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.info_outline,
                  color: Colors.white,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  '${l10n.tr('currently_using')}: ${BluetoothSupport.getBrowserName()}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
