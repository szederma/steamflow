// lib/widgets/ai_suggestion_widgets.dart
// Clean, subtle AI suggestions widgets
import 'package:flutter/material.dart';
import '../services/ai_personalization_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';

/// Build formatted text with support for **bold** markdown syntax
Widget buildFormattedAIText(
  String text, {
  TextStyle? baseStyle,
  TextStyle? boldStyle,
  TextAlign textAlign = TextAlign.start,
}) {
  final defaultBaseStyle = TextStyle(
    fontSize: 14,
    color: Colors.white.withValues(alpha:0.85),
    height: 1.4,
  );

  final effectiveBaseStyle = baseStyle ?? defaultBaseStyle;
  final effectiveBoldStyle = boldStyle ??
      effectiveBaseStyle.copyWith(
        fontWeight: FontWeight.bold,
        color: AppTheme.primaryColor,
      );

  // Parse **bold** text
  final boldRegex = RegExp(r'\*\*([^*]+)\*\*');
  final matches = boldRegex.allMatches(text);

  if (matches.isEmpty) {
    return Text(text, style: effectiveBaseStyle, textAlign: textAlign);
  }

  final spans = <TextSpan>[];
  int lastEnd = 0;

  for (final match in matches) {
    // Add text before the match
    if (match.start > lastEnd) {
      spans.add(TextSpan(
        text: text.substring(lastEnd, match.start),
        style: effectiveBaseStyle,
      ));
    }

    // Add the bold text (without the ** markers)
    spans.add(TextSpan(
      text: match.group(1),
      style: effectiveBoldStyle,
    ));

    lastEnd = match.end;
  }

  // Add remaining text after last match
  if (lastEnd < text.length) {
    spans.add(TextSpan(
      text: text.substring(lastEnd),
      style: effectiveBaseStyle,
    ));
  }

  return RichText(
    text: TextSpan(children: spans),
    textAlign: textAlign,
  );
}

/// A clean AI suggestions box - visible but non-distracting
class AISuggestionsBox extends StatefulWidget {
  final String page;
  final void Function(String route)? onNavigate;
  final void Function(String actionId)? onAction;
  final bool showToggle;
  final String? title;
  final bool autoRefresh;
  final bool compact; // kept for API compatibility

  const AISuggestionsBox({
    super.key,
    required this.page,
    this.onNavigate,
    this.onAction,
    this.showToggle = true,
    this.title,
    this.autoRefresh = true,
    this.compact = false,
  });

  @override
  State<AISuggestionsBox> createState() => _AISuggestionsBoxState();
}

class _AISuggestionsBoxState extends State<AISuggestionsBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _expandAnimation;
  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _expandAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOut,
    );

    if (AIPersonalizationService.instance.isAIEnabled(widget.page)) {
      if (widget.autoRefresh) _refreshSuggestions();
    }

    AIPersonalizationService.instance.addListener(_onServiceUpdate);
  }

  @override
  void dispose() {
    AIPersonalizationService.instance.removeListener(_onServiceUpdate);
    _animationController.dispose();
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshSuggestions() async {
    switch (widget.page) {
      case 'home':
        await AIPersonalizationService.instance.generateHomeSuggestions();
        break;
      case 'learn':
        await AIPersonalizationService.instance.generateLearnSuggestions();
        break;
      case 'control':
        await AIPersonalizationService.instance.generateControlSuggestions();
        break;
    }
  }

  void _toggleExpanded() {
    AppHaptics.light();
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        _animationController.forward();
      } else {
        _animationController.reverse();
      }
    });
  }

  void _toggleAI() {
    AppHaptics.medium();
    final service = AIPersonalizationService.instance;
    final newState = !service.isAIEnabled(widget.page);
    service.toggleAI(widget.page, newState);
    if (newState) _refreshSuggestions();
  }

  @override
  Widget build(BuildContext context) {
    final service = AIPersonalizationService.instance;
    final isEnabled = service.isAIEnabled(widget.page);
    final isLoading = service.isGenerating;
    final suggestions = service.getSuggestionsForPage(widget.page);
    final l10n = LocalizationService.instance;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.accentPurple.withValues(alpha:0.08),
            AppTheme.primaryColor.withValues(alpha:0.05),
            AppTheme.accentPink.withValues(alpha:0.03),
          ],
        ),
        border: Border.all(
          color: AppTheme.accentPurple.withValues(alpha:0.2),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Clean header
          _buildHeader(isEnabled, isLoading, suggestions.length, l10n),
          // Expandable content
          SizeTransition(
            sizeFactor: _expandAnimation,
            child: isEnabled && suggestions.isNotEmpty
                ? _buildContent(suggestions)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
      bool isEnabled, bool isLoading, int count, LocalizationService l10n) {
    return InkWell(
      onTap: isEnabled && count > 0 ? _toggleExpanded : null,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            // AI icon - slightly larger
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.accentPurple.withValues(alpha:0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                color: isEnabled ? AppTheme.accentPurple : Colors.white.withValues(alpha:0.3),
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            // Title
            Expanded(
              child: Text(
                widget.title ?? l10n.tr('ai_suggestions'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: isEnabled ? Colors.white.withValues(alpha:0.9) : Colors.white.withValues(alpha:0.4),
                ),
              ),
            ),
            // Count badge - subtle
            if (isEnabled && count > 0) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.accentPurple.withValues(alpha:0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha:0.7),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            // Loading indicator
            if (isLoading)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(AppTheme.accentPurple.withValues(alpha:0.6)),
                ),
              ),
            if (isLoading) const SizedBox(width: 10),
            // Expand icon
            if (isEnabled && count > 0)
              Icon(
                _isExpanded ? Icons.expand_less : Icons.expand_more,
                color: Colors.white.withValues(alpha:0.5),
                size: 22,
              ),
            if (widget.showToggle) ...[
              const SizedBox(width: 10),
              _buildToggle(isEnabled),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildToggle(bool isEnabled) {
    return GestureDetector(
      onTap: _toggleAI,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isEnabled 
              ? AppTheme.accentPurple.withValues(alpha:0.2) 
              : Colors.white.withValues(alpha:0.06),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          isEnabled ? 'ON' : 'OFF',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isEnabled ? Colors.white.withValues(alpha:0.9) : Colors.white.withValues(alpha:0.4),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(List<AISuggestion> suggestions) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: suggestions
            .take(3)
            .map((s) => _SuggestionTile(
                  suggestion: s,
                  onTap: s.actionRoute != null
                      ? () => widget.onNavigate?.call(s.actionRoute!)
                      : s.actionId != null
                          ? () => widget.onAction?.call(s.actionId!)
                          : null,
                  onDismiss: () => AIPersonalizationService.instance
                      .dismissSuggestion(s.id, widget.page),
                ))
            .toList(),
      ),
    );
  }
}

/// Clean suggestion tile - subtle colors, bigger and cleaner
class _SuggestionTile extends StatelessWidget {
  final AISuggestion suggestion;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;

  const _SuggestionTile(
      {required this.suggestion, this.onTap, this.onDismiss});

  IconData get _icon {
    switch (suggestion.type) {
      case AISuggestionType.achievement:
        return Icons.emoji_events_rounded;
      case AISuggestionType.struggleHelp:
        return Icons.help_outline_rounded;
      case AISuggestionType.exerciseHint:
        return Icons.lightbulb_outline_rounded;
      case AISuggestionType.learningProgress:
        return Icons.trending_up_rounded;
      case AISuggestionType.sensorFeedback:
        return Icons.sensors_rounded;
      case AISuggestionType.difficultyAdjustment:
        return Icons.tune_rounded;
      case AISuggestionType.recommendation:
        return Icons.recommend_rounded;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onDismiss,
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha:0.06),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _icon,
                color: Colors.white.withValues(alpha:0.7),
                size: 20,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: buildFormattedAIText(
                suggestion.message,
                baseStyle: TextStyle(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha:0.85),
                  height: 1.4,
                ),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white.withValues(alpha:0.4), 
                  size: 20,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact floating exercise hint - appears when user is struggling
class ExerciseHintBubble extends StatefulWidget {
  final String exerciseId;
  final VoidCallback? onDismiss;
  final VoidCallback? onOpenChat;

  const ExerciseHintBubble({
    super.key,
    required this.exerciseId,
    this.onDismiss,
    this.onOpenChat,
  });

  @override
  State<ExerciseHintBubble> createState() => _ExerciseHintBubbleState();
}

class _ExerciseHintBubbleState extends State<ExerciseHintBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _scaleAnimation =
        CurvedAnimation(parent: _controller, curve: Curves.elasticOut);
    _controller.forward();
    AIPersonalizationService.instance.addListener(_onHintUpdate);
  }

  @override
  void dispose() {
    AIPersonalizationService.instance.removeListener(_onHintUpdate);
    _controller.dispose();
    super.dispose();
  }

  void _onHintUpdate() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hint = AIPersonalizationService.instance.currentExerciseHint;
    if (hint == null) return const SizedBox.shrink();

    return ScaleTransition(
      scale: _scaleAnimation,
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF4ECDC4).withValues(alpha:0.95),
              const Color(0xFF44A08D).withValues(alpha:0.95),
            ],
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF4ECDC4).withValues(alpha:0.2),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.lightbulb_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    hint.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 2),
                  buildFormattedAIText(
                    hint.message,
                    baseStyle: TextStyle(
                      color: Colors.white.withValues(alpha:0.9),
                      fontSize: 10,
                    ),
                    boldStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white70, size: 16),
              onPressed: () {
                AppHaptics.light();
                AIPersonalizationService.instance.clearExerciseState();
                widget.onDismiss?.call();
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

/// Real-time exercise observer widget - watches user actions and provides contextual help
class ExerciseAIObserver extends StatefulWidget {
  final String exerciseId;
  final String exerciseType;
  final Widget child;

  const ExerciseAIObserver({
    super.key,
    required this.exerciseId,
    required this.exerciseType,
    required this.child,
  });

  @override
  State<ExerciseAIObserver> createState() => _ExerciseAIObserverState();
}

class _ExerciseAIObserverState extends State<ExerciseAIObserver> {
  @override
  void initState() {
    super.initState();
    AIPersonalizationService.instance.startExerciseObservation(
      exerciseId: widget.exerciseId,
      exerciseType: widget.exerciseType,
    );
  }

  @override
  void dispose() {
    AIPersonalizationService.instance.stopExerciseObservation();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        // Floating hint at bottom
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: ExerciseHintBubble(exerciseId: widget.exerciseId),
        ),
      ],
    );
  }
}

/// Sensor feedback widget - compact
class SensorFeedbackWidget extends StatelessWidget {
  final int? leftReading;
  final int? rightReading;
  final bool isConnected;

  const SensorFeedbackWidget({
    super.key,
    this.leftReading,
    this.rightReading,
    this.isConnected = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!isConnected) return const SizedBox.shrink();

    String? message;
    Color? color;
    IconData? icon;

    // Check sensor quality
    if ((leftReading != null && leftReading! < 20) ||
        (rightReading != null && rightReading! < 20)) {
      message = LocalizationService.instance.tr('sensor_too_close');
      color = Colors.orange;
      icon = Icons.warning_amber_rounded;
    } else if ((leftReading != null && leftReading! > 800) ||
        (rightReading != null && rightReading! > 800)) {
      message = LocalizationService.instance.tr('sensor_out_of_range');
      color = Colors.red;
      icon = Icons.error_outline;
    }

    if (message == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color!.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha:0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 6),
          Text(message, style: TextStyle(color: color, fontSize: 11)),
        ],
      ),
    );
  }
}

/// Inline AI tip - very minimal
class InlineAITip extends StatelessWidget {
  final String message;
  final VoidCallback? onDismiss;
  final VoidCallback? onTap;

  const InlineAITip({
    super.key,
    required this.message,
    this.onDismiss,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.primaryColor.withValues(alpha:0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.primaryColor.withValues(alpha:0.15)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, color: AppTheme.primaryColor, size: 12),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                message,
                style: const TextStyle(fontSize: 11, color: Colors.white70),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (onDismiss != null) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onDismiss,
                child: const Icon(Icons.close, size: 12, color: Colors.white38),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Dori AI Suggestions Box - Suggestions appear as speech bubbles from Dori avatar
class DoriAISuggestionsBox extends StatefulWidget {
  final String page;
  final void Function(String route)? onNavigate;
  final void Function(String actionId)? onAction;
  final bool showToggle;
  final bool autoRefresh;

  const DoriAISuggestionsBox({
    super.key,
    required this.page,
    this.onNavigate,
    this.onAction,
    this.showToggle = true,
    this.autoRefresh = true,
  });

  @override
  State<DoriAISuggestionsBox> createState() => _DoriAISuggestionsBoxState();
}

class _DoriAISuggestionsBoxState extends State<DoriAISuggestionsBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _bubbleAnimation;
  int _currentSuggestionIndex = 0;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _bubbleAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.elasticOut,
    );
    _animationController.forward();

    if (AIPersonalizationService.instance.isAIEnabled(widget.page)) {
      if (widget.autoRefresh) _refreshSuggestions();
    }

    AIPersonalizationService.instance.addListener(_onServiceUpdate);
  }

  @override
  void dispose() {
    AIPersonalizationService.instance.removeListener(_onServiceUpdate);
    _animationController.dispose();
    super.dispose();
  }

  void _onServiceUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshSuggestions() async {
    switch (widget.page) {
      case 'home':
        await AIPersonalizationService.instance.generateHomeSuggestions();
        break;
      case 'learn':
        await AIPersonalizationService.instance.generateLearnSuggestions();
        break;
      case 'control':
        await AIPersonalizationService.instance.generateControlSuggestions();
        break;
    }
  }

  void _cycleSuggestion(List<AISuggestion> suggestions) {
    if (suggestions.isEmpty) return;
    AppHaptics.light();
    _animationController.reset();
    setState(() {
      _currentSuggestionIndex = (_currentSuggestionIndex + 1) % suggestions.length;
    });
    _animationController.forward();
  }

  @override
  Widget build(BuildContext context) {
    final service = AIPersonalizationService.instance;
    final isEnabled = service.isAIEnabled(widget.page);
    final isLoading = service.isGenerating;
    final suggestions = service.getSuggestionsForPage(widget.page);

    if (!isEnabled || suggestions.isEmpty) {
      return const SizedBox.shrink();
    }

    // Get current suggestion
    final currentSuggestion = suggestions[_currentSuggestionIndex % suggestions.length];

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.accentPurple.withValues(alpha:0.06),
            AppTheme.primaryColor.withValues(alpha:0.03),
          ],
        ),
        border: Border.all(
          color: AppTheme.accentPurple.withValues(alpha:0.15),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Mini Dori Avatar
            _MiniDoriAvatar(isLoading: isLoading),
            
            const SizedBox(width: 12),
            
            // Speech bubble with suggestion
            Expanded(
              child: ScaleTransition(
                scale: _bubbleAnimation,
                alignment: Alignment.centerLeft,
                child: _DoriSpeechBubble(
                  suggestion: currentSuggestion,
                  onTap: currentSuggestion.actionRoute != null
                      ? () => widget.onNavigate?.call(currentSuggestion.actionRoute!)
                      : currentSuggestion.actionId != null
                          ? () => widget.onAction?.call(currentSuggestion.actionId!)
                          : null,
                  onDismiss: () {
                    AIPersonalizationService.instance
                        .dismissSuggestion(currentSuggestion.id, widget.page);
                    // Move to next suggestion
                    if (suggestions.length > 1) {
                      _cycleSuggestion(suggestions);
                    }
                  },
                ),
              ),
            ),
            
            // Navigation arrows for multiple suggestions
            if (suggestions.length > 1)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () => _cycleSuggestion(suggestions),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha:0.06),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white.withValues(alpha:0.5),
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_currentSuggestionIndex + 1}/${suggestions.length}',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha:0.4),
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

/// Mini Dori Avatar for suggestions
class _MiniDoriAvatar extends StatelessWidget {
  final bool isLoading;

  const _MiniDoriAvatar({this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.accentPurple.withValues(alpha:0.3),
            AppTheme.primaryColor.withValues(alpha:0.2),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.accentPurple.withValues(alpha:0.3),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.accentPurple.withValues(alpha:0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: isLoading
          ? Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(AppTheme.accentPurple.withValues(alpha:0.7)),
                ),
              ),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CustomPaint(
                size: const Size(48, 48),
                painter: _MiniDoriFacePainter(),
              ),
            ),
    );
  }
}

/// Simple Dori face painter
class _MiniDoriFacePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    
    // Eyes
    final eyePaint = Paint()..color = Colors.white;
    final pupilPaint = Paint()..color = const Color(0xFF2D1B69);
    
    // Left eye
    canvas.drawOval(
      Rect.fromCenter(center: Offset(center.dx - 8, center.dy - 4), width: 10, height: 12),
      eyePaint,
    );
    canvas.drawCircle(
      Offset(center.dx - 7, center.dy - 3),
      3,
      pupilPaint,
    );
    
    // Right eye
    canvas.drawOval(
      Rect.fromCenter(center: Offset(center.dx + 8, center.dy - 4), width: 10, height: 12),
      eyePaint,
    );
    canvas.drawCircle(
      Offset(center.dx + 9, center.dy - 3),
      3,
      pupilPaint,
    );
    
    // Smile
    final smilePath = Path();
    smilePath.moveTo(center.dx - 8, center.dy + 8);
    smilePath.quadraticBezierTo(center.dx, center.dy + 16, center.dx + 8, center.dy + 8);
    canvas.drawPath(
      smilePath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Speech bubble coming from Dori
class _DoriSpeechBubble extends StatelessWidget {
  final AISuggestion suggestion;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;

  const _DoriSpeechBubble({
    required this.suggestion,
    this.onTap,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Speech bubble pointer
          Positioned(
            left: -8,
            top: 14,
            child: CustomPaint(
              size: const Size(12, 12),
              painter: _BubblePointerPainter(),
            ),
          ),
          // Main bubble
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: Colors.white.withValues(alpha:0.1),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: AppTheme.accentPurple.withValues(alpha:0.8),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Dóri',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accentPurple,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      buildFormattedAIText(
                        suggestion.message,
                        baseStyle: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withValues(alpha:0.9),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: AppTheme.accentPurple.withValues(alpha:0.7),
                  ),
                ],
              ],
            ),
          ),
          // Dismiss button
          if (onDismiss != null)
            Positioned(
              top: -4,
              right: -4,
              child: GestureDetector(
                onTap: onDismiss,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha:0.5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 12,
                    color: Colors.white.withValues(alpha:0.7),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bubble pointer painter
class _BubblePointerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    path.moveTo(size.width, 0);
    path.lineTo(0, size.height / 2);
    path.lineTo(size.width, size.height);
    path.close();
    
    canvas.drawPath(
      path,
      Paint()..color = Colors.white.withValues(alpha:0.08),
    );
    
    // Border
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha:0.1)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
