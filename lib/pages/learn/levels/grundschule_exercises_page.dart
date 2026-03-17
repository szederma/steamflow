// lib/pages/learn/levels/grundschule_exercises_page.dart
import 'package:flutter/material.dart';
import '../../../widgets/level_exercises_content.dart';
import '../../../theme/app_theme.dart';

class GrundschuleExercisesPage extends StatelessWidget {
  final VoidCallback onBack;
  final Function(String exerciseId) onExerciseSelected;

  const GrundschuleExercisesPage({
    super.key,
    required this.onBack,
    required this.onExerciseSelected,
  });

  static const List<LevelExerciseItem> _exercises = [
    LevelExerciseItem(
      id: 'high_low_tones',
      titleKey: 'high_low_tones',
      descriptionKey: 'high_low_tones_desc',
      icon: Icons.swap_vert_rounded,
      difficultyKey: 'exercise_simple',
      durationMinutes: 12,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return LevelExercisesContent(
      levelId: 'grundschule',
      levelTitleKey: 'grundschule',
      levelColor: AppTheme.primaryColor,
      exercises: _exercises,
      onBack: onBack,
      onExerciseSelected: onExerciseSelected,
    );
  }
}
