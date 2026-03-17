// lib/widgets/ai_chat_widget.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:math' as math;
import '../services/ai_assistant_service.dart';
import '../services/localization_service.dart';
import '../services/user_data_service.dart';
import '../services/auth_service.dart';
import '../ble/ble_controller.dart';
import '../theme/app_theme.dart';
import 'app_avatar.dart';
import 'settings_dialogs.dart';

/// Shows the AI chat modal as a full-screen overlay above everything
/// Call this from anywhere Dóri avatar is tapped
/// Returns false if user is not logged in (and shows login prompt)
bool showAIChatModal(BuildContext context,
    {String? currentPage,
    String? currentExercise,
    Map<String, dynamic>? screenContext}) {
  // Check if user is logged in
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    // Show login required dialog
    _showLoginRequiredDialog(context);
    return false;
  }

  // Get device connection status and sensor readings
  final ble = BleController.I;
  final isConnected = ble.status == AppBleStatus.connected;
  int? leftSensor;
  int? rightSensor;

  // Get the latest sensor readings if connected
  if (isConnected) {
    final lastReading = ble.lastReading;
    if (lastReading != null) {
      leftSensor = lastReading.d1;
      rightSensor = lastReading.d2;
    }
  }

  // Build comprehensive context
  final fullContext = <String, dynamic>{
    if (screenContext != null) ...screenContext,
    'isDeviceConnected': isConnected,
    if (leftSensor != null) 'leftSensorReading': leftSensor,
    if (rightSensor != null) 'rightSensorReading': rightSensor,
  };

  // Update context before showing
  AIAssistantService().updateContext(
    page: currentPage,
    exercise: currentExercise,
    screenContext: fullContext,
    isDeviceConnected: isConnected,
    leftSensorReading: leftSensor,
    rightSensorReading: rightSensor,
  );

  // Register a live context provider that gets called before each message
  AIAssistantService().registerLiveContextProvider(() {
    final currentBle = BleController.I;
    final connected = currentBle.status == AppBleStatus.connected;
    final reading = currentBle.lastReading;

    return {
      'isDeviceConnected': connected,
      if (reading != null) 'leftSensorReading': reading.d1,
      if (reading != null) 'rightSensorReading': reading.d2,
      'currentTime': DateTime.now().toIso8601String(),
    };
  });

  // Use showGeneralDialog to ensure it appears above EVERYTHING including navbar
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withValues(alpha:0.6),
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (context, animation, secondaryAnimation) {
      return AIChatModal(
        currentPage: currentPage,
        currentExercise: currentExercise,
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curvedAnimation = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 1),
          end: Offset.zero,
        ).animate(curvedAnimation),
        child: child,
      );
    },
  );
  return true;
}

/// Shows a dialog prompting the user to log in to use Dóri AI
void _showLoginRequiredDialog(BuildContext context) {
  final l10n = LocalizationService.instance;

  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF2A2A2A),
            ),
            clipBehavior: Clip.antiAlias,
            child: ClipOval(
              child: SizedBox(
                width: 40,
                height: 40,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: AppAvatar(
                    size: 40,
                    mood: AvatarMood.happy,
                    enableAIChat: false,
                    enableEyeTracking: false,
                    enableInteractions: false,
                    showSpeechBubble: false,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.tr('login_required'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        l10n.tr('login_required_for_ai'),
        style: TextStyle(
          color: Colors.white.withValues(alpha:0.8),
          fontSize: 14,
          height: 1.5,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(
              color: Colors.white.withValues(alpha:0.6),
            ),
          ),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(context);
            // Navigate to settings page where login is available
            context.go('/settings');
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(l10n.tr('go_to_login')),
        ),
      ],
    ),
  );
}

/// The main chat modal widget
class AIChatModal extends StatefulWidget {
  final String? currentPage;
  final String? currentExercise;

  const AIChatModal({
    super.key,
    this.currentPage,
    this.currentExercise,
  });

  @override
  State<AIChatModal> createState() => _AIChatModalState();
}

class _AIChatModalState extends State<AIChatModal> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final AIAssistantService _aiService = AIAssistantService();

  bool _isLoading = false;
  bool _showGreeting = true;
  StreamSubscription<BleReading>? _bleSubscription;

  @override
  void initState() {
    super.initState();
    // Show greeting if no history
    _showGreeting = _aiService.chatHistory.isEmpty;

    // Subscribe to BLE readings to keep context updated
    _bleSubscription = BleController.I.readingStream.listen((reading) {
      // Update AI context with latest sensor readings
      _aiService.updateContext(
        leftSensorReading: reading.d1,
        rightSensorReading: reading.d2,
        isDeviceConnected: BleController.I.status == AppBleStatus.connected,
      );
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _bleSubscription?.cancel();
    // Clean up the live context provider when modal closes
    _aiService.registerLiveContextProvider(null);
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isLoading) return;

    _textController.clear();
    _showGreeting = false;

    setState(() => _isLoading = true);
    _scrollToBottom();

    await _aiService.sendMessage(text);

    setState(() => _isLoading = false);
    _scrollToBottom();
  }

  void _clearChat() {
    _aiService.clearHistory();
    setState(() => _showGreeting = true);
  }

  /// Handle action button taps (language change, etc.)
  void _handleAction(String actionId) {
    switch (actionId) {
      case 'change_language':
        _showLanguageDialog();
        break;
      case 'change_username':
        _showUsernameDialog();
        break;
      case 'configure_tones':
        Navigator.pop(context);
        context.go('/instruments');
        break;
      case 'connect_device':
        Navigator.pop(context);
        context.go('/connection');
        break;
      case 'disconnect_device':
        _disconnectDevice();
        break;
      case 'toggle_sound':
        _toggleSound();
        break;
      case 'login':
        Navigator.pop(context);
        context.go('/settings');
        break;
      case 'logout':
        _handleLogout();
        break;
    }
  }

  void _showLanguageDialog() async {
    // Use the same dialog as settings page
    await showLanguageSelectionDialog(context);
  }

  void _showUsernameDialog() async {
    final userDataService = UserDataService.instance;
    final currentUsername = userDataService.getDisplayName();

    // Use the same dialog as settings page
    final newUsername = await showUsernameChangeDialog(
      context,
      currentUsername: currentUsername,
    );

    // If user entered a new username, update it
    if (newUsername != null && newUsername.isNotEmpty) {
      final success = await updateUsername(newUsername);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(LocalizationService.instance.tr('username_updated')),
            backgroundColor: AppTheme.cardColor,
          ),
        );
      }
    }
  }

  void _disconnectDevice() {
    // Disconnect the BLE device
    BleController.I.disconnect();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(LocalizationService.instance.tr('device_disconnected')),
        backgroundColor: AppTheme.cardColor,
      ),
    );
  }

  void _toggleSound() {
    // TODO: Implement sound toggle
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(LocalizationService.instance.tr('sound_toggled')),
        backgroundColor: AppTheme.cardColor,
      ),
    );
  }

  void _handleLogout() async {
    // Use the same dialog as settings page
    final shouldSignOut = await showSignOutDialog(context);
    if (shouldSignOut && mounted) {
      await AuthService().signOut();
      if (mounted) {
        Navigator.pop(context); // Close chat
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    final topPadding = MediaQuery.of(context).padding.top;
    final l10n = LocalizationService.instance;

    // Max width for consistent look on larger screens
    const maxWidth = 720.0;

    return GestureDetector(
      // Tapping outside the modal (on the barrier area) closes it
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            // Prevent taps inside the modal from closing it
            onTap: () {},
            child: Container(
              height: screenHeight - topPadding - 20,
              width: screenWidth > maxWidth ? maxWidth : null,
              margin: const EdgeInsets.only(top: 20),
              decoration: BoxDecoration(
                color: const Color(0xFF121212),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: screenWidth > maxWidth
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha:0.3),
                          blurRadius: 20,
                          spreadRadius: 5,
                        ),
                      ]
                    : null,
              ),
              child: Column(
                children: [
                  // Handle bar
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha:0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Header
                  _buildHeader(l10n),

                  // Divider
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha:0.08),
                  ),

                  // Chat messages
                  Expanded(
                    child: _buildChatArea(),
                  ),

                  // Input area
                  _buildInputArea(l10n, bottomPadding),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      child: Row(
        children: [
          // Real Dóri avatar - same as in the app, properly contained
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1E1E1E),
            ),
            clipBehavior: Clip.antiAlias,
            child: ClipOval(
              child: SizedBox(
                width: 50,
                height: 50,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: AppAvatar(
                    size: 50,
                    mood: AvatarMood.happy,
                    enableAIChat: false, // Don't open chat from within chat
                    enableEyeTracking: false,
                    enableInteractions: false,
                    showSpeechBubble: false,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Title
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dóri',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.3,
                  ),
                ),
                Text(
                  l10n.tr('ai_assistant_subtitle'),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha:0.5),
                  ),
                ),
              ],
            ),
          ),

          // Clear chat button
          if (_aiService.chatHistory.isNotEmpty)
            IconButton(
              onPressed: _clearChat,
              icon: Icon(
                Icons.refresh_rounded,
                color: Colors.white.withValues(alpha:0.5),
              ),
              tooltip: l10n.tr('clear_chat'),
            ),

          // Close button
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(
              Icons.close_rounded,
              color: Colors.white.withValues(alpha:0.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatArea() {
    final messages = _aiService.chatHistory;

    if (messages.isEmpty && _showGreeting) {
      return _buildWelcomeScreen();
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      itemCount: messages.length + (_isLoading ? 1 : 0),
      itemBuilder: (context, index) {
        if (_isLoading && index == messages.length) {
          return _buildTypingIndicator();
        }

        final message = messages[index];
        final isUser = message.role == 'user';

        return _ChatBubble(
          message: message.content,
          isUser: isUser,
          index: index,
          onAction: _handleAction,
        );
      },
    );
  }

  Widget _buildWelcomeScreen() {
    final l10n = LocalizationService.instance;
    final greeting = _aiService.getGreeting();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 20),

          // Real animated Dóri avatar - properly contained
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutBack,
            builder: (context, value, child) => Transform.scale(
              scale: value,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1E1E1E),
                  border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha:0.3),
                    width: 2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ClipOval(
                  child: SizedBox(
                    width: 116,
                    height: 116,
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: AppAvatar(
                        size: 116,
                        mood: AvatarMood.happy,
                        enableAIChat: false,
                        enableEyeTracking: false,
                        enableInteractions: false,
                        showSpeechBubble: false,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Greeting message
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.cardColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppTheme.primaryColor.withValues(alpha:0.2),
              ),
            ),
            child: Text(
              greeting,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.white.withValues(alpha:0.9),
                height: 1.5,
              ),
            ),
          ),

          const SizedBox(height: 32),

          // Quick question suggestions
          Text(
            l10n.tr('try_asking'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha:0.4),
              letterSpacing: 0.5,
            ),
          ),

          const SizedBox(height: 16),

          // Suggestion chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _SuggestionChip(
                text: l10n.tr('suggestion_what_is_steamflow'),
                onTap: () =>
                    _submitSuggestion(l10n.tr('suggestion_what_is_steamflow')),
              ),
              _SuggestionChip(
                text: l10n.tr('suggestion_how_sensors_work'),
                onTap: () =>
                    _submitSuggestion(l10n.tr('suggestion_how_sensors_work')),
              ),
              _SuggestionChip(
                text: l10n.tr('suggestion_high_low_tones'),
                onTap: () =>
                    _submitSuggestion(l10n.tr('suggestion_high_low_tones')),
              ),
              _SuggestionChip(
                text: l10n.tr('suggestion_connect_device'),
                onTap: () =>
                    _submitSuggestion(l10n.tr('suggestion_connect_device')),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // AI disclaimer
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.05),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: Colors.white.withValues(alpha:0.4),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n.tr('ai_disclaimer'),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha:0.4),
                      height: 1.3,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _submitSuggestion(String text) {
    _textController.text = text;
    _sendMessage();
  }

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Real Dóri avatar - properly contained
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1E1E1E),
            ),
            clipBehavior: Clip.antiAlias,
            child: ClipOval(
              child: SizedBox(
                width: 32,
                height: 32,
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: AppAvatar(
                    size: 32,
                    mood: AvatarMood.happy,
                    enableAIChat: false,
                    enableEyeTracking: false,
                    enableInteractions: false,
                    showSpeechBubble: false,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Typing dots
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.cardColor,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: const _TypingDots(),
          ),
        ],
      ),
    );
  }

  Widget _buildInputArea(LocalizationService l10n, double bottomPadding) {
    // Ensure minimum bottom padding for navbar visibility
    final effectiveBottomPadding = bottomPadding > 0 ? bottomPadding : 16.0;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + effectiveBottomPadding),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha:0.08),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            // Text field
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF242424),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: _focusNode.hasFocus
                        ? AppTheme.primaryColor.withValues(alpha:0.5)
                        : Colors.white.withValues(alpha:0.1),
                  ),
                ),
                child: TextField(
                  controller: _textController,
                  focusNode: _focusNode,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    hintText: l10n.tr('ask_dori'),
                    hintStyle: TextStyle(
                      color: Colors.white.withValues(alpha:0.3),
                      fontSize: 15,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                  ),
                  maxLines: 4,
                  minLines: 1,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendMessage(),
                  onTap: () => setState(() {}),
                ),
              ),
            ),

            const SizedBox(width: 12),

            // Send button
            GestureDetector(
              onTap: _sendMessage,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: _isLoading
                        ? [Colors.grey, Colors.grey.shade700]
                        : [AppTheme.primaryColor, AppTheme.accentPurple],
                  ),
                  boxShadow: _isLoading
                      ? []
                      : [
                          BoxShadow(
                            color: AppTheme.primaryColor.withValues(alpha:0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                ),
                child: Icon(
                  _isLoading ? Icons.hourglass_empty : Icons.send_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Individual chat bubble with navigation and action button support
class _ChatBubble extends StatelessWidget {
  final String message;
  final bool isUser;
  final int index;
  final Function(String actionId)? onAction;

  const _ChatBubble({
    required this.message,
    required this.isUser,
    required this.index,
    this.onAction,
  });

  /// Parse message and extract navigation and action commands
  /// Now supports extracting translated button labels from the AI response
  List<_MessagePart> _parseMessage(String text) {
    final parts = <_MessagePart>[];
    final l10n = LocalizationService.instance;

    // Combined regex for both NAVIGATE and ACTION
    final regex = RegExp(r'\[(NAVIGATE|ACTION):([^\]]+)\]');

    int lastEnd = 0;
    for (final match in regex.allMatches(text)) {
      // Add text before the match
      if (match.start > lastEnd) {
        final textBefore = text.substring(lastEnd, match.start).trim();
        if (textBefore.isNotEmpty) {
          parts.add(_MessagePart(text: textBefore));
        }
      }

      final type = match.group(1)!;
      final value = match.group(2)!;

      if (type == 'NAVIGATE') {
        // Try to extract a translated button label from the text before the marker
        // Look for patterns like "Ugrás a Hang felismerés-hez" or "Go to Tone Recognition"
        String buttonLabel =
            _extractButtonLabel(text, match.start, value, l10n);

        parts.add(_MessagePart(
          text: buttonLabel,
          navigationRoute: value,
        ));
      } else if (type == 'ACTION') {
        final quickAction = AppQuickActions.findById(value);
        // Get translated action label
        String actionLabel = quickAction?.labelKey ?? value;
        // Try to get localized version
        final translated = l10n.tr(actionLabel);
        if (translated != actionLabel) {
          actionLabel = translated;
        }
        parts.add(_MessagePart(
          text: actionLabel,
          actionId: value,
        ));
      }

      lastEnd = match.end;
    }

    // Add remaining text
    if (lastEnd < text.length) {
      final textAfter = text.substring(lastEnd).trim();
      if (textAfter.isNotEmpty) {
        parts.add(_MessagePart(text: textAfter));
      }
    }

    return parts.isEmpty ? [_MessagePart(text: text)] : parts;
  }

  /// Extract a translated button label from context around the navigation marker
  String _extractButtonLabel(String fullText, int markerStart, String route,
      LocalizationService l10n) {
    // Route to translated name mapping
    final Map<String, Map<String, String>> routeLabels = {
      '/': {'en': 'Home', 'hu': 'Főoldal', 'de': 'Startseite'},
      '/control': {'en': 'Control', 'hu': 'Vezérlés', 'de': 'Steuerung'},
      '/learn': {'en': 'Learn', 'hu': 'Tanulás', 'de': 'Lernen'},
      '/settings': {
        'en': 'Settings',
        'hu': 'Beállítások',
        'de': 'Einstellungen'
      },
      '/learn/elementary': {
        'en': 'Elementary',
        'hu': 'Általános iskola',
        'de': 'Grundschule'
      },
      '/learn/intermediate': {
        'en': 'Middle School',
        'hu': 'Középiskola',
        'de': 'Mittelschule'
      },
      '/learn/elementary/tone_recognition': {
        'en': 'Tone Recognition',
        'hu': 'Hang felismerés',
        'de': 'Tonerkennung'
      },
      '/learn/elementary/high_low_tones': {
        'en': 'High & Low Tones',
        'hu': 'Magas és mély hangok',
        'de': 'Hohe und tiefe Töne'
      },
      '/learn/intermediate/sound-propagation': {
        'en': 'How Does Sound Travel?',
        'hu': 'Hogyan terjed a hang?',
        'de': 'Wie verbreitet sich Ton in der Luft?'
      },
      '/learn/intermediate/build_steamflow': {
        'en': 'Build STEAMflow',
        'hu': 'STEAMflow építése',
        'de': 'STEAMflow bauen'
      },
      '/learn/intermediate/harmonics': {
        'en': 'Harmonics',
        'hu': 'Felharmonikusok',
        'de': 'Obertöne'
      },
      '/learn/intermediate/sound-speed': {
        'en': 'Speed of Sound',
        'hu': 'Hangsebesség',
        'de': 'Schallgeschwindigkeit'
      },
      '/learn/games': {'en': 'Games', 'hu': 'Játékok', 'de': 'Spiele'},
      '/learn/games/follow-pattern': {
        'en': 'Follow Pattern',
        'hu': 'Mintakövetés',
        'de': 'Muster folgen'
      },
      '/learn/games/distance-challenge': {
        'en': 'Distance Challenge',
        'hu': 'Távolság kihívás',
        'de': 'Entfernungs-Herausforderung'
      },
      '/learn/games/speed-test': {
        'en': 'Speed Test',
        'hu': 'Sebesség teszt',
        'de': 'Geschwindigkeitstest'
      },
      '/learn/songs': {'en': 'Songs', 'hu': 'Dalok', 'de': 'Lieder'},
      '/tone-configuration': {
        'en': 'Tone Settings',
        'hu': 'Hang beállítások',
        'de': 'Ton-Einstellungen'
      },
      '/recordings': {
        'en': 'Recordings',
        'hu': 'Felvételek',
        'de': 'Aufnahmen'
      },
    };

    final lang = l10n.languageCode;
    final langKey = lang == 'hu' ? 'hu' : (lang == 'de' ? 'de' : 'en');

    // Return the translated label for this route
    if (routeLabels.containsKey(route)) {
      return routeLabels[route]![langKey] ?? routeLabels[route]!['en']!;
    }

    // Fallback labels based on language
    switch (lang) {
      case 'hu':
        return 'Ugrás oda';
      case 'de':
        return 'Los geht\'s';
      default:
        return 'Go there';
    }
  }

  /// Build formatted text with support for **bold** markdown and better structure
  Widget _buildFormattedText(String text, {required bool isUser}) {
    final baseStyle = TextStyle(
      color: Colors.white.withValues(alpha:isUser ? 1.0 : 0.95),
      fontSize: 15,
      height: 1.6,
    );

    final boldStyle = baseStyle.copyWith(
      fontWeight: FontWeight.w700,
      color: isUser
          ? Colors.white
          : const Color(0xFF64B5F6), // Light blue for highlights
    );

    // Parse **bold** text
    final boldRegex = RegExp(r'\*\*([^*]+)\*\*');
    final matches = boldRegex.allMatches(text);

    if (matches.isEmpty) {
      return Text(text, style: baseStyle);
    }

    final spans = <TextSpan>[];
    int lastEnd = 0;

    for (final match in matches) {
      // Add text before the match
      if (match.start > lastEnd) {
        spans.add(TextSpan(
          text: text.substring(lastEnd, match.start),
          style: baseStyle,
        ));
      }

      // Add the bold text (without the ** markers)
      spans.add(TextSpan(
        text: match.group(1),
        style: boldStyle,
      ));

      lastEnd = match.end;
    }

    // Add remaining text after last match
    if (lastEnd < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastEnd),
        style: baseStyle,
      ));
    }

    return RichText(
      text: TextSpan(children: spans),
    );
  }

  /// Build a structured widget layout for AI responses
  /// Separates text content from action buttons for better readability
  Widget _buildStructuredContent(List<_MessagePart> parts) {
    // Separate text parts from buttons
    final textParts = <_MessagePart>[];
    final buttonParts = <_MessagePart>[];

    for (final part in parts) {
      if (part.navigationRoute != null || part.actionId != null) {
        buttonParts.add(part);
      } else {
        textParts.add(part);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Render all text content together with proper formatting
        if (textParts.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: textParts.map((part) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _buildFormattedText(part.text, isUser: false),
              );
            }).toList(),
          ),

        // Add some spacing before buttons if we have both text and buttons
        if (textParts.isNotEmpty && buttonParts.isNotEmpty)
          const SizedBox(height: 12),

        // Render buttons in a clean wrap layout
        if (buttonParts.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: buttonParts.map((part) {
              if (part.navigationRoute != null) {
                return _NavigationButton(
                  label: part.text,
                  route: part.navigationRoute!,
                );
              } else {
                return _ActionButton(
                  label: part.text,
                  actionId: part.actionId!,
                  onAction: onAction,
                );
              }
            }).toList(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final parts =
        isUser ? [_MessagePart(text: message)] : _parseMessage(message);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 300 + (index * 50).clamp(0, 200)),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 20 * (1 - value)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          mainAxisAlignment:
              isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser) ...[
              // Real Dóri avatar - properly contained
              Container(
                width: 36,
                height: 36,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1E1E1E),
                  border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha:0.3),
                    width: 1.5,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ClipOval(
                  child: SizedBox(
                    width: 33,
                    height: 33,
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: AppAvatar(
                        size: 33,
                        mood: AvatarMood.happy,
                        enableAIChat: false,
                        enableEyeTracking: false,
                        enableInteractions: false,
                        showSpeechBubble: false,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],

            // Message bubble
            Flexible(
              child: Container(
                padding: EdgeInsets.all(isUser ? 14 : 16),
                decoration: BoxDecoration(
                  gradient: isUser
                      ? LinearGradient(
                          colors: [
                            AppTheme.primaryColor,
                            AppTheme.primaryColor.withValues(alpha:0.85),
                          ],
                        )
                      : null,
                  color: isUser ? null : const Color(0xFF1E2530),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(20),
                    topRight: const Radius.circular(20),
                    bottomLeft: Radius.circular(isUser ? 20 : 6),
                    bottomRight: Radius.circular(isUser ? 6 : 20),
                  ),
                  border: isUser
                      ? null
                      : Border.all(
                          color: Colors.white.withValues(alpha:0.08),
                          width: 1,
                        ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha:0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: isUser
                    ? _buildFormattedText(message, isUser: true)
                    : _buildStructuredContent(parts),
              ),
            ),

            if (isUser) const SizedBox(width: 46),
          ],
        ),
      ),
    );
  }
}

/// Part of a parsed message
class _MessagePart {
  final String text;
  final String? navigationRoute;
  final String? actionId;

  _MessagePart({required this.text, this.navigationRoute, this.actionId});
}

/// Navigation button widget - clean, compact design
class _NavigationButton extends StatelessWidget {
  final String label;
  final String route;

  const _NavigationButton({
    required this.label,
    required this.route,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // Close the chat modal first
        Navigator.of(context).pop();
        // Navigate to the route
        context.go(route);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.primaryColor.withValues(alpha:0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha:0.4),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.arrow_forward_rounded,
              color: AppTheme.primaryColor,
              size: 16,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: AppTheme.primaryColor,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Action button widget (for quick actions like language change, username change, etc.)
class _ActionButton extends StatelessWidget {
  final String label;
  final String actionId;
  final Function(String actionId)? onAction;

  const _ActionButton({
    required this.label,
    required this.actionId,
    this.onAction,
  });

  /// Get translated label for action
  String _getTranslatedLabel() {
    final l10n = LocalizationService.instance;
    final lang = l10n.languageCode;

    // Action ID to translated labels
    final Map<String, Map<String, String>> actionLabels = {
      'change_language': {
        'en': 'Change Language',
        'hu': 'Nyelv váltása',
        'de': 'Sprache ändern'
      },
      'change_username': {
        'en': 'Change Username',
        'hu': 'Felhasználónév módosítása',
        'de': 'Benutzername ändern'
      },
      'configure_tones': {
        'en': 'Tone Settings',
        'hu': 'Hang beállítások',
        'de': 'Ton-Einstellungen'
      },
      'connect_device': {
        'en': 'Connect Device',
        'hu': 'Eszköz csatlakoztatása',
        'de': 'Gerät verbinden'
      },
      'disconnect_device': {
        'en': 'Disconnect Device',
        'hu': 'Eszköz leválasztása',
        'de': 'Gerät trennen'
      },
      'toggle_sound': {
        'en': 'Toggle Sound',
        'hu': 'Hang ki/be',
        'de': 'Ton ein/aus'
      },
      'login': {'en': 'Login', 'hu': 'Bejelentkezés', 'de': 'Anmelden'},
      'logout': {'en': 'Logout', 'hu': 'Kijelentkezés', 'de': 'Abmelden'},
    };

    final langKey = lang == 'hu' ? 'hu' : (lang == 'de' ? 'de' : 'en');

    if (actionLabels.containsKey(actionId)) {
      return actionLabels[actionId]![langKey] ?? actionLabels[actionId]!['en']!;
    }

    return label; // Fallback to provided label
  }

  IconData _getIconForAction() {
    switch (actionId) {
      case 'change_language':
        return Icons.language_rounded;
      case 'change_username':
        return Icons.person_rounded;
      case 'configure_tones':
        return Icons.tune_rounded;
      case 'connect_device':
        return Icons.bluetooth_rounded;
      case 'disconnect_device':
        return Icons.bluetooth_disabled_rounded;
      case 'toggle_sound':
        return Icons.volume_up_rounded;
      case 'login':
        return Icons.login_rounded;
      case 'logout':
        return Icons.logout_rounded;
      default:
        return Icons.touch_app_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        if (onAction != null) {
          onAction!(actionId);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.accentPurple.withValues(alpha:0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppTheme.accentPurple.withValues(alpha:0.4),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _getIconForAction(),
              color: AppTheme.accentPurple,
              size: 16,
            ),
            const SizedBox(width: 8),
            Text(
              _getTranslatedLabel(),
              style: TextStyle(
                color: AppTheme.accentPurple,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Suggestion chip button
class _SuggestionChip extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _SuggestionChip({
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha:0.3),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.primaryColor,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// Animated typing indicator dots
class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final delay = index * 0.2;
            final value = math.sin((_controller.value - delay) * math.pi * 2);
            final offset = value.clamp(0.0, 1.0) * -4;

            return Container(
              margin: EdgeInsets.only(right: index < 2 ? 4 : 0),
              child: Transform.translate(
                offset: Offset(0, offset),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.primaryColor.withValues(alpha:0.7),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
