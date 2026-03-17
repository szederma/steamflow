// lib/pages/auth_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../services/education_auth_service.dart';
import '../services/localization_service.dart';
import '../services/onboarding_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';
import '../widgets/animated_scale_tap.dart';

/// Clean login page with forgot password functionality.
/// Registration is handled by the role-based flow (role selection → personal/teacher/student).
class AuthPage extends StatefulWidget {
  final String? returnTo;
  final bool fromOnboarding;

  const AuthPage({super.key, this.returnTo, this.fromOnboarding = false});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> with TickerProviderStateMixin {
  final _auth = AuthService();

  // Controllers
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _resetEmailController = TextEditingController();

  // Focus nodes
  final _emailFocus = FocusNode();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();

  // State
  bool _isLoading = false;
  bool _showPassword = false;
  bool _showForgotPassword = false;
  bool _isStudentLogin = false;
  String? _errorMessage;
  String? _successMessage;

  // Animation
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  late AnimationController _entranceController;
  late Animation<double> _headerOpacity;
  late Animation<Offset> _headerSlide;
  late Animation<double> _cardOpacity;
  late Animation<Offset> _cardSlide;
  late Animation<double> _linksOpacity;
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;
  late AnimationController _loadingRingController;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();

    // Staggered entrance: header → card → links
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
    _headerOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.35, curve: Curves.easeOutCubic),
      ),
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
      ),
    );
    _cardOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.2, 0.7, curve: Curves.easeOutCubic),
      ),
    );
    _cardSlide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.2, 0.75, curve: Curves.easeOutCubic),
      ),
    );
    _linksOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.5, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    _entranceController.forward();

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _shakeAnimation = Tween<double>(begin: 0, end: 10).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticIn),
    );
    _loadingRingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _entranceController.dispose();
    _shakeController.dispose();
    _loadingRingController.dispose();
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _resetEmailController.dispose();
    _emailFocus.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _clearMessages() {
    setState(() {
      _errorMessage = null;
      _successMessage = null;
    });
  }

  void _showError(String message) {
    AppHaptics.error();
    _shakeController.reset();
    _shakeController.forward();
    setState(() {
      _errorMessage = message;
      _successMessage = null;
    });
  }

  void _showSuccess(String message) {
    AppHaptics.success();
    setState(() {
      _successMessage = message;
      _errorMessage = null;
    });
  }

  Future<void> _handleLogin() async {
    _clearMessages();
    final l10n = LocalizationService.instance;

    final password = _passwordController.text;
    String email;

    if (_isStudentLogin) {
      // Student login with username
      final username = _usernameController.text.trim().toLowerCase();
      
      if (username.isEmpty) {
        _showError(l10n.tr('username_required'));
        return;
      }
      
      // Convert username to pseudo-email
      email = EducationAuthService.usernameToEmail(username);
    } else {
      // Regular email login
      email = _emailController.text.trim();
      
      if (email.isEmpty) {
        _showError(l10n.tr('email_required'));
        return;
      }
    }

    if (password.isEmpty) {
      _showError(l10n.tr('password_required'));
      return;
    }

    setState(() {
      _isLoading = true;
      _loadingRingController.repeat();
    });

    try {
      await _auth.signIn(email: email, password: password);

      // Sync language from account
      await LocalizationService.instance.syncLanguageFromAccount();

      if (!mounted) return;

      // Check if email is verified (skip for student accounts with pseudo-emails)
      final user = FirebaseAuth.instance.currentUser;
      final isStudentAccount = email.endsWith(EducationAuthService.pseudoEmailDomain);
      
      if (user != null && !user.emailVerified && !isStudentAccount) {
        String returnTo = widget.returnTo ?? '/home';
        if (!returnTo.startsWith('/')) {
          returnTo = '/$returnTo';
        }
        final encodedReturnTo = Uri.encodeComponent(returnTo);
        context.go('/verify-email?returnTo=$encodedReturnTo');
        return;
      }

      // Check if user needs to change password (teacher-created accounts)
      // These accounts must complete activation through the registration page
      final eduAuthService = EducationAuthService();
      final needsChange = await eduAuthService.needsPasswordChange();
      if (needsChange) {
        await FirebaseAuth.instance.signOut();
        if (mounted) {
          _showError(l10n.tr('account_not_activated_use_register'));
        }
        return;
      }

      await OnboardingService.hasSeenOnboarding();
      if (!mounted) return;

      _loadingRingController.stop();
      _loadingRingController.reset();
      AppHaptics.success();
      _navigateToDestination();
    } catch (e) {
      if (!mounted) return;
      _showError(e is AuthException ? e.message : l10n.tr('error_unknown'));
    } finally {
      if (mounted) {
        _loadingRingController.stop();
        _loadingRingController.reset();
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handlePasswordReset() async {
    _clearMessages();
    final l10n = LocalizationService.instance;

    final email = _resetEmailController.text.trim();

    if (email.isEmpty) {
      _showError(l10n.tr('email_required'));
      return;
    }

    setState(() => _isLoading = true);

    try {
      await _auth.sendResetPasswordEmail(email);
      if (!mounted) return;
      _showSuccess(l10n.tr('reset_email_sent'));
    } catch (_) {
      // Always show success to not reveal if email exists
      if (!mounted) return;
      _showSuccess(l10n.tr('reset_email_sent'));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navigateToDestination() {
    String returnTo = widget.returnTo ?? '/home';

    try {
      returnTo = Uri.decodeComponent(returnTo);
    } catch (_) {}

    if (!returnTo.startsWith('/')) {
      returnTo = '/$returnTo';
    }

    if (returnTo == '/home') {
      returnTo = '/';
    }

    context.go(returnTo);
  }

  void _navigateToRegister() {
    AppHaptics.light();
    final returnTo = widget.returnTo ?? '/home';
    final encodedReturnTo = Uri.encodeComponent(returnTo);
    debugPrint('Navigating to register with returnTo: $encodedReturnTo');
    if (mounted) {
      context.go('/register?returnTo=$encodedReturnTo');
    }
  }

  void _goBack() {
    if (widget.fromOnboarding && context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final size = MediaQuery.sizeOf(context);
    final screenWidth = size.width;
    final screenHeight = size.height;
    final isLargeScreen = screenWidth > 600;
    final isWideDesktop = screenWidth > 900;
    final isCompactHeight = screenHeight < 600;
    // Responsive padding: comfortable on desktop, snug on mobile, safe on very small
    final padding = isWideDesktop
        ? 48.0
        : isLargeScreen
            ? 40.0
            : screenWidth < 360
                ? 16.0
                : 24.0;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: padding,
                vertical: isCompactHeight ? 16 : padding,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isWideDesktop ? 460 : 440,
                  minWidth: 280,
                ),
                child: AnimatedBuilder(
                  animation: _shakeAnimation,
                  builder: (context, child) {
                    return Transform.translate(
                      offset: Offset(
                        _shakeController.isAnimating
                            ? _shakeAnimation.value *
                                ((_shakeController.value * 10).toInt() % 2 == 0
                                    ? 1
                                    : -1)
                            : 0,
                        0,
                      ),
                      child: child,
                    );
                  },
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Header – staggered entrance
                      FadeTransition(
                        opacity: _headerOpacity,
                        child: SlideTransition(
                          position: _headerSlide,
                          child: _buildHeader(l10n),
                        ),
                      ),

                      const SizedBox(height: 40),

                      // Main card – staggered + AnimatedSwitcher for forgot password
                      FadeTransition(
                        opacity: _cardOpacity,
                        child: SlideTransition(
                          position: _cardSlide,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 280),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, animation) {
                              return FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position: Tween<Offset>(
                                    begin: const Offset(0, 0.03),
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: child,
                                ),
                              );
                            },
                            child: _showForgotPassword
                                ? KeyedSubtree(
                                    key: const ValueKey('forgot'),
                                    child: _buildForgotPasswordCard(l10n),
                                  )
                                : KeyedSubtree(
                                    key: const ValueKey('login'),
                                    child: _buildLoginCard(l10n),
                                  ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Register link + Jugend Forscht
                      if (!_showForgotPassword)
                        FadeTransition(
                          opacity: _linksOpacity,
                          child: Column(
                            children: [
                              _buildRegisterLink(l10n),
                              const SizedBox(height: 16),
                              _buildJugendForschtButton(l10n),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(LocalizationService l10n) {
    return Column(
      children: [
        // Back button row
        Row(
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _goBack,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    size: 22,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const Spacer(),
          ],
        ),

        const SizedBox(height: 28),

        // Logo
        Center(
          child: Hero(
            tag: 'steamflow_logo',
            child: Image.asset(
              'assets/images/logo2.png',
              height: 72,
              errorBuilder: (_, __, ___) => Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.music_note_rounded,
                  size: 48,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 10),

        Text(
          _showForgotPassword
              ? l10n.tr('reset_password')
              : l10n.tr('welcome_back'),
          style: TextStyle(
            fontSize: 16,
            color: Colors.white.withValues(alpha: 0.65),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildLoginCard(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.login_rounded,
                  color: AppTheme.primaryColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('sign_in'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.tr('sign_in_to_continue'),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Error/Success message
          if (_errorMessage != null || _successMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: _buildMessageBanner(),
            ),

          // Login mode toggle
          _buildLoginModeToggle(l10n),
          
          const SizedBox(height: 20),

          // Email or Username field based on mode
          if (_isStudentLogin)
            _buildTextField(
              controller: _usernameController,
              focusNode: _usernameFocus,
              label: l10n.tr('username'),
              icon: Icons.badge_outlined,
              keyboardType: TextInputType.text,
              onSubmit: () => _passwordFocus.requestFocus(),
              prefixText: '@',
            )
          else
            _buildTextField(
              controller: _emailController,
              focusNode: _emailFocus,
              label: l10n.tr('email'),
              icon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              onSubmit: () => _passwordFocus.requestFocus(),
            ),

          const SizedBox(height: 16),

          // Password field
          _buildTextField(
            controller: _passwordController,
            focusNode: _passwordFocus,
            label: l10n.tr('password'),
            icon: Icons.lock_outline_rounded,
            isPassword: true,
            onSubmit: _handleLogin,
          ),

          const SizedBox(height: 12),

          // Forgot password link
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                AppHaptics.light();
                setState(() {
                  _showForgotPassword = true;
                  _clearMessages();
                });
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: Text(
                l10n.tr('forgot_password'),
                style: TextStyle(
                  fontSize: 13,
                  color: AppTheme.primaryColor.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Login button (scale-on-tap + animates to green + tick on success)
          AnimatedScaleTap(
            onTap: _isLoading ? null : _handleLogin,
            scaleDown: 0.98,
            child: _buildPrimaryButton(
              label: l10n.tr('sign_in'),
              onTap: () {},
              isLoading: _isLoading,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildForgotPasswordCard(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Title
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.accentBlue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.lock_reset_rounded,
                  color: AppTheme.accentBlue,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('reset_password'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.tr('reset_password_subtitle'),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // Error/Success message
          if (_errorMessage != null || _successMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: _buildMessageBanner(),
            ),

          // Email field
          _buildTextField(
            controller: _resetEmailController,
            label: l10n.tr('email'),
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            onSubmit: _handlePasswordReset,
          ),

          const SizedBox(height: 24),

          // Reset button
          AnimatedScaleTap(
            onTap: _isLoading ? null : _handlePasswordReset,
            scaleDown: 0.98,
            child: _buildPrimaryButton(
              label: l10n.tr('send_reset_email'),
              onTap: () {},
              isLoading: _isLoading,
              color: AppTheme.accentBlue,
            ),
          ),

          const SizedBox(height: 12),

          // Back to login
          TextButton(
            onPressed: () {
              AppHaptics.light();
              setState(() {
                _showForgotPassword = false;
                _clearMessages();
              });
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.arrow_back_rounded, size: 18),
                const SizedBox(width: 8),
                Text(l10n.tr('back_to_login')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBanner() {
    final isError = _errorMessage != null;
    final message = _errorMessage ?? _successMessage ?? '';
    final color = isError ? AppTheme.errorColor : AppTheme.successColor;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginModeToggle(LocalizationService l10n) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (_isStudentLogin) {
                  AppHaptics.light();
                  setState(() => _isStudentLogin = false);
                }
              },
              child: AnimatedContainer(
                duration: AppTheme.normalAnimation,
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: !_isStudentLogin
                      ? AppTheme.primaryColor.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.email_outlined,
                      size: 18,
                      color: !_isStudentLogin
                          ? AppTheme.primaryColor
                          : Colors.white.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.tr('email'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: !_isStudentLogin ? FontWeight.w600 : FontWeight.normal,
                        color: !_isStudentLogin
                            ? AppTheme.primaryColor
                            : Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (!_isStudentLogin) {
                  AppHaptics.light();
                  setState(() => _isStudentLogin = true);
                }
              },
              child: AnimatedContainer(
                duration: AppTheme.normalAnimation,
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _isStudentLogin
                      ? AppTheme.accentGreen.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.school_outlined,
                      size: 18,
                      color: _isStudentLogin
                          ? AppTheme.accentGreen
                          : Colors.white.withValues(alpha: 0.5),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      l10n.tr('student'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: _isStudentLogin ? FontWeight.w600 : FontWeight.normal,
                        color: _isStudentLogin
                            ? AppTheme.accentGreen
                            : Colors.white.withValues(alpha: 0.5),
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

  Widget _buildTextField({
    required TextEditingController controller,
    FocusNode? focusNode,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    bool isPassword = false,
    VoidCallback? onSubmit,
    String? prefixText,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: !_isLoading,
      keyboardType: keyboardType,
      obscureText: isPassword && !_showPassword,
      textInputAction: onSubmit != null ? TextInputAction.done : TextInputAction.next,
      onSubmitted: onSubmit != null ? (_) => onSubmit() : null,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20),
        prefixText: prefixText,
        prefixStyle: TextStyle(
          color: Colors.white.withValues(alpha: 0.7),
          fontSize: 16,
        ),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              )
            : null,
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppTheme.primaryColor),
        ),
      ),
    );
  }

  static const double _buttonHeight = 54;
  static const double _buttonRadius = 14;

  Widget _buildPrimaryButton({
    required String label,
    required VoidCallback onTap,
    bool isLoading = false,
    Color? color,
  }) {
    final baseColor = color ?? AppTheme.primaryColor;
    final showLoadingRing = isLoading;

    return GestureDetector(
      onTap: isLoading ? null : onTap,
      child: AnimatedBuilder(
        animation: _loadingRingController,
        builder: (context, child) {
          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: _buttonHeight,
                    width: width,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_buttonRadius),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          baseColor,
                          baseColor.withValues(alpha: 0.88),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: baseColor.withValues(alpha: 0.32),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Center(
                      child: showLoadingRing
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Text(
                              label,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                  if (showLoadingRing)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _ButtonRingPainter(
                            progress: _loadingRingController.value,
                            ringColor: Colors.white.withValues(alpha: 0.9),
                            strokeWidth: 2.8,
                            borderRadius: _buttonRadius,
                            isSpinning: true,
                            spinArcFraction: 0.72,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildRegisterLink(LocalizationService l10n) {
    return GestureDetector(
      onTap: _navigateToRegister,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.tr('no_account'),
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              l10n.tr('sign_up'),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.primaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // State for Jugend Forscht button
  bool _isJugendForschtLoading = false;

  Future<void> _startJugendForscht() async {
    // Show the explanation dialog
    final shouldContinue = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _JugendForschtDialog(),
    );

    if (shouldContinue != true || !mounted) return;

    setState(() => _isJugendForschtLoading = true);

    try {
      // Set language to German for Jugend Forscht
      await LocalizationService.instance.setLanguage(AppLanguage.german);
      
      final result = await _auth.signInAnonymously();
      if (result != null && mounted) {
        // Mark onboarding as complete
        await OnboardingService.markOnboardingCompleted();
        if (!mounted) return;
        context.go('/');
      }
    } catch (e) {
      if (mounted) {
        _showError('Failed to start demo: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isJugendForschtLoading = false);
      }
    }
  }

  // Jugend Forscht brand colors - clean teal theme
  static const Color _jfPrimaryColor = Color(0xFF00ACC1);  // Cyan 600
  static const Color _jfAccentColor = Color(0xFF26C6DA);   // Cyan 400

  Widget _buildJugendForschtButton(LocalizationService l10n) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: _isJugendForschtLoading ? null : _startJugendForscht,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _jfPrimaryColor.withValues(alpha: 0.35),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isJugendForschtLoading)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _jfPrimaryColor,
                  ),
                )
              else ...[
                Icon(
                  Icons.science_outlined,
                  size: 20,
                  color: _jfAccentColor,
                ),
                const SizedBox(width: 10),
                Text(
                  'Jugend Forscht',
                  style: AppTheme.bodyMedium.copyWith(
                    color: Colors.white.withValues(alpha: 0.95),
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== JUGEND FORSCHT DIALOG ====================

class _JugendForschtDialog extends StatelessWidget {
  // Jugend Forscht brand colors - clean teal theme
  static const Color _primaryColor = Color(0xFF00ACC1);  // Cyan 600
  static const Color _accentColor = Color(0xFF26C6DA);   // Cyan 400
  static const Color _backgroundColor = Color(0xFF141424);
  static const Color _surfaceColor = Color(0xFF1E1E32);

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    
    return Dialog(
      backgroundColor: _backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      elevation: 24,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Icon with subtle glow
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _primaryColor.withValues(alpha: 0.12),
                  boxShadow: [
                    BoxShadow(
                      color: _primaryColor.withValues(alpha: 0.2),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Icon(
                  Icons.science_outlined,
                  size: 32,
                  color: _accentColor,
                ),
              ),
              const SizedBox(height: 20),
              
              // Title
              Text(
                l10n.tr('jugend_forscht_title'),
                style: AppTheme.headlineSmall.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: -0.3,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              
              // Description
              Text(
                l10n.tr('jugend_forscht_desc'),
                style: AppTheme.bodyMedium.copyWith(
                  color: Colors.white.withValues(alpha: 0.7),
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              
              // Info card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _surfaceColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _primaryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: _accentColor,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        l10n.tr('jugend_forscht_warning'),
                        style: AppTheme.bodySmall.copyWith(
                          color: Colors.white.withValues(alpha: 0.6),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              
              // Buttons
              Row(
                children: [
                  // Cancel
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        l10n.tr('cancel'),
                        style: AppTheme.bodyMedium.copyWith(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Start
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        l10n.tr('start_demo'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paints an animated ring stroke around a rounded rectangle (button outline).
/// [isSpinning]: if true, [progress] is rotation 0..1 and a partial arc spins around; otherwise progress draws the stroke from 0 to 100%.
class _ButtonRingPainter extends CustomPainter {
  final double progress;
  final Color ringColor;
  final double borderRadius;
  final double strokeWidth;
  final bool isSpinning;
  final double spinArcFraction;

  _ButtonRingPainter({
    required this.progress,
    required this.ringColor,
    required this.borderRadius,
    this.strokeWidth = 3,
    this.isSpinning = false,
    this.spinArcFraction = 0.72,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final half = strokeWidth / 2;
    final rect = Rect.fromLTWH(half, half, size.width - strokeWidth, size.height - strokeWidth);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular((borderRadius - half).clamp(2.0, 20.0)));
    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final totalLength = metric.length;

    double start;
    double segmentLength;
    if (isSpinning) {
      start = (progress % 1.0) * totalLength;
      segmentLength = totalLength * spinArcFraction.clamp(0.1, 1.0);
    } else {
      if (progress <= 0) return;
      start = 0;
      segmentLength = totalLength * progress.clamp(0.0, 1.0);
    }

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ringColor;

    if (start + segmentLength <= totalLength) {
      canvas.drawPath(metric.extractPath(start, start + segmentLength), paint);
    } else {
      final firstPart = totalLength - start;
      canvas.drawPath(metric.extractPath(start, totalLength), paint);
      canvas.drawPath(metric.extractPath(0, segmentLength - firstPart), paint);
    }
  }

  @override
  bool shouldRepaint(_ButtonRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.ringColor != ringColor ||
      oldDelegate.isSpinning != isSpinning ||
      oldDelegate.spinArcFraction != spinArcFraction;
}
