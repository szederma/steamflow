// lib/pages/learn/levels/oberstufe_exercises_page.dart
import 'package:flutter/material.dart';
import '../../../widgets/level_exercises_content.dart';
import '../../../theme/app_theme.dart';

class OberstufeExercisesPage extends StatelessWidget {
  final VoidCallback onBack;
  final Function(String exerciseId) onExerciseSelected;

  const OberstufeExercisesPage({
    super.key,
    required this.onBack,
    required this.onExerciseSelected,
  });

  static const List<LevelExerciseItem> _exercises = [
    LevelExerciseItem(
      id: 'beat',
      titleKey: 'beat_title',
      descriptionKey: 'beat_full_desc',
      icon: Icons.waves_rounded,
      difficultyKey: 'exercise_medium',
      durationMinutes: 17,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return LevelExercisesContent(
      levelId: 'oberstufe',
      levelTitleKey: 'oberstufe',
      levelColor: AppTheme.accentPink,
      exercises: _exercises,
      onBack: onBack,
      onExerciseSelected: onExerciseSelected,
    );
  }
}
