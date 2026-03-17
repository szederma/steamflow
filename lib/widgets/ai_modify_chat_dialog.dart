// lib/widgets/ai_modify_chat_dialog.dart
import 'package:flutter/material.dart';
import '../models/ai_modify_conversation.dart';
import '../models/custom_exercise.dart';
import '../services/ai_modify_conversation_service.dart';
import '../services/exercise_ai_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import 'exercise_animation_widgets.dart';

/// Chat-style dialog for "Modify current animation". Left: animation preview. Right: chat. Stays open after each apply.
Future<void> showModifyAnimationChatDialog(
  BuildContext context, {
  required Map<String, dynamic> currentConfig,
  String? currentCaption,
  String? currentDescription,
  required String exerciseId,
  String? stepId,
  List<AiModifyMessage> initialMessages = const [],
  String? initialConversationId,
  required void Function(AnimationAIResult result) onSuccess,
}) async {
  await showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: true,
      child: Dialog(
        backgroundColor: AppTheme.cardColor,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800, maxHeight: 580),
          child: _ModifyAnimationChatBody(
            currentConfig: currentConfig,
            currentCaption: currentCaption,
            currentDescription: currentDescription,
            exerciseId: exerciseId,
            stepId: stepId,
            initialMessages: initialMessages,
            initialConversationId: initialConversationId,
            onSuccess: (r) => onSuccess(r),
            onClose: () => Navigator.of(ctx, rootNavigator: true).pop(),
          ),
        ),
      ),
    ),
  );
}

class _ModifyAnimationChatBody extends StatefulWidget {
  final Map<String, dynamic> currentConfig;
  final String? currentCaption;
  final String? currentDescription;
  final String exerciseId;
  final String? stepId;
  final List<AiModifyMessage> initialMessages;
  final String? initialConversationId;
  final void Function(AnimationAIResult result) onSuccess;
  final VoidCallback onClose;

  const _ModifyAnimationChatBody({
    required this.currentConfig,
    this.currentCaption,
    this.currentDescription,
    required this.exerciseId,
    this.stepId,
    this.initialMessages = const [],
    this.initialConversationId,
    required this.onSuccess,
    required this.onClose,
  });

  @override
  State<_ModifyAnimationChatBody> createState() =>
      _ModifyAnimationChatBodyState();
}

class _ModifyAnimationChatBodyState extends State<_ModifyAnimationChatBody> {
  late List<AiModifyMessage> _messages;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _loading = false;
  bool _loadingHistory = false;
  String? _conversationId;
  Map<String, dynamic> _currentConfig = {};

  @override
  void initState() {
    super.initState();
    _messages = List<AiModifyMessage>.from(widget.initialMessages);
    _conversationId = widget.initialConversationId;
    _currentConfig = Map<String, dynamic>.from(widget.currentConfig);
    if (_messages.isEmpty) _loadingHistory = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitialHistory());
  }

  Future<void> _loadInitialHistory() async {
    try {
      final c = await AiModifyConversationService.instance
          .getLatestForAnimation(widget.exerciseId, widget.stepId);
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        if (c != null) {
          _messages = List<AiModifyMessage>.from(c.messages);
          _conversationId = c.id;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _clearChat() async {
    if (_conversationId != null) {
      try {
        await AiModifyConversationService.instance.delete(_conversationId!);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _messages = [];
      _conversationId = null;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<Map<String, String>> _toApiMessages() {
    return _messages.map((m) => {'role': m.role, 'content': m.content}).toList();
  }

  Future<void> _saveConversation() async {
    if (_messages.isEmpty) return;
    try {
      final svc = AiModifyConversationService.instance;
      final l10n = LocalizationService.instance;
      if (_conversationId == null) {
        final c = await svc.create(
          type: AiModifyConversationType.animation,
          exerciseId: widget.exerciseId,
          stepId: widget.stepId,
          title: l10n.tr('modify_current_animation'),
          messages: _messages,
        );
        _conversationId = c.id;
      } else {
        await svc.update(id: _conversationId!, messages: _messages);
      }
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _loading) return;
    _controller.clear();
    setState(() {
      _messages.add(AiModifyMessage(role: 'user', content: text));
      _loading = true;
    });
    await _saveConversation();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });

    final result = await ExerciseAIService.instance.modifyAnimationChat(
      _toApiMessages(),
      _currentConfig,
      currentCaption: widget.currentCaption,
      currentDescription: widget.currentDescription,
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.error!),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (result.clarifyMessage != null) {
      setState(() {
        _messages.add(AiModifyMessage(
            role: 'assistant', content: result.clarifyMessage!));
      });
      _saveConversation();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      });
      return;
    }
    if (result.animationConfig != null) {
      _currentConfig = result.animationConfig!;
      final l10n = LocalizationService.instance;
      setState(() {
        _messages.add(AiModifyMessage(
          role: 'assistant',
          content: l10n.tr('modify_applied_continue'),
        ));
      });
      widget.onSuccess(result);
      _saveConversation();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  Widget _buildHeader({required String title, VoidCallback? onClear, required VoidCallback onClose}) {
    final l10n = LocalizationService.instance;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(Icons.auto_awesome, color: AppTheme.accentPink, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: AppTheme.headlineSmall.copyWith(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onClear != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: l10n.tr('clear_chat'),
              onPressed: onClear,
            ),
          IconButton(icon: const Icon(Icons.close), onPressed: onClose),
        ],
      ),
    );
  }

  Widget _buildPreviewPanel({
    required String animationType,
    required Map<String, dynamic> animationConfig,
    String? caption,
  }) {
    final hasLayers = animationConfig.isNotEmpty &&
        animationConfig['schema'] is Map &&
        (animationConfig['schema'] as Map)['layers'] is List &&
        ((animationConfig['schema'] as Map)['layers'] as List).isNotEmpty;
    return SizedBox(
      width: 320,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Text(
              LocalizationService.instance.tr('animation_preview'),
              style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
            ),
          ),
          Expanded(
            child: hasLayers
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: ExerciseAnimationPlayer(
                      animationType: animationType,
                      animationConfig: animationConfig,
                      caption: caption,
                      height: double.infinity,
                    ),
                  )
                : Center(
                    child: Text(
                      LocalizationService.instance.tr('no_animation_yet'),
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatColumn({
    required LocalizationService l10n,
    required bool loadingHistory,
    required bool loading,
    required ScrollController scrollController,
    required List<AiModifyMessage> messages,
    required String hint,
    required VoidCallback onSend,
    required TextEditingController controller,
    List<String>? suggestionChips,
  }) {
    return Column(
      children: [
        Expanded(
          child: loadingHistory && messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentPink),
                      ),
                      const SizedBox(height: 12),
                      Text(l10n.tr('loading'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary)),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: messages.length + (loading ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == messages.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(Icons.smart_toy_outlined, size: 18, color: AppTheme.textSecondary),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentPink),
                            ),
                          ],
                        ),
                      );
                    }
                    final m = messages[index];
                    final isUser = m.role == 'user';
                    return Align(
                      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isUser
                              ? AppTheme.accentPink.withValues(alpha: 0.2)
                              : AppTheme.surfaceColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isUser ? AppTheme.accentPink.withValues(alpha: 0.4) : AppTheme.cardBorder,
                          ),
                        ),
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: Text(m.content, style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary)),
                      ),
                    );
                  },
                ),
        ),
        if (suggestionChips != null && suggestionChips.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: suggestionChips
                  .map((label) => ActionChip(
                        label: Text(label, style: AppTheme.bodySmall),
                        onPressed: loading || loadingHistory
                            ? null
                            : () {
                                controller.text = label;
                                onSend();
                              },
                        backgroundColor: AppTheme.surfaceColor,
                        side: BorderSide(color: AppTheme.cardBorder),
                      ))
                  .toList(),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: !loading && !loadingHistory,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    hintText: loadingHistory ? l10n.tr('loading') : hint,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  onSubmitted: (_) => onSend(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: (loading || loadingHistory) ? null : onSend,
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildHeader(
          title: l10n.tr('modify_current_animation'),
          onClear: _messages.isNotEmpty ? _clearChat : null,
          onClose: widget.onClose,
        ),
        const Divider(height: 1),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPreviewPanel(
                animationType: 'schema',
                animationConfig: _currentConfig,
                caption: widget.currentCaption,
              ),
              VerticalDivider(width: 1, color: AppTheme.cardBorder),
              Expanded(
                child: _buildChatColumn(
                  l10n: l10n,
                  loadingHistory: _loadingHistory,
                  loading: _loading,
                  scrollController: _scrollController,
                  messages: _messages,
                  hint: l10n.tr('modify_current_placeholder'),
                  onSend: _send,
                  controller: _controller,
                  suggestionChips: null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Create animation dialog: left = preview (or "No animation yet"), right = chat. Stays open until user taps "Use this animation".
Future<void> showCreateAnimationChatDialog(
  BuildContext context, {
  required String exerciseId,
  String? stepId,
  List<AiModifyMessage> initialMessages = const [],
  String? initialConversationId,
  required void Function(AnimationAIResult result, [String? conversationId]) onSuccess,
  void Function(List<AiModifyMessage> messages, String? conversationId)? onClosed,
}) async {
  await showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: true,
      child: Dialog(
        backgroundColor: AppTheme.cardColor,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800, maxHeight: 580),
          child: _CreateAnimationChatBody(
            exerciseId: exerciseId,
            stepId: stepId,
            initialMessages: initialMessages,
            initialConversationId: initialConversationId,
            onSuccess: onSuccess,
            onClose: () => Navigator.of(ctx, rootNavigator: true).pop(),
            onClosed: onClosed,
          ),
        ),
      ),
    ),
  );
}

class _CreateAnimationChatBody extends StatefulWidget {
  final String exerciseId;
  final String? stepId;
  final List<AiModifyMessage> initialMessages;
  final String? initialConversationId;
  final void Function(AnimationAIResult result, [String? conversationId]) onSuccess;
  final VoidCallback onClose;
  final void Function(List<AiModifyMessage> messages, String? conversationId)? onClosed;

  const _CreateAnimationChatBody({
    required this.exerciseId,
    this.stepId,
    this.initialMessages = const [],
    this.initialConversationId,
    required this.onSuccess,
    required this.onClose,
    this.onClosed,
  });

  @override
  State<_CreateAnimationChatBody> createState() => _CreateAnimationChatBodyState();
}

class _CreateAnimationChatBodyState extends State<_CreateAnimationChatBody> {
  late List<AiModifyMessage> _messages;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _loading = false;
  bool _loadingHistory = false;
  String? _conversationId;
  AnimationAIResult? _latestResult;

  @override
  void initState() {
    super.initState();
    _messages = List<AiModifyMessage>.from(widget.initialMessages);
    _conversationId = widget.initialConversationId;
    _loadingHistory = true; // Always load from Firestore so we show latest saved history
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitialHistory());
  }

  /// Load saved conversation so history always shows. Try by id first, then query by exerciseId+stepId. Never clear existing messages.
  Future<void> _loadInitialHistory() async {
    AiModifyConversation? c;
    try {
      final svc = AiModifyConversationService.instance;
      final id = widget.initialConversationId?.trim();
      if (id != null && id.isNotEmpty) {
        c = await svc.get(id);
      }
      if (c == null || c.messages.isEmpty) {
        final byStep = await svc.getLatestForAnimation(widget.exerciseId, widget.stepId);
        if (byStep != null && byStep.messages.isNotEmpty) c = byStep;
      }
    } catch (_) {
      c = null;
    }
    if (!mounted) return;
    setState(() {
      _loadingHistory = false;
      if (c != null && c.messages.isNotEmpty) {
        _messages = List<AiModifyMessage>.from(c.messages);
        _conversationId = c.id;
      } else if (c != null) {
        _conversationId = c.id;
        if (_messages.isEmpty) _messages = List<AiModifyMessage>.from(widget.initialMessages);
      } else if (_messages.isEmpty) {
        _messages = List<AiModifyMessage>.from(widget.initialMessages);
      }
    });
  }

  /// Save immediately. Pass [messages] to save that exact list (e.g. right after adding a message).
  Future<void> _saveConversation([List<AiModifyMessage>? messages]) async {
    final toSave = messages ?? List<AiModifyMessage>.from(_messages);
    if (toSave.isEmpty) return;
    final svc = AiModifyConversationService.instance;
    final l10n = LocalizationService.instance;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        if (_conversationId == null) {
          final c = await svc.create(
            type: AiModifyConversationType.animation,
            exerciseId: widget.exerciseId,
            stepId: widget.stepId,
            title: l10n.tr('create_animation_with_ai'),
            messages: toSave,
          );
          if (mounted) setState(() => _conversationId = c.id);
        } else {
          await svc.update(id: _conversationId!, messages: toSave);
        }
        return;
      } catch (_) {}
    }
  }

  List<Map<String, String>> _toApiMessages() {
    return _messages.map((m) => {'role': m.role, 'content': m.content}).toList();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _loading) return;
    _controller.clear();
    setState(() {
      _messages.add(AiModifyMessage(role: 'user', content: text));
      _loading = true;
    });
    final listWithUser = List<AiModifyMessage>.from(_messages);
    await _saveConversation(listWithUser);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });

    final result = await ExerciseAIService.instance.createAnimationChat(_toApiMessages());

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.error!), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    if (result.clarifyMessage != null) {
      setState(() {
        _messages.add(AiModifyMessage(role: 'assistant', content: result.clarifyMessage!));
      });
      await _saveConversation(List<AiModifyMessage>.from(_messages));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
      return;
    }
    if (result.animationConfig != null) {
      final l10n = LocalizationService.instance;
      setState(() {
        _latestResult = result;
        _messages.add(AiModifyMessage(role: 'assistant', content: l10n.tr('refine_animation')));
      });
      final listWithAssistant = List<AiModifyMessage>.from(_messages);
      await _saveConversation(listWithAssistant);
      widget.onClosed?.call(listWithAssistant, _conversationId);
    }
  }

  void _applyAndClose() {
    if (_latestResult == null) return;
    widget.onClosed?.call(List<AiModifyMessage>.from(_messages), _conversationId);
    widget.onSuccess(_latestResult!, _conversationId);
    widget.onClose();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Widget _buildCreateLeftPanel() {
    final l10n = LocalizationService.instance;
    final hasResult = _latestResult != null &&
        _latestResult!.animationConfig != null &&
        _latestResult!.animationConfig!.isNotEmpty &&
        _latestResult!.animationConfig!['schema'] is Map &&
        ((_latestResult!.animationConfig!['schema'] as Map)['layers'] is List) &&
        ((_latestResult!.animationConfig!['schema'] as Map)['layers'] as List).isNotEmpty;
    return SizedBox(
      width: 320,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Text(
              l10n.tr('animation_preview'),
              style: AppTheme.caption.copyWith(color: AppTheme.textSecondary),
            ),
          ),
          Expanded(
            child: hasResult
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: ExerciseAnimationPlayer(
                      animationType: _latestResult!.animationType ?? 'schema',
                      animationConfig: _latestResult!.animationConfig!,
                      caption: _latestResult!.caption,
                      height: double.infinity,
                    ),
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.animation_outlined, size: 56, color: AppTheme.textTertiary),
                          const SizedBox(height: 16),
                          Text(
                            l10n.tr('no_animation_yet'),
                            style: AppTheme.headlineSmall.copyWith(
                                  color: AppTheme.textSecondary,
                                  fontSize: 18,
                                ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.tr('describe_or_refine'),
                            style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          if (hasResult)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _applyAndClose,
                  icon: const Icon(Icons.check_circle_outline, size: 20),
                  label: Text(l10n.tr('use_this_animation')),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    const suggestionChips = [
      'Running person',
      'Sine wave with axes',
      'Dog with moving tail',
      'Flute with sound waves',
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.auto_awesome, color: AppTheme.accentPink, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.tr('create_animation_with_ai'),
                  style: AppTheme.headlineSmall.copyWith(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_messages.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: l10n.tr('clear_chat'),
                  onPressed: () async {
                    if (_conversationId != null) {
                      try {
                        await AiModifyConversationService.instance.delete(_conversationId!);
                      } catch (_) {}
                    }
                    if (mounted) {
                      setState(() {
                        _messages = [];
                        _conversationId = null;
                        _latestResult = null;
                      });
                    }
                  },
                ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () async {
                  await _saveConversation();
                  if (mounted) {
                    widget.onClosed?.call(List<AiModifyMessage>.from(_messages), _conversationId);
                    widget.onClose();
                  }
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildCreateLeftPanel(),
              VerticalDivider(width: 1, color: AppTheme.cardBorder),
              Expanded(
                child: _buildCreateChatColumn(l10n, suggestionChips),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCreateChatColumn(LocalizationService l10n, List<String> suggestionChips) {
    return Column(
      children: [
        Expanded(
          child: _loadingHistory && _messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentPink),
                      ),
                      const SizedBox(height: 12),
                      Text(l10n.tr('loading'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary)),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: _messages.length + (_loading ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(Icons.smart_toy_outlined, size: 18, color: AppTheme.textSecondary),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentPink),
                            ),
                          ],
                        ),
                      );
                    }
                    final m = _messages[index];
                    final isUser = m.role == 'user';
                    return Align(
                      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isUser
                              ? AppTheme.accentPink.withValues(alpha: 0.2)
                              : AppTheme.surfaceColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isUser ? AppTheme.accentPink.withValues(alpha: 0.4) : AppTheme.cardBorder,
                          ),
                        ),
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: Text(
                          m.content,
                          style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: suggestionChips
                .map((label) => ActionChip(
                      label: Text(label, style: AppTheme.bodySmall),
                      onPressed: _loading || _loadingHistory
                          ? null
                          : () {
                              _controller.text = label;
                              _send();
                            },
                      backgroundColor: AppTheme.surfaceColor,
                      side: BorderSide(color: AppTheme.cardBorder),
                    ))
                .toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: !_loading && !_loadingHistory,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    hintText: _loadingHistory ? l10n.tr('loading') : l10n.tr('describe_animation_placeholder'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _loading || _loadingHistory ? null : _send,
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Chat-style dialog for "Modify exercise with AI". Keeps history so the AI understands what was modified before. Stays open after each apply so you can ask for more changes.
/// Pass [initialMessages] and [initialConversationId] when pre-loading from Firestore so the chat opens with history 100% reliably.
Future<void> showModifyExerciseChatDialog(
  BuildContext context, {
  required CustomExercise exercise,
  List<AiModifyMessage> initialMessages = const [],
  String? initialConversationId,
  required void Function(CustomExercise updated) onSuccess,
}) async {
  await showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: true,
      child: Dialog(
        backgroundColor: AppTheme.cardColor,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
          child: _ModifyExerciseChatBody(
            exercise: exercise,
            initialMessages: initialMessages,
            initialConversationId: initialConversationId,
            onSuccess: (ex) => onSuccess(ex),
            onClose: () => Navigator.of(ctx, rootNavigator: true).pop(),
          ),
        ),
      ),
    ),
  );
}

class _ModifyExerciseChatBody extends StatefulWidget {
  final CustomExercise exercise;
  final List<AiModifyMessage> initialMessages;
  final String? initialConversationId;
  final void Function(CustomExercise updated) onSuccess;
  final VoidCallback onClose;

  const _ModifyExerciseChatBody({
    required this.exercise,
    this.initialMessages = const [],
    this.initialConversationId,
    required this.onSuccess,
    required this.onClose,
  });

  @override
  State<_ModifyExerciseChatBody> createState() => _ModifyExerciseChatBodyState();
}

class _ModifyExerciseChatBodyState extends State<_ModifyExerciseChatBody> {
  late List<AiModifyMessage> _messages;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _loading = false;
  bool _loadingHistory = false;
  String? _conversationId;
  late CustomExercise _currentExercise;

  @override
  void initState() {
    super.initState();
    _messages = List<AiModifyMessage>.from(widget.initialMessages);
    _conversationId = widget.initialConversationId;
    _currentExercise = widget.exercise;
    if (_messages.isEmpty) _loadingHistory = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInitialHistory());
  }

  Future<void> _loadInitialHistory() async {
    try {
      final c = await AiModifyConversationService.instance
          .getLatestForExercise(_currentExercise.id);
      if (!mounted) return;
      setState(() {
        _loadingHistory = false;
        if (c != null) {
          _messages = List<AiModifyMessage>.from(c.messages);
          _conversationId = c.id;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _clearChat() async {
    if (_conversationId != null) {
      try {
        await AiModifyConversationService.instance.delete(_conversationId!);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _messages = [];
      _conversationId = null;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<Map<String, String>> _toApiMessages() {
    return _messages.map((m) => {'role': m.role, 'content': m.content}).toList();
  }

  Future<void> _saveConversation() async {
    if (_messages.isEmpty) return;
    try {
      final svc = AiModifyConversationService.instance;
      final l10n = LocalizationService.instance;
      if (_conversationId == null) {
        final c = await svc.create(
          type: AiModifyConversationType.exercise,
          exerciseId: _currentExercise.id,
          title: _currentExercise.title.isNotEmpty
              ? _currentExercise.title
              : l10n.tr('modify_exercise_with_ai'),
          messages: _messages,
        );
        _conversationId = c.id;
      } else {
        await svc.update(id: _conversationId!, messages: _messages);
      }
    } catch (_) {}
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _loading) return;
    _controller.clear();
    setState(() {
      _messages.add(AiModifyMessage(role: 'user', content: text));
      _loading = true;
    });
    await _saveConversation();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });

    final result = await ExerciseAIService.instance.modifyExerciseChat(
      _toApiMessages(),
      _currentExercise,
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.error!),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (result.clarifyMessage != null) {
      setState(() {
        _messages.add(AiModifyMessage(
            role: 'assistant', content: result.clarifyMessage!));
      });
      _saveConversation();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      });
      return;
    }
    if (result.exercise != null) {
      _currentExercise = result.exercise!;
      final l10n = LocalizationService.instance;
      setState(() {
        _messages.add(AiModifyMessage(
          role: 'assistant',
          content: l10n.tr('modify_applied_continue'),
        ));
      });
      widget.onSuccess(_currentExercise);
      _saveConversation();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.auto_awesome, color: AppTheme.accentPink, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.tr('modify_exercise_with_ai'),
                  style: AppTheme.headlineSmall.copyWith(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_messages.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: l10n.tr('clear_chat'),
                  onPressed: () async {
                    await _clearChat();
                  },
                ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: widget.onClose,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loadingHistory && _messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentPink),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n.tr('loading'),
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: _messages.length + (_loading ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == _messages.length) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.smart_toy_outlined,
                          size: 18, color: AppTheme.textSecondary),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppTheme.accentPink,
                        ),
                      ),
                    ],
                  ),
                );
              }
              final m = _messages[index];
              final isUser = m.role == 'user';
              return Align(
                alignment:
                    isUser ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isUser
                        ? AppTheme.accentPink.withValues(alpha: 0.2)
                        : AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isUser
                          ? AppTheme.accentPink.withValues(alpha: 0.4)
                          : AppTheme.cardBorder,
                    ),
                  ),
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.85,
                  ),
                  child: Text(
                    m.content,
                    style: AppTheme.bodyMedium.copyWith(
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: !_loading && !_loadingHistory,
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    hintText: _loadingHistory ? l10n.tr('loading') : l10n.tr('modify_exercise_placeholder'),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: (_loading || _loadingHistory) ? null : _send,
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
