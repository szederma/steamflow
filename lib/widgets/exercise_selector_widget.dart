// lib/widgets/exercise_selector_widget.dart
import 'package:flutter/material.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';

/// Data class representing an exercise for selection
class SelectableExercise {
  final String id;
  final String title;
  final String description;
  final String levelId;
  final IconData icon;
  final String difficulty;
  final int estimatedMinutes;
  final List<String> tags;

  const SelectableExercise({
    required this.id,
    required this.title,
    required this.description,
    required this.levelId,
    required this.icon,
    required this.difficulty,
    required this.estimatedMinutes,
    this.tags = const [],
  });
}

/// Widget for selecting exercises from the catalog
/// Reuses the same structure as the Learn page (Grundschule/Mittelstufe/Oberstufe tabs)
class ExerciseSelectorWidget extends StatefulWidget {
  final Set<String> selectedExerciseIds;
  final ValueChanged<Set<String>> onSelectionChanged;
  final bool showEstimatedTime;

  const ExerciseSelectorWidget({
    super.key,
    required this.selectedExerciseIds,
    required this.onSelectionChanged,
    this.showEstimatedTime = true,
  });

  @override
  State<ExerciseSelectorWidget> createState() => _ExerciseSelectorWidgetState();
}

class _ExerciseSelectorWidgetState extends State<ExerciseSelectorWidget>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // Exercise data organized by level
  late final Map<String, List<SelectableExercise>> _exercisesByLevel;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _initializeExercises();
  }

  void _initializeExercises() {
    final l10n = LocalizationService.instance;
    
    _exercisesByLevel = {
      'grundschule': [
        SelectableExercise(
          id: 'high_low_tones',
          title: l10n.tr('high_low_tones'),
          description: l10n.tr('high_low_tones_desc'),
          levelId: 'grundschule',
          icon: Icons.music_note_rounded,
          difficulty: l10n.tr('exercise_beginner'),
          estimatedMinutes: 12,
          tags: ['tones', 'frequency', 'basics'],
        ),
      ],
      'mittelstufe': [
        SelectableExercise(
          id: 'build_steamflow',
          title: l10n.tr('build_steamflow_title'),
          description: l10n.tr('build_steamflow_full_desc'),
          levelId: 'mittelstufe',
          icon: Icons.construction_rounded,
          difficulty: l10n.tr('exercise_entry'),
          estimatedMinutes: 18,
          tags: ['hardware', 'setup', 'tutorial'],
        ),
        SelectableExercise(
          id: 'sound-propagation',
          title: l10n.tr('schallausbreitung_title'),
          description: l10n.tr('schallausbreitung_full_desc'),
          levelId: 'mittelstufe',
          icon: Icons.waves_rounded,
          difficulty: l10n.tr('exercise_medium'),
          estimatedMinutes: 12,
          tags: ['waves', 'physics', 'visualization'],
        ),
        SelectableExercise(
          id: 'harmonics',
          title: l10n.tr('harmonics_title'),
          description: l10n.tr('harmonics_full_desc'),
          levelId: 'mittelstufe',
          icon: Icons.graphic_eq_rounded,
          difficulty: l10n.tr('exercise_medium'),
          estimatedMinutes: 15,
          tags: ['harmonics', 'overtones', 'advanced'],
        ),
      ],
      'oberstufe': [
        SelectableExercise(
          id: 'beat',
          title: l10n.tr('beat_title'),
          description: l10n.tr('beat_description'),
          levelId: 'oberstufe',
          icon: Icons.waves_rounded,
          difficulty: l10n.tr('exercise_advanced'),
          estimatedMinutes: 20,
          tags: ['beat', 'frequency', 'superposition', 'waves'],
        ),
        // Placeholder for future exercises
        SelectableExercise(
          id: 'fourier_analysis',
          title: l10n.tr('oberstufe') + ' - Coming Soon',
          description: 'Advanced frequency analysis',
          levelId: 'oberstufe',
          icon: Icons.analytics_rounded,
          difficulty: l10n.tr('exercise_advanced'),
          estimatedMinutes: 20,
          tags: ['advanced', 'math', 'fourier'],
        ),
      ],
    };
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<SelectableExercise> _getFilteredExercises(String levelId) {
    final exercises = _exercisesByLevel[levelId] ?? [];
    if (_searchQuery.isEmpty) return exercises;

    final query = _searchQuery.toLowerCase();
    return exercises.where((e) {
      return e.title.toLowerCase().contains(query) ||
          e.description.toLowerCase().contains(query) ||
          e.tags.any((tag) => tag.toLowerCase().contains(query));
    }).toList();
  }

  void _toggleSelection(String exerciseId) {
    final newSelection = Set<String>.from(widget.selectedExerciseIds);
    if (newSelection.contains(exerciseId)) {
      newSelection.remove(exerciseId);
    } else {
      newSelection.add(exerciseId);
    }
    widget.onSelectionChanged(newSelection);
  }

  void _selectAll(String levelId) {
    final exercises = _exercisesByLevel[levelId] ?? [];
    final newSelection = Set<String>.from(widget.selectedExerciseIds);
    for (final exercise in exercises) {
      newSelection.add(exercise.id);
    }
    widget.onSelectionChanged(newSelection);
  }

  void _deselectAll(String levelId) {
    final exercises = _exercisesByLevel[levelId] ?? [];
    final newSelection = Set<String>.from(widget.selectedExerciseIds);
    for (final exercise in exercises) {
      newSelection.remove(exercise.id);
    }
    widget.onSelectionChanged(newSelection);
  }

  int _getTotalEstimatedMinutes() {
    int total = 0;
    for (final entry in _exercisesByLevel.entries) {
      for (final exercise in entry.value) {
        if (widget.selectedExerciseIds.contains(exercise.id)) {
          total += exercise.estimatedMinutes;
        }
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Column(
      children: [
        // Search bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value),
            decoration: InputDecoration(
              hintText: l10n.tr('search_exercises'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white.withValues(alpha:0.05),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ),

        // Tab bar
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.05),
            borderRadius: BorderRadius.circular(12),
          ),
          child: TabBar(
            controller: _tabController,
            indicator: BoxDecoration(
              color: AppTheme.primaryColor,
              borderRadius: BorderRadius.circular(10),
            ),
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white.withValues(alpha:0.6),
            labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            tabs: [
              Tab(text: l10n.tr('grundschule')),
              Tab(text: l10n.tr('mittelstufe')),
              Tab(text: l10n.tr('oberstufe')),
            ],
          ),
        ),

        // Tab content
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildExerciseList('grundschule'),
              _buildExerciseList('mittelstufe'),
              _buildExerciseList('oberstufe'),
            ],
          ),
        ),

        // Selection summary
        if (widget.showEstimatedTime)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.cardColor,
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha:0.1),
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${widget.selectedExerciseIds.length} ${l10n.tr('exercises_selected')}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                Text(
                  '~${_getTotalEstimatedMinutes()} ${l10n.tr('minutes')}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha:0.7),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildExerciseList(String levelId) {
    final l10n = LocalizationService.instance;
    final exercises = _getFilteredExercises(levelId);
    final allSelected = exercises.isNotEmpty &&
        exercises.every((e) => widget.selectedExerciseIds.contains(e.id));

    if (exercises.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 48,
              color: Colors.white.withValues(alpha:0.3),
            ),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isEmpty
                  ? l10n.tr('no_exercises_available')
                  : l10n.tr('no_exercises_found'),
              style: TextStyle(
                color: Colors.white.withValues(alpha:0.5),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        // Select all / Deselect all
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: allSelected
                    ? () => _deselectAll(levelId)
                    : () => _selectAll(levelId),
                child: Text(
                  allSelected ? l10n.tr('deselect_all') : l10n.tr('select_all'),
                  style: TextStyle(
                    color: AppTheme.primaryColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Exercise list
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: exercises.length,
            itemBuilder: (context, index) {
              final exercise = exercises[index];
              return _ExerciseSelectionCard(
                exercise: exercise,
                isSelected: widget.selectedExerciseIds.contains(exercise.id),
                onToggle: () => _toggleSelection(exercise.id),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Card for an individual exercise in the selector
class _ExerciseSelectionCard extends StatelessWidget {
  final SelectableExercise exercise;
  final bool isSelected;
  final VoidCallback onToggle;

  const _ExerciseSelectionCard({
    required this.exercise,
    required this.isSelected,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor.withValues(alpha:0.15)
              : Colors.white.withValues(alpha:0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppTheme.primaryColor
                : Colors.white.withValues(alpha:0.1),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            // Checkbox
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: isSelected ? AppTheme.primaryColor : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected
                      ? AppTheme.primaryColor
                      : Colors.white.withValues(alpha:0.3),
                  width: 2,
                ),
              ),
              child: isSelected
                  ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                  : null,
            ),

            const SizedBox(width: 16),

            // Icon
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _getLevelColor(exercise.levelId).withValues(alpha:0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                exercise.icon,
                color: _getLevelColor(exercise.levelId),
                size: 22,
              ),
            ),

            const SizedBox(width: 14),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    exercise.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    exercise.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha:0.6),
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _buildTag(exercise.difficulty, Colors.white.withValues(alpha:0.2)),
                      const SizedBox(width: 8),
                      _buildTag(
                        '~${exercise.estimatedMinutes} ${l10n.tr('min')}',
                        _getLevelColor(exercise.levelId).withValues(alpha:0.2),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTag(String text, Color bgColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: Colors.white.withValues(alpha:0.8),
        ),
      ),
    );
  }

  Color _getLevelColor(String levelId) {
    switch (levelId) {
      case 'grundschule':
        return AppTheme.primaryColor;
      case 'mittelstufe':
        return AppTheme.accentPurple;
      case 'oberstufe':
        return AppTheme.accentYellow;
      default:
        return AppTheme.primaryColor;
    }
  }
}

/// Dialog for selecting exercises (full-screen modal)
class ExerciseSelectorDialog extends StatefulWidget {
  final Set<String> initialSelection;
  final String? title;

  const ExerciseSelectorDialog({
    super.key,
    this.initialSelection = const {},
    this.title,
  });

  static Future<Set<String>?> show(
    BuildContext context, {
    Set<String> initialSelection = const {},
    String? title,
  }) {
    return showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => ExerciseSelectorDialog(
        initialSelection: initialSelection,
        title: title,
      ),
    );
  }

  @override
  State<ExerciseSelectorDialog> createState() => _ExerciseSelectorDialogState();
}

class _ExerciseSelectorDialogState extends State<ExerciseSelectorDialog> {
  late Set<String> _selection;

  @override
  void initState() {
    super.initState();
    _selection = Set<String>.from(widget.initialSelection);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title ?? l10n.tr('select_exercises'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(null),
                    child: Text(l10n.tr('cancel')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _selection.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(_selection),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                    ),
                    child: Text(
                      '${l10n.tr('confirm')} (${_selection.length})',
                    ),
                  ),
                ],
              ),
            ),

            // Exercise selector
            Expanded(
              child: ExerciseSelectorWidget(
                selectedExerciseIds: _selection,
                onSelectionChanged: (newSelection) {
                  setState(() => _selection = newSelection);
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
