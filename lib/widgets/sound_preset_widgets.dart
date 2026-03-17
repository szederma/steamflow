// lib/widgets/sound_preset_widgets.dart
import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../models/sound_preset.dart';
import '../services/sound_preset_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';
import '../instruments/unified_audio_engine.dart' as audio_engine;

/// Dialog for creating or editing a sound preset
class PresetEditorDialog extends StatefulWidget {
  /// Preset to edit (null for creating new)
  final SoundPreset? preset;

  /// Initial harmonic levels (used when creating new)
  final List<double>? initialHarmonicLevels;

  /// Initial effects (used when creating new)
  final PresetEffectOptions? initialEffects;

  const PresetEditorDialog({
    super.key,
    this.preset,
    this.initialHarmonicLevels,
    this.initialEffects,
  });

  @override
  State<PresetEditorDialog> createState() => _PresetEditorDialogState();
}

class _PresetEditorDialogState extends State<PresetEditorDialog> {
  late TextEditingController _nameController;
  late List<double> _harmonicLevels;
  late PresetEffectOptions _effects;
  bool _isSaving = false;
  bool _isPlaying = false;
  String? _errorMessage;
  dynamic _audioEngine;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.preset?.name ?? '');
    _harmonicLevels = widget.preset?.harmonicLevels != null
        ? List.from(widget.preset!.harmonicLevels)
        : widget.initialHarmonicLevels != null
            ? List.from(widget.initialHarmonicLevels!)
            : [1.0, 0.3, 0.2, 0.15, 0.1, 0.08, 0.05, 0.03];
    _effects = widget.preset?.effects ?? widget.initialEffects ?? const PresetEffectOptions();
    _initAudioEngine();
  }

  Future<void> _initAudioEngine() async {
    _audioEngine = audio_engine.createAudioEngine();
    await _audioEngine.initialize();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _audioEngine?.dispose();
    super.dispose();
  }

  /// Play a short test sound with current settings
  Future<void> _playTestSound() async {
    if (_audioEngine == null || _isPlaying) return;

    setState(() => _isPlaying = true);
    AppHaptics.light();

    try {
      // Convert effects to AudioEffectOptions
      final effectOptions = audio_engine.AudioEffectOptions(
        beating: _effects.beating,
        inharmonicity: _effects.inharmonicity,
        attackSweep: _effects.attackSweep,
        breathNoise: _effects.breathNoise,
        inharmonicityB: _effects.inharmonicityB,
        beatingOffset: _effects.beatingOffset,
        attackSweepStart: _effects.attackSweepStart,
        attackSweepEnd: _effects.attackSweepEnd,
        attackSweepMs: _effects.attackSweepMs,
        breathNoiseLevel: _effects.breathNoiseLevel,
      );

      // Play C4 (261 Hz) with the current harmonics and effects for 1.5 seconds
      await _audioEngine.playCustomHarmonicsWithEffects(
        261.0,
        _harmonicLevels,
        effects: effectOptions,
        volume: 0.7,
        durationMs: 1500,
      );

      // Wait for sound to finish
      await Future.delayed(const Duration(milliseconds: 1600));
    } catch (e) {
      // Ignore errors
    }

    if (mounted) {
      setState(() => _isPlaying = false);
    }
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = LocalizationService.instance.tr('preset_name_required'));
      return;
    }
    if (name.length > 50) {
      setState(() => _errorMessage = LocalizationService.instance.tr('preset_name_too_long'));
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      SoundPreset result;
      if (widget.preset != null) {
        // Update existing preset
        result = widget.preset!.copyWith(
          name: name,
          harmonicLevels: _harmonicLevels,
          effects: _effects,
        );
        await SoundPresetService.instance.updatePreset(result);
      } else {
        // Create new preset
        result = await SoundPresetService.instance.createPreset(
          name: name,
          harmonicLevels: _harmonicLevels,
          effects: _effects,
        );
      }

      if (mounted) {
        Navigator.of(context).pop(result);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final isEditing = widget.preset != null;
    final screenHeight = MediaQuery.of(context).size.height;
    final isCompact = screenHeight < 700;

    return Dialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: isCompact ? 24 : 40,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: screenHeight * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.white.withValues(alpha:0.1)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha:0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isEditing ? Icons.edit_rounded : Icons.add_rounded,
                      color: AppTheme.primaryColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      isEditing
                          ? l10n.tr('edit_preset')
                          : l10n.tr('create_preset'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: Colors.white.withValues(alpha:0.5)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Content
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Name input
                    Text(
                      l10n.tr('preset_name'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha:0.7),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: l10n.tr('enter_preset_name'),
                        hintStyle: TextStyle(color: Colors.white.withValues(alpha:0.3)),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha:0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      maxLength: 50,
                      buildCounter: (context,
                              {required currentLength,
                              required isFocused,
                              maxLength}) =>
                          null,
                    ),

                    if (_errorMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.errorColor,
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),

                    // Harmonic levels
                    Text(
                      l10n.tr('harmonic_levels'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha:0.7),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _HarmonicLevelsEditor(
                      levels: _harmonicLevels,
                      onChanged: (levels) {
                        setState(() => _harmonicLevels = levels);
                      },
                    ),

                    const SizedBox(height: 24),

                    // Effects toggles
                    Text(
                      l10n.tr('sound_effects'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha:0.7),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _EffectsEditor(
                      effects: _effects,
                      onChanged: (effects) {
                        setState(() => _effects = effects);
                      },
                    ),
                  ],
                ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha:0.1)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        l10n.tr('cancel'),
                        style: TextStyle(color: Colors.white.withValues(alpha:0.6)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Play test button
                  IconButton(
                    onPressed: _isPlaying ? null : _playTestSound,
                    icon: _isPlaying
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white54,
                            ),
                          )
                        : const Icon(Icons.play_arrow_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha:0.1),
                      foregroundColor: Colors.white70,
                      padding: const EdgeInsets.all(12),
                    ),
                    tooltip: l10n.tr('listen'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              isEditing
                                  ? l10n.tr('save_changes')
                                  : l10n.tr('create_preset'),
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Widget for editing harmonic levels
class _HarmonicLevelsEditor extends StatelessWidget {
  final List<double> levels;
  final ValueChanged<List<double>> onChanged;

  const _HarmonicLevelsEditor({
    required this.levels,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha:0.08)),
      ),
      child: Column(
        children: [
          // Visual bar display - IMPROVED with better visibility
          Container(
            height: 120,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha:0.3),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white.withValues(alpha:0.1)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(8, (index) {
                final level = index < levels.length ? levels[index] : 0.0;
                final color = _getHarmonicColor(index);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        // Percentage label at top
                        Text(
                          '${(level * 100).round()}%',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: level > 0.1 ? color : Colors.white.withValues(alpha:0.4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        // The actual bar with glow effect
                        Expanded(
                          child: Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              // Background bar (empty state)
                              Container(
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: Colors.white.withValues(alpha:0.05),
                                ),
                              ),
                              // Filled bar
                              FractionallySizedBox(
                                heightFactor: level.clamp(0.02, 1.0),
                                alignment: Alignment.bottomCenter,
                                child: Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        color,
                                        color.withValues(alpha:0.7),
                                      ],
                                    ),
                                    boxShadow: level > 0.1
                                        ? [
                                            BoxShadow(
                                              color: color.withValues(alpha:0.4),
                                              blurRadius: 8,
                                              spreadRadius: 0,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Label
                        Text(
                          index == 0 ? l10n.tr('fundamental_short') : 'H$index',
                          style: TextStyle(
                            fontSize: 10,
                            color: level > 0.1 ? color : Colors.white.withValues(alpha:0.5),
                            fontWeight: index == 0 ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 16),
          // Sliders
          ...List.generate(8, (index) {
            final level = index < levels.length ? levels[index] : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 50,
                    child: Text(
                      index == 0 ? l10n.tr('fundamental_short') : 'H$index',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha:0.7),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: _getHarmonicColor(index),
                        inactiveTrackColor: Colors.white.withValues(alpha:0.1),
                        thumbColor: _getHarmonicColor(index),
                        trackHeight: 4,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                      ),
                      child: Slider(
                        value: level,
                        min: 0,
                        max: 1,
                        onChanged: (value) {
                          final newLevels = List<double>.from(levels);
                          while (newLevels.length <= index) {
                            newLevels.add(0.0);
                          }
                          newLevels[index] = value;
                          onChanged(newLevels);
                        },
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${(level * 100).round()}%',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha:0.5),
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Color _getHarmonicColor(int index) {
    final colors = [
      AppTheme.primaryColor,
      AppTheme.accentBlue,
      AppTheme.accentPurple,
      AppTheme.successColor,
      AppTheme.warningColor,
      AppTheme.infoColor,
      const Color(0xFFFF6B9D),
      const Color(0xFF9F6BFF),
    ];
    return colors[index % colors.length];
  }
}

/// Widget for editing effects
class _EffectsEditor extends StatelessWidget {
  final PresetEffectOptions effects;
  final ValueChanged<PresetEffectOptions> onChanged;

  const _EffectsEditor({
    required this.effects,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha:0.08)),
      ),
      child: Column(
        children: [
          _EffectToggle(
            icon: Icons.waves_rounded,
            title: l10n.tr('effect_beating'),
            subtitle: l10n.tr('effect_beating_desc'),
            value: effects.beating,
            onChanged: (v) => onChanged(effects.copyWith(beating: v)),
          ),
          const SizedBox(height: 12),
          _EffectToggle(
            icon: Icons.graphic_eq_rounded,
            title: l10n.tr('effect_inharmonicity'),
            subtitle: l10n.tr('effect_inharmonicity_desc'),
            value: effects.inharmonicity,
            onChanged: (v) => onChanged(effects.copyWith(inharmonicity: v)),
          ),
          const SizedBox(height: 12),
          _EffectToggle(
            icon: Icons.trending_down_rounded,
            title: l10n.tr('effect_attack_sweep'),
            subtitle: l10n.tr('effect_attack_sweep_desc'),
            value: effects.attackSweep,
            onChanged: (v) => onChanged(effects.copyWith(attackSweep: v)),
          ),
          const SizedBox(height: 12),
          _EffectToggle(
            icon: Icons.air_rounded,
            title: l10n.tr('effect_breath_noise'),
            subtitle: l10n.tr('effect_breath_noise_desc'),
            value: effects.breathNoise,
            onChanged: (v) => onChanged(effects.copyWith(breathNoise: v)),
          ),
        ],
      ),
    );
  }
}

class _EffectToggle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _EffectToggle({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        AppHaptics.light();
        onChanged(!value);
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: value
                    ? AppTheme.primaryColor.withValues(alpha:0.15)
                    : Colors.white.withValues(alpha:0.04),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                size: 18,
                color: value ? AppTheme.primaryColor : Colors.white.withValues(alpha:0.4),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: value ? Colors.white : Colors.white.withValues(alpha:0.7),
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha:0.4),
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: (v) {
                AppHaptics.light();
                onChanged(v);
              },
              activeThumbColor: AppTheme.primaryColor,
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog for renaming a preset
class PresetRenameDialog extends StatefulWidget {
  final SoundPreset preset;

  const PresetRenameDialog({super.key, required this.preset});

  @override
  State<PresetRenameDialog> createState() => _PresetRenameDialogState();
}

class _PresetRenameDialogState extends State<PresetRenameDialog> {
  late TextEditingController _controller;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.preset.name);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMessage = LocalizationService.instance.tr('preset_name_required'));
      return;
    }
    if (name.length > 50) {
      setState(() => _errorMessage = LocalizationService.instance.tr('preset_name_too_long'));
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await SoundPresetService.instance.renamePreset(widget.preset.id, name);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        l10n.tr('rename_preset'),
        style: const TextStyle(color: Colors.white),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            style: const TextStyle(color: Colors.white),
            autofocus: true,
            decoration: InputDecoration(
              hintText: l10n.tr('enter_preset_name'),
              hintStyle: TextStyle(color: Colors.white.withValues(alpha:0.3)),
              filled: true,
              fillColor: Colors.white.withValues(alpha:0.06),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            maxLength: 50,
          ),
          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _errorMessage!,
                style: TextStyle(fontSize: 12, color: AppTheme.errorColor),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(color: Colors.white.withValues(alpha:0.6)),
          ),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(l10n.tr('save'), style: const TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

/// Dialog for confirming preset deletion
class PresetDeleteDialog extends StatefulWidget {
  final SoundPreset preset;

  const PresetDeleteDialog({super.key, required this.preset});

  @override
  State<PresetDeleteDialog> createState() => _PresetDeleteDialogState();
}

class _PresetDeleteDialogState extends State<PresetDeleteDialog> {
  bool _isDeleting = false;

  Future<void> _delete() async {
    setState(() => _isDeleting = true);
    try {
      await SoundPresetService.instance.deletePreset(widget.preset.id);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDeleting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        l10n.tr('delete_preset'),
        style: const TextStyle(color: Colors.white),
      ),
      content: Text(
        l10n.tr('delete_preset_confirm').replaceAll('{name}', widget.preset.name),
        style: TextStyle(color: Colors.white.withValues(alpha:0.7)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(color: Colors.white.withValues(alpha:0.6)),
          ),
        ),
        ElevatedButton(
          onPressed: _isDeleting ? null : _delete,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.errorColor,
          ),
          child: _isDeleting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(l10n.tr('delete'), style: const TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

/// A card displaying a preset in a list
class PresetListCard extends StatelessWidget {
  final SoundPreset preset;
  final bool isSelected;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  const PresetListCard({
    super.key,
    required this.preset,
    this.isSelected = false,
    this.onTap,
    this.onEdit,
    this.onRename,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.primaryColor.withValues(alpha:0.15)
                : Colors.white.withValues(alpha:0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? AppTheme.primaryColor.withValues(alpha:0.4)
                  : Colors.white.withValues(alpha:0.08),
            ),
          ),
          child: Row(
            children: [
              // Harmonic preview
              _MiniHarmonicPreview(levels: preset.harmonicLevels),
              const SizedBox(width: 12),
              // Name and info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isSelected ? AppTheme.primaryColor : Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _getEffectsSummary(context),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha:0.4),
                      ),
                    ),
                  ],
                ),
              ),
              // Actions
              if (onEdit != null || onRename != null || onDelete != null)
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: Colors.white.withValues(alpha:0.5),
                    size: 20,
                  ),
                  color: const Color(0xFF2A2A2A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onSelected: (value) {
                    switch (value) {
                      case 'edit':
                        onEdit?.call();
                        break;
                      case 'rename':
                        onRename?.call();
                        break;
                      case 'delete':
                        onDelete?.call();
                        break;
                    }
                  },
                  itemBuilder: (context) {
                    final l10n = LocalizationService.instance;
                    return [
                      if (onEdit != null)
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              Icon(Icons.tune_rounded, size: 18, color: Colors.white.withValues(alpha:0.7)),
                              const SizedBox(width: 10),
                              Text(l10n.tr('modify'), style: const TextStyle(color: Colors.white)),
                            ],
                          ),
                        ),
                      if (onRename != null)
                        PopupMenuItem(
                          value: 'rename',
                          child: Row(
                            children: [
                              Icon(Icons.edit_rounded, size: 18, color: Colors.white.withValues(alpha:0.7)),
                              const SizedBox(width: 10),
                              Text(l10n.tr('rename'), style: const TextStyle(color: Colors.white)),
                            ],
                          ),
                        ),
                      if (onDelete != null)
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_rounded, size: 18, color: AppTheme.errorColor),
                              const SizedBox(width: 10),
                              Text(l10n.tr('delete'), style: TextStyle(color: AppTheme.errorColor)),
                            ],
                          ),
                        ),
                    ];
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _getEffectsSummary(BuildContext context) {
    final l10n = LocalizationService.instance;
    final effects = <String>[];
    if (preset.effects.beating) effects.add(l10n.tr('effect_beating_short'));
    if (preset.effects.inharmonicity) effects.add(l10n.tr('effect_inharmonicity_short'));
    if (preset.effects.attackSweep) effects.add(l10n.tr('effect_attack_short'));
    if (preset.effects.breathNoise) effects.add(l10n.tr('effect_breath_short'));
    if (effects.isEmpty) return l10n.tr('no_effects');
    return effects.join(' • ');
  }
}

/// Mini harmonic preview bars
class _MiniHarmonicPreview extends StatelessWidget {
  final List<double> levels;

  const _MiniHarmonicPreview({required this.levels});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 32,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(math.min(8, levels.length), (index) {
          final level = levels[index];
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0.5),
              child: FractionallySizedBox(
                heightFactor: level.clamp(0.1, 1.0),
                alignment: Alignment.bottomCenter,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(1),
                    color: _getBarColor(index),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Color _getBarColor(int index) {
    final colors = [
      AppTheme.primaryColor,
      AppTheme.accentBlue,
      AppTheme.accentPurple,
      AppTheme.successColor,
      AppTheme.warningColor,
      AppTheme.infoColor,
      const Color(0xFFFF6B9D),
      const Color(0xFF9F6BFF),
    ];
    return colors[index % colors.length].withValues(alpha:0.8);
  }
}
