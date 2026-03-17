// lib/pages/education/assignments/assignment_create_edit_page.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/education/education_models.dart';
import '../../../services/assignment_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/exercise_selector_widget.dart';

/// Page for creating or editing an assignment
class AssignmentCreateEditPage extends StatefulWidget {
  final String classId;
  final Assignment? assignment; // null = create, non-null = edit

  const AssignmentCreateEditPage({
    super.key,
    required this.classId,
    this.assignment,
  });

  @override
  State<AssignmentCreateEditPage> createState() => _AssignmentCreateEditPageState();
}

class _AssignmentCreateEditPageState extends State<AssignmentCreateEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final AssignmentService _assignmentService = AssignmentService();

  final bool _isLoading = false;
  bool _isSubmitting = false;

  // Form values
  List<String> _selectedExerciseIds = [];
  AssignmentLevel _selectedLevel = AssignmentLevel.mittelstufe;
  DateTime? _dueDate;
  TimeOfDay? _dueTime;
  bool _allowLateSubmissions = false;
  bool _showAnswersAfterSubmission = false;

  bool get _isEditMode => widget.assignment != null;

  @override
  void initState() {
    super.initState();
    if (_isEditMode) {
      _loadExistingAssignment();
    }
  }

  void _loadExistingAssignment() {
    final a = widget.assignment!;
    _titleController.text = a.title;
    _descriptionController.text = a.description ?? '';
    _selectedExerciseIds = List.from(a.exerciseIds);
    _selectedLevel = a.level;
    _dueDate = a.dueAt;
    _dueTime = a.dueAt != null ? TimeOfDay.fromDateTime(a.dueAt!) : null;
    _allowLateSubmissions = a.allowLateSubmissions;
    _showAnswersAfterSubmission = a.showAnswersAfterSubmission;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: AppTheme.surfaceColor,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => _confirmDiscard(context),
        ),
        title: Text(
          _isEditMode ? l10n.tr('edit_assignment') : l10n.tr('create_assignment'),
        ),
        actions: [
          if (!_isSubmitting)
            TextButton(
              onPressed: _canSaveDraft ? () => _save(asDraft: true) : null,
              child: Text(l10n.tr('save_draft')),
            ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _canPublish ? () => _save(asDraft: false) : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(_isEditMode ? l10n.tr('save') : l10n.tr('publish')),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      // Title field
                      _buildSectionTitle(l10n.tr('title')),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _titleController,
                        style: const TextStyle(color: Colors.white),
                        decoration: _inputDecoration(
                          hintText: l10n.tr('assignment_title_hint'),
                          prefixIcon: Icons.title_rounded,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return l10n.tr('title_required');
                          }
                          return null;
                        },
                        onChanged: (_) => setState(() {}),
                      ),

                      const SizedBox(height: 24),

                      // Description field (optional)
                      _buildSectionTitle(l10n.tr('description'), optional: true),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _descriptionController,
                        style: const TextStyle(color: Colors.white),
                        maxLines: 3,
                        decoration: _inputDecoration(
                          hintText: l10n.tr('assignment_description_hint'),
                          prefixIcon: Icons.description_rounded,
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Level selector
                      _buildSectionTitle(l10n.tr('level')),
                      const SizedBox(height: 8),
                      _buildLevelSelector(l10n),

                      const SizedBox(height: 24),

                      // Exercise selector
                      _buildSectionTitle(l10n.tr('exercises')),
                      const SizedBox(height: 8),
                      _buildExerciseSelector(l10n),

                      const SizedBox(height: 24),

                      // Due date/time
                      _buildSectionTitle(l10n.tr('due_date'), optional: true),
                      const SizedBox(height: 8),
                      _buildDateTimePicker(l10n),

                      const SizedBox(height: 24),

                      // Settings
                      _buildSectionTitle(l10n.tr('settings')),
                      const SizedBox(height: 8),
                      _buildSettingsSection(l10n),

                      const SizedBox(height: 48),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, {bool optional = false}) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        if (optional) ...[
          const SizedBox(width: 6),
          Text(
            '(${LocalizationService.instance.tr('optional')})',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha:0.5),
            ),
          ),
        ],
      ],
    );
  }

  InputDecoration _inputDecoration({
    String? hintText,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: Colors.white.withValues(alpha:0.3)),
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, color: Colors.white.withValues(alpha:0.5), size: 20)
          : null,
      filled: true,
      fillColor: Colors.white.withValues(alpha:0.05),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.white.withValues(alpha:0.1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.white.withValues(alpha:0.1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.primaryColor),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppTheme.errorColor),
      ),
    );
  }

  Widget _buildLevelSelector(LocalizationService l10n) {
    return Row(
      children: AssignmentLevel.values.map((level) {
        final isSelected = _selectedLevel == level;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: level != AssignmentLevel.oberstufe ? 12 : 0,
            ),
            child: InkWell(
              onTap: () => setState(() => _selectedLevel = level),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.primaryColor.withValues(alpha:0.15)
                      : Colors.white.withValues(alpha:0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected
                        ? AppTheme.primaryColor
                        : Colors.white.withValues(alpha:0.1),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      _getLevelIcon(level),
                      color: isSelected
                          ? AppTheme.primaryColor
                          : Colors.white.withValues(alpha:0.5),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _getLevelLabel(level, l10n),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                        color: isSelected
                            ? AppTheme.primaryColor
                            : Colors.white.withValues(alpha:0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  IconData _getLevelIcon(AssignmentLevel level) {
    switch (level) {
      case AssignmentLevel.grundschule:
        return Icons.child_care_rounded;
      case AssignmentLevel.mittelstufe:
        return Icons.school_rounded;
      case AssignmentLevel.oberstufe:
        return Icons.workspace_premium_rounded;
      case AssignmentLevel.mixed:
        return Icons.shuffle_rounded;
    }
  }

  String _getLevelLabel(AssignmentLevel level, LocalizationService l10n) {
    switch (level) {
      case AssignmentLevel.grundschule:
        return l10n.tr('grundschule');
      case AssignmentLevel.mittelstufe:
        return l10n.tr('mittelstufe');
      case AssignmentLevel.oberstufe:
        return l10n.tr('oberstufe');
      case AssignmentLevel.mixed:
        return l10n.tr('mixed_level');
    }
  }

  Widget _buildExerciseSelector(LocalizationService l10n) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha:0.1)),
      ),
      child: Column(
        children: [
          // Selected exercises summary
          if (_selectedExerciseIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.successColor.withValues(alpha:0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: AppTheme.successColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_selectedExerciseIds.length} ${l10n.tr('exercises_selected')}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          l10n.tr('tap_to_edit'),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha:0.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Add/Edit exercises button
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _openExerciseSelector,
              borderRadius: _selectedExerciseIds.isEmpty
                  ? BorderRadius.circular(12)
                  : const BorderRadius.only(
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(12),
                    ),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: _selectedExerciseIds.isNotEmpty
                      ? Border(
                          top: BorderSide(color: Colors.white.withValues(alpha:0.1)),
                        )
                      : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _selectedExerciseIds.isEmpty
                          ? Icons.add_rounded
                          : Icons.edit_rounded,
                      color: AppTheme.primaryColor,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _selectedExerciseIds.isEmpty
                          ? l10n.tr('select_exercises')
                          : l10n.tr('edit_selection'),
                      style: TextStyle(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openExerciseSelector() async {
    final result = await ExerciseSelectorDialog.show(
      context,
      initialSelection: _selectedExerciseIds.toSet(),
    );

    if (result != null) {
      setState(() {
        _selectedExerciseIds = result.toList();
      });
    }
  }

  Widget _buildDateTimePicker(LocalizationService l10n) {
    final dateFormat = DateFormat.yMMMd();
    final timeFormat = DateFormat.jm();

    return Row(
      children: [
        // Date picker
        Expanded(
          child: InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha:0.1)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    color: Colors.white.withValues(alpha:0.5),
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _dueDate != null
                        ? dateFormat.format(_dueDate!)
                        : l10n.tr('select_date'),
                    style: TextStyle(
                      color: _dueDate != null
                          ? Colors.white
                          : Colors.white.withValues(alpha:0.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(width: 12),

        // Time picker
        Expanded(
          child: InkWell(
            onTap: _dueDate != null ? _pickTime : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:_dueDate != null ? 0.05 : 0.02),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha:_dueDate != null ? 0.1 : 0.05),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.access_time_rounded,
                    color: Colors.white.withValues(alpha:_dueDate != null ? 0.5 : 0.3),
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    _dueTime != null
                        ? timeFormat.format(DateTime(2000, 1, 1, _dueTime!.hour, _dueTime!.minute))
                        : l10n.tr('select_time'),
                    style: TextStyle(
                      color: _dueTime != null
                          ? Colors.white
                          : Colors.white.withValues(alpha:_dueDate != null ? 0.5 : 0.3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Clear button
        if (_dueDate != null) ...[
          const SizedBox(width: 8),
          IconButton(
            onPressed: () => setState(() {
              _dueDate = null;
              _dueTime = null;
            }),
            icon: Icon(
              Icons.clear_rounded,
              color: Colors.white.withValues(alpha:0.5),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.dark(
              primary: AppTheme.primaryColor,
              surface: AppTheme.cardColor,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _dueDate = picked;
        _dueTime ??= const TimeOfDay(hour: 23, minute: 59);
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _dueTime ?? const TimeOfDay(hour: 23, minute: 59),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.dark(
              primary: AppTheme.primaryColor,
              surface: AppTheme.cardColor,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() => _dueTime = picked);
    }
  }

  Widget _buildSettingsSection(LocalizationService l10n) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha:0.1)),
      ),
      child: Column(
        children: [
          // Allow late submissions
          SwitchListTile(
            title: Text(
              l10n.tr('allow_late_submissions'),
              style: const TextStyle(color: Colors.white),
            ),
            subtitle: Text(
              l10n.tr('allow_late_submissions_hint'),
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha:0.5),
              ),
            ),
            value: _allowLateSubmissions,
            onChanged: (value) => setState(() => _allowLateSubmissions = value),
            activeColor: AppTheme.primaryColor,
          ),

          Divider(color: Colors.white.withValues(alpha:0.1), height: 1),

          // Show answers after submission
          SwitchListTile(
            title: Text(
              l10n.tr('show_answers_after_submission'),
              style: const TextStyle(color: Colors.white),
            ),
            subtitle: Text(
              l10n.tr('show_answers_after_submission_hint'),
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha:0.5),
              ),
            ),
            value: _showAnswersAfterSubmission,
            onChanged: (value) => setState(() => _showAnswersAfterSubmission = value),
            activeColor: AppTheme.primaryColor,
          ),
        ],
      ),
    );
  }

  bool get _canSaveDraft {
    return _titleController.text.trim().isNotEmpty && !_isSubmitting;
  }

  bool get _canPublish {
    return _titleController.text.trim().isNotEmpty &&
        _selectedExerciseIds.isNotEmpty &&
        !_isSubmitting;
  }

  Future<void> _save({required bool asDraft}) async {
    if (!_formKey.currentState!.validate()) return;

    if (!asDraft && _selectedExerciseIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(LocalizationService.instance.tr('select_at_least_one_exercise')),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      DateTime? dueAt;
      if (_dueDate != null) {
        dueAt = DateTime(
          _dueDate!.year,
          _dueDate!.month,
          _dueDate!.day,
          _dueTime?.hour ?? 23,
          _dueTime?.minute ?? 59,
        );
      }

      if (_isEditMode) {
        // Update existing assignment using update map
        await _assignmentService.updateAssignment(
          widget.classId,
          widget.assignment!.id,
          {
            'title': _titleController.text.trim(),
            if (_descriptionController.text.trim().isNotEmpty)
              'description': _descriptionController.text.trim(),
            'exerciseIds': _selectedExerciseIds,
            'level': _selectedLevel.value,
            if (dueAt != null) 'dueAt': dueAt,
            'allowLateSubmissions': _allowLateSubmissions,
            'showAnswersAfterSubmission': _showAnswersAfterSubmission,
            'status': asDraft ? AssignmentStatus.draft.value : AssignmentStatus.published.value,
          },
        );
      } else {
        // Create new assignment
        // Get current user ID for createdBy
        final user = await _getCurrentUserId();
        await _assignmentService.createAssignment(
          classId: widget.classId,
          createdBy: user,
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim().isEmpty
              ? null
              : _descriptionController.text.trim(),
          exerciseIds: _selectedExerciseIds,
          level: _selectedLevel,
          dueAt: dueAt,
          allowLateSubmissions: _allowLateSubmissions,
          showAnswersAfterSubmission: _showAnswersAfterSubmission,
          status: asDraft ? AssignmentStatus.draft : AssignmentStatus.published,
        );
      }

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  String _getCurrentUserId() {
    return FirebaseAuth.instance.currentUser?.uid ?? 'unknown';
  }

  Future<void> _confirmDiscard(BuildContext context) async {
    final hasChanges = _titleController.text.isNotEmpty ||
        _descriptionController.text.isNotEmpty ||
        _selectedExerciseIds.isNotEmpty ||
        _dueDate != null;

    if (!hasChanges || _isEditMode) {
      Navigator.of(context).pop();
      return;
    }

    final l10n = LocalizationService.instance;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text(l10n.tr('discard_changes')),
        content: Text(l10n.tr('discard_changes_message')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.tr('keep_editing')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
            ),
            child: Text(l10n.tr('discard')),
          ),
        ],
      ),
    );

    if (discard == true && mounted) {
      Navigator.of(context).pop();
    }
  }
}
