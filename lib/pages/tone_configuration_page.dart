// lib/pages/tone_configuration_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/tone_configuration.dart';
import '../services/tone_range_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';
import '../ble/ble_controller.dart';

/// Page for configuring tone widths
/// Shows a visual representation of the instrument from above
/// with the sensor in the middle and 7 tones on each side
/// Each tone can be resized by dragging its edges
class ToneConfigurationPage extends StatefulWidget {
  const ToneConfigurationPage({super.key});

  @override
  State<ToneConfigurationPage> createState() => _ToneConfigurationPageState();
}

class _ToneConfigurationPageState extends State<ToneConfigurationPage> {
  final _service = ToneRangeService.instance;
  late ToneConfiguration _config;
  StreamSubscription<ToneConfiguration>? _configSub;
  bool _isSaving = false;

  // Real-time measurement state
  bool _showRealTimeMeasurements = false;
  StreamSubscription<BleReading>? _bleSub;
  StreamSubscription<AppBleStatus>? _bleStatusSub;
  double? _leftDistance;
  double? _rightDistance;
  bool _isBleConnected = false;

  @override
  void initState() {
    super.initState();
    _config = _service.configuration;

    // Listen for configuration changes
    _configSub = _service.configurationStream.listen((config) {
      if (mounted) {
        setState(() => _config = config);
      }
    });

    // Check initial BLE status
    _isBleConnected = BleController.I.status == AppBleStatus.connected;

    // Listen for BLE status changes
    _bleStatusSub = BleController.I.statusStream.listen((status) {
      if (mounted) {
        setState(() {
          _isBleConnected = status == AppBleStatus.connected;
          // Turn off measurements if disconnected
          if (!_isBleConnected) {
            _showRealTimeMeasurements = false;
            _leftDistance = null;
            _rightDistance = null;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _configSub?.cancel();
    _bleSub?.cancel();
    _bleStatusSub?.cancel();
    super.dispose();
  }

  void _toggleRealTimeMeasurements(bool value) {
    setState(() {
      _showRealTimeMeasurements = value;
      if (value && _isBleConnected) {
        // Start listening to BLE readings
        _bleSub?.cancel();
        _bleSub = BleController.I.readings.listen((reading) {
          if (mounted) {
            setState(() {
              // Filter out values that are too far (e.g., > 80cm is likely noise)
              _leftDistance = (reading.leftCm != null && reading.leftCm! <= 80)
                  ? reading.leftCm
                  : null;
              _rightDistance =
                  (reading.rightCm != null && reading.rightCm! <= 80)
                      ? reading.rightCm
                      : null;
            });
          }
        });
      } else {
        // Stop listening
        _bleSub?.cancel();
        _bleSub = null;
        _leftDistance = null;
        _rightDistance = null;
      }
    });
  }

  Future<void> _updateToneWidth(String tone, double width) async {
    // Clamp width to valid range
    width = width.clamp(1.0, 15.0);

    // Update local state immediately
    setState(() {
      _config = _config.setWidth(tone, width);
    });

    // Save (locally for non-logged-in, to Firestore for logged-in)
    await _service.setToneWidth(tone, width);
  }

  Future<void> _resetToDefault() async {
    final l10n = LocalizationService.instance;
    AppHaptics.medium();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Text(
          l10n.tr('reset_to_default_question'),
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          l10n.tr('all_tones_reset_to').replaceAll(
              '{width}', ToneConfiguration.defaultWidth.toInt().toString()),
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              l10n.tr('cancel'),
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
            ),
            child: Text(l10n.tr('reset')),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isSaving = true);
      await _service.resetToDefault();
      if (mounted) {
        setState(() => _isSaving = false);
        AppHaptics.success();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('reset_successful')),
            backgroundColor: AppTheme.successColor,
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDefault = _config.isDefault();
    final canSave = _service.canSaveToCloud;
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/settings');
            }
          },
        ),
        title: Text(
          l10n.tr('configure_tones'),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(AppTheme.primaryColor),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              // Info bar (cloud sync status)
              if (!canSave)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: AppTheme.warningColor.withValues(alpha:0.15),
                  child: Row(
                    children: [
                      Icon(Icons.cloud_off_rounded,
                          size: 18, color: AppTheme.warningColor),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.tr('not_signed_in_local_only'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.warningColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Main content
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Info card
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha:0.06),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: AppTheme.infoColor,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.tr('drag_edges_instruction'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Real-time measurements toggle
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _showRealTimeMeasurements
                                ? AppTheme.primaryColor.withValues(alpha:0.3)
                                : Colors.white.withValues(alpha:0.06),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.speed_rounded,
                                  color: _isBleConnected
                                      ? AppTheme.primaryColor
                                      : AppTheme.textSecondary,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.tr('show_realtime_measurements'),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: _isBleConnected
                                              ? AppTheme.textPrimary
                                              : AppTheme.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _isBleConnected
                                            ? l10n.tr(
                                                'realtime_measurements_desc')
                                            : l10n
                                                .tr('requires_ble_connection'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.textSecondary,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: _showRealTimeMeasurements,
                                  onChanged: _isBleConnected
                                      ? _toggleRealTimeMeasurements
                                      : null,
                                  activeThumbColor: AppTheme.primaryColor,
                                ),
                              ],
                            ),
                            // Show current measurements when enabled
                            if (_showRealTimeMeasurements &&
                                _isBleConnected) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha:0.04),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _DistanceDisplay(
                                        label: l10n.tr('left_distance'),
                                        distance: _leftDistance,
                                        color: AppTheme.accentPurple,
                                        maxValidDistance: _config.getTotalRange(
                                                isLeft: true) +
                                            ToneConfiguration.minDistance,
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 40,
                                      color: Colors.white.withValues(alpha:0.1),
                                    ),
                                    Expanded(
                                      child: _DistanceDisplay(
                                        label: l10n.tr('right_distance'),
                                        distance: _rightDistance,
                                        color: AppTheme.accentBlue,
                                        maxValidDistance: _config.getTotalRange(
                                                isLeft: false) +
                                            ToneConfiguration.minDistance,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Interactive tone visualization
                      _InteractiveToneVisualization(
                        config: _config,
                        onToneWidthChanged: _updateToneWidth,
                        showMeasurements: _showRealTimeMeasurements,
                        leftDistance: _leftDistance,
                        rightDistance: _rightDistance,
                      ),

                      const SizedBox(height: 32),

                      // Reset button - prominently displayed
                      Center(
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: isDefault ? null : _resetToDefault,
                            icon: const Icon(Icons.restart_alt_rounded),
                            label: Text(l10n.tr('reset_to_default_5cm')),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isDefault
                                  ? AppTheme.cardColor
                                  : AppTheme.primaryColor,
                              foregroundColor: isDefault
                                  ? AppTheme.textSecondary
                                  : Colors.white,
                              disabledBackgroundColor: AppTheme.cardColor,
                              disabledForegroundColor: AppTheme.textSecondary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: isDefault
                                      ? Colors.white.withValues(alpha:0.1)
                                      : Colors.transparent,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      if (isDefault)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Center(
                            child: Text(
                              l10n.tr('already_default'),
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ),

                      const SizedBox(height: 24),

                      // Total ranges info
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha:0.06),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.tr('total_range'),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: _RangeInfoTile(
                                    label: l10n.tr('left_range'),
                                    value:
                                        '${_config.getTotalRange(isLeft: true).toStringAsFixed(0)} cm',
                                    color: AppTheme.accentPurple,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _RangeInfoTile(
                                    label: l10n.tr('right_range'),
                                    value:
                                        '${_config.getTotalRange(isLeft: false).toStringAsFixed(0)} cm',
                                    color: AppTheme.accentBlue,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive visualization where tones can be resized by dragging
class _InteractiveToneVisualization extends StatefulWidget {
  final ToneConfiguration config;
  final Function(String tone, double width) onToneWidthChanged;
  final bool showMeasurements;
  final double? leftDistance;
  final double? rightDistance;

  const _InteractiveToneVisualization({
    required this.config,
    required this.onToneWidthChanged,
    this.showMeasurements = false,
    this.leftDistance,
    this.rightDistance,
  });

  @override
  State<_InteractiveToneVisualization> createState() =>
      _InteractiveToneVisualizationState();
}

class _InteractiveToneVisualizationState
    extends State<_InteractiveToneVisualization> {
  String? _selectedTone;
  String? _draggingTone;
  bool _draggingLeftEdge = false;
  double _dragStartWidth = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha:0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Icon(
                Icons.tune_rounded,
                color: AppTheme.primaryColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                l10n.tr('view_from_above'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Legend
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _LegendDot(
                  color: AppTheme.accentPurple, label: l10n.tr('left_range')),
              const SizedBox(width: 20),
              _LegendDot(
                  color: const Color(0xFF64748B), label: l10n.tr('sensor')),
              const SizedBox(width: 20),
              _LegendDot(
                  color: AppTheme.accentBlue, label: l10n.tr('right_range')),
            ],
          ),

          const SizedBox(height: 20),

          // Interactive tone bars
          LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth;
              return _buildToneBars(maxWidth);
            },
          ),

          const SizedBox(height: 16),

          // Selected tone info
          if (_selectedTone != null)
            _SelectedToneInfo(
              tone: _selectedTone!,
              width: widget.config.getWidth(_selectedTone!),
              isLeft: ToneConfiguration.leftTones.contains(_selectedTone),
              onWidthChanged: (width) {
                widget.onToneWidthChanged(_selectedTone!, width);
              },
              onCopyToAll: () async {
                final width = widget.config.getWidth(_selectedTone!);
                for (final tone in ToneConfiguration.allTones) {
                  await widget.onToneWidthChanged(tone, width);
                }
                AppHaptics.success();
              },
            ),
        ],
      ),
    );
  }

  Widget _buildToneBars(double maxWidth) {
    final l10n = LocalizationService.instance;
    // Layout: Always fill maxWidth with proportional scaling
    // The sensor position moves based on left:right ratio
    final leftTotal = widget.config.getTotalRange(isLeft: true);
    final rightTotal = widget.config.getTotalRange(isLeft: false);
    final totalToneWidth = leftTotal + rightTotal;

    // Sensor width stays fixed (visual only)
    const sensorWidth = 40.0;
    const gap = 2.0; // Small gap between tones and sensor

    // Available space for tone bars
    final availableWidth = maxWidth - sensorWidth - (gap * 2);

    // Calculate proportional widths - left and right scale to their ratios
    final leftRatio = leftTotal / totalToneWidth;
    final rightRatio = rightTotal / totalToneWidth;
    final leftPixels = availableWidth * leftRatio;
    final rightPixels = availableWidth * rightRatio;

    // Scale factors for each side
    final leftScale = leftPixels / leftTotal;
    final rightScale = rightPixels / rightTotal;

    // Sensor position: after left side
    final sensorX = leftPixels + gap;

    final toneHeight = 60.0;

    return Column(
      children: [
        // Ratio indicator
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                l10n.tr('ratio_label'),
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.accentPurple.withValues(alpha:0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${leftTotal.toStringAsFixed(0)} cm',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accentPurple,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  ':',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.accentBlue.withValues(alpha:0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${rightTotal.toStringAsFixed(0)} cm',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.accentBlue,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Tone bars
        SizedBox(
          height: toneHeight + 30,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Left tones (filling left portion)
              ..._buildLeftTones(leftPixels, leftScale, toneHeight),

              // Sensor (positioned based on ratio)
              Positioned(
                left: sensorX,
                top: 0,
                child: Container(
                  width: sensorWidth,
                  height: toneHeight,
                  decoration: BoxDecoration(
                    color: const Color(0xFF64748B),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.sensors_rounded,
                        color: Colors.white.withValues(alpha:0.9),
                        size: 20,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        LocalizationService.instance.tr('sensor'),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha:0.8),
                          fontSize: 8,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Right tones (filling right portion)
              ..._buildRightTones(
                  sensorX + sensorWidth + gap, rightScale, toneHeight),

              // Real-time measurement indicator lines
              if (widget.showMeasurements) ...[
                // Left measurement indicator
                if (widget.leftDistance != null &&
                    widget.leftDistance! >= ToneConfiguration.minDistance &&
                    widget.leftDistance! <=
                        leftTotal + ToneConfiguration.minDistance)
                  _MeasurementIndicator(
                    distance: widget.leftDistance!,
                    maxDistance: leftTotal + ToneConfiguration.minDistance,
                    scale: leftScale,
                    toneHeight: toneHeight,
                    isLeft: true,
                    sensorX: sensorX,
                    sensorWidth: sensorWidth,
                    gap: gap,
                  ),
                // Right measurement indicator
                if (widget.rightDistance != null &&
                    widget.rightDistance! >= ToneConfiguration.minDistance &&
                    widget.rightDistance! <=
                        rightTotal + ToneConfiguration.minDistance)
                  _MeasurementIndicator(
                    distance: widget.rightDistance!,
                    maxDistance: rightTotal + ToneConfiguration.minDistance,
                    scale: rightScale,
                    toneHeight: toneHeight,
                    isLeft: false,
                    sensorX: sensorX,
                    sensorWidth: sensorWidth,
                    gap: gap,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildLeftTones(
      double totalLeftPixels, double scale, double toneHeight) {
    final widgets = <Widget>[];
    var currentX = 0.0; // Start from left edge

    // Build from left (C3) to right (H3) - reversed order in leftTones
    final reversedTones = ToneConfiguration.leftTones.reversed.toList();

    for (int i = 0; i < reversedTones.length; i++) {
      final tone = reversedTones[i];
      final width = widget.config.getWidth(tone) * scale;

      // Color gradient (darker at edges, brighter near center)
      final progress = i / (reversedTones.length - 1);
      final baseColor = AppTheme.accentPurple;
      final color =
          Color.lerp(baseColor.withValues(alpha:0.5), baseColor, progress)!;

      widgets.add(_buildToneBar(
        tone: tone,
        left: currentX,
        width: width,
        height: toneHeight,
        color: color,
        isLeft: true,
        scale: scale,
      ));

      currentX += width;
    }

    return widgets;
  }

  List<Widget> _buildRightTones(
      double startX, double scale, double toneHeight) {
    final widgets = <Widget>[];
    var currentX = startX;

    for (int i = 0; i < ToneConfiguration.rightTones.length; i++) {
      final tone = ToneConfiguration.rightTones[i];
      final width = widget.config.getWidth(tone) * scale;

      // Color gradient
      final progress = i / (ToneConfiguration.rightTones.length - 1);
      final baseColor = AppTheme.accentBlue;
      final color =
          Color.lerp(baseColor, baseColor.withValues(alpha:0.5), progress)!;

      widgets.add(_buildToneBar(
        tone: tone,
        left: currentX,
        width: width,
        height: toneHeight,
        color: color,
        isLeft: false,
        scale: scale,
      ));

      currentX += width;
    }

    return widgets;
  }

  Widget _buildToneBar({
    required String tone,
    required double left,
    required double width,
    required double height,
    required Color color,
    required bool isLeft,
    required double scale,
  }) {
    final isSelected = _selectedTone == tone;
    final isDragging = _draggingTone == tone;
    final toneWidth = widget.config.getWidth(tone);

    return Positioned(
      left: left,
      top: 0,
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedTone = _selectedTone == tone ? null : tone;
          });
          AppHaptics.selection();
        },
        onHorizontalDragStart: (details) {
          setState(() {
            _draggingTone = tone;
            _dragStartWidth = toneWidth;
            // Determine which edge is being dragged based on position
            final localX = details.localPosition.dx;
            _draggingLeftEdge = isLeft ? (localX > width - 20) : (localX < 20);
          });
          AppHaptics.light();
        },
        onHorizontalDragUpdate: (details) {
          if (_draggingTone != tone) return;

          // Calculate delta in cm
          final deltaCm = details.delta.dx / scale;
          var newWidth = _dragStartWidth;

          if (isLeft) {
            // Left tones: dragging left edge = decrease width, right edge = increase
            if (_draggingLeftEdge) {
              newWidth += deltaCm;
            } else {
              newWidth -= deltaCm;
            }
          } else {
            // Right tones: dragging left edge = decrease width, right edge = increase
            if (_draggingLeftEdge) {
              newWidth -= deltaCm;
            } else {
              newWidth += deltaCm;
            }
          }

          _dragStartWidth = newWidth.clamp(1.0, 15.0);
          widget.onToneWidthChanged(tone, _dragStartWidth);
        },
        onHorizontalDragEnd: (_) {
          setState(() {
            _draggingTone = null;
          });
          AppHaptics.light();
        },
        child: AnimatedContainer(
          duration:
              isDragging ? Duration.zero : const Duration(milliseconds: 150),
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? Colors.white : Colors.white.withValues(alpha:0.2),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: isSelected
                ? [BoxShadow(color: color.withValues(alpha:0.5), blurRadius: 8)]
                : null,
          ),
          child: Stack(
            children: [
              // Drag handles on edges
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 16,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha:0.15),
                        Colors.transparent,
                      ],
                    ),
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(7),
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 3,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha:0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 16,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha:0.15),
                      ],
                    ),
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(7),
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 3,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha:0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              // Tone name and width in center
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tone,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: width > 35 ? 13 : 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha:0.3),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${toneWidth.toStringAsFixed(0)}cm',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha:0.9),
                          fontSize: width > 35 ? 10 : 8,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Selected tone info panel with slider
class _SelectedToneInfo extends StatelessWidget {
  final String tone;
  final double width;
  final bool isLeft;
  final ValueChanged<double> onWidthChanged;
  final VoidCallback onCopyToAll;

  const _SelectedToneInfo({
    required this.tone,
    required this.width,
    required this.isLeft,
    required this.onWidthChanged,
    required this.onCopyToAll,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final color = isLeft ? AppTheme.accentPurple : AppTheme.accentBlue;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withValues(alpha:0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    tone,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('selected_tone'),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    Text(
                      '${width.toStringAsFixed(0)} ${l10n.tr('cm_width')}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: onCopyToAll,
                icon: Icon(Icons.copy_all_rounded, size: 18, color: color),
                label: Text(
                  l10n.tr('apply_to_all'),
                  style: TextStyle(color: color, fontSize: 12),
                ),
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text(
                '1',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: color,
                    inactiveTrackColor: color.withValues(alpha:0.2),
                    thumbColor: color,
                    overlayColor: color.withValues(alpha:0.2),
                    trackHeight: 6,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 10),
                  ),
                  child: Slider(
                    value: width.clamp(1.0, 15.0),
                    min: 1.0,
                    max: 15.0,
                    divisions: 14,
                    onChanged: (value) {
                      onWidthChanged(value);
                      AppHaptics.selection();
                    },
                  ),
                ),
              ),
              Text(
                '15',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
          Center(
            child: Text(
              'cm',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Legend dot widget
class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// Range info tile
class _RangeInfoTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _RangeInfoTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha:0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Real-time distance display widget
class _DistanceDisplay extends StatelessWidget {
  final String label;
  final double? distance;
  final Color color;
  final double maxValidDistance;

  const _DistanceDisplay({
    required this.label,
    required this.distance,
    required this.color,
    required this.maxValidDistance,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final isValid = distance != null &&
        distance! >= ToneConfiguration.minDistance &&
        distance! <= maxValidDistance;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          if (isValid)
            Text(
              '${distance!.toStringAsFixed(1)} cm',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            )
          else if (distance != null)
            Text(
              l10n.tr('out_of_range'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary,
              ),
            )
          else
            Text(
              '-- cm',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Animated measurement indicator line that shows current hand position
class _MeasurementIndicator extends StatelessWidget {
  final double distance;
  final double maxDistance;
  final double scale;
  final double toneHeight;
  final bool isLeft;
  final double sensorX;
  final double sensorWidth;
  final double gap;

  const _MeasurementIndicator({
    required this.distance,
    required this.maxDistance,
    required this.scale,
    required this.toneHeight,
    required this.isLeft,
    required this.sensorX,
    required this.sensorWidth,
    required this.gap,
  });

  @override
  Widget build(BuildContext context) {
    // Calculate position based on distance from sensor
    // Distance starts at minDistance (3cm) from sensor
    final distanceFromSensor = distance - ToneConfiguration.minDistance;
    final pixelDistance = distanceFromSensor * scale;

    // Calculate x position
    double xPos;
    if (isLeft) {
      // Left side: sensor is at sensorX, distance goes left
      // The tone bar starts at sensorX - gap and extends left
      xPos = sensorX - gap - pixelDistance;
    } else {
      // Right side: sensor ends at sensorX + sensorWidth, distance goes right
      // The tone bar starts at sensorX + sensorWidth + gap
      xPos = sensorX + sensorWidth + gap + pixelDistance;
    }

    final color = isLeft ? AppTheme.accentPurple : AppTheme.accentBlue;

    return Positioned(
      left: xPos - 1.5, // Center the 3px line
      top: -8,
      child: Column(
        children: [
          // Triangle pointer at top
          CustomPaint(
            size: const Size(10, 6),
            painter: _TrianglePainter(color: color),
          ),
          // Vertical line
          Container(
            width: 3,
            height: toneHeight + 16,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1.5),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha:0.5),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          // Triangle pointer at bottom
          Transform.rotate(
            angle: 3.14159, // 180 degrees
            child: CustomPaint(
              size: const Size(10, 6),
              painter: _TrianglePainter(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom painter for triangle indicators
class _TrianglePainter extends CustomPainter {
  final Color color;

  _TrianglePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(0, 0)
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_TrianglePainter oldDelegate) =>
      color != oldDelegate.color;
}
