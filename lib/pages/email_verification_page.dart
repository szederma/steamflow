// lib/pages/email_verification_page.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';
import '../services/auth_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';
// Conditional import for web-specific lifecycle handling
import '../utils/web_lifecycle.dart'
    if (dart.library.html) '../utils/web_lifecycle_web.dart';

/// Page shown when a user is logged in but hasn't verified their email.
/// Blocks access to the app until email verification is complete.
/// Account will be deleted after 10 minutes if not verified.
class EmailVerificationPage extends StatefulWidget {
  final String? returnTo;

  const EmailVerificationPage({super.key, this.returnTo});

  @override
  State<EmailVerificationPage> createState() => _EmailVerificationPageState();
}

class _EmailVerificationPageState extends State<EmailVerificationPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final auth = AuthService();

  Timer? _verificationTimer;
  Timer? _countdownTimer;
  bool _isCheckingVerification = false;
  bool _canResendEmail = true;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  bool _isDeleting = false; // Prevent multiple deletion attempts

  // Use the same timeout as AuthService for consistency
  // 10 seconds for testing, 600 (10 minutes) for production
  int _remainingSeconds = AuthService.verificationTimeoutSeconds;
  DateTime? _accountCreatedAt;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();

    // Register for app lifecycle events
    WidgetsBinding.instance.addObserver(this);

    // Register web-specific beforeunload handler for browser close
    if (kIsWeb) {
      registerWebBeforeUnload(_deleteAccountOnExit);
    }

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Load account creation time and start timers
    _loadAccountCreationTime();
    _startVerificationCheck();
    _startCountdownTimer(); // Start countdown immediately

    // Also mark the account with expiration time for server-side reference
    _markAccountExpiration();
  }

  /// Mark account with expiration timestamp so other clients can clean it up
  Future<void> _markAccountExpiration() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({
        'verificationExpiresAt': Timestamp.fromDate(
          DateTime.now()
              .add(Duration(seconds: AuthService.verificationTimeoutSeconds)),
        ),
      });
    } catch (e) {
      debugPrint('Failed to mark account expiration: $e');
    }
  }

  Future<void> _loadAccountCreationTime() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data();
        
        // For upgraded accounts, use the upgrade timestamp
        // Otherwise use the original creation time
        final upgradedAt = data?['upgradedFromAnonymousAt'] as Timestamp?;
        final createdAt = data?['createdAt'] as Timestamp?;
        
        // Prefer upgrade time if this was an upgraded anonymous account
        final referenceTime = upgradedAt ?? createdAt;
        
        if (referenceTime != null) {
          _accountCreatedAt = referenceTime.toDate();
          _updateRemainingTime(); // Update with actual creation time
        }
      }
    } catch (e) {
      // If we can't load creation time, use current time as fallback
      debugPrint('Failed to load account creation time: $e');
      _accountCreatedAt = DateTime.now();
    }
  }

  void _updateRemainingTime() {
    if (_accountCreatedAt == null) {
      // If we don't have creation time yet, just decrement by 1 second
      setState(() {
        _remainingSeconds = _remainingSeconds > 0 ? _remainingSeconds - 1 : 0;
      });
      return;
    }

    final elapsed = DateTime.now().difference(_accountCreatedAt!).inSeconds;
    final remaining = AuthService.verificationTimeoutSeconds - elapsed;

    setState(() {
      _remainingSeconds = remaining > 0 ? remaining : 0;
    });
  }

  void _startCountdownTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;

      _updateRemainingTime();

      // If time expired, sign out and redirect to login
      if (_remainingSeconds <= 0) {
        _countdownTimer?.cancel();
        _handleTimeExpired();
      }
    });
  }

  Future<void> _handleTimeExpired() async {
    if (_isDeleting) return; // Prevent multiple attempts
    _isDeleting = true;
    
    final l10n = LocalizationService.instance;

    AppHaptics.error();

    // Show message
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.tr('verification_time_expired')),
          backgroundColor: AppTheme.errorColor,
          duration: const Duration(seconds: 4),
        ),
      );
    }

    // Try to delete the unverified account
    bool deleted = false;
    
    // Method 1: Client-side deletion
    try {
      debugPrint('EmailVerificationPage: Attempting client-side account deletion...');
      await auth.deleteUnverifiedAccount();
      deleted = true;
      debugPrint('EmailVerificationPage: Client-side deletion successful');
    } catch (e) {
      debugPrint('EmailVerificationPage: Client-side deletion failed: $e');
    }
    
    // Method 2: Cloud Function fallback
    if (!deleted) {
      try {
        debugPrint('EmailVerificationPage: Trying Cloud Function deletion...');
        final functions = FirebaseFunctions.instance;
        final callable = functions.httpsCallable('deleteExpiredAccount');
        await callable.call();
        deleted = true;
        debugPrint('EmailVerificationPage: Cloud Function deletion successful');
      } catch (e) {
        debugPrint('EmailVerificationPage: Cloud Function deletion failed: $e');
      }
    }
    
    // Method 3: Just sign out if deletion fails (server cleanup will happen)
    if (!deleted) {
      try {
        debugPrint('EmailVerificationPage: Falling back to sign out...');
        await auth.signOut();
        debugPrint('EmailVerificationPage: Sign out successful');
      } catch (e) {
        debugPrint('EmailVerificationPage: Sign out also failed: $e');
      }
    }

    if (mounted) {
      context.go('/login');
    }
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Unregister web listener
    if (kIsWeb) {
      unregisterWebBeforeUnload();
    }
    _verificationTimer?.cancel();
    _countdownTimer?.cancel();
    _cooldownTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  bool _isVerificationInProgress = false;
  
  void _startVerificationCheck() {
    _verificationTimer?.cancel();
    _verificationTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkVerification();
    });
  }
  
  Future<void> _checkVerification() async {
    // Prevent overlapping checks
    if (_isVerificationInProgress || !mounted) return;
    _isVerificationInProgress = true;

    setState(() => _isCheckingVerification = true);

    try {
      final isVerified = await auth.checkEmailVerified();

      if (!mounted) return;

      if (isVerified) {
        // Cancel timers first
        _verificationTimer?.cancel();
        _countdownTimer?.cancel();
        
        AppHaptics.success();
        
        // Small delay to ensure Firebase state is fully updated
        await Future.delayed(const Duration(milliseconds: 100));
        
        if (!mounted) return;

        // Navigate to the return destination or home
        String returnTo = widget.returnTo ?? '/home';
        if (!returnTo.startsWith('/')) {
          returnTo = '/$returnTo';
        }
        
        debugPrint('EmailVerificationPage: Email verified! Navigating to $returnTo');
        context.go(returnTo);
        return; // Exit early, don't reset checking state
      }
    } catch (e) {
      debugPrint('EmailVerificationPage: Error checking verification: $e');
    } finally {
      _isVerificationInProgress = false;
      if (mounted) {
        setState(() => _isCheckingVerification = false);
      }
    }
  }

  Future<void> _resendVerificationEmail() async {
    if (!_canResendEmail) return;

    final l10n = LocalizationService.instance;

    try {
      await auth.resendVerificationEmail();
      AppHaptics.light();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('verification_email_resent')),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }

      // Start cooldown
      setState(() {
        _canResendEmail = false;
        _resendCooldown = 60;
      });

      _cooldownTimer?.cancel();
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        setState(() {
          _resendCooldown--;
          if (_resendCooldown <= 0) {
            _canResendEmail = true;
            timer.cancel();
          }
        });
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('error_sending_email')),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    }
  }

  Future<void> _manualCheck() async {
    final l10n = LocalizationService.instance;

    // Prevent overlapping checks
    if (_isVerificationInProgress) return;
    _isVerificationInProgress = true;
    
    setState(() => _isCheckingVerification = true);
    
    try {
      final isVerified = await auth.checkEmailVerified();
      if (!mounted) return;

      if (isVerified) {
        _verificationTimer?.cancel();
        _countdownTimer?.cancel();
        AppHaptics.success();
        
        // Small delay to ensure Firebase state is fully updated
        await Future.delayed(const Duration(milliseconds: 100));
        
        if (!mounted) return;

        String returnTo = widget.returnTo ?? '/home';
        if (!returnTo.startsWith('/')) {
          returnTo = '/$returnTo';
        }
        
        debugPrint('EmailVerificationPage: Manual check - verified! Navigating to $returnTo');
        context.go(returnTo);
        return; // Don't reset state, we're navigating away
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('email_not_verified_yet')),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      debugPrint('EmailVerificationPage: Manual check error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tr('error_checking_verification')),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    } finally {
      _isVerificationInProgress = false;
      if (mounted) {
        setState(() => _isCheckingVerification = false);
      }
    }
  }

  Future<void> _signOut() async {
    // Delete the unverified account when logging out
    // This prevents email squatting
    if (!_isDeleting) {
      _isDeleting = true;
      bool deleted = false;
      
      // Method 1: Client-side deletion
      try {
        debugPrint('EmailVerificationPage: Attempting client-side deletion on logout...');
        await auth.deleteUnverifiedAccount();
        deleted = true;
        debugPrint('EmailVerificationPage: Client-side deletion successful');
      } catch (e) {
        debugPrint('EmailVerificationPage: Client-side deletion failed: $e');
      }
      
      // Method 2: Cloud Function fallback
      if (!deleted) {
        try {
          debugPrint('EmailVerificationPage: Trying Cloud Function deletion on logout...');
          final functions = FirebaseFunctions.instance;
          final callable = functions.httpsCallable('deleteExpiredAccount');
          await callable.call();
          deleted = true;
          debugPrint('EmailVerificationPage: Cloud Function deletion successful');
        } catch (e) {
          debugPrint('EmailVerificationPage: Cloud Function deletion failed: $e');
        }
      }
      
      // Method 3: Just sign out (server will clean up)
      if (!deleted) {
        try {
          await auth.signOut();
        } catch (e) {
          debugPrint('EmailVerificationPage: Sign out failed: $e');
        }
      }
    }
    if (mounted) {
      context.go('/login');
    }
  }

  /// Handle app lifecycle changes - delete account only if app is fully terminated
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    // Only delete on detached (app being terminated), NOT on paused (backgrounded)
    // This allows users to switch apps briefly without losing their account
    if (state == AppLifecycleState.detached) {
      _deleteAccountOnExit();
    }
    
    // Reset deleting flag when app is resumed in case it was set
    if (state == AppLifecycleState.resumed) {
      _isDeleting = false;
    }
  }

  Future<void> _deleteAccountOnExit() async {
    if (_isDeleting) return;
    _isDeleting = true;

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && !user.emailVerified) {
        await auth.deleteUnverifiedAccount();
      }
    } catch (e) {
      debugPrint('Failed to delete unverified account on exit: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? '';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Animated mail icon
                  AnimatedBuilder(
                    animation: _pulseAnimation,
                    builder: (context, child) {
                      return Transform.scale(
                        scale: _pulseAnimation.value,
                        child: child,
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppTheme.accentBlue.withValues(alpha:0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            Icons.mark_email_unread_rounded,
                            color: AppTheme.accentBlue,
                            size: 64,
                          ),
                          if (_isCheckingVerification)
                            const SizedBox(
                              width: 80,
                              height: 80,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation(AppTheme.accentBlue),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Title
                  Text(
                    l10n.tr('verify_your_email'),
                    style: AppTheme.displayMedium,
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 16),

                  // Subtitle with email
                  Text(
                    l10n
                        .tr('verification_email_sent')
                        .replaceAll('{email}', email),
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.white.withValues(alpha:0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 8),

                  Text(
                    l10n.tr('check_inbox_and_spam'),
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha:0.5),
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 24),

                  // Countdown timer
                  _buildCountdownTimer(l10n),

                  const SizedBox(height: 24),

                  // Info box
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.accentBlue.withValues(alpha:0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.accentBlue.withValues(alpha:0.3),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: AppTheme.accentBlue,
                          size: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.tr('verification_required_to_continue'),
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withValues(alpha:0.8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Manual check button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isCheckingVerification ? null : _manualCheck,
                      icon: _isCheckingVerification
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation(Colors.white),
                              ),
                            )
                          : const Icon(Icons.check_circle_outline_rounded),
                      label: Text(l10n.tr('i_verified_my_email')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Resend button
                  TextButton.icon(
                    onPressed:
                        _canResendEmail ? _resendVerificationEmail : null,
                    icon: Icon(
                      Icons.refresh_rounded,
                      color: _canResendEmail
                          ? AppTheme.primaryColor
                          : Colors.white.withValues(alpha:0.3),
                    ),
                    label: Text(
                      _canResendEmail
                          ? l10n.tr('resend_verification_email')
                          : '${l10n.tr("resend_in")} $_resendCooldown ${l10n.tr("seconds")}',
                      style: TextStyle(
                        color: _canResendEmail
                            ? AppTheme.primaryColor
                            : Colors.white.withValues(alpha:0.3),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Divider
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 1,
                          color: Colors.white.withValues(alpha:0.1),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          l10n.tr('or'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha:0.5),
                            fontSize: 14,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Container(
                          height: 1,
                          color: Colors.white.withValues(alpha:0.1),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Sign out to use different account
                  TextButton.icon(
                    onPressed: _signOut,
                    icon: Icon(
                      Icons.logout_rounded,
                      color: Colors.white.withValues(alpha:0.6),
                    ),
                    label: Text(
                      l10n.tr('sign_out_use_different_account'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha:0.6),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Auto-check status
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppTheme.successColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        l10n.tr('auto_checking_verification'),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha:0.4),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCountdownTimer(LocalizationService l10n) {
    // Determine color based on remaining time
    Color timerColor;
    if (_remainingSeconds > 300) {
      // More than 5 minutes - green
      timerColor = AppTheme.successColor;
    } else if (_remainingSeconds > 120) {
      // 2-5 minutes - yellow/warning
      timerColor = AppTheme.warningColor;
    } else {
      // Less than 2 minutes - red/urgent
      timerColor = AppTheme.errorColor;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: timerColor.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: timerColor.withValues(alpha:0.3),
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.timer_outlined,
                color: timerColor,
                size: 24,
              ),
              const SizedBox(width: 8),
              Text(
                l10n.tr('time_remaining'),
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white.withValues(alpha:0.7),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _formatTime(_remainingSeconds),
            style: TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.bold,
              color: timerColor,
              fontFamily: 'monospace',
              letterSpacing: 4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.tr('account_deleted_if_not_verified'),
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha:0.5),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
