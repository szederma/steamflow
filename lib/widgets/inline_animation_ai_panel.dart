// lib/widgets/inline_animation_ai_panel.dart
// Inline two-panel UI for animation AI: preview (left) + chat (right). No popup.
// Keeps chat history (Firestore + cache) and passes full history to AI when generating.

import 'package:flutter/material.dart';
import '../models/ai_modify_conversation.dart';
import '../services/ai_modify_conversation_service.dart';
import '../services/exercise_ai_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import 'exercise_animation_widgets.dart';

/// Inline panel: left = animation preview, right = chat. Applies result to parent via [onApply].
/// Full chat history is loaded on init and sent to AI on each generate so the model knows context.
class InlineAnimationAiPanel extends StatefulWidget {
  final String exerciseId;
  final String? stepId;
  final Map<String, dynamic> initialConfig;
  final String? initialCaption;
  final String? initialDescription;
  final String? initialConversationId;
  final void Function(AnimationAIResult result, String? conversationId) onApply;
  final VoidCallback? onDeleteAnimation;
  /// Called whenever messages or conversationId change so parent can persist them on Save draft/Publish only.
  final void Function(List<AiModifyMessage> messages, String? conversationId)? onChatUpdated;

  const InlineAnimationAiPanel({
    super.key,
    required this.exerciseId,
    this.stepId,
    this.initialConfig = const {},
    this.initialCaption,
    this.initialDescription,
    this.initialConversationId,
    required this.onApply,
    this.onDeleteAnimation,
    this.onChatUpdated,
  });

  @override
  State<InlineAnimationAiPanel> createState() => _InlineAnimationAiPanelState();
}

class _InlineAnimationAiPanelState extends State<InlineAnimationAiPanel> {
  late List<AiModifyMessage> _messages;
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _loading = false;
  bool _loadingHistory = false;
  /// Phased load so we never build heavy content in one frame: 0=placeholder, 1=chat only, 2=chat+preview area, 3=preview with player.
  int _loadPhase = 0;
  String? _conversationId;
  Map<String, dynamic> _currentConfig = {};
  String? _currentCaption;
  /// Incremented whenever we apply a new config so the preview player fully rebuilds and shows the update.
  int _previewVersion = 0;

  /// Suggestions that give the AI enough detail for high-quality, recognizable animations (SAS pipeline).
  static const List<String> _suggestionChips = [
    'Running person with moving arms and legs',
    'Sine wave with labeled axes',
    'Brown dog with wagging tail and ears',
    'Flute with sound waves',
    'Coordinate system with grid',
  ];

  @override
  void initState() {
    super.initState();
    _currentCaption = widget.initialCaption;
    _messages = [];
    _loadingHistory = true;
    // Phase 1: show chat + preview placeholder.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _loadPhase = 1);
      _loadHistory();
      // Phase 2: copy config and show preview area (no player yet).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _currentConfig = Map<String, dynamic>.from(widget.initialConfig);
        setState(() => _loadPhase = 2);
        // Phase 3: show animation player (one more frame so UI stays responsive).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _loadPhase = 3);
        });
      });
    });
  }

  Future<void> _loadHistory() async {
    List<AiModifyMessage>? loaded;
    String? convId;
    final cached = AiModifyConversationService.getCachedAnimationChat(widget.exerciseId, widget.stepId);
    if (cached != null) {
      loaded = cached.messages;
      convId = cached.conversationId;
    } else {
      try {
        final c = await AiModifyConversationService.instance
            .getLatestForAnimation(widget.exerciseId, widget.stepId);
        loaded = c?.messages;
        convId = c?.id;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _loadingHistory = false;
      if (loaded != null && loaded.isNotEmpty) {
        _messages = List<AiModifyMessage>.from(loaded);
        _conversationId = convId;
      }
    });
    widget.onChatUpdated?.call(_messages, _conversationId);
  }

  @override
  void didUpdateWidget(InlineAnimationAiPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialConversationId != widget.initialConversationId) {
      _conversationId = widget.initialConversationId;
    }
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

  bool get _hasLayers =>
      _currentConfig.isNotEmpty &&
      _currentConfig['schema'] is Map &&
      (_currentConfig['schema'] as Map)['layers'] is List &&
      ((_currentConfig['schema'] as Map)['layers'] as List).isNotEmpty;

  /// Detect if the user wants a completely new animation rather than a modification.
  /// ONLY match phrases that EXPLICITLY ask for a full redo/replacement.
  /// Quality improvements like "make X more realistic" should go through modify
  /// so only the targeted element is changed.
  bool _wantsCompleteRedo(String text) {
    final lower = text.toLowerCase();
    // Explicit full-redo phrases only
    const redoPhrases = [
      'start over', 'from scratch', 'completely new', 'brand new',
      'new animation', 'different animation', 'scrap', 'restart',
      'delete everything', 'delete all', 'remove everything',
      'redo everything', 'regenerate everything', 'redo the whole',
      'replace everything', 'make the whole thing new',
      'completely different', 'totally different',
      'forget this', 'throw away', 'start fresh',
    ];
    if (redoPhrases.any((p) => lower.contains(p))) return true;

    // "redo" / "regenerate" alone (not "redo the eyes" / "regenerate the dog")
    // Only counts as full redo if the request is very short (no specific target)
    if ((lower.contains('redo') || lower.contains('regenerate')) && lower.length < 25) {
      return true;
    }

    return false;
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
    AiModifyConversationService.setCachedAnimationChat(
        widget.exerciseId, widget.stepId, listWithUser, _conversationId);
    widget.onChatUpdated?.call(listWithUser, _conversationId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });

    AnimationAIResult result;
    final bool shouldModify = _hasLayers && !_wantsCompleteRedo(text);
    if (shouldModify) {
      result = await ExerciseAIService.instance.modifyAnimationChat(
        _toApiMessages(),
        _currentConfig,
        currentCaption: _currentCaption ?? widget.initialCaption,
        currentDescription: widget.initialDescription,
      );
      // Only fall back to full regeneration if modify completely failed
      // (parsing error, empty response, etc.) — not for quality issues
      if (result.error != null && result.animationConfig == null) {
        result = await ExerciseAIService.instance.createAnimationChat(_toApiMessages());
      }
    } else {
      result = await ExerciseAIService.instance.createAnimationChat(_toApiMessages());
    }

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
      AiModifyConversationService.setCachedAnimationChat(
          widget.exerciseId, widget.stepId, List<AiModifyMessage>.from(_messages), _conversationId);
      widget.onChatUpdated?.call(List<AiModifyMessage>.from(_messages), _conversationId);
      _scrollToEnd();
      return;
    }
    if (result.animationConfig != null) {
      setState(() {
        _currentConfig = Map<String, dynamic>.from(result.animationConfig!);
        _currentCaption = result.caption ?? _currentCaption;
        _previewVersion += 1; // Force preview to rebuild so the new animation is shown
        _messages.add(AiModifyMessage(
          role: 'assistant',
          content: LocalizationService.instance.tr('modify_applied_continue'),
        ));
      });
      widget.onApply(result, _conversationId);
      AiModifyConversationService.setCachedAnimationChat(
          widget.exerciseId, widget.stepId, List<AiModifyMessage>.from(_messages), _conversationId);
      widget.onChatUpdated?.call(List<AiModifyMessage>.from(_messages), _conversationId);
      _scrollToEnd();
    }
  }

  void _scrollToEnd() {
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

  Future<void> _clearChat() async {
    if (_conversationId != null) {
      try {
        await AiModifyConversationService.instance.delete(_conversationId!);
      } catch (_) {}
    }
    AiModifyConversationService.setCachedAnimationChat(widget.exerciseId, widget.stepId, [], null);
    if (!mounted) return;
    setState(() {
      _messages = [];
      _conversationId = null;
    });
    widget.onChatUpdated?.call([], null);
  }

  /// Delete animation and chat history: remove from Firestore, clear cache and messages, reset preview, notify parent.
  Future<void> _deleteAnimationAndChat() async {
    if (_conversationId != null) {
      try {
        await AiModifyConversationService.instance.delete(_conversationId!);
      } catch (_) {}
    }
    AiModifyConversationService.setCachedAnimationChat(widget.exerciseId, widget.stepId, [], null);
    if (!mounted) return;
    setState(() {
      _messages = [];
      _conversationId = null;
      _currentConfig = {};
      _currentCaption = null;
    });
    widget.onChatUpdated?.call([], null);
    widget.onDeleteAnimation?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadPhase == 0) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
          border: Border.all(color: AppTheme.cardBorder),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryColor),
              ),
              const SizedBox(height: 12),
              Text(
                LocalizationService.instance.tr('animation_preview'),
                style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
              ),
            ],
          ),
        ),
      );
    }
    final l10n = LocalizationService.instance;
    final showPreviewSection = _loadPhase >= 2;
    final showPreviewPlayer = _loadPhase >= 3;
    return Container(
      height: 680,
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, color: AppTheme.accentPink, size: 20),
                const SizedBox(width: 8),
                Text(
                  l10n.tr('create_animation_with_ai'),
                  style: AppTheme.bodyMedium.copyWith(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (_messages.isNotEmpty)
                  TextButton.icon(
                    onPressed: _loading ? null : _clearChat,
                    icon: const Icon(Icons.chat_bubble_outline, size: 18),
                    label: Text(l10n.tr('clear_chat')),
                  ),
                if (widget.onDeleteAnimation != null && (_hasLayers || _messages.isNotEmpty))
                  TextButton.icon(
                    onPressed: _loading ? null : _deleteAnimationAndChat,
                    icon: const Icon(Icons.delete_forever_outlined, size: 18),
                    label: Text(l10n.tr('delete_animation')),
                    style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 260),
              child: _buildChat(l10n),
            ),
          ),
          const Divider(height: 1),
          SizedBox(
            height: 320,
            child: showPreviewSection ? _buildPreview(showPreviewPlayer) : _buildPreviewPlaceholder(),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewPlaceholder() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryColor),
          ),
          const SizedBox(height: 8),
          Text(
            LocalizationService.instance.tr('animation_preview'),
            style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(bool showPlayer) {
    if (!showPlayer) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryColor),
            ),
            const SizedBox(height: 8),
            Text(
              LocalizationService.instance.tr('animation_preview'),
              style: AppTheme.caption.copyWith(color: AppTheme.textTertiary),
            ),
          ],
        ),
      );
    }
    final hasLayers = _currentConfig.isNotEmpty &&
        _currentConfig['schema'] is Map &&
        (_currentConfig['schema'] as Map)['layers'] is List &&
        ((_currentConfig['schema'] as Map)['layers'] as List).isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                    key: ValueKey<int>(_previewVersion),
                    animationType: 'schema',
                    animationConfig: Map<String, dynamic>.from(_currentConfig),
                    caption: _currentCaption,
                    height: double.infinity,
                  ),
                )
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.animation_outlined, size: 48, color: AppTheme.textTertiary),
                        const SizedBox(height: 12),
                        Text(
                          LocalizationService.instance.tr('no_animation_yet'),
                          style: AppTheme.headlineSmall.copyWith(
                            color: AppTheme.textSecondary,
                            fontSize: 16,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          LocalizationService.instance.tr('describe_or_refine'),
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.textTertiary),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildChat(LocalizationService l10n) {
    return Column(
      children: [
        Expanded(
          child: _loadingHistory && _messages.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentPink),
                      ),
                      const SizedBox(height: 8),
                      Text(l10n.tr('loading'), style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary)),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  itemCount: _messages.length + (_loading ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(Icons.smart_toy_outlined, size: 16, color: AppTheme.textSecondary),
                            const SizedBox(width: 6),
                            SizedBox(
                              width: 18,
                              height: 18,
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
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isUser
                              ? AppTheme.accentPink.withValues(alpha: 0.2)
                              : AppTheme.cardColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isUser ? AppTheme.accentPink.withValues(alpha: 0.4) : AppTheme.cardBorder,
                          ),
                        ),
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: Text(
                          m.content,
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.textPrimary),
                        ),
                      ),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
          child: Text(
            l10n.tr('animation_ai_tip'),
            style: AppTheme.caption.copyWith(color: AppTheme.textTertiary, fontStyle: FontStyle.italic),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: _suggestionChips
                .map((label) => ActionChip(
                      label: Text(label, style: AppTheme.bodySmall),
                      onPressed: _loading || _loadingHistory
                          ? null
                          : () {
                              _controller.text = label;
                              _send();
                            },
                      backgroundColor: AppTheme.cardColor,
                      side: BorderSide(color: AppTheme.cardBorder),
                    ))
                .toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: !_loading && !_loadingHistory,
                  maxLines: 2,
                  minLines: 1,
                  style: AppTheme.bodyMedium.copyWith(color: AppTheme.textPrimary),
                  decoration: InputDecoration(
                    hintText: _loadingHistory ? l10n.tr('loading') : l10n.tr('describe_animation_placeholder'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: _loading || _loadingHistory ? null : _send,
                icon: const Icon(Icons.send_rounded, size: 20),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
