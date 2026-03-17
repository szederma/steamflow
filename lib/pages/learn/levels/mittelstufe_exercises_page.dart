// lib/pages/learn/levels/mittelstufe_exercises_page.dart
import 'package:flutter/material.dart';
import '../../../widgets/level_exercises_content.dart';
import '../../../theme/app_theme.dart';

class MittelstufeExercisesPage extends StatelessWidget {
  final VoidCallback onBack;
  final Function(String exerciseId) onExerciseSelected;

  const MittelstufeExercisesPage({
    super.key,
    required this.onBack,
    required this.onExerciseSelected,
  });

  static const List<LevelExerciseItem> _exercises = [
    LevelExerciseItem(
      id: 'build_steamflow',
      titleKey: 'build_steamflow_title',
      descriptionKey: 'build_steamflow_full_desc',
      icon: Icons.construction_rounded,
      difficultyKey: 'exercise_entry',
      durationMinutes: 18,
    ),
    LevelExerciseItem(
      id: 'sound-propagation',
      titleKey: 'schallausbreitung_title',
      descriptionKey: 'schallausbreitung_full_desc',
      icon: Icons.waves_rounded,
      difficultyKey: 'exercise_medium',
      durationMinutes: 12,
    ),
    LevelExerciseItem(
      id: 'harmonics',
      titleKey: 'harmonics_title',
      descriptionKey: 'harmonics_full_desc',
      icon: Icons.graphic_eq_rounded,
      difficultyKey: 'exercise_medium',
      durationMinutes: 17,
    ),
    LevelExerciseItem(
      id: 'sound-speed',
      titleKey: 'speed_of_sound_title',
      descriptionKey: 'speed_of_sound_full_desc',
      icon: Icons.speed_rounded,
      difficultyKey: 'exercise_medium',
      durationMinutes: 12,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return LevelExercisesContent(
      levelId: 'mittelstufe',
      levelTitleKey: 'mittelstufe',
      levelColor: AppTheme.accentPurple,
      exercises: _exercises,
      onBack: onBack,
      onExerciseSelected: onExerciseSelected,
    );
  }
}
