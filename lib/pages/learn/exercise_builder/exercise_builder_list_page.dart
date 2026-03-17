// lib/pages/learn/exercise_builder/exercise_builder_list_page.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../ble/ble_controller.dart';
import '../../../models/custom_exercise.dart';
import '../../../services/custom_exercise_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';
import 'exercise_builder_ai_create_page.dart';
import 'exercise_builder_preview_page.dart';

/// Landing page: list of user's exercises, edit/delete, and "Add new" (from scratch or with AI).
class ExerciseBuilderListPage extends StatefulWidget {
  final VoidCallback onBack;

  const ExerciseBuilderListPage({
    super.key,
    required this.onBack,
  });

  @override
  State<ExerciseBuilderListPage> createState() => _ExerciseBuilderListPageState();
}

class _ExerciseBuilderListPageState extends State<ExerciseBuilderListPage> {
  final CustomExerciseService _service = CustomExerciseService.instance;
  /// Single stream so the list updates in real time when exercises are saved elsewhere (same or other device).
  late final Stream<List<CustomExercise>> _exerciseStream = _service.streamExercises();

  void _openEditor(String? exerciseId) {
    if (exerciseId != null) {
      context.go('/learn/exercise-builder/$exerciseId');
    } else {
      context.go('/learn/exercise-builder/new');
    }
  }

  void _openPreview(CustomExercise exercise) {
    final hasDeviceSteps = exercise.steps.any((s) =>
        s is SensorTaskStep ||
        s is ToneTargetGameStep ||
        s is CoordinateTargetStep ||
        s is SingleAxisTargetStep);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ExerciseBuilderPreviewPage(
          exercise: exercise,
          onBack: () => Navigator.of(context).pop(),
          bleController: hasDeviceSteps ? BleController.I : null,
        ),
      ),
    );
  }

  void _openAICreate() {
    Navigator.of(context).push<CustomExercise?>(
      MaterialPageRoute(
        builder: (context) => ExerciseBuilderAICreatePage(
          onBack: () => Navigator.of(context).pop(),
          onApply: (exercise) => Navigator.of(context).pop(exercise),
        ),
      ),
    ).then((exercise) {
      if (exercise != null && mounted) {
        _service.saveExercise(exercise);
        _openEditor(exercise.id);
      }
    });
  }

  void _showAddNewChoice() {
    final l10n = LocalizationService.instance;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tr('add_new_exercise'),
                style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('add_new_exercise_subtitle'),
                style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha:0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.edit_note_rounded, color: AppTheme.primaryColor, size: 24),
                ),
                title: Text(
                  l10n.tr('build_from_scratch'),
                  style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary),
                ),
                subtitle: Text(
                  l10n.tr('build_from_scratch_desc'),
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
                ),
                onTap: () {
                  Navigator.pop(context);
                  HapticFeedback.lightImpact();
                  _createNewFromScratch();
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentPurple.withValues(alpha:0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded, color: AppTheme.accentPurple, size: 24),
                ),
                title: Text(
                  l10n.tr('describe_to_ai'),
                  style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary),
                ),
                subtitle: Text(
                  l10n.tr('describe_to_ai_desc'),
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
                ),
                onTap: () {
                  Navigator.pop(context);
                  HapticFeedback.lightImpact();
                  _openAICreate();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _createNewFromScratch() async {
    final ex = await _service.createNew();
    if (mounted) _openEditor(ex.id);
  }

  Future<void> _deleteExercise(CustomExercise ex) async {
    final l10n = LocalizationService.instance;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text(l10n.tr('delete_exercise')),
        content: Text(
          l10n.tr('delete_exercise_confirm').replaceAll('{title}', ex.title.isEmpty ? l10n.tr('untitled_exercise') : ex.title),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorColor),
            child: Text(l10n.tr('delete')),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _service.deleteExercise(ex.id);
    }
  }

  Future<void> _duplicateExercise(CustomExercise ex) async {
    try {
      final copy = await _service.duplicateExercise(ex.id);
      if (mounted) _openEditor(copy.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(LocalizationService.instance.tr('error_loading_exercise')), behavior: SnackBarBehavior.floating),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: widget.onBack,
        ),
        title: Text(
          l10n.tr('exercise_builder'),
          style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
        ),
      ),
      body: StreamBuilder<List<CustomExercise>>(
        stream: _exerciseStream,
        builder: (context, snapshot) {
          // On stream error, show empty state so the menu never shows "Could not load exercise"; user can pull-to-refresh.
          final exercises = snapshot.hasError ? <CustomExercise>[] : (snapshot.data ?? []);
          final loading = snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData;
          return RefreshIndicator(
            onRefresh: () async {
              await _service.listExercises();
            },
            color: AppTheme.primaryColor,
            child: loading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor))
                : exercises.isEmpty
                    ? LayoutBuilder(
                        builder: (context, constraints) => SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: constraints.maxHeight),
                            child: Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 900),
                                child: _buildEmptyState(l10n),
                              ),
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: _buildList(l10n, exercises),
                        ),
                      ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddNewChoice,
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.tr('add_new_exercise')),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
    );
  }

  Widget _buildEmptyState(LocalizationService l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.edit_note_rounded, size: 64, color: AppTheme.textTertiary),
            const SizedBox(height: 16),
            Text(
              l10n.tr('no_exercises_yet'),
              style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('no_exercises_yet_desc'),
              style: AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _showAddNewChoice,
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.tr('add_new_exercise')),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(LocalizationService l10n, List<CustomExercise> exercises) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
      itemCount: exercises.length,
      itemBuilder: (context, index) {
        final ex = exercises[index];
        return _ExerciseListTile(
          exercise: ex,
          onPreview: () => _openPreview(ex),
          onEdit: () => _openEditor(ex.id),
          onDuplicate: () => _duplicateExercise(ex),
          onDelete: () => _deleteExercise(ex),
        );
      },
    );
  }
}

class _ExerciseListTile extends StatelessWidget {
  final CustomExercise exercise;
  final VoidCallback onPreview;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  const _ExerciseListTile({
    required this.exercise,
    required this.onPreview,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final title = exercise.title.isEmpty ? l10n.tr('untitled_exercise') : exercise.title;
    final isPublished = exercise.isPublished;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppTheme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        side: BorderSide(color: AppTheme.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary, fontSize: 18),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isPublished
                                  ? AppTheme.accentGreen.withValues(alpha: 0.15)
                                  : AppTheme.textTertiary.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isPublished ? l10n.tr('published') : l10n.tr('draft'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isPublished ? AppTheme.accentGreen : AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (exercise.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          exercise.description,
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        '${exercise.steps.length} ${l10n.tr('step')}${exercise.steps.length == 1 ? '' : 's'}',
                        style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded),
                  color: AppTheme.cardColor,
                  onSelected: (value) {
                    switch (value) {
                      case 'preview':
                        onPreview();
                        break;
                      case 'edit':
                        onEdit();
                        break;
                      case 'duplicate':
                        onDuplicate();
                        break;
                      case 'delete':
                        onDelete();
                        break;
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(value: 'preview', child: ListTile(title: Text(l10n.tr('preview')), leading: const Icon(Icons.visibility_rounded, size: 20), contentPadding: EdgeInsets.zero)),
                    PopupMenuItem(value: 'edit', child: ListTile(title: Text(l10n.tr('edit')), leading: const Icon(Icons.edit_rounded, size: 20), contentPadding: EdgeInsets.zero)),
                    PopupMenuItem(value: 'duplicate', child: ListTile(title: Text(l10n.tr('duplicate')), leading: const Icon(Icons.copy_rounded, size: 20), contentPadding: EdgeInsets.zero)),
                    PopupMenuItem(value: 'delete', child: ListTile(title: Text(l10n.tr('delete'), style: const TextStyle(color: AppTheme.errorColor)), leading: const Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.errorColor), contentPadding: EdgeInsets.zero)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onPreview();
                  },
                  icon: const Icon(Icons.visibility_rounded, size: 18),
                  label: Text(l10n.tr('preview')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.primaryColor,
                    side: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.5)),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onEdit();
                  },
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: Text(l10n.tr('edit')),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
