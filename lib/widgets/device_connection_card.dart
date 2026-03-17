// lib/widgets/device_connection_card.dart
// A clear, always-visible device status widget that guides users through connection

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../ble/ble_controller.dart';
import '../theme/app_theme.dart';
import 'device_picker.dart';

/// Compact device status indicator for the top of pages
class DeviceStatusIndicator extends StatelessWidget {
  final bool showConnectButton;
  
  const DeviceStatusIndicator({
    super.key,
    this.showConnectButton = true,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppBleStatus>(
      stream: BleController.I.statusStream,
      initialData: BleController.I.status,
      builder: (context, snapshot) {
        final status = snapshot.data ?? AppBleStatus.idle;
        final statusInfo = _getStatusInfo(status);
        
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: statusInfo.color.withValues(alpha:0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: statusInfo.color.withValues(alpha:0.25),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              // Status icon with animation
              _AnimatedStatusIcon(status: status, color: statusInfo.color),
              const SizedBox(width: 12),
              
              // Status text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusInfo.title,
                      style: AppTheme.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: statusInfo.color,
                      ),
                    ),
                    if (statusInfo.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        statusInfo.subtitle!,
                        style: AppTheme.caption.copyWith(
                          color: statusInfo.color.withValues(alpha:0.8),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              
              // Action button
              if (showConnectButton)
                _buildActionButton(context, status, statusInfo),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActionButton(
    BuildContext context,
    AppBleStatus status,
    _StatusInfo statusInfo,
  ) {
    switch (status) {
      case AppBleStatus.connected:
        return IconButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            BleController.I.disconnect();
          },
          icon: const Icon(Icons.link_off_rounded, size: 20),
          style: IconButton.styleFrom(
            foregroundColor: statusInfo.color,
            backgroundColor: statusInfo.color.withValues(alpha:0.15),
          ),
          tooltip: 'Disconnect',
        );
        
      case AppBleStatus.scanning:
      case AppBleStatus.connecting:
        return const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
        
      default:
        return TextButton(
          onPressed: () {
            HapticFeedback.lightImpact();
            showDevicePicker(context);
          },
          style: TextButton.styleFrom(
            foregroundColor: statusInfo.color,
            backgroundColor: statusInfo.color.withValues(alpha:0.15),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text('Connect'),
        );
    }
  }

  _StatusInfo _getStatusInfo(AppBleStatus status) {
    switch (status) {
      case AppBleStatus.connected:
        return _StatusInfo(
          title: 'Connected',
          subtitle: 'STEAMflow ready to play',
          color: AppTheme.successColor,
          icon: Icons.bluetooth_connected_rounded,
        );
        
      case AppBleStatus.scanning:
        return _StatusInfo(
          title: 'Searching...',
          subtitle: 'Looking for STEAMflow',
          color: AppTheme.primaryColor,
          icon: Icons.bluetooth_searching_rounded,
        );
        
      case AppBleStatus.connecting:
        return _StatusInfo(
          title: 'Connecting...',
          subtitle: 'Please wait',
          color: AppTheme.primaryColor,
          icon: Icons.bluetooth_rounded,
        );
        
      case AppBleStatus.poweredOff:
        return _StatusInfo(
          title: 'Bluetooth Off',
          subtitle: 'Turn on Bluetooth to connect',
          color: AppTheme.warningColor,
          icon: Icons.bluetooth_disabled_rounded,
        );
        
      case AppBleStatus.error:
        return _StatusInfo(
          title: 'Connection Failed',
          subtitle: 'Tap to retry',
          color: AppTheme.errorColor,
          icon: Icons.error_outline_rounded,
        );
        
      default:
        return _StatusInfo(
          title: 'Not Connected',
          subtitle: 'Tap to connect your STEAMflow',
          color: AppTheme.textTertiary,
          icon: Icons.bluetooth_rounded,
        );
    }
  }
}

class _StatusInfo {
  final String title;
  final String? subtitle;
  final Color color;
  final IconData icon;

  const _StatusInfo({
    required this.title,
    this.subtitle,
    required this.color,
    required this.icon,
  });
}

/// Animated status icon
class _AnimatedStatusIcon extends StatefulWidget {
  final AppBleStatus status;
  final Color color;

  const _AnimatedStatusIcon({
    required this.status,
    required this.color,
  });

  @override
  State<_AnimatedStatusIcon> createState() => _AnimatedStatusIconState();
}

class _AnimatedStatusIconState extends State<_AnimatedStatusIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _updateAnimation();
  }

  @override
  void didUpdateWidget(_AnimatedStatusIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _updateAnimation();
    }
  }

  void _updateAnimation() {
    if (widget.status == AppBleStatus.scanning ||
        widget.status == AppBleStatus.connecting) {
      _controller.repeat();
    } else {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = _getIcon();
    
    if (widget.status == AppBleStatus.scanning ||
        widget.status == AppBleStatus.connecting) {
      return AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return Transform.scale(
            scale: 1.0 + (_controller.value * 0.1),
            child: Opacity(
              opacity: 0.7 + (_controller.value * 0.3),
              child: child,
            ),
          );
        },
        child: Icon(icon, color: widget.color, size: 24),
      );
    }
    
    return Icon(icon, color: widget.color, size: 24);
  }

  IconData _getIcon() {
    switch (widget.status) {
      case AppBleStatus.connected:
        return Icons.bluetooth_connected_rounded;
      case AppBleStatus.scanning:
        return Icons.bluetooth_searching_rounded;
      case AppBleStatus.connecting:
        return Icons.bluetooth_rounded;
      case AppBleStatus.poweredOff:
        return Icons.bluetooth_disabled_rounded;
      case AppBleStatus.error:
        return Icons.error_outline_rounded;
      default:
        return Icons.bluetooth_rounded;
    }
  }
}

/// Full device connection card with guidance
class DeviceConnectionCard extends StatelessWidget {
  final bool expanded;
  
  const DeviceConnectionCard({
    super.key,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppBleStatus>(
      stream: BleController.I.statusStream,
      initialData: BleController.I.status,
      builder: (context, snapshot) {
        final status = snapshot.data ?? AppBleStatus.idle;
        
        if (status == AppBleStatus.connected && !expanded) {
          return const DeviceStatusIndicator();
        }
        
        return _ExpandedConnectionCard(status: status);
      },
    );
  }
}

class _ExpandedConnectionCard extends StatelessWidget {
  final AppBleStatus status;

  const _ExpandedConnectionCard({required this.status});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.cardBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha:0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.bluetooth_rounded,
                  color: AppTheme.primaryColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'STEAMflow Device',
                      style: AppTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _getStatusText(status),
                      style: AppTheme.bodySmall.copyWith(
                        color: _getStatusColor(status),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          
          if (status != AppBleStatus.connected) ...[
            const SizedBox(height: 16),
            const Divider(color: AppTheme.cardBorder),
            const SizedBox(height: 16),
            
            // Help tips
            _HelpTip(
              icon: Icons.power_settings_new_rounded,
              text: 'Make sure your STEAMflow is turned on',
            ),
            const SizedBox(height: 8),
            _HelpTip(
              icon: Icons.visibility_rounded,
              text: 'Look for the blue LED indicator',
            ),
            const SizedBox(height: 8),
            _HelpTip(
              icon: Icons.near_me_rounded,
              text: 'Stay within 2 meters of your device',
            ),
            
            const SizedBox(height: 20),
            
            // Connect button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: status == AppBleStatus.scanning ||
                        status == AppBleStatus.connecting
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        showDevicePicker(context);
                      },
                icon: status == AppBleStatus.scanning ||
                        status == AppBleStatus.connecting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.search_rounded),
                label: Text(
                  status == AppBleStatus.scanning
                      ? 'Searching...'
                      : status == AppBleStatus.connecting
                          ? 'Connecting...'
                          : 'Find My STEAMflow',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _getStatusText(AppBleStatus status) {
    switch (status) {
      case AppBleStatus.connected:
        return 'Connected and ready';
      case AppBleStatus.scanning:
        return 'Searching for device...';
      case AppBleStatus.connecting:
        return 'Connecting...';
      case AppBleStatus.poweredOff:
        return 'Bluetooth is turned off';
      case AppBleStatus.error:
        return 'Connection failed - tap to retry';
      default:
        return 'Not connected';
    }
  }

  Color _getStatusColor(AppBleStatus status) {
    switch (status) {
      case AppBleStatus.connected:
        return AppTheme.successColor;
      case AppBleStatus.error:
        return AppTheme.errorColor;
      case AppBleStatus.poweredOff:
        return AppTheme.warningColor;
      default:
        return AppTheme.textSecondary;
    }
  }
}

class _HelpTip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _HelpTip({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: AppTheme.textTertiary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: AppTheme.bodySmall.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Banner shown when device is not connected (for pages that need it)
class DeviceRequiredBanner extends StatelessWidget {
  const DeviceRequiredBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppBleStatus>(
      stream: BleController.I.statusStream,
      initialData: BleController.I.status,
      builder: (context, snapshot) {
        final status = snapshot.data ?? AppBleStatus.idle;
        
        if (status == AppBleStatus.connected) {
          return const SizedBox.shrink();
        }
        
        return Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.warningColor.withValues(alpha:0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppTheme.warningColor.withValues(alpha:0.25),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withValues(alpha:0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bluetooth_disabled_rounded,
                  color: AppTheme.warningColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Device Required',
                      style: AppTheme.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.warningColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Connect your STEAMflow to use this feature',
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.warningColor.withValues(alpha:0.8),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  showDevicePicker(context);
                },
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.warningColor,
                  backgroundColor: AppTheme.warningColor.withValues(alpha:0.15),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                ),
                child: const Text('Connect'),
              ),
            ],
          ),
        );
      },
    );
  }
}
