// lib/widgets/proactive_tip_bubble.dart
// Floating AI tip bubble that appears on pages with contextual help
import 'package:flutter/material.dart';
import '../services/proactive_tip_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';

/// A floating bubble that shows proactive AI tips
/// Displays Dóri's avatar with a speech bubble containing the tip
class ProactiveTipBubble extends StatefulWidget {
  /// Current page route for context
  final String currentPage;
  
  /// Optional exercise ID for exercise-specific tips
  final String? currentExercise;
  
  /// Whether device is connected
  final bool isDeviceConnected;
  
  /// Left sensor reading (for device tips)
  final int? leftSensorReading;
  
  /// Right sensor reading (for device tips)
  final int? rightSensorReading;
  
  /// Whether an exercise is currently active
  final bool isExerciseActive;
  
  /// Current score in exercise
  final int? currentScore;
  
  /// Number of wrong answers
  final int? wrongAnswers;
  
  /// Callback when bubble is tapped (opens full chat)
  final VoidCallback? onTapOpenChat;
  
  /// Callback when tip action is triggered
  final void Function(String actionId)? onAction;
  
  /// Callback when navigation is triggered
  final void Function(String route)? onNavigate;

  const ProactiveTipBubble({
    super.key,
    required this.currentPage,
    this.currentExercise,
    this.isDeviceConnected = false,
    this.leftSensorReading,
    this.rightSensorReading,
    this.isExerciseActive = false,
    this.currentScore,
    this.wrongAnswers,
    this.onTapOpenChat,
    this.onAction,
    this.onNavigate,
  });

  @override
  State<ProactiveTipBubble> createState() => _ProactiveTipBubbleState();
}

class _ProactiveTipBubbleState extends State<ProactiveTipBubble> 
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  
  bool _isVisible = false;
  bool _isExpanded = false;
  ProactiveTip? _currentTip;

  @override
  void initState() {
    super.initState();
    
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    
    _scaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.elasticOut,
      ),
    );
    
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeIn,
      ),
    );

    // Listen for tip updates
    ProactiveTipService.instance.addListener(_onTipUpdate);
    
    // Generate initial tip
    _checkForTips();
  }

  @override
  void didUpdateWidget(ProactiveTipBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    
    // Check for new tips when context changes
    if (oldWidget.currentPage != widget.currentPage ||
        oldWidget.isDeviceConnected != widget.isDeviceConnected ||
        oldWidget.wrongAnswers != widget.wrongAnswers) {
      _checkForTips();
    }
  }

  @override
  void dispose() {
    ProactiveTipService.instance.removeListener(_onTipUpdate);
    _animationController.dispose();
    super.dispose();
  }

  void _onTipUpdate() {
    final tip = ProactiveTipService.instance.currentTip;
    if (tip != _currentTip) {
      setState(() {
        _currentTip = tip;
        _isVisible = tip != null;
        _isExpanded = tip != null;
      });
      
      if (_isVisible) {
        _animationController.forward(from: 0);
        // Auto-collapse after 8 seconds
        Future.delayed(const Duration(seconds: 8), () {
          if (mounted && _isExpanded) {
            setState(() => _isExpanded = false);
          }
        });
      }
    }
  }

  Future<void> _checkForTips() async {
    final context = TipContext(
      currentPage: widget.currentPage,
      currentExercise: widget.currentExercise,
      isDeviceConnected: widget.isDeviceConnected,
      leftSensorReading: widget.leftSensorReading,
      rightSensorReading: widget.rightSensorReading,
      isExerciseActive: widget.isExerciseActive,
      currentScore: widget.currentScore,
      wrongAnswers: widget.wrongAnswers,
    );
    
    await ProactiveTipService.instance.generateTip(context);
  }

  void _toggleExpanded() {
    AppHaptics.light();
    setState(() {
      _isExpanded = !_isExpanded;
    });
  }

  void _dismissTip() {
    AppHaptics.light();
    ProactiveTipService.instance.dismissCurrentTip();
    setState(() {
      _isVisible = false;
      _isExpanded = false;
      _currentTip = null;
    });
  }

  void _openChat() {
    AppHaptics.medium();
    // Clear tip when opening chat
    ProactiveTipService.instance.clearTip();
    setState(() {
      _isVisible = false;
      _currentTip = null;
    });
    
    // Open the full chat widget
    widget.onTapOpenChat?.call();
  }

  void _handleTipAction() {
    if (_currentTip?.actionId != null) {
      widget.onAction?.call(_currentTip!.actionId!);
      _dismissTip();
    } else if (_currentTip?.navigateTo != null) {
      widget.onNavigate?.call(_currentTip!.navigateTo!);
      _dismissTip();
    } else {
      _openChat();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isVisible || _currentTip == null) {
      return const SizedBox.shrink();
    }

    return Positioned(
      bottom: 100,
      right: 16,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: ScaleTransition(
          scale: _scaleAnimation,
          alignment: Alignment.bottomRight,
          child: _buildBubble(),
        ),
      ),
    );
  }

  Widget _buildBubble() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Expanded message bubble
        if (_isExpanded) _buildMessageBubble(),
        
        const SizedBox(width: 8),
        
        // Avatar button
        _buildAvatarButton(),
      ],
    );
  }

  Widget _buildMessageBubble() {
    return Container(
      constraints: const BoxConstraints(maxWidth: 260),
      decoration: BoxDecoration(
        color: AppTheme.cardElevated,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Message content
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    _currentTip!.message,
                    style: AppTheme.bodyMedium.copyWith(
                      color: AppTheme.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
                // Close button
                GestureDetector(
                  onTap: _dismissTip,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(
                      Icons.close,
                      size: 18,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          // Action buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Primary action button
                if (_currentTip!.navigateTo != null || _currentTip!.actionId != null)
                  _buildActionButton(
                    label: LocalizationService.instance.tr('lets_go'),
                    onTap: _handleTipAction,
                    isPrimary: true,
                  ),
                
                const Spacer(),
                
                // Ask Dóri button
                _buildActionButton(
                  label: LocalizationService.instance.tr('ask_dori'),
                  onTap: _openChat,
                  isPrimary: _currentTip!.navigateTo == null && _currentTip!.actionId == null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required String label,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isPrimary 
              ? AppTheme.primaryColor.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: AppTheme.bodySmall.copyWith(
            color: isPrimary ? AppTheme.primaryColor : AppTheme.textSecondary,
            fontWeight: isPrimary ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarButton() {
    return GestureDetector(
      onTap: _toggleExpanded,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Avatar image
            ClipOval(
              child: Image.asset(
                'assets/images/dori_avatar.png',
                width: 56,
                height: 56,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  // Fallback avatar
                  return Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppTheme.primaryColor,
                          AppTheme.primaryColor.withValues(alpha: 0.7),
                        ],
                      ),
                    ),
                    child: const Icon(
                      Icons.assistant,
                      color: Colors.white,
                      size: 28,
                    ),
                  );
                },
              ),
            ),
            
            // Notification dot
            if (!_isExpanded)
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppTheme.surfaceColor,
                      width: 2,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A simpler inline tip widget that can be placed within page content
class InlineTipCard extends StatelessWidget {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;
  final IconData? icon;

  const InlineTipCard({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // Avatar
          ClipOval(
            child: Image.asset(
              'assets/images/dori_avatar.png',
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.primaryColor,
                  ),
                  child: Icon(
                    icon ?? Icons.lightbulb_outline,
                    color: Colors.white,
                    size: 20,
                  ),
                );
              },
            ),
          ),
          
          const SizedBox(width: 12),
          
          // Message
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  style: AppTheme.bodySmall.copyWith(
                    color: AppTheme.textPrimary,
                  ),
                ),
                if (actionLabel != null) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: onAction,
                    child: Text(
                      actionLabel!,
                      style: AppTheme.bodySmall.copyWith(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          
          // Dismiss button
          if (onDismiss != null)
            GestureDetector(
              onTap: onDismiss,
              child: Icon(
                Icons.close,
                size: 18,
                color: AppTheme.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}
