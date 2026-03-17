// lib/pages/learn/exercise_builder/exercise_builder_ai_create_page.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/ai_modify_conversation.dart';
import '../../../models/custom_exercise.dart';
import '../../../services/ai_modify_conversation_service.dart';
import '../../../services/exercise_ai_service.dart';
import '../../../services/localization_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/ai_modify_chat_dialog.dart';
import 'exercise_builder_preview_page.dart';

/// AI-assisted exercise creation: describe what you want, answer clarifications, then apply or modify.
class ExerciseBuilderAICreatePage extends StatefulWidget {
  final VoidCallback onBack;
  final void Function(CustomExercise exercise) onApply;

  const ExerciseBuilderAICreatePage({
    super.key,
    required this.onBack,
    required this.onApply,
  });

  @override
  State<ExerciseBuilderAICreatePage> createState() => _ExerciseBuilderAICreatePageState();
}

class _ExerciseBuilderAICreatePageState extends State<ExerciseBuilderAICreatePage> {
  final ExerciseAIService _ai = ExerciseAIService.instance;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Map<String, String>> _conversation = [];
  String? _clarifyMessage;
  CustomExercise? _generated;
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _loading) return;

    setState(() {
      _conversation.add({'role': 'user', 'content': text});
      _inputController.clear();
      _clarifyMessage = null;
      _error = null;
      _loading = true;
    });

    final result = await _ai.generateFromConversation(messages: _conversation);

    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.error != null) {
        _error = result.error;
      } else if (result.clarifyMessage != null) {
        _clarifyMessage = result.clarifyMessage;
        _conversation.add({'role': 'assistant', 'content': result.clarifyMessage!});
      } else if (result.exercise != null) {
        _generated = result.exercise;
      }
    });
  }

  // ignore: unused_element - reserved for future "modify existing" flow
  Future<void> _modifyWithAI(String additionalDescription) async {
    final current = _generated;
    if (current == null || _loading) return;

    final existingJson = _exerciseToJsonForAI(current);
    setState(() {
      _conversation.add({'role': 'user', 'content': additionalDescription});
      _loading = true;
      _generated = null;
      _error = null;
    });

    final result = await _ai.generateFromConversation(
      messages: _conversation,
      existingExerciseJson: existingJson,
    );

    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.error != null) _error = result.error;
      else if (result.clarifyMessage != null) {
        _clarifyMessage = result.clarifyMessage;
        _conversation.add({'role': 'assistant', 'content': result.clarifyMessage!});
      } else if (result.exercise != null) _generated = result.exercise;
    });
  }

  String _exerciseToJsonForAI(CustomExercise ex) {
    final map = {'title': ex.title, 'description': ex.description, 'steps': ex.steps.map((s) => s.toMap()).toList()};
    return jsonEncode(map);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: widget.onBack),
        title: Text(
          l10n.tr('describe_to_ai'),
          style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_conversation.isEmpty)
                        _buildIntro(l10n)
                      else
                        _buildConversation(),
                      if (_clarifyMessage != null) _buildClarifyCard(l10n),
                      if (_error != null) _buildErrorCard(),
                      if (_generated != null) _buildGeneratedCard(l10n),
                      if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: AppTheme.primaryColor))),
                    ],
                  ),
                ),
              ),
              _buildInputBar(l10n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIntro(LocalizationService l10n) {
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
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: AppTheme.accentPurple, size: 28),
              const SizedBox(width: 12),
              Text(l10n.tr('ai_exercise_intro_title'), style: AppTheme.headlineSmall.copyWith(color: AppTheme.textPrimary)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.tr('ai_exercise_intro_desc'),
            style: AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildConversation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _conversation.map((msg) {
        final isUser = msg['role'] == 'user';
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Align(
            alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isUser ? AppTheme.primaryColor.withValues(alpha:0.2) : AppTheme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: isUser ? null : Border.all(color: AppTheme.cardBorder),
              ),
              constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width).clamp(0, 900) * 0.85),
              child: Text(
                msg['content']!,
                style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildClarifyCard(LocalizationService l10n) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.accentYellow.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        border: Border.all(color: AppTheme.accentYellow.withValues(alpha:0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline_rounded, color: AppTheme.accentYellow, size: 22),
              const SizedBox(width: 8),
              Text(l10n.tr('ai_asks_clarification'), style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 8),
          Text(_clarifyMessage!, style: AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary, height: 1.4)),
        ],
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.errorColor.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        border: Border.all(color: AppTheme.errorColor.withValues(alpha:0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppTheme.errorColor, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(_error!, style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary))),
        ],
      ),
    );
  }

  Widget _buildGeneratedCard(LocalizationService l10n) {
    final ex = _generated!;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.accentGreen.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        border: Border.all(color: AppTheme.accentGreen.withValues(alpha:0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppTheme.accentGreen, size: 24),
              const SizedBox(width: 10),
              Text(l10n.tr('ai_generated_exercise'), style: AppTheme.headlineSmall.copyWith(color: AppTheme.accentGreen)),
            ],
          ),
          const SizedBox(height: 12),
          Text(ex.title.isEmpty ? l10n.tr('untitled_exercise') : ex.title, style: AppTheme.bodyLarge.copyWith(color: AppTheme.textPrimary, fontWeight: FontWeight.w600)),
          if (ex.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(ex.description, style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary), maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
          Text('${ex.steps.length} ${l10n.tr("step")}${ex.steps.length == 1 ? '' : 's'}', style: AppTheme.caption.copyWith(color: AppTheme.textTertiary)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openPreview(ex),
                  icon: const Icon(Icons.preview_rounded, size: 20),
                  label: Text(l10n.tr('preview_exercise')),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.primaryColor, side: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.5))),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openModifyExerciseDialog(ex),
                  icon: const Icon(Icons.auto_fix_high_rounded, size: 20),
                  label: Text(l10n.tr('modify_exercise')),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.accentPurple, side: BorderSide(color: AppTheme.accentPurple.withValues(alpha: 0.5))),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                HapticFeedback.lightImpact();
                widget.onApply(ex);
              },
              icon: const Icon(Icons.check_rounded, size: 20),
              label: Text(l10n.tr('use_this_exercise')),
              style: FilledButton.styleFrom(backgroundColor: AppTheme.accentGreen, foregroundColor: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _openPreview(CustomExercise ex) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => ExerciseBuilderPreviewPage(
          exercise: ex,
          onBack: () => Navigator.of(context).pop(),
          bleController: null,
        ),
      ),
    );
  }

  Future<void> _openModifyExerciseDialog(CustomExercise ex) async {
    List<AiModifyMessage> initialMessages = [];
    String? initialConversationId;
    try {
      final c = await AiModifyConversationService.instance.getLatestForExercise(ex.id);
      if (c != null) {
        initialMessages = List<AiModifyMessage>.from(c.messages);
        initialConversationId = c.id;
      }
    } catch (_) {}
    if (!mounted) return;
    await showModifyExerciseChatDialog(
      context,
      exercise: ex,
      initialMessages: initialMessages,
      initialConversationId: initialConversationId,
      onSuccess: (updated) {
        if (mounted) setState(() => _generated = updated);
      },
    );
  }

  Widget _buildInputBar(LocalizationService l10n) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(color: AppTheme.cardColor, border: Border(top: BorderSide(color: AppTheme.cardBorder))),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputController,
              maxLines: 2,
              enabled: !_loading,
              style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
              decoration: InputDecoration(
                hintText: _generated != null ? l10n.tr('describe_changes_hint') : l10n.tr('describe_exercise_hint'),
                hintStyle: TextStyle(color: AppTheme.textTertiary),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              onSubmitted: (_) => _send(),
            ),
          ),
          const SizedBox(width: 12),
          IconButton.filled(
            onPressed: _loading ? null : _send,
            icon: _loading ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded),
          ),
        ],
      ),
    );
  }
}
