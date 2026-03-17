// lib/pages/learn/exercise_builder/exercise_builder_page.dart
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../models/custom_exercise.dart';
import '../../../services/custom_exercise_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';
import '../../../ble/ble_controller.dart';
import '../../../models/ai_modify_conversation.dart';
import '../../../models/tone_configuration.dart';
import '../../../services/ai_modify_conversation_service.dart';
import '../../../services/exercise_builder_guard.dart';
import '../../../widgets/ai_modify_chat_dialog.dart';
import '../../../widgets/inline_animation_ai_panel.dart';
import 'exercise_builder_preview_page.dart';

enum _ExerciseBuilderLeaveChoice { saveDraftAndLeave, publishAndLeave, leaveWithoutSaving, cancel }

/// Block-based Exercise Builder: add, reorder, and edit steps (Explanation, Distance Task, Sound Task, Quiz).
class ExerciseBuilderPage extends StatefulWidget {
  final VoidCallback onBack;
  final String? exerciseId;

  const ExerciseBuilderPage({
    super.key,
    required this.onBack,
    this.exerciseId,
  });

  @override
  State<ExerciseBuilderPage> createState() => _ExerciseBuilderPageState();
}

class _ExerciseBuilderPageState extends State<ExerciseBuilderPage> {
  final CustomExerciseService _service = CustomExerciseService.instance;
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  CustomExercise? _exercise;
  bool _loading = true;
  bool _saving = false;
  /// Defer building the heavy steps list by one frame so opening an exercise doesn't freeze the app.
  bool _stepsListReady = false;
  /// Only build the heavy editor (InlineAnimationAiPanel etc.) for expanded steps so the list doesn't freeze.
  final Set<String> _expandedStepIds = {};
  /// Build the heavy editor only after this set contains step id (deferred by one frame so expand tap doesn't freeze).
  final Set<String> _editorReadyStepIds = {};
  /// When loading by id: 'not_found' or 'access_denied'; null when ok or new.
  String? _loadErrorReason;

  static const int _maxUndoStack = 50;
  final List<Map<String, dynamic>> _undoStack = [];
  final List<Map<String, dynamic>> _redoStack = [];

  /// Latest animation chat per step (messages + conversationId). Persisted to user account only on Save draft/Publish.
  final Map<String, ({List<AiModifyMessage> messages, String? conversationId})> _animationChatByStepId = {};

  /// Snapshot after last load or save; used to detect unsaved changes.
  String? _lastSavedSnapshot;

  /// Build a comparable snapshot of current state (title, description, exercise, chat lengths).
  String _computeSnapshot() {
    if (_exercise == null) return '';
    final ex = _exercise!.copyWith(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
    );
    final chatLengths = <String, int>{};
    for (final e in _animationChatByStepId.entries) {
      chatLengths[e.key] = e.value.messages.length;
    }
    final map = <String, dynamic>{
      'title': ex.title,
      'description': ex.description,
      'exercise': ex.toMap(),
      'chats': chatLengths,
    };
    return jsonEncode(map);
  }

  bool _hasUnsavedChanges() {
    if (_exercise == null || _lastSavedSnapshot == null) return false;
    return _computeSnapshot() != _lastSavedSnapshot;
  }

  /// Called when user tries to leave (back button or system back). If unsaved, shows dialog; otherwise leaves.
  Future<void> _onWantToLeave() async {
    if (!_hasUnsavedChanges()) {
      widget.onBack();
      return;
    }
    if (!mounted) return;
    final choice = await _showLeaveWithUnsavedDialog();
    if (!mounted) return;
    switch (choice) {
      case _ExerciseBuilderLeaveChoice.saveDraftAndLeave:
        await _saveDraft();
        if (!mounted) return;
        ExerciseBuilderGuard.instance.unregister();
        widget.onBack();
        break;
      case _ExerciseBuilderLeaveChoice.publishAndLeave:
        await _publish();
        if (!mounted) return;
        ExerciseBuilderGuard.instance.unregister();
        widget.onBack();
        break;
      case _ExerciseBuilderLeaveChoice.leaveWithoutSaving:
        ExerciseBuilderGuard.instance.unregister();
        widget.onBack();
        break;
      case _ExerciseBuilderLeaveChoice.cancel:
        break;
    }
  }

  Future<_ExerciseBuilderLeaveChoice> _showLeaveWithUnsavedDialog() async {
    final l10n = LocalizationService.instance;
    final result = await showDialog<_ExerciseBuilderLeaveChoice>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text(l10n.tr('unsaved_changes')),
        content: Text(l10n.tr('unsaved_changes_message')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_ExerciseBuilderLeaveChoice.leaveWithoutSaving),
            child: Text(l10n.tr('leave_without_saving')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(_ExerciseBuilderLeaveChoice.cancel),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(_ExerciseBuilderLeaveChoice.saveDraftAndLeave),
            icon: const Icon(Icons.save_rounded, size: 20),
            label: Text(l10n.tr('save_draft_and_leave')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(_ExerciseBuilderLeaveChoice.publishAndLeave),
            icon: const Icon(Icons.publish_rounded, size: 20),
            label: Text(l10n.tr('publish_and_leave')),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
    return result ?? _ExerciseBuilderLeaveChoice.cancel;
  }

  /// Called by [ExerciseBuilderGuard] when something else wants to navigate away (e.g. navbar).
  /// Shows the leave dialog and runs [onConfirmed] only when user chooses to leave.
  void _showLeaveDialogThen(void Function() onConfirmed) {
    _showLeaveWithUnsavedDialog().then((choice) {
      if (!mounted) return;
      switch (choice) {
        case _ExerciseBuilderLeaveChoice.saveDraftAndLeave:
          _saveDraft().then((_) {
            if (!mounted) return;
            // Unregister guard so the router redirect won't block navigation
            ExerciseBuilderGuard.instance.unregister();
            onConfirmed();
          });
          break;
        case _ExerciseBuilderLeaveChoice.publishAndLeave:
          _publish().then((_) {
            if (!mounted) return;
            ExerciseBuilderGuard.instance.unregister();
            onConfirmed();
          });
          break;
        case _ExerciseBuilderLeaveChoice.leaveWithoutSaving:
          // Unregister guard BEFORE navigating so the router redirect
          // doesn't intercept and re-show the dialog in a loop
          ExerciseBuilderGuard.instance.unregister();
          onConfirmed();
          break;
        case _ExerciseBuilderLeaveChoice.cancel:
          break;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _loadExercise();
    // Build path from widget so we don't need GoRouterState.of(context) in initState (can throw).
    final path = widget.exerciseId == null
        ? '/learn/exercise-builder/new'
        : '/learn/exercise-builder/${widget.exerciseId}';
    ExerciseBuilderGuard.instance.register(
      currentPath: path,
      hasUnsaved: _hasUnsavedChanges,
      showLeaveDialogThen: _showLeaveDialogThen,
      onNavigate: (targetPath) {
        if (mounted) context.go(targetPath);
      },
    );
  }

  @override
  void dispose() {
    ExerciseBuilderGuard.instance.unregister();
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadExercise() async {
    _loadErrorReason = null;
    if (widget.exerciseId != null && widget.exerciseId != 'new') {
      final ex = await _service.getExercise(widget.exerciseId!);
      final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (!mounted) return;
      if (ex == null) {
        setState(() {
          _exercise = null;
          _loading = false;
          _loadErrorReason = 'not_found';
        });
        return;
      }
      if (ex.creatorId != currentUserId) {
        setState(() {
          _exercise = null;
          _loading = false;
          _loadErrorReason = 'access_denied';
        });
        return;
      }
      setState(() {
        _exercise = ex;
        _titleController.text = ex.title;
        _descriptionController.text = ex.description;
        _stepsListReady = false;
      });
      _lastSavedSnapshot = _computeSnapshot();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _stepsListReady = true);
      });
    } else {
      await _createNew();
      if (mounted && _exercise != null) {
        context.go('/learn/exercise-builder/${_exercise!.id}');
        _lastSavedSnapshot = _computeSnapshot();
        return;
      }
    }
    if (mounted) {
      setState(() => _loading = false);
      if (_exercise != null) _lastSavedSnapshot = _computeSnapshot();
    }
  }

  Future<void> _createNew() async {
    final ex = await _service.createNew();
    if (mounted) {
      setState(() {
        _exercise = ex;
        _titleController.clear();
        _descriptionController.clear();
        _stepsListReady = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _stepsListReady = true);
      });
    }
  }

  void _pushUndo() {
    if (_exercise == null) return;
    final m = _exercise!.toMap();
    m['title'] = _titleController.text;
    m['description'] = _descriptionController.text;
    _undoStack.add(jsonDecode(jsonEncode(m)) as Map<String, dynamic>);
    if (_undoStack.length > _maxUndoStack) _undoStack.removeAt(0);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    final m = Map<String, dynamic>.from(_exercise!.toMap());
    m['title'] = _titleController.text;
    m['description'] = _descriptionController.text;
    _redoStack.add(jsonDecode(jsonEncode(m)) as Map<String, dynamic>);
    if (_redoStack.length > _maxUndoStack) _redoStack.removeAt(0);
    final restored = CustomExercise.fromMap(_undoStack.removeLast());
    setState(() {
      _exercise = restored;
      _titleController.text = restored.title;
      _descriptionController.text = restored.description;
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    final m = Map<String, dynamic>.from(_exercise!.toMap());
    m['title'] = _titleController.text;
    m['description'] = _descriptionController.text;
    _undoStack.add(jsonDecode(jsonEncode(m)) as Map<String, dynamic>);
    if (_undoStack.length > _maxUndoStack) _undoStack.removeAt(0);
    final restored = CustomExercise.fromMap(_redoStack.removeLast());
    setState(() {
      _exercise = restored;
      _titleController.text = restored.title;
      _descriptionController.text = restored.description;
    });
  }

  void _updateExercise(CustomExercise ex) {
    if (_exercise != null) {
      _pushUndo();
      _redoStack.clear();
    }
    setState(() => _exercise = ex);
  }

  Future<void> _showModifyExerciseDialog(BuildContext context) async {
    if (_exercise == null) return;
    List<AiModifyMessage>? messages;
    String? convId;
    try {
      final c = await AiModifyConversationService.instance
          .getLatestForExercise(_exercise!.id);
      messages = c?.messages;
      convId = c?.id;
    } catch (_) {}
    if (!context.mounted) return;
    await showModifyExerciseChatDialog(context,
      exercise: _exercise!,
      initialMessages: messages ?? [],
      initialConversationId: convId,
      onSuccess: (updated) {
        _updateExercise(updated);
        setState(() {
          _titleController.text = updated.title;
          _descriptionController.text = updated.description;
        });
      },
    );
  }

  /// Persist all animation step chat histories to the user account, then return exercise with updated step conversationIds.
  Future<CustomExercise> _persistAllAnimationChatsAndReturnExercise(CustomExercise exercise) async {
    final l10n = LocalizationService.instance;
    final svc = AiModifyConversationService.instance;
    List<ExerciseStep> newSteps = List<ExerciseStep>.from(exercise.steps);
    for (int i = 0; i < newSteps.length; i++) {
      final step = newSteps[i];
      final chat = _animationChatByStepId[step.id];
      if (chat == null || chat.messages.isEmpty) continue;
      try {
        String? conversationId = chat.conversationId;
        if (conversationId == null) {
          final c = await svc.create(
            type: AiModifyConversationType.animation,
            exerciseId: exercise.id,
            stepId: step.id,
            title: l10n.tr('create_animation_with_ai'),
            messages: chat.messages,
          );
          conversationId = c.id;
          AiModifyConversationService.setCachedAnimationChat(
              exercise.id, step.id, chat.messages, conversationId);
        } else {
          await svc.update(id: conversationId, messages: chat.messages);
          AiModifyConversationService.setCachedAnimationChat(
              exercise.id, step.id, chat.messages, conversationId);
        }
        if (step is ExplanationStep) {
          newSteps[i] = step.copyWith(animationConversationId: conversationId);
        } else if (step is AnimationStep) {
          newSteps[i] = step.copyWith(animationConversationId: conversationId);
        }
      } catch (_) {}
    }
    return exercise.copyWith(steps: newSteps);
  }

  Future<void> _saveDraft() async {
    if (_exercise == null || _saving) return;
    setState(() => _saving = true);
    CustomExercise updated = _exercise!.copyWith(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
    );
    try {
      updated = await _persistAllAnimationChatsAndReturnExercise(updated);
      await _service.saveExercise(updated);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(LocalizationService.instance.tr('error_saving_exercise')),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    if (mounted) {
      setState(() {
        _exercise = updated;
        _saving = false;
      });
      _lastSavedSnapshot = _computeSnapshot();
      if (widget.exerciseId == null) {
        context.go('/learn/exercise-builder/${updated.id}');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(LocalizationService.instance.tr('saved_draft')),
          backgroundColor: AppTheme.accentGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _publish() async {
    if (_exercise == null || _saving) return;
    await _saveDraft();
    if (!mounted) return;
    final updated = _exercise!.copyWith(isPublished: true);
    try {
      await _service.saveExercise(updated);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(LocalizationService.instance.tr('error_saving_exercise')),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    if (mounted) {
      setState(() => _exercise = updated);
      _lastSavedSnapshot = _computeSnapshot();
      if (widget.exerciseId == null) {
        context.go('/learn/exercise-builder/${updated.id}');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(LocalizationService.instance.tr('published')),
          backgroundColor: AppTheme.accentGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openPreview({bool useBle = false}) {
    if (_exercise == null) return;
    final ex = _exercise!.copyWith(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
    );
    final hasDeviceSteps = ex.steps.any((s) =>
        s is SensorTaskStep ||
        s is ToneTargetGameStep ||
        s is CoordinateTargetStep ||
        s is SingleAxisTargetStep);
    final passBle = useBle || hasDeviceSteps;
    final coordinateStepTargetCount = <String, int>{};
    for (final s in ex.steps) {
      if (s is CoordinateTargetStep) {
        coordinateStepTargetCount[s.id] = s.numberOfTargets.clamp(1, 50);
      }
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ExerciseBuilderPreviewPage(
          exercise: ex,
          onBack: () => Navigator.of(context).pop(),
          bleController: passBle ? BleController.I : null,
          coordinateStepTargetCount: coordinateStepTargetCount.isEmpty ? null : coordinateStepTargetCount,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    if (_loading) {
      return Scaffold(
        backgroundColor: AppTheme.surfaceColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: widget.onBack,
          ),
        ),
        body: const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor)),
      );
    }

    if (_exercise == null) {
      final isAccessDenied = _loadErrorReason == 'access_denied';
      final message = isAccessDenied
          ? l10n.tr('exercise_access_denied')
          : l10n.tr('error_loading_exercise');
      return Scaffold(
        backgroundColor: AppTheme.surfaceColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: widget.onBack,
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isAccessDenied ? Icons.lock_outline : Icons.error_outline_rounded,
                  size: 48,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.list_rounded, size: 20),
                  label: Text(l10n.tr('back_to_exercise_list')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !_hasUnsavedChanges(),
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        await _onWantToLeave();
      },
      child: Scaffold(
        backgroundColor: AppTheme.surfaceColor,
        appBar: _buildAppBar(l10n),
        body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                MediaQuery.of(context).size.width > 600 ? 32 : 20,
                16,
                MediaQuery.of(context).size.width > 600 ? 32 : 20,
                100,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeaderCard(l10n),
                      const SizedBox(height: 24),
                      _stepsListReady ? _buildStepsList(l10n) : _buildStepsListPlaceholder(l10n),
                      const SizedBox(height: 16),
                      _buildAddStepButton(l10n),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  PreferredSizeWidget _buildAppBar(LocalizationService l10n) {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: _onWantToLeave,
      ),
      title: Text(
        l10n.tr('exercise_builder'),
        style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
      ),
      actions: [
        IconButton(
          onPressed: _undoStack.isEmpty ? null : _undo,
          icon: const Icon(Icons.undo_rounded),
          tooltip: l10n.tr('undo'),
        ),
        IconButton(
          onPressed: _redoStack.isEmpty ? null : _redo,
          icon: const Icon(Icons.redo_rounded),
          tooltip: l10n.tr('redo'),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: () => _showModifyExerciseDialog(context),
          icon: const Icon(Icons.auto_fix_high_rounded, size: 20),
          label: Text(l10n.tr('modify_exercise_with_ai')),
        ),
        TextButton.icon(
          onPressed: _exercise!.steps.isEmpty ? null : () => _openPreview(useBle: false),
          icon: const Icon(Icons.preview_rounded, size: 20),
          label: Text(l10n.tr('preview')),
        ),
        const SizedBox(width: 8),
        TextButton.icon(
          onPressed: _saving ? null : _saveDraft,
          icon: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryColor),
                )
              : const Icon(Icons.save_rounded, size: 20),
          label: Text(l10n.tr('save_draft')),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: _saving ? null : _publish,
          icon: const Icon(Icons.publish_rounded, size: 20),
          label: Text(l10n.tr('publish')),
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.accentGreen,
            foregroundColor: Colors.white,
          ),
        ),
        const SizedBox(width: 16),
      ],
    );
  }

  Widget _buildHeaderCard(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.tr('exercise_title'),
            style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _titleController,
            style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: l10n.tr('exercise_title_hint'),
              hintStyle: TextStyle(color: AppTheme.textTertiary),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                borderSide: BorderSide(color: AppTheme.cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                borderSide: BorderSide(color: AppTheme.cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                borderSide: const BorderSide(color: AppTheme.primaryColor, width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.tr('exercise_description'),
            style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _descriptionController,
            style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
            maxLines: 2,
            decoration: InputDecoration(
              hintText: l10n.tr('exercise_description_hint'),
              hintStyle: TextStyle(color: AppTheme.textTertiary),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                borderSide: BorderSide(color: AppTheme.cardBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                borderSide: BorderSide(color: AppTheme.cardBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                borderSide: const BorderSide(color: AppTheme.primaryColor, width: 2),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          _buildLanguageSelector(l10n),
        ],
      ),
    );
  }

  Widget _buildLanguageSelector(LocalizationService l10n) {
    final exercise = _exercise;
    if (exercise == null) return const SizedBox.shrink();
    final mode = exercise.languageMode;
    final fixed = exercise.fixedLanguage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.tr('exercise_language'),
          style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 8),
        _LanguageOptionTile(
          selected: mode == ExerciseLanguageMode.userPreferred,
          icon: Icons.person_rounded,
          title: l10n.tr('exercise_language_user_preferred'),
          subtitle: l10n.tr('exercise_language_user_preferred_desc'),
          onTap: () {
            _updateExercise(exercise.copyWith(
              languageMode: ExerciseLanguageMode.userPreferred,
              clearFixedLanguage: true,
            ));
          },
        ),
        const SizedBox(height: 8),
        _LanguageOptionTile(
          selected: mode == ExerciseLanguageMode.fixed,
          icon: Icons.language_rounded,
          title: l10n.tr('exercise_language_fixed'),
          subtitle: l10n.tr('exercise_language_fixed_desc'),
          onTap: () {
            _updateExercise(exercise.copyWith(
              languageMode: ExerciseLanguageMode.fixed,
              fixedLanguage: fixed ?? l10n.languageCode,
            ));
          },
          trailing: mode == ExerciseLanguageMode.fixed
              ? _buildFixedLanguageDropdown(fixed ?? 'en')
              : null,
        ),
      ],
    );
  }

  Widget _buildFixedLanguageDropdown(String currentCode) {
    const languages = [
      ('en', 'English'),
      ('de', 'Deutsch'),
      ('hu', 'Magyar'),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
        border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.5)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: currentCode,
          dropdownColor: AppTheme.cardColor,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          icon: const Icon(Icons.arrow_drop_down_rounded, color: AppTheme.primaryColor),
          items: languages
              .map((lang) => DropdownMenuItem(
                    value: lang.$1,
                    child: Text(lang.$2),
                  ))
              .toList(),
          onChanged: (code) {
            if (code == null || _exercise == null) return;
            _updateExercise(_exercise!.copyWith(fixedLanguage: code));
          },
        ),
      ),
    );
  }

  Widget _buildStepsListPlaceholder(LocalizationService l10n) {
    return SizedBox(
      height: 48,
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryColor),
        ),
      ),
    );
  }

  Widget _buildStepsList(LocalizationService l10n) {
    final steps = _exercise!.steps;
    if (steps.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40),
        decoration: BoxDecoration(
          color: AppTheme.cardColor.withValues(alpha:0.5),
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          border: Border.all(color: AppTheme.cardBorder, style: BorderStyle.solid),
        ),
        child: Column(
          children: [
            Icon(Icons.add_circle_outline_rounded, size: 48, color: AppTheme.textTertiary),
            const SizedBox(height: 12),
            Text(
              l10n.tr('add_first_step'),
              style: AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.tr('add_first_step_hint'),
              style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorder: (oldIndex, newIndex) {
        if (newIndex > oldIndex) newIndex--;
        final newSteps = List<ExerciseStep>.from(steps);
        final item = newSteps.removeAt(oldIndex);
        newSteps.insert(newIndex, item);
        final reordered = _withOrder(newSteps);
        _updateExercise(_exercise!.copyWith(steps: reordered));
      },
      itemCount: steps.length,
      itemBuilder: (context, index) {
        final step = steps[index];
        final isExpanded = _expandedStepIds.contains(step.id);
        final editorReady = _editorReadyStepIds.contains(step.id);
        return _StepBlockCard(
          key: ValueKey(step.id),
          step: step,
          index: index + 1,
          exerciseId: _exercise!.id,
          isExpanded: isExpanded,
          isEditorReady: editorReady,
          onToggleExpand: () {
            setState(() {
              if (_expandedStepIds.contains(step.id)) {
                _expandedStepIds.remove(step.id);
              } else {
                _expandedStepIds.add(step.id);
                if (!_editorReadyStepIds.contains(step.id)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _expandedStepIds.contains(step.id)) {
                        setState(() => _editorReadyStepIds.add(step.id));
                      }
                    });
                  });
                }
              }
            });
          },
          onChanged: (updated) {
            final newSteps = List<ExerciseStep>.from(steps);
            final idx = newSteps.indexWhere((s) => s.id == step.id);
            if (idx >= 0) {
              newSteps[idx] = updated;
              _updateExercise(_exercise!.copyWith(steps: newSteps));
            }
          },
          onDelete: () {
            final newSteps = steps.where((s) => s.id != step.id).toList();
            _updateExercise(_exercise!.copyWith(steps: _withOrder(newSteps)));
            _expandedStepIds.remove(step.id);
          },
          onAnimationChatUpdated: (stepId, messages, conversationId) {
            setState(() {
              _animationChatByStepId[stepId] = (messages: messages, conversationId: conversationId);
            });
          },
          buildEditorPlaceholder: _buildEditorPlaceholder,
        );
      },
    );
  }

  Widget _buildEditorPlaceholder() {
    return SizedBox(
      height: 120,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryColor),
            ),
            const SizedBox(height: 12),
            Text(
              'Loading editor…',
              style: TextStyle(color: AppTheme.textTertiary, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  List<ExerciseStep> _withOrder(List<ExerciseStep> steps) {
    return steps.asMap().entries.map((e) => e.value.copyWithOrder(e.key)).toList();
  }

  Widget _buildAddStepButton(LocalizationService l10n) {
    return OutlinedButton.icon(
      onPressed: () => _showAddStepPicker(l10n),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        side: BorderSide(color: AppTheme.primaryColor.withValues(alpha:0.5)),
        foregroundColor: AppTheme.primaryColor,
      ),
      icon: const Icon(Icons.add_rounded),
      label: Text(l10n.tr('add_step')),
    );
  }

  void _showAddStepPicker(LocalizationService l10n) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => _AddStepDialog(
        l10n: l10n,
        onSelect: (type) {
          Navigator.of(context).pop();
          _addStep(type);
        },
        onCancel: () => Navigator.of(context).pop(),
      ),
    );
  }

  void _addStep(ExerciseStepType type) {
    final l10n = LocalizationService.instance;
    final steps = List<ExerciseStep>.from(_exercise!.steps);
    final id = const Uuid().v4();
    final order = steps.length;
    final newStep = switch (type) {
      ExerciseStepType.explanation => ExplanationStep(id: id, order: order),
      ExerciseStepType.animation => AnimationStep(id: id, order: order),
      ExerciseStepType.distanceTask => SensorTaskStep(
          id: id,
          order: order,
          taskType: SensorTaskType.distanceReading,
        ),
      ExerciseStepType.soundTask => SensorTaskStep(
          id: id,
          order: order,
          taskType: SensorTaskType.toneMatch,
        ),
      ExerciseStepType.holdTask => SensorTaskStep(
          id: id,
          order: order,
          taskType: SensorTaskType.holdDistance,
          successCondition: SensorSuccessCondition.withinRange,
          rangeMinCm: 10,
          rangeMaxCm: 30,
          holdDurationSeconds: 3,
        ),
      ExerciseStepType.sequenceTask => SensorTaskStep(
          id: id,
          order: order,
          taskType: SensorTaskType.toneSequence,
          targetTones: ['C4', 'E4', 'G4'],
        ),
      ExerciseStepType.toneTargetGame => ToneTargetGameStep(
          id: id,
          order: order,
          challenges: [
            ToneTargetChallenge(instruction: 'Hit the deepest tone', kind: ToneTargetKind.single, toneSingle: 'C3'),
            ToneTargetChallenge(instruction: 'Hit a high tone (e.g. like a small mouse)', kind: ToneTargetKind.single, toneSingle: 'A4'),
          ],
          triesPerTarget: 1,
          completionMode: ToneTargetCompletionMode.count,
          completionCount: 2,
        ),
      ExerciseStepType.coordinateTarget => CoordinateTargetStep(
          id: id,
          order: order,
          instructions: l10n.tr('coordinate_target_instructions_default'),
          xMin: 0,
          xMax: 10,
          yMin: 0,
          yMax: 10,
          targetX: 5,
          targetY: 5,
          tolerance: 0.5,
          showTargetPoint: true,
          holdDurationSeconds: 2.0,
          targetMode: CoordinateTargetMode.fixed,
          numberOfTargets: 1,
          targetPoints: const [],
          randomStyle: CoordinateRandomStyle.wholeNumbers,
        ),
      ExerciseStepType.singleAxisTarget => SingleAxisTargetStep(
          id: id,
          order: order,
          instructions: l10n.tr('single_axis_target_instructions_default'),
          axis: DeviceAxis.x,
          axisMin: 0,
          axisMax: 10,
          targetValue: 5,
          tolerance: 0.5,
        ),
      ExerciseStepType.quiz => QuizStep(id: id, order: order),
      ExerciseStepType.matching => MatchingStep(id: id, order: order),
      ExerciseStepType.fillBlanks => FillBlanksStep(id: id, order: order),
      ExerciseStepType.trueFalse => TrueFalseStep(id: id, order: order),
      ExerciseStepType.ordering => OrderingStep(id: id, order: order),
      ExerciseStepType.infoCard => InfoCardStep(id: id, order: order),
      ExerciseStepType.freeResponse => FreeResponseStep(id: id, order: order),
      ExerciseStepType.calculation => CalculationStep(id: id, order: order),
      ExerciseStepType.sortCategories => SortCategoriesStep(id: id, order: order),
    };
    steps.add(newStep);
    _updateExercise(_exercise!.copyWith(steps: steps));
    HapticFeedback.lightImpact();
  }
}

class _AddStepTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onTap;

  const _AddStepTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accentColor = AppTheme.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accentColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, height: 1.35),
                    ),
                  ],
                ),
              ),
              Icon(Icons.add_circle_outline_rounded, size: 20, color: accentColor.withValues(alpha: 0.7)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered dialog for adding a step: structured by category, easy to scan.
class _AddStepDialog extends StatelessWidget {
  final LocalizationService l10n;
  final void Function(ExerciseStepType type) onSelect;
  final VoidCallback onCancel;

  const _AddStepDialog({
    required this.l10n,
    required this.onSelect,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.of(context).size.height * 0.88;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: maxH),
        child: Container(
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 12, 16),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  border: Border(bottom: BorderSide(color: AppTheme.cardBorder)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.tr('add_step'),
                            style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.tr('choose_step_type'),
                            style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: onCancel,
                      icon: const Icon(Icons.close_rounded),
                      style: IconButton.styleFrom(foregroundColor: AppTheme.textSecondary),
                      tooltip: l10n.tr('close'),
                    ),
                  ],
                ),
              ),
              // Scrollable list of categories and step types
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DialogSection(
                        label: l10n.tr('cat_info_content'),
                        icon: Icons.article_rounded,
                        color: AppTheme.primaryColor,
                        children: [
                          _AddStepTile(icon: Icons.text_snippet_rounded, title: l10n.tr('block_explanation'), subtitle: l10n.tr('block_explanation_desc'), accentColor: AppTheme.primaryColor, onTap: () => onSelect(ExerciseStepType.explanation)),
                          _AddStepTile(icon: Icons.lightbulb_rounded, title: l10n.tr('block_info_card'), subtitle: l10n.tr('block_info_card_desc'), accentColor: AppTheme.primaryColor, onTap: () => onSelect(ExerciseStepType.infoCard)),
                        ],
                      ),
                      _DialogSection(
                        label: l10n.tr('cat_visuals'),
                        icon: Icons.animation_rounded,
                        color: AppTheme.accentPink,
                        children: [
                          _AddStepTile(icon: Icons.animation_rounded, title: l10n.tr('block_animation'), subtitle: l10n.tr('block_animation_desc'), accentColor: AppTheme.accentPink, onTap: () => onSelect(ExerciseStepType.animation)),
                        ],
                      ),
                      _DialogSection(
                        label: l10n.tr('cat_knowledge_check'),
                        icon: Icons.fact_check_rounded,
                        color: AppTheme.accentYellow,
                        children: [
                          _AddStepTile(icon: Icons.quiz_rounded, title: l10n.tr('block_quiz'), subtitle: l10n.tr('block_quiz_desc'), accentColor: AppTheme.accentYellow, onTap: () => onSelect(ExerciseStepType.quiz)),
                          _AddStepTile(icon: Icons.thumbs_up_down_rounded, title: l10n.tr('block_true_false'), subtitle: l10n.tr('block_true_false_desc'), accentColor: AppTheme.accentYellow, onTap: () => onSelect(ExerciseStepType.trueFalse)),
                          _AddStepTile(icon: Icons.short_text_rounded, title: l10n.tr('block_fill_blanks'), subtitle: l10n.tr('block_fill_blanks_desc'), accentColor: const Color(0xFF26A69A), onTap: () => onSelect(ExerciseStepType.fillBlanks)),
                          _AddStepTile(icon: Icons.compare_arrows_rounded, title: l10n.tr('block_matching'), subtitle: l10n.tr('block_matching_desc'), accentColor: const Color(0xFF26A69A), onTap: () => onSelect(ExerciseStepType.matching)),
                          _AddStepTile(icon: Icons.sort_rounded, title: l10n.tr('block_ordering'), subtitle: l10n.tr('block_ordering_desc'), accentColor: const Color(0xFFAB47BC), onTap: () => onSelect(ExerciseStepType.ordering)),
                          _AddStepTile(icon: Icons.category_rounded, title: l10n.tr('block_sort_categories'), subtitle: l10n.tr('block_sort_categories_desc'), accentColor: const Color(0xFF8E24AA), onTap: () => onSelect(ExerciseStepType.sortCategories)),
                        ],
                      ),
                      _DialogSection(
                        label: l10n.tr('cat_maths'),
                        icon: Icons.calculate_rounded,
                        color: const Color(0xFFE65100),
                        children: [
                          _AddStepTile(icon: Icons.calculate_rounded, title: l10n.tr('block_calculation'), subtitle: l10n.tr('block_calculation_desc'), accentColor: const Color(0xFFE65100), onTap: () => onSelect(ExerciseStepType.calculation)),
                        ],
                      ),
                      _DialogSection(
                        label: l10n.tr('cat_writing'),
                        icon: Icons.edit_note_rounded,
                        color: const Color(0xFF00897B),
                        children: [
                          _AddStepTile(icon: Icons.edit_note_rounded, title: l10n.tr('block_free_response'), subtitle: l10n.tr('block_free_response_desc'), accentColor: const Color(0xFF00897B), onTap: () => onSelect(ExerciseStepType.freeResponse)),
                        ],
                      ),
                      _DialogSection(
                        label: l10n.tr('cat_steamflow_device'),
                        icon: Icons.sensors_rounded,
                        color: AppTheme.accentGreen,
                        children: [
                          _AddStepTile(icon: Icons.straighten_rounded, title: l10n.tr('block_distance_task'), subtitle: l10n.tr('block_distance_task_desc'), accentColor: AppTheme.accentGreen, onTap: () => onSelect(ExerciseStepType.distanceTask)),
                          _AddStepTile(icon: Icons.music_note_rounded, title: l10n.tr('block_sound_task'), subtitle: l10n.tr('block_sound_task_desc'), accentColor: AppTheme.accentPurple, onTap: () => onSelect(ExerciseStepType.soundTask)),
                          _AddStepTile(icon: Icons.timer_rounded, title: l10n.tr('block_hold_task'), subtitle: l10n.tr('block_hold_task_desc'), accentColor: const Color(0xFF00897B), onTap: () => onSelect(ExerciseStepType.holdTask)),
                          _AddStepTile(icon: Icons.queue_music_rounded, title: l10n.tr('block_sequence_task'), subtitle: l10n.tr('block_sequence_task_desc'), accentColor: const Color(0xFF7B1FA2), onTap: () => onSelect(ExerciseStepType.sequenceTask)),
                          _AddStepTile(icon: Icons.games_rounded, title: l10n.tr('block_tone_target_game'), subtitle: l10n.tr('block_tone_target_game_desc'), accentColor: const Color(0xFFE91E63), onTap: () => onSelect(ExerciseStepType.toneTargetGame)),
                        ],
                      ),
                      _DialogSection(
                        label: l10n.tr('cat_maths_device'),
                        icon: Icons.analytics_rounded,
                        color: const Color(0xFF1565C0),
                        children: [
                          _AddStepTile(icon: Icons.gps_fixed_rounded, title: l10n.tr('block_coordinate_target'), subtitle: l10n.tr('block_coordinate_target_desc'), accentColor: const Color(0xFF1565C0), onTap: () => onSelect(ExerciseStepType.coordinateTarget)),
                          _AddStepTile(icon: Icons.show_chart_rounded, title: l10n.tr('block_single_axis_target'), subtitle: l10n.tr('block_single_axis_target_desc'), accentColor: const Color(0xFF2E7D32), onTap: () => onSelect(ExerciseStepType.singleAxisTarget)),
                        ],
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

/// One category block in the add-step dialog: label + list of step tiles.
class _DialogSection extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final List<Widget> children;

  const _DialogSection({
    required this.label,
    required this.icon,
    required this.color,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: color),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: Column(
              children: [
                for (int i = 0; i < children.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: AppTheme.cardBorder),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StepBlockCard extends StatelessWidget {
  final ExerciseStep step;
  final int index;
  final String exerciseId;
  final bool isExpanded;
  final bool isEditorReady;
  final VoidCallback onToggleExpand;
  final ValueChanged<ExerciseStep> onChanged;
  final VoidCallback onDelete;
  final void Function(String stepId, List<AiModifyMessage> messages, String? conversationId) onAnimationChatUpdated;
  final Widget Function() buildEditorPlaceholder;

  const _StepBlockCard({
    super.key,
    required this.step,
    required this.index,
    required this.exerciseId,
    required this.isExpanded,
    required this.isEditorReady,
    required this.onToggleExpand,
    required this.onChanged,
    required this.onDelete,
    required this.onAnimationChatUpdated,
    required this.buildEditorPlaceholder,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final (IconData icon, String label, Color color) = switch (step.type) {
      ExerciseStepType.explanation => (Icons.text_snippet_rounded, l10n.tr('block_explanation'), AppTheme.primaryColor),
      ExerciseStepType.animation => (Icons.animation_rounded, l10n.tr('block_animation'), AppTheme.accentPink),
      ExerciseStepType.distanceTask => (Icons.straighten_rounded, l10n.tr('block_distance_task'), AppTheme.accentGreen),
      ExerciseStepType.soundTask => (Icons.music_note_rounded, l10n.tr('block_sound_task'), AppTheme.accentPurple),
      ExerciseStepType.holdTask => (Icons.timer_rounded, l10n.tr('block_hold_task'), const Color(0xFF00897B)),
      ExerciseStepType.sequenceTask => (Icons.queue_music_rounded, l10n.tr('block_sequence_task'), const Color(0xFF7B1FA2)),
      ExerciseStepType.toneTargetGame => (Icons.games_rounded, l10n.tr('block_tone_target_game'), const Color(0xFFE91E63)),
      ExerciseStepType.coordinateTarget => (Icons.gps_fixed_rounded, l10n.tr('block_coordinate_target'), const Color(0xFF1565C0)),
      ExerciseStepType.singleAxisTarget => (Icons.show_chart_rounded, l10n.tr('block_single_axis_target'), const Color(0xFF2E7D32)),
      ExerciseStepType.quiz => (Icons.quiz_rounded, l10n.tr('block_quiz'), AppTheme.accentYellow),
      ExerciseStepType.matching => (Icons.compare_arrows_rounded, l10n.tr('block_matching'), const Color(0xFF26A69A)),
      ExerciseStepType.fillBlanks => (Icons.short_text_rounded, l10n.tr('block_fill_blanks'), const Color(0xFFEF6C00)),
      ExerciseStepType.trueFalse => (Icons.thumbs_up_down_rounded, l10n.tr('block_true_false'), const Color(0xFF5C6BC0)),
      ExerciseStepType.ordering => (Icons.sort_rounded, l10n.tr('block_ordering'), const Color(0xFFAB47BC)),
      ExerciseStepType.infoCard => (Icons.lightbulb_rounded, l10n.tr('block_info_card'), const Color(0xFF42A5F5)),
      ExerciseStepType.freeResponse => (Icons.edit_note_rounded, l10n.tr('block_free_response'), const Color(0xFF00897B)),
      ExerciseStepType.calculation => (Icons.calculate_rounded, l10n.tr('block_calculation'), const Color(0xFFE65100)),
      ExerciseStepType.sortCategories => (Icons.category_rounded, l10n.tr('block_sort_categories'), const Color(0xFF8E24AA)),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: AppTheme.cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        side: BorderSide(color: AppTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: color.withValues(alpha:0.12),
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(AppTheme.radiusMedium),
              bottom: Radius.circular(isExpanded ? 0 : AppTheme.radiusMedium),
            ),
            child: ReorderableDragStartListener(
              index: index - 1,
              child: InkWell(
                onTap: onToggleExpand,
                borderRadius: BorderRadius.vertical(
                  top: const Radius.circular(AppTheme.radiusMedium),
                  bottom: Radius.circular(isExpanded ? 0 : AppTheme.radiusMedium),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.drag_handle_rounded, color: AppTheme.textTertiary, size: 22),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha:0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${l10n.tr('step')} $index',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(icon, color: color, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color),
                        ),
                      ),
                      Icon(
                        isExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: AppTheme.textTertiary,
                        size: 24,
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 22),
                        onPressed: onDelete,
                        color: AppTheme.textTertiary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.all(16),
              child: isEditorReady
                  ? _StepEditor(
                      step: step,
                      exerciseId: exerciseId,
                      onChanged: onChanged,
                      onAnimationChatUpdated: onAnimationChatUpdated,
                    )
                  : buildEditorPlaceholder(),
            ),
        ],
      ),
    );
  }
}

class _StepEditor extends StatelessWidget {
  final ExerciseStep step;
  final String exerciseId;
  final ValueChanged<ExerciseStep> onChanged;
  final void Function(String stepId, List<AiModifyMessage> messages, String? conversationId) onAnimationChatUpdated;

  const _StepEditor({
    required this.step,
    required this.exerciseId,
    required this.onChanged,
    required this.onAnimationChatUpdated,
  });

  @override
  Widget build(BuildContext context) {
    return switch (step) {
      ExplanationStep s => _ExplanationEditor(step: s, exerciseId: exerciseId, onChanged: (v) => onChanged(v), onAnimationChatUpdated: onAnimationChatUpdated),
      AnimationStep s => _AnimationEditor(step: s, exerciseId: exerciseId, onChanged: (v) => onChanged(v), onAnimationChatUpdated: onAnimationChatUpdated),
      SensorTaskStep s => _SensorTaskEditor(step: s, onChanged: (v) => onChanged(v)),
      QuizStep s => _QuizEditor(step: s, onChanged: (v) => onChanged(v)),
      MatchingStep s => _MatchingEditor(step: s, onChanged: (v) => onChanged(v)),
      FillBlanksStep s => _FillBlanksEditor(step: s, onChanged: (v) => onChanged(v)),
      TrueFalseStep s => _TrueFalseEditor(step: s, onChanged: (v) => onChanged(v)),
      OrderingStep s => _OrderingEditor(step: s, onChanged: (v) => onChanged(v)),
      InfoCardStep s => _InfoCardEditor(step: s, onChanged: (v) => onChanged(v)),
      FreeResponseStep s => _FreeResponseEditor(step: s, onChanged: (v) => onChanged(v)),
      CalculationStep s => _CalculationEditor(step: s, onChanged: (v) => onChanged(v)),
      SortCategoriesStep s => _SortCategoriesEditor(step: s, onChanged: (v) => onChanged(v)),
      ToneTargetGameStep s => _ToneTargetGameEditor(step: s, onChanged: (v) => onChanged(v)),
      CoordinateTargetStep s => _CoordinateTargetEditor(step: s, onChanged: (v) => onChanged(v)),
      SingleAxisTargetStep s => _SingleAxisTargetEditor(step: s, onChanged: (v) => onChanged(v)),
      _ => const SizedBox.shrink(),
    };
  }
}

class _ExplanationEditor extends StatefulWidget {
  final ExplanationStep step;
  final String exerciseId;
  final ValueChanged<ExplanationStep> onChanged;
  final void Function(String stepId, List<AiModifyMessage> messages, String? conversationId) onAnimationChatUpdated;

  const _ExplanationEditor({
    required this.step,
    required this.exerciseId,
    required this.onChanged,
    required this.onAnimationChatUpdated,
  });

  @override
  State<_ExplanationEditor> createState() => _ExplanationEditorState();
}

class _ExplanationEditorState extends State<_ExplanationEditor> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.step.content);
  }

  @override
  void didUpdateWidget(_ExplanationEditor oldWidget) {
    if (oldWidget.step.content != widget.step.content && _controller.text != widget.step.content) {
      _controller.text = widget.step.content;
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clearStepAnimationAndChat(ExplanationStep step) {
    if (step.animationConversationId != null) {
      AiModifyConversationService.instance.delete(step.animationConversationId!);
    }
    widget.onChanged(step.copyWith(animationDescription: '', animationType: '', animationConfig: {}, clearAnimationConversationId: true));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.tr('content'),
          style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          maxLines: 6,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('explanation_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              borderSide: BorderSide(color: AppTheme.cardBorder),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          onChanged: (text) => widget.onChanged(widget.step.copyWith(content: text)),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.tr('add_image_placeholder'),
          style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontStyle: FontStyle.italic),
        ),
        const SizedBox(height: 16),
        InlineAnimationAiPanel(
          exerciseId: widget.exerciseId,
          stepId: widget.step.id,
          initialConfig: widget.step.animationConfig,
          initialCaption: null,
          initialDescription: widget.step.animationDescription,
          initialConversationId: widget.step.animationConversationId,
          onApply: (r, conversationId) => widget.onChanged(widget.step.copyWith(
            animationDescription: r.animationDescription ?? widget.step.animationDescription,
            animationType: r.animationType ?? 'schema',
            animationConfig: r.animationConfig ?? {},
            animationConversationId: conversationId ?? widget.step.animationConversationId,
          )),
          onDeleteAnimation: () => _clearStepAnimationAndChat(widget.step),
          onChatUpdated: (messages, conversationId) => widget.onAnimationChatUpdated(widget.step.id, messages, conversationId),
        ),
      ],
    );
  }
}

class _AnimationEditor extends StatefulWidget {
  final AnimationStep step;
  final String exerciseId;
  final ValueChanged<AnimationStep> onChanged;
  final void Function(String stepId, List<AiModifyMessage> messages, String? conversationId) onAnimationChatUpdated;

  const _AnimationEditor({
    required this.step,
    required this.exerciseId,
    required this.onChanged,
    required this.onAnimationChatUpdated,
  });

  @override
  State<_AnimationEditor> createState() => _AnimationEditorState();
}

class _AnimationEditorState extends State<_AnimationEditor> {
  late TextEditingController _captionController;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController(text: widget.step.caption);
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  void _clearStepAnimationAndChat(AnimationStep step) {
    if (step.animationConversationId != null) {
      AiModifyConversationService.instance.delete(step.animationConversationId!);
    }
    widget.onChanged(step.copyWith(animationDescription: '', animationType: '', animationConfig: {}, clearAnimationConversationId: true));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('caption_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _captionController,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('animation_caption_hint'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(caption: v)),
        ),
        const SizedBox(height: 16),
        InlineAnimationAiPanel(
          exerciseId: widget.exerciseId,
          stepId: widget.step.id,
          initialConfig: widget.step.animationConfig,
          initialCaption: widget.step.caption,
          initialDescription: widget.step.animationDescription,
          initialConversationId: widget.step.animationConversationId,
          onApply: (r, conversationId) => widget.onChanged(widget.step.copyWith(
            animationDescription: r.animationDescription ?? widget.step.animationDescription,
            animationType: r.animationType ?? widget.step.animationType,
            animationConfig: r.animationConfig ?? widget.step.animationConfig,
            caption: r.caption ?? widget.step.caption,
            animationConversationId: conversationId ?? widget.step.animationConversationId,
          )),
          onDeleteAnimation: () => _clearStepAnimationAndChat(widget.step),
          onChatUpdated: (messages, conversationId) => widget.onAnimationChatUpdated(widget.step.id, messages, conversationId),
        ),
      ],
    );
  }
}

class _SensorTaskEditor extends StatefulWidget {
  final SensorTaskStep step;
  final ValueChanged<SensorTaskStep> onChanged;

  const _SensorTaskEditor({required this.step, required this.onChanged});

  @override
  State<_SensorTaskEditor> createState() => _SensorTaskEditorState();
}

class _SensorTaskEditorState extends State<_SensorTaskEditor> {
  late TextEditingController _instructionsController;
  late TextEditingController _successMessageController;

  @override
  void initState() {
    super.initState();
    _instructionsController = TextEditingController(text: widget.step.instructions);
    _successMessageController = TextEditingController(text: widget.step.successMessage ?? '');
  }

  @override
  void dispose() {
    _instructionsController.dispose();
    _successMessageController.dispose();
    super.dispose();
  }

  void _update(SensorTaskStep s) => widget.onChanged(s);

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final isDistance = widget.step.taskType == SensorTaskType.distanceReading;
    final isHold = widget.step.taskType == SensorTaskType.holdDistance;
    final isSound = widget.step.taskType == SensorTaskType.toneMatch;
    final isSequence = widget.step.taskType == SensorTaskType.toneSequence;
    final showDistanceFields = isDistance || isHold;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('instructions'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _instructionsController,
          maxLines: 3,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('task_instructions_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => _update(widget.step.copyWith(instructions: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('sensor_side'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        DropdownButtonFormField<SensorSide>(
          value: widget.step.sensorSide,
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          dropdownColor: AppTheme.cardColor,
          items: [
            DropdownMenuItem(value: SensorSide.left, child: Text(l10n.tr('sensor_side_left'))),
            DropdownMenuItem(value: SensorSide.right, child: Text(l10n.tr('sensor_side_right'))),
            DropdownMenuItem(value: SensorSide.both, child: Text(l10n.tr('sensor_side_both'))),
          ],
          onChanged: (v) {
            if (v != null) _update(widget.step.copyWith(sensorSide: v));
          },
        ),
        if (showDistanceFields) ...[
          const SizedBox(height: 16),
          Text(l10n.tr('success_condition'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
          const SizedBox(height: 6),
          DropdownButtonFormField<SensorSuccessCondition>(
            value: widget.step.successCondition,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            dropdownColor: AppTheme.cardColor,
            items: [
              DropdownMenuItem(value: SensorSuccessCondition.anyReading, child: Text(l10n.tr('success_any_reading'))),
              DropdownMenuItem(value: SensorSuccessCondition.withinRange, child: Text(l10n.tr('success_within_range'))),
              DropdownMenuItem(value: SensorSuccessCondition.exactValue, child: Text(l10n.tr('success_exact_value'))),
            ],
            onChanged: (v) {
              if (v != null) _update(widget.step.copyWith(successCondition: v));
            },
          ),
        ],
        if (showDistanceFields && widget.step.successCondition == SensorSuccessCondition.withinRange) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: widget.step.rangeMinCm?.toString() ?? '',
                  decoration: InputDecoration(labelText: l10n.tr('range_min_cm'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) {
                    final min = double.tryParse(v);
                    _update(widget.step.copyWith(rangeMinCm: min));
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  initialValue: widget.step.rangeMaxCm?.toString() ?? '',
                  decoration: InputDecoration(labelText: l10n.tr('range_max_cm'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (v) {
                    final max = double.tryParse(v);
                    _update(widget.step.copyWith(rangeMaxCm: max));
                  },
                ),
              ),
            ],
          ),
        ],
        if (showDistanceFields && widget.step.successCondition == SensorSuccessCondition.exactValue) ...[
          const SizedBox(height: 12),
          TextFormField(
            initialValue: widget.step.targetValueCm?.toString() ?? '',
            decoration: InputDecoration(labelText: l10n.tr('target_cm'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) {
              final t = double.tryParse(v);
              _update(widget.step.copyWith(targetValueCm: t));
            },
          ),
        ],
        if (isHold) ...[
          const SizedBox(height: 12),
          Text(l10n.tr('hold_duration_seconds'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
          const SizedBox(height: 6),
          TextFormField(
            initialValue: widget.step.holdDurationSeconds?.toString() ?? '3',
            decoration: InputDecoration(
              hintText: '3',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final sec = int.tryParse(v);
              _update(widget.step.copyWith(holdDurationSeconds: sec != null && sec > 0 ? sec : 3));
            },
          ),
        ],
        if (isSound) ...[
          const SizedBox(height: 12),
          Text(l10n.tr('target_tone'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            value: widget.step.targetTone != null && ToneConfiguration.allTones.contains(widget.step.targetTone)
                ? widget.step.targetTone
                : 'C4',
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            dropdownColor: AppTheme.cardColor,
            items: ToneConfiguration.allTones.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
            onChanged: (v) => _update(widget.step.copyWith(targetTone: v)),
          ),
        ],
        if (isSequence) ...[
          const SizedBox(height: 12),
          Text(l10n.tr('tone_sequence'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...widget.step.targetTones.asMap().entries.map((e) {
                final i = e.key;
                final tone = e.value;
                return Chip(
                  label: Text('${i + 1}. $tone'),
                  deleteIcon: const Icon(Icons.close, size: 18),
                  onDeleted: () {
                    final list = List<String>.from(widget.step.targetTones)..removeAt(i);
                    _update(widget.step.copyWith(targetTones: list));
                  },
                );
              }),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: widget.step.targetTones.length < 10 ? null : ToneConfiguration.allTones.first,
                  decoration: InputDecoration(
                    hintText: l10n.tr('add_tone'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                  dropdownColor: AppTheme.cardColor,
                  items: ToneConfiguration.allTones.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: widget.step.targetTones.length >= 10
                      ? null
                      : (v) {
                          if (v != null) {
                            final list = List<String>.from(widget.step.targetTones)..add(v);
                            _update(widget.step.copyWith(targetTones: list));
                          }
                        },
                ),
              ),
            ],
          ),
          if (widget.step.targetTones.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.tr('tone_sequence_hint'),
                style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
              ),
            ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _successMessageController,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('success_message_optional'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => _update(widget.step.copyWith(successMessage: v.isEmpty ? null : v)),
        ),
      ],
    );
  }
}

class _QuizEditor extends StatefulWidget {
  final QuizStep step;
  final ValueChanged<QuizStep> onChanged;

  const _QuizEditor({required this.step, required this.onChanged});

  @override
  State<_QuizEditor> createState() => _QuizEditorState();
}

class _QuizEditorState extends State<_QuizEditor> {
  late TextEditingController _questionController;
  late List<TextEditingController> _optionControllers;

  @override
  void initState() {
    super.initState();
    _questionController = TextEditingController(text: widget.step.question);
    _optionControllers = widget.step.options.map((o) => TextEditingController(text: o.text)).toList();
    if (_optionControllers.length < 2) {
      while (_optionControllers.length < 2) {
        _optionControllers.add(TextEditingController());
      }
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    for (final c in _optionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  int _correctIndexClamped(int maxIdx) {
    for (int i = 0; i < widget.step.options.length && i <= maxIdx; i++) {
      if (widget.step.options[i].isCorrect) return i;
    }
    return 0;
  }

  void _emit() {
    final texts = _optionControllers.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
    if (texts.isEmpty) return;
    int correctIndex = _correctIndexClamped(texts.length - 1);
    final newOptions = texts.asMap().entries.map((e) => QuizOption(
      text: e.value,
      isCorrect: e.key == correctIndex,
    )).toList();
    widget.onChanged(widget.step.copyWith(
      question: _questionController.text.trim(),
      options: newOptions,
    ));
  }

  void _setCorrectIndex(int index) {
    final texts = _optionControllers.map((c) => c.text.trim()).toList();
    final options = texts.asMap().entries.map((e) => QuizOption(
      text: e.value,
      isCorrect: e.key == index,
    )).toList();
    if (options.isEmpty) return;
    widget.onChanged(widget.step.copyWith(options: options));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('question'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _questionController,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('quiz_question_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (_) => _emit(),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('options_correct_one'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 8),
        ...List.generate(_optionControllers.length, (i) {
          final groupValue = _correctIndexClamped(_optionControllers.length - 1);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Radio<int>(
                  value: i,
                  groupValue: groupValue,
                  onChanged: (v) {
                    if (v != null) _setCorrectIndex(v);
                  },
                ),
                Expanded(
                  child: TextField(
                    controller: _optionControllers[i],
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: '${l10n.tr('option')} ${i + 1}',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onChanged: (_) => _emit(),
                  ),
                ),
              ],
            ),
          );
        }),
        TextButton.icon(
          onPressed: () {
            setState(() {
              _optionControllers.add(TextEditingController());
            });
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.tr('add_option')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Matching Editor
// ---------------------------------------------------------------------------
class _MatchingEditor extends StatefulWidget {
  final MatchingStep step;
  final ValueChanged<MatchingStep> onChanged;
  const _MatchingEditor({required this.step, required this.onChanged});
  @override
  State<_MatchingEditor> createState() => _MatchingEditorState();
}

class _MatchingEditorState extends State<_MatchingEditor> {
  late TextEditingController _instructionsCtrl;
  late TextEditingController _explanationCtrl;
  late List<(TextEditingController, TextEditingController)> _pairCtrls;

  @override
  void initState() {
    super.initState();
    _instructionsCtrl = TextEditingController(text: widget.step.instructions);
    _explanationCtrl = TextEditingController(text: widget.step.explanation ?? '');
    _pairCtrls = widget.step.pairs
        .map((p) => (TextEditingController(text: p.item), TextEditingController(text: p.category)))
        .toList();
    if (_pairCtrls.length < 2) {
      while (_pairCtrls.length < 2) {
        _pairCtrls.add((TextEditingController(), TextEditingController()));
      }
    }
  }

  @override
  void dispose() {
    _instructionsCtrl.dispose();
    _explanationCtrl.dispose();
    for (final (a, b) in _pairCtrls) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  void _emit() {
    final pairs = _pairCtrls
        .where((p) => p.$1.text.trim().isNotEmpty || p.$2.text.trim().isNotEmpty)
        .map((p) => MatchingPair(item: p.$1.text.trim(), category: p.$2.text.trim()))
        .toList();
    widget.onChanged(widget.step.copyWith(
      instructions: _instructionsCtrl.text.trim(),
      pairs: pairs,
      explanation: _explanationCtrl.text.trim().isEmpty ? null : _explanationCtrl.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('instructions'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _instructionsCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('matching_instructions_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (_) => _emit(),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('matching_pairs'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 4),
        Text(l10n.tr('matching_pairs_hint'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary)),
        const SizedBox(height: 8),
        ...List.generate(_pairCtrls.length, (i) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(
                  width: 28, height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF26A69A).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFF26A69A))),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pairCtrls[i].$1,
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: l10n.tr('item'),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onChanged: (_) => _emit(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.arrow_forward_rounded, size: 18, color: AppTheme.textTertiary),
                ),
                Expanded(
                  child: TextField(
                    controller: _pairCtrls[i].$2,
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: l10n.tr('category'),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onChanged: (_) => _emit(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: AppTheme.textTertiary,
                  onPressed: _pairCtrls.length <= 2 ? null : () {
                    setState(() {
                      _pairCtrls[i].$1.dispose();
                      _pairCtrls[i].$2.dispose();
                      _pairCtrls.removeAt(i);
                    });
                    _emit();
                  },
                ),
              ],
            ),
          );
        }),
        TextButton.icon(
          onPressed: () {
            setState(() => _pairCtrls.add((TextEditingController(), TextEditingController())));
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.tr('add_pair')),
        ),
        const SizedBox(height: 12),
        Text(l10n.tr('explanation_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _explanationCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('explanation_after_check'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (_) => _emit(),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Fill-in-the-Blanks Editor
// ---------------------------------------------------------------------------
class _FillBlanksEditor extends StatefulWidget {
  final FillBlanksStep step;
  final ValueChanged<FillBlanksStep> onChanged;
  const _FillBlanksEditor({required this.step, required this.onChanged});
  @override
  State<_FillBlanksEditor> createState() => _FillBlanksEditorState();
}

class _FillBlanksEditorState extends State<_FillBlanksEditor> {
  late TextEditingController _textCtrl;
  late List<TextEditingController> _answerCtrls;
  late TextEditingController _explanationCtrl;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.step.textWithBlanks);
    _answerCtrls = widget.step.answers.map((a) => TextEditingController(text: a)).toList();
    _explanationCtrl = TextEditingController(text: widget.step.explanation ?? '');
    _syncAnswerFieldsToText();
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    for (final c in _answerCtrls) {
      c.dispose();
    }
    _explanationCtrl.dispose();
    super.dispose();
  }

  void _syncAnswerFieldsToText() {
    final count = '___'.allMatches(_textCtrl.text).length;
    while (_answerCtrls.length < count) {
      _answerCtrls.add(TextEditingController());
    }
    while (_answerCtrls.isNotEmpty && _answerCtrls.length > count) {
      _answerCtrls.removeLast().dispose();
    }
  }

  void _emit() {
    final answers = _answerCtrls.map((c) => c.text.trim()).toList();
    widget.onChanged(widget.step.copyWith(
      textWithBlanks: _textCtrl.text,
      answers: answers,
      explanation: _explanationCtrl.text.trim().isEmpty ? null : _explanationCtrl.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final blankCount = '___'.allMatches(_textCtrl.text).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('text_with_blanks'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 4),
        Text(l10n.tr('fill_blanks_hint'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary)),
        const SizedBox(height: 8),
        TextField(
          controller: _textCtrl,
          maxLines: 4,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('fill_blanks_example'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          onChanged: (_) {
            setState(() => _syncAnswerFieldsToText());
            _emit();
          },
        ),
        if (blankCount > 0) ...[
          const SizedBox(height: 16),
          Text('${l10n.tr('correct_answers')} ($blankCount)', style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
          const SizedBox(height: 8),
          ...List.generate(_answerCtrls.length, (i) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 28, height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF6C00).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFFEF6C00))),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _answerCtrls[i],
                      style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                        hintText: '${l10n.tr('answer')} ${i + 1}',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      onChanged: (_) => _emit(),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
        const SizedBox(height: 12),
        Text(l10n.tr('explanation_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _explanationCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('explanation_after_check'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (_) => _emit(),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// True/False Editor
// ---------------------------------------------------------------------------
class _TrueFalseEditor extends StatefulWidget {
  final TrueFalseStep step;
  final ValueChanged<TrueFalseStep> onChanged;
  const _TrueFalseEditor({required this.step, required this.onChanged});
  @override
  State<_TrueFalseEditor> createState() => _TrueFalseEditorState();
}

class _TrueFalseEditorState extends State<_TrueFalseEditor> {
  late TextEditingController _statementCtrl;
  late TextEditingController _explanationCtrl;

  @override
  void initState() {
    super.initState();
    _statementCtrl = TextEditingController(text: widget.step.statement);
    _explanationCtrl = TextEditingController(text: widget.step.explanation ?? '');
  }

  @override
  void dispose() {
    _statementCtrl.dispose();
    _explanationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('statement'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _statementCtrl,
          maxLines: 3,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('true_false_statement_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(statement: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('correct_answer_is'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 8),
        Row(
          children: [
            _TFChoiceChip(
              label: l10n.tr('true_label'),
              selected: widget.step.isTrue,
              color: AppTheme.accentGreen,
              onTap: () => widget.onChanged(widget.step.copyWith(isTrue: true)),
            ),
            const SizedBox(width: 12),
            _TFChoiceChip(
              label: l10n.tr('false_label'),
              selected: !widget.step.isTrue,
              color: AppTheme.errorColor,
              onTap: () => widget.onChanged(widget.step.copyWith(isTrue: false)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('explanation_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _explanationCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('explanation_after_check'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(
            explanation: v.trim().isEmpty ? null : v.trim(),
          )),
        ),
      ],
    );
  }
}

class _TFChoiceChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _TFChoiceChip({required this.label, required this.selected, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.2) : AppTheme.surfaceColor,
      borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: selected ? color : AppTheme.cardBorder, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 20,
                color: selected ? color : AppTheme.textTertiary,
              ),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w600,
                color: selected ? color : AppTheme.textSecondary,
              )),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ordering Editor
// ---------------------------------------------------------------------------
class _OrderingEditor extends StatefulWidget {
  final OrderingStep step;
  final ValueChanged<OrderingStep> onChanged;
  const _OrderingEditor({required this.step, required this.onChanged});
  @override
  State<_OrderingEditor> createState() => _OrderingEditorState();
}

class _OrderingEditorState extends State<_OrderingEditor> {
  late TextEditingController _instructionsCtrl;
  late TextEditingController _explanationCtrl;
  late List<TextEditingController> _itemCtrls;

  @override
  void initState() {
    super.initState();
    _instructionsCtrl = TextEditingController(text: widget.step.instructions);
    _explanationCtrl = TextEditingController(text: widget.step.explanation ?? '');
    _itemCtrls = widget.step.correctOrder.map((s) => TextEditingController(text: s)).toList();
    if (_itemCtrls.length < 2) {
      while (_itemCtrls.length < 2) {
        _itemCtrls.add(TextEditingController());
      }
    }
  }

  @override
  void dispose() {
    _instructionsCtrl.dispose();
    _explanationCtrl.dispose();
    for (final c in _itemCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _emit() {
    final items = _itemCtrls.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();
    widget.onChanged(widget.step.copyWith(
      instructions: _instructionsCtrl.text.trim(),
      correctOrder: items,
      explanation: _explanationCtrl.text.trim().isEmpty ? null : _explanationCtrl.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('instructions'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _instructionsCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('ordering_instructions_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (_) => _emit(),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('items_in_correct_order'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 4),
        Text(l10n.tr('ordering_items_hint'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary)),
        const SizedBox(height: 8),
        ...List.generate(_itemCtrls.length, (i) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Container(
                  width: 28, height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFAB47BC).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xFFAB47BC))),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _itemCtrls[i],
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: '${l10n.tr('item')} ${i + 1}',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onChanged: (_) => _emit(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: AppTheme.textTertiary,
                  onPressed: _itemCtrls.length <= 2 ? null : () {
                    setState(() {
                      _itemCtrls[i].dispose();
                      _itemCtrls.removeAt(i);
                    });
                    _emit();
                  },
                ),
              ],
            ),
          );
        }),
        TextButton.icon(
          onPressed: () {
            setState(() => _itemCtrls.add(TextEditingController()));
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.tr('add_item')),
        ),
        const SizedBox(height: 12),
        Text(l10n.tr('explanation_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _explanationCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('explanation_after_check'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (_) => _emit(),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Info Card Editor
// ---------------------------------------------------------------------------
class _InfoCardEditor extends StatefulWidget {
  final InfoCardStep step;
  final ValueChanged<InfoCardStep> onChanged;
  const _InfoCardEditor({required this.step, required this.onChanged});
  @override
  State<_InfoCardEditor> createState() => _InfoCardEditorState();
}

class _InfoCardEditorState extends State<_InfoCardEditor> {
  late TextEditingController _titleCtrl;
  late TextEditingController _contentCtrl;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.step.title);
    _contentCtrl = TextEditingController(text: widget.step.content);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('card_style'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: InfoCardStyle.values.map((style) {
            final selected = widget.step.cardStyle == style;
            final (IconData icon, Color color, String label) = switch (style) {
              InfoCardStyle.tip => (Icons.tips_and_updates_rounded, AppTheme.accentYellow, l10n.tr('style_tip')),
              InfoCardStyle.warning => (Icons.warning_amber_rounded, AppTheme.errorColor, l10n.tr('style_warning')),
              InfoCardStyle.keyConcept => (Icons.lightbulb_rounded, const Color(0xFF42A5F5), l10n.tr('style_key_concept')),
              InfoCardStyle.funFact => (Icons.auto_awesome_rounded, AppTheme.accentPink, l10n.tr('style_fun_fact')),
            };
            return Material(
              color: selected ? color.withValues(alpha: 0.15) : AppTheme.surfaceColor,
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              child: InkWell(
                onTap: () => widget.onChanged(widget.step.copyWith(cardStyle: style)),
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: selected ? color : AppTheme.cardBorder, width: selected ? 2 : 1),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 18, color: selected ? color : AppTheme.textTertiary),
                      const SizedBox(width: 6),
                      Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? color : AppTheme.textSecondary)),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('card_title'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _titleCtrl,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('info_card_title_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(title: v)),
        ),
        const SizedBox(height: 12),
        Text(l10n.tr('content'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _contentCtrl,
          maxLines: 5,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('info_card_content_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(content: v)),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Free Response Editor
// ---------------------------------------------------------------------------
class _FreeResponseEditor extends StatefulWidget {
  final FreeResponseStep step;
  final ValueChanged<FreeResponseStep> onChanged;
  const _FreeResponseEditor({required this.step, required this.onChanged});
  @override
  State<_FreeResponseEditor> createState() => _FreeResponseEditorState();
}

class _FreeResponseEditorState extends State<_FreeResponseEditor> {
  late TextEditingController _promptCtrl;
  late TextEditingController _sampleCtrl;
  late TextEditingController _criteriaCtrl;
  late TextEditingController _minWordsCtrl;

  @override
  void initState() {
    super.initState();
    _promptCtrl = TextEditingController(text: widget.step.prompt);
    _sampleCtrl = TextEditingController(text: widget.step.sampleAnswer);
    _criteriaCtrl = TextEditingController(text: widget.step.gradingCriteria);
    _minWordsCtrl = TextEditingController(text: widget.step.minWords > 0 ? widget.step.minWords.toString() : '');
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    _sampleCtrl.dispose();
    _criteriaCtrl.dispose();
    _minWordsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF00897B).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF00897B).withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: const Color(0xFF00897B)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.tr('free_response_ai_info'),
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('student_prompt'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _promptCtrl,
          maxLines: 3,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('free_response_prompt_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(prompt: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('sample_answer'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 4),
        Text(l10n.tr('sample_answer_desc'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 11)),
        const SizedBox(height: 6),
        TextField(
          controller: _sampleCtrl,
          maxLines: 4,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('sample_answer_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(sampleAnswer: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('grading_criteria'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 4),
        Text(l10n.tr('grading_criteria_desc'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, fontSize: 11)),
        const SizedBox(height: 6),
        TextField(
          controller: _criteriaCtrl,
          maxLines: 4,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('grading_criteria_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(gradingCriteria: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('min_words'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        SizedBox(
          width: 120,
          child: TextField(
            controller: _minWordsCtrl,
            keyboardType: TextInputType.number,
            style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: '0',
              hintStyle: TextStyle(color: AppTheme.textTertiary),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            onChanged: (v) => widget.onChanged(widget.step.copyWith(minWords: int.tryParse(v) ?? 0)),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tr('free_response_require_correct'), style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(l10n.tr('free_response_require_correct_desc'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, height: 1.4)),
                ],
              ),
            ),
            Switch.adaptive(
              value: widget.step.requireCorrectBeforeContinue,
              onChanged: (v) => widget.onChanged(widget.step.copyWith(requireCorrectBeforeContinue: v)),
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Calculation Editor
// ---------------------------------------------------------------------------
class _CalculationEditor extends StatefulWidget {
  final CalculationStep step;
  final ValueChanged<CalculationStep> onChanged;
  const _CalculationEditor({required this.step, required this.onChanged});
  @override
  State<_CalculationEditor> createState() => _CalculationEditorState();
}

class _CalculationEditorState extends State<_CalculationEditor> {
  late TextEditingController _questionCtrl;
  late TextEditingController _answerCtrl;
  late TextEditingController _toleranceCtrl;
  late TextEditingController _unitCtrl;
  late TextEditingController _hintCtrl;
  late TextEditingController _explanationCtrl;

  @override
  void initState() {
    super.initState();
    _questionCtrl = TextEditingController(text: widget.step.question);
    _answerCtrl = TextEditingController(text: widget.step.correctAnswer != 0 ? widget.step.correctAnswer.toString() : '');
    _toleranceCtrl = TextEditingController(text: widget.step.tolerance != 0 ? widget.step.tolerance.toString() : '');
    _unitCtrl = TextEditingController(text: widget.step.unit);
    _hintCtrl = TextEditingController(text: widget.step.hint);
    _explanationCtrl = TextEditingController(text: widget.step.explanation ?? '');
  }

  @override
  void dispose() {
    _questionCtrl.dispose();
    _answerCtrl.dispose();
    _toleranceCtrl.dispose();
    _unitCtrl.dispose();
    _hintCtrl.dispose();
    _explanationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('question'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _questionCtrl,
          maxLines: 3,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('calculation_question_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(question: v)),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tr('correct_answer'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _answerCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: '343',
                      hintStyle: TextStyle(color: AppTheme.textTertiary),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    onChanged: (v) => widget.onChanged(widget.step.copyWith(correctAnswer: double.tryParse(v) ?? 0)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tr('tolerance'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _toleranceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: '\u00b1 0',
                      hintStyle: TextStyle(color: AppTheme.textTertiary),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    onChanged: (v) => widget.onChanged(widget.step.copyWith(tolerance: double.tryParse(v) ?? 0)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 80,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tr('unit'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _unitCtrl,
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'm/s',
                      hintStyle: TextStyle(color: AppTheme.textTertiary),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    ),
                    onChanged: (v) => widget.onChanged(widget.step.copyWith(unit: v)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('hint_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _hintCtrl,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('calculation_hint_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(hint: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('explanation_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _explanationCtrl,
          maxLines: 3,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('explanation_after_check'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(explanation: v.isEmpty ? null : v)),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Sort Categories Editor
// ---------------------------------------------------------------------------
class _SortCategoriesEditor extends StatefulWidget {
  final SortCategoriesStep step;
  final ValueChanged<SortCategoriesStep> onChanged;
  const _SortCategoriesEditor({required this.step, required this.onChanged});
  @override
  State<_SortCategoriesEditor> createState() => _SortCategoriesEditorState();
}

class _SortCategoriesEditorState extends State<_SortCategoriesEditor> {
  late TextEditingController _instrCtrl;
  late TextEditingController _explanationCtrl;

  @override
  void initState() {
    super.initState();
    _instrCtrl = TextEditingController(text: widget.step.instructions);
    _explanationCtrl = TextEditingController(text: widget.step.explanation ?? '');
  }

  @override
  void dispose() {
    _instrCtrl.dispose();
    _explanationCtrl.dispose();
    super.dispose();
  }

  void _addCategory() {
    final cats = List<SortCategory>.from(widget.step.categories);
    cats.add(const SortCategory(name: '', items: []));
    widget.onChanged(widget.step.copyWith(categories: cats));
  }

  void _removeCategory(int idx) {
    final cats = List<SortCategory>.from(widget.step.categories);
    cats.removeAt(idx);
    widget.onChanged(widget.step.copyWith(categories: cats));
  }

  void _updateCategoryName(int idx, String name) {
    final cats = List<SortCategory>.from(widget.step.categories);
    cats[idx] = SortCategory(name: name, items: cats[idx].items);
    widget.onChanged(widget.step.copyWith(categories: cats));
  }

  void _addItem(int catIdx) {
    final cats = List<SortCategory>.from(widget.step.categories);
    final items = List<String>.from(cats[catIdx].items)..add('');
    cats[catIdx] = SortCategory(name: cats[catIdx].name, items: items);
    widget.onChanged(widget.step.copyWith(categories: cats));
  }

  void _removeItem(int catIdx, int itemIdx) {
    final cats = List<SortCategory>.from(widget.step.categories);
    final items = List<String>.from(cats[catIdx].items)..removeAt(itemIdx);
    cats[catIdx] = SortCategory(name: cats[catIdx].name, items: items);
    widget.onChanged(widget.step.copyWith(categories: cats));
  }

  void _updateItem(int catIdx, int itemIdx, String value) {
    final cats = List<SortCategory>.from(widget.step.categories);
    final items = List<String>.from(cats[catIdx].items);
    items[itemIdx] = value;
    cats[catIdx] = SortCategory(name: cats[catIdx].name, items: items);
    widget.onChanged(widget.step.copyWith(categories: cats));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('instructions'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _instrCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('sort_categories_instr_hint'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(instructions: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('categories'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 8),
        ...List.generate(widget.step.categories.length, (ci) {
          final cat = widget.step.categories[ci];
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor,
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: TextEditingController(text: cat.name),
                        style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          hintText: l10n.tr('category_name_hint'),
                          hintStyle: TextStyle(color: AppTheme.textTertiary),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        ),
                        onChanged: (v) => _updateCategoryName(ci, v),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.errorColor),
                      onPressed: () => _removeCategory(ci),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const Divider(height: 12),
                ...List.generate(cat.items.length, (ii) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        const SizedBox(width: 8),
                        Icon(Icons.circle, size: 6, color: AppTheme.textTertiary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: TextEditingController(text: cat.items[ii]),
                            style: AppTheme.bodySmall.copyWith(color: AppTheme.textPrimary),
                            decoration: InputDecoration(
                              hintText: l10n.tr('item_hint'),
                              hintStyle: TextStyle(color: AppTheme.textTertiary),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 4),
                            ),
                            onChanged: (v) => _updateItem(ci, ii, v),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 16, color: AppTheme.textTertiary),
                          onPressed: () => _removeItem(ci, ii),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  );
                }),
                TextButton.icon(
                  onPressed: () => _addItem(ci),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(l10n.tr('add_item')),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.primaryColor,
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          );
        }),
        OutlinedButton.icon(
          onPressed: _addCategory,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.tr('add_category')),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.primaryColor,
            side: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.3)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('explanation_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _explanationCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('explanation_after_check'),
            hintStyle: TextStyle(color: AppTheme.textTertiary),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => widget.onChanged(widget.step.copyWith(explanation: v.isEmpty ? null : v)),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Coordinate Target Editor (maths with device: hit point on coordinate system)
// ---------------------------------------------------------------------------
class _CoordinateTargetEditor extends StatelessWidget {
  final CoordinateTargetStep step;
  final ValueChanged<CoordinateTargetStep> onChanged;

  const _CoordinateTargetEditor({required this.step, required this.onChanged});

  static double _parseDouble(String v, double fallback) {
    final n = double.tryParse(v.replaceAll(',', '.'));
    return n ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('instructions'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('coordinate_target_instructions_hint'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.instructions),
          onChanged: (v) => onChanged(step.copyWith(instructions: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('coordinate_hold_duration'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: '2',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.holdDurationSeconds.toString()),
          onChanged: (v) {
            final n = _parseDouble(v, step.holdDurationSeconds);
            if (n >= 0.5 && n <= 15) onChanged(step.copyWith(holdDurationSeconds: n));
          },
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('coordinate_target_mode'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        DropdownButtonFormField<CoordinateTargetMode>(
          value: step.targetMode,
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          items: [
            DropdownMenuItem(value: CoordinateTargetMode.fixed, child: Text(l10n.tr('coordinate_target_mode_fixed'))),
            DropdownMenuItem(value: CoordinateTargetMode.random, child: Text(l10n.tr('coordinate_target_mode_random'))),
          ],
          onChanged: (v) {
            if (v != null) {
              // When switching to Random, ensure at least 2 targets so multi-target works.
              final newCount = v == CoordinateTargetMode.random && step.numberOfTargets < 2
                  ? 2
                  : step.numberOfTargets;
              var newPoints = step.targetPoints;
              if (step.targetMode == CoordinateTargetMode.fixed && newCount > newPoints.length) {
                while (newPoints.length < newCount) {
                  newPoints = [...newPoints, CoordinatePoint(x: step.targetX, y: step.targetY)];
                }
              }
              onChanged(step.copyWith(targetMode: v, numberOfTargets: newCount, targetPoints: newPoints));
            }
          },
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('coordinate_number_of_targets'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        DropdownButtonFormField<int>(
          value: step.numberOfTargets.clamp(1, 10),
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          items: List.generate(10, (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}'))),
          onChanged: (v) {
            if (v != null) {
              var newPoints = step.targetPoints;
              if (step.targetMode == CoordinateTargetMode.fixed && v > newPoints.length) {
                while (newPoints.length < v) {
                  newPoints = [...newPoints, CoordinatePoint(x: step.targetX, y: step.targetY)];
                }
              } else if (v < newPoints.length) {
                newPoints = newPoints.sublist(0, v);
              }
              onChanged(step.copyWith(numberOfTargets: v, targetPoints: newPoints));
            }
          },
        ),
        if (step.targetMode == CoordinateTargetMode.random) ...[
          const SizedBox(height: 16),
          Text(l10n.tr('coordinate_random_style'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
          const SizedBox(height: 6),
          DropdownButtonFormField<CoordinateRandomStyle>(
            value: step.randomStyle,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            items: [
              DropdownMenuItem(value: CoordinateRandomStyle.any, child: Text(l10n.tr('coordinate_random_style_any'))),
              DropdownMenuItem(value: CoordinateRandomStyle.wholeNumbers, child: Text(l10n.tr('coordinate_random_style_whole'))),
              DropdownMenuItem(value: CoordinateRandomStyle.halfSteps, child: Text(l10n.tr('coordinate_random_style_half'))),
            ],
            onChanged: (v) {
              if (v != null) onChanged(step.copyWith(randomStyle: v));
            },
          ),
        ],
        const SizedBox(height: 16),
        Text(l10n.tr('coordinate_axis_range'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: _numberField(l10n.tr('x_min'), step.xMin, (v) => onChanged(step.copyWith(xMin: v)), -9999, 9999)),
            const SizedBox(width: 8),
            Expanded(child: _numberField(l10n.tr('x_max'), step.xMax, (v) => onChanged(step.copyWith(xMax: v)), -9999, 9999)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _numberField(l10n.tr('y_min'), step.yMin, (v) => onChanged(step.copyWith(yMin: v)), -9999, 9999)),
            const SizedBox(width: 8),
            Expanded(child: _numberField(l10n.tr('y_max'), step.yMax, (v) => onChanged(step.copyWith(yMax: v)), -9999, 9999)),
          ],
        ),
        const SizedBox(height: 16),
        if (step.targetMode == CoordinateTargetMode.fixed) ...[
          Text(
            step.numberOfTargets == 1 ? l10n.tr('coordinate_target_point') : l10n.tr('coordinate_target_points_list'),
            style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 6),
          if (step.numberOfTargets == 1)
            Row(
              children: [
                Expanded(child: _numberField('X', step.targetX, (v) => onChanged(step.copyWith(targetX: v)), -9999, 9999)),
                const SizedBox(width: 8),
                Expanded(child: _numberField('Y', step.targetY, (v) => onChanged(step.copyWith(targetY: v)), -9999, 9999)),
              ],
            ),
          if (step.numberOfTargets > 1) ...[
            ...List.generate(step.targetPoints.length, (i) {
              final p = i < step.targetPoints.length ? step.targetPoints[i] : CoordinatePoint(x: step.targetX, y: step.targetY);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    SizedBox(width: 24, child: Text('${i + 1}.', style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary))),
                    const SizedBox(width: 8),
                    Expanded(child: _numberField('X', p.x, (v) {
                      final pts = List<CoordinatePoint>.from(step.targetPoints);
                      while (pts.length <= i) pts.add(CoordinatePoint(x: step.targetX, y: step.targetY));
                      pts[i] = CoordinatePoint(x: v, y: pts[i].y);
                      onChanged(step.copyWith(targetPoints: pts));
                    }, -9999, 9999)),
                    const SizedBox(width: 8),
                    Expanded(child: _numberField('Y', p.y, (v) {
                      final pts = List<CoordinatePoint>.from(step.targetPoints);
                      while (pts.length <= i) pts.add(CoordinatePoint(x: step.targetX, y: step.targetY));
                      pts[i] = CoordinatePoint(x: pts[i].x, y: v);
                      onChanged(step.copyWith(targetPoints: pts));
                    }, -9999, 9999)),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline, size: 22),
                      onPressed: () {
                        final pts = List<CoordinatePoint>.from(step.targetPoints)..removeAt(i);
                        onChanged(step.copyWith(numberOfTargets: (step.numberOfTargets - 1).clamp(1, 10), targetPoints: pts));
                      },
                    ),
                  ],
                ),
              );
            }),
            TextButton.icon(
              icon: const Icon(Icons.add, size: 20),
              label: Text(l10n.tr('coordinate_add_target_point')),
              onPressed: () {
                final pts = List<CoordinatePoint>.from(step.targetPoints)..add(CoordinatePoint(x: step.targetX, y: step.targetY));
                onChanged(step.copyWith(numberOfTargets: pts.length, targetPoints: pts));
              },
            ),
          ],
          const SizedBox(height: 16),
        ],
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tr('coordinate_show_target_point'), style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(l10n.tr('coordinate_show_target_point_desc'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary, height: 1.35)),
                ],
              ),
            ),
            Switch.adaptive(
              value: step.showTargetPoint,
              onChanged: (v) => onChanged(step.copyWith(showTargetPoint: v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(l10n.tr('coordinate_tolerance_hint'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary)),
        const SizedBox(height: 6),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            labelText: l10n.tr('tolerance'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.tolerance.toString()),
          onChanged: (v) {
            final n = _parseDouble(v, step.tolerance);
            if (n >= 0 && n <= 5) onChanged(step.copyWith(tolerance: n));
          },
        ),
        const SizedBox(height: 12),
        TextField(
          maxLines: 1,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('success_message_optional'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.successMessage ?? ''),
          onChanged: (v) => onChanged(step.copyWith(successMessage: v.isEmpty ? null : v)),
        ),
      ],
    );
  }

  Widget _numberField(String label, double value, ValueChanged<double> onChanged, double min, double max) {
    final c = TextEditingController(text: value.toString());
    return TextField(
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      controller: c,
      onChanged: (v) {
        final n = _parseDouble(v, value);
        final clamped = n.clamp(min, max);
        if (clamped != value) onChanged(clamped);
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Single Axis Target Editor (maths with device: reach value on one axis)
// ---------------------------------------------------------------------------
class _SingleAxisTargetEditor extends StatelessWidget {
  final SingleAxisTargetStep step;
  final ValueChanged<SingleAxisTargetStep> onChanged;

  const _SingleAxisTargetEditor({required this.step, required this.onChanged});

  static double _parseDouble(String v, double fallback) {
    final n = double.tryParse(v.replaceAll(',', '.'));
    return n ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('instructions'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('single_axis_target_instructions_hint'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.instructions),
          onChanged: (v) => onChanged(step.copyWith(instructions: v)),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<DeviceAxis>(
          value: step.axis,
          decoration: InputDecoration(
            labelText: l10n.tr('axis'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          items: [
            DropdownMenuItem(value: DeviceAxis.x, child: Text(l10n.tr('axis_x_right_sensor'))),
            DropdownMenuItem(value: DeviceAxis.y, child: Text(l10n.tr('axis_y_left_sensor'))),
          ],
          onChanged: (v) {
            if (v != null) onChanged(step.copyWith(axis: v));
          },
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _numField(l10n.tr('axis_min'), step.axisMin, (v) => onChanged(step.copyWith(axisMin: v)))),
            const SizedBox(width: 8),
            Expanded(child: _numField(l10n.tr('axis_max'), step.axisMax, (v) => onChanged(step.copyWith(axisMax: v)))),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            labelText: l10n.tr('target_value'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.targetValue.toString()),
          onChanged: (v) {
            final n = _parseDouble(v, step.targetValue);
            onChanged(step.copyWith(targetValue: n));
          },
        ),
        const SizedBox(height: 8),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            labelText: l10n.tr('tolerance'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.tolerance.toString()),
          onChanged: (v) {
            final n = _parseDouble(v, step.tolerance);
            if (n >= 0 && n <= 5) onChanged(step.copyWith(tolerance: n));
          },
        ),
        const SizedBox(height: 12),
        TextField(
          maxLines: 1,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('success_message_optional'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          controller: TextEditingController(text: step.successMessage ?? ''),
          onChanged: (v) => onChanged(step.copyWith(successMessage: v.isEmpty ? null : v)),
        ),
      ],
    );
  }

  Widget _numField(String label, double value, ValueChanged<double> onChanged) {
    return TextField(
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      controller: TextEditingController(text: value.toString()),
      onChanged: (v) => onChanged(_parseDouble(v, value)),
    );
  }
}

// ---------------------------------------------------------------------------
// Tone Target Game Editor
// ---------------------------------------------------------------------------
class _ToneTargetGameEditor extends StatefulWidget {
  final ToneTargetGameStep step;
  final ValueChanged<ToneTargetGameStep> onChanged;

  const _ToneTargetGameEditor({required this.step, required this.onChanged});

  @override
  State<_ToneTargetGameEditor> createState() => _ToneTargetGameEditorState();
}

class _ToneTargetGameEditorState extends State<_ToneTargetGameEditor> {
  late TextEditingController _instructionsCtrl;
  late TextEditingController _successMsgCtrl;

  @override
  void initState() {
    super.initState();
    _instructionsCtrl = TextEditingController(text: widget.step.instructions);
    _successMsgCtrl = TextEditingController(text: widget.step.successMessage ?? '');
  }

  @override
  void dispose() {
    _instructionsCtrl.dispose();
    _successMsgCtrl.dispose();
    super.dispose();
  }

  void _update(ToneTargetGameStep s) => widget.onChanged(s);

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final step = widget.step;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tr('instructions'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        TextField(
          controller: _instructionsCtrl,
          maxLines: 2,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('tone_target_game_instructions_hint'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => _update(step.copyWith(instructions: v)),
        ),
        const SizedBox(height: 16),
        Text(l10n.tr('tone_target_challenges'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 6),
        ...step.challenges.asMap().entries.map((e) {
          final i = e.key;
          final c = e.value;
          return _ToneTargetChallengeTile(
            challenge: c,
            onChanged: (nc) {
              final list = List<ToneTargetChallenge>.from(step.challenges)..[i] = nc;
              _update(step.copyWith(challenges: list));
            },
            onRemove: step.challenges.length <= 1 ? null : () {
              final list = List<ToneTargetChallenge>.from(step.challenges)..removeAt(i);
              _update(step.copyWith(challenges: list));
            },
          );
        }),
        TextButton.icon(
          onPressed: () {
            final list = List<ToneTargetChallenge>.from(step.challenges)
              ..add(ToneTargetChallenge(instruction: '', kind: ToneTargetKind.single, toneSingle: 'C4'));
            _update(step.copyWith(challenges: list));
          },
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(l10n.tr('add_challenge')),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tr('tries_per_target'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
                  const SizedBox(height: 4),
                  DropdownButtonFormField<int>(
                    value: step.triesPerTarget.clamp(1, 5),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    dropdownColor: AppTheme.cardColor,
                    items: [1, 2, 3, 4, 5].map((n) => DropdownMenuItem(value: n, child: Text('$n'))).toList(),
                    onChanged: (v) => v != null ? _update(step.copyWith(triesPerTarget: v)) : null,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.tr('complete'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
                  const SizedBox(height: 4),
                  DropdownButtonFormField<ToneTargetCompletionMode>(
                    value: step.completionMode,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    dropdownColor: AppTheme.cardColor,
                    items: [
                      DropdownMenuItem(value: ToneTargetCompletionMode.all, child: Text(l10n.tr('complete_all'))),
                      DropdownMenuItem(value: ToneTargetCompletionMode.count, child: Text(l10n.tr('complete_count'))),
                    ],
                    onChanged: (v) => v != null ? _update(step.copyWith(completionMode: v)) : null,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (step.completionMode == ToneTargetCompletionMode.count) ...[
          const SizedBox(height: 12),
          Text(l10n.tr('how_many_to_complete'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
          const SizedBox(height: 4),
          SizedBox(
            width: 100,
            child: TextFormField(
              initialValue: step.completionCount.toString(),
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              keyboardType: TextInputType.number,
              onChanged: (v) {
                final n = int.tryParse(v);
                if (n != null && n >= 1) _update(step.copyWith(completionCount: n));
              },
            ),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: Text(l10n.tr('shuffle_challenges'), style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary))),
            Switch.adaptive(
              value: step.shuffleChallenges,
              onChanged: (v) => _update(step.copyWith(shuffleChallenges: v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(l10n.tr('success_message_optional'), style: AppTheme.caption.copyWith(color: AppTheme.textSecondary)),
        const SizedBox(height: 4),
        TextField(
          controller: _successMsgCtrl,
          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: l10n.tr('success_message_optional'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall), borderSide: BorderSide(color: AppTheme.cardBorder)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onChanged: (v) => _update(step.copyWith(successMessage: v.isEmpty ? null : v)),
        ),
      ],
    );
  }
}

class _ToneTargetChallengeTile extends StatelessWidget {
  final ToneTargetChallenge challenge;
  final ValueChanged<ToneTargetChallenge> onChanged;
  final VoidCallback? onRemove;

  const _ToneTargetChallengeTile({required this.challenge, required this.onChanged, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final tones = ToneConfiguration.allTones;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: AppTheme.surfaceColor,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: challenge.instruction,
                    style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      labelText: l10n.tr('challenge_instruction'),
                      hintText: l10n.tr('challenge_instruction_hint'),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onChanged: (v) => onChanged(challenge.copyWith(instruction: v)),
                  ),
                ),
                if (onRemove != null)
                  IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: onRemove, color: AppTheme.textTertiary),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ToneTargetKind>(
              value: challenge.kind,
              decoration: InputDecoration(
                labelText: l10n.tr('target_type'),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              dropdownColor: AppTheme.cardColor,
              items: [
                DropdownMenuItem(value: ToneTargetKind.single, child: Text(l10n.tr('target_single_tone'))),
                DropdownMenuItem(value: ToneTargetKind.range, child: Text(l10n.tr('target_range'))),
                DropdownMenuItem(value: ToneTargetKind.tonePlusMinusOne, child: Text(l10n.tr('target_plus_minus_one'))),
              ],
              onChanged: (v) => v != null ? onChanged(challenge.copyWith(kind: v)) : null,
            ),
            const SizedBox(height: 8),
            if (challenge.kind == ToneTargetKind.single)
              DropdownButtonFormField<String>(
                value: tones.contains(challenge.toneSingle) ? challenge.toneSingle : tones.first,
                decoration: InputDecoration(labelText: l10n.tr('target_tone'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
                dropdownColor: AppTheme.cardColor,
                items: tones.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => v != null ? onChanged(challenge.copyWith(toneSingle: v)) : null,
              ),
            if (challenge.kind == ToneTargetKind.range)
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: tones.contains(challenge.toneRangeMin) ? challenge.toneRangeMin : tones.first,
                      decoration: InputDecoration(labelText: l10n.tr('range_min'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
                      dropdownColor: AppTheme.cardColor,
                      items: tones.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                      onChanged: (v) => v != null ? onChanged(challenge.copyWith(toneRangeMin: v)) : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: tones.contains(challenge.toneRangeMax) ? challenge.toneRangeMax : tones.last,
                      decoration: InputDecoration(labelText: l10n.tr('range_max'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
                      dropdownColor: AppTheme.cardColor,
                      items: tones.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                      onChanged: (v) => v != null ? onChanged(challenge.copyWith(toneRangeMax: v)) : null,
                    ),
                  ),
                ],
              ),
            if (challenge.kind == ToneTargetKind.tonePlusMinusOne)
              DropdownButtonFormField<String>(
                value: tones.contains(challenge.toneCenter) ? challenge.toneCenter : 'C4',
                decoration: InputDecoration(labelText: l10n.tr('center_tone'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSmall))),
                dropdownColor: AppTheme.cardColor,
                items: tones.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => v != null ? onChanged(challenge.copyWith(toneCenter: v)) : null,
              ),
          ],
        ),
      ),
    );
  }
}

/// Selectable option tile for exercise language mode.
class _LanguageOptionTile extends StatelessWidget {
  const _LanguageOptionTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.08)
              : AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
          border: Border.all(
            color: selected
                ? AppTheme.primaryColor
                : AppTheme.cardBorder,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: selected ? AppTheme.primaryColor : AppTheme.textTertiary,
              size: 22,
            ),
            const SizedBox(width: 12),
            Icon(icon, color: selected ? AppTheme.primaryColor : AppTheme.textSecondary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.bodyMedium.copyWith(
                      color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 12),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}
