// lib/pages/onboarding/onboarding_entry_screen.dart
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/auth_service.dart';
import '../../services/localization_service.dart';
import '../../services/onboarding_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/haptics.dart';
import '../../widgets/animated_scale_tap.dart';

/// Entry screen with Login, Register, and Continue as Guest buttons
/// Clean, minimal design with clear hierarchy
class OnboardingEntryScreen extends StatefulWidget {
  final String? returnTo;

  const OnboardingEntryScreen({super.key, this.returnTo});

  @override
  State<OnboardingEntryScreen> createState() => _OnboardingEntryScreenState();
}

class _OnboardingEntryScreenState extends State<OnboardingEntryScreen>
    with TickerProviderStateMixin {
  // Main entrance animation controller
  late AnimationController _entranceController;

  // Logo animations - fade, scale, and slide-up entrance
  late Animation<double> _logoFade;
  late Animation<double> _logoScale;
  late Animation<Offset> _logoPositionTween;

  // Content animations - staggered fade and slide (after logo moves)
  late Animation<double> _titleFade;
  late Animation<Offset> _titleSlide;
  late Animation<double> _subtitleFade;
  late Animation<Offset> _subtitleSlide;

  // Feature preview animations - staggered icons
  late Animation<double> _featuresFade;
  late Animation<double> _feature1Scale;
  late Animation<double> _feature2Scale;
  late Animation<double> _feature3Scale;
  late Animation<double> _feature4Scale;

  // Button animations - staggered from bottom
  late Animation<double> _buttonsFade;
  late Animation<Offset> _buttonsSlide;
  late Animation<double> _guestFade;
  late Animation<Offset> _guestSlide;
  late Animation<double> _languageFade;

  void _onLanguageChanged() {
    if (mounted) setState(() {});
  }

  /// If URL points to onboarding but this account has already completed it, go to destination instead.
  void _skipOnboardingIfAlreadyCompleted() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) return;
    OnboardingService.hasSeenOnboarding().then((completed) {
      if (!completed || !mounted) return;
      String dest = widget.returnTo ?? '/';
      if (!dest.startsWith('/')) dest = '/$dest';
      if (dest == '/home') dest = '/';
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go(dest);
        });
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _skipOnboardingIfAlreadyCompleted();

    // Main entrance sequence - 2.4 seconds total for very smooth feel
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    // LOGO: Fades in centered smoothly (0-20%), pause, then slides up (25-50%)
    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.20, curve: Curves.easeOut),
      ),
    );

    _logoScale = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.22, curve: Curves.easeOutCubic),
      ),
    );

    // Logo slide-up entrance (same timing as before)
    _logoPositionTween = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.25, 0.50, curve: Curves.easeInOutCubic),
      ),
    );

    // TITLE: Fades in while logo is finishing slide (42-60%)
    _titleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.42, 0.60, curve: Curves.easeOut),
      ),
    );

    _titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.42, 0.62, curve: Curves.easeOutCubic),
      ),
    );

    // SUBTITLE: Slight delay after title (50-68%)
    _subtitleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.50, 0.68, curve: Curves.easeOut),
      ),
    );

    _subtitleSlide = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.50, 0.70, curve: Curves.easeOutCubic),
      ),
    );

    // FEATURES: Staggered scale-in (52-75%)
    _featuresFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.52, 0.68, curve: Curves.easeOut),
      ),
    );

    _feature1Scale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.52, 0.68, curve: Curves.elasticOut),
      ),
    );

    _feature2Scale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.56, 0.72, curve: Curves.elasticOut),
      ),
    );

    _feature3Scale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.60, 0.76, curve: Curves.elasticOut),
      ),
    );

    _feature4Scale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.64, 0.80, curve: Curves.elasticOut),
      ),
    );

    // BUTTONS: Staggered entrance (68-88%)
    _buttonsFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.68, 0.88, curve: Curves.easeOut),
      ),
    );

    _buttonsSlide = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.68, 0.90, curve: Curves.easeOutCubic),
      ),
    );

    // GUEST BUTTON: After main buttons (76-94%)
    _guestFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.76, 0.94, curve: Curves.easeOut),
      ),
    );

    _guestSlide = Tween<Offset>(
      begin: const Offset(0, 0.1),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.76, 0.96, curve: Curves.easeOutCubic),
      ),
    );

    // LANGUAGE: Last element (84-100%)
    _languageFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.84, 1.0, curve: Curves.easeOut),
      ),
    );

    // Start entrance animation
    _entranceController.forward();
    LocalizationService.instance.addListener(_onLanguageChanged);
  }

  @override
  void dispose() {
    LocalizationService.instance.removeListener(_onLanguageChanged);
    _entranceController.dispose();
    super.dispose();
  }

  bool _isSigningIn = false;

  void _continueAsGuest() {
    AppHaptics.medium();
    final returnTo = widget.returnTo ?? '/';
    context.go(
        '/onboarding/carousel?mode=guest&returnTo=${Uri.encodeComponent(returnTo)}');
  }

  Future<void> _startJugendForscht() async {
    if (_isSigningIn) return;
    
    // Show confirmation dialog first
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _JugendForschtDialog(),
    );
    
    if (confirmed != true || !mounted) return;
    
    AppHaptics.medium();
    setState(() => _isSigningIn = true);
    
    try {
      // Set language to German for Jugend Forscht
      await LocalizationService.instance.setLanguage(AppLanguage.german);
      
      // Sign in anonymously - creates a temporary account
      await AuthService().signInAnonymously();
      
      if (!mounted) return;
      
      // Navigate directly to home
      context.go(widget.returnTo ?? '/');
    } catch (e) {
      debugPrint('Failed to sign in anonymously: $e');
      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(LocalizationService.instance.tr('error_unknown')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  void _goToLogin() {
    AppHaptics.light();
    final returnTo = widget.returnTo ?? '/';
    context.push(
        '/login?returnTo=${Uri.encodeComponent(returnTo)}&fromOnboarding=true');
  }

  void _goToRegister() {
    AppHaptics.light();
    final returnTo = widget.returnTo ?? '/';
    context.push(
        '/register?returnTo=${Uri.encodeComponent(returnTo)}&fromOnboarding=true');
  }

  void _showLanguageSelector() {
    AppHaptics.light();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => const _LanguageBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.height < 700;
    final isWide = screenSize.width > 600;
    final isNarrow = screenSize.width < 360;
    final l10n = LocalizationService.instance;

    // Responsive horizontal padding
    final horizontalPadding = isNarrow ? 20.0 : (isWide ? 32.0 : 28.0);
    final verticalPadding = isCompact ? 20.0 : 40.0;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      body: Stack(
        children: [
          _buildBackground(),

          // Content layer - scrollable (logo scrolls with it)
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isWide ? 420 : 440,
                    minWidth: 280,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: verticalPadding,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Logo - scrolls with content, entrance animation
                        FadeTransition(
                          opacity: _logoFade,
                          child: SlideTransition(
                            position: _logoPositionTween,
                            child: ScaleTransition(
                              scale: _logoScale,
                              child: _buildLogo(isCompact),
                            ),
                          ),
                        ),
                        SizedBox(height: isCompact ? 24 : 32),

                        // Title section with staggered animation
                        _buildAnimatedTitleSection(l10n, isCompact),

                        SizedBox(height: isCompact ? 32 : 48),

                      // Feature preview icons (responsive so no horizontal overflow)
                      _buildFeaturePreview(isCompact, isNarrow),

                        SizedBox(height: isCompact ? 24 : 32),

                        // Buttons section with staggered animation
                        _buildAnimatedButtonsSection(l10n, isCompact),

                        SizedBox(height: isCompact ? 16 : 24),

                        // Language selector
                        FadeTransition(
                          opacity: _languageFade,
                          child: _buildLanguageButton(l10n),
                        ),

                        SizedBox(
                          height: (isCompact ? 16 : 24) +
                              MediaQuery.of(context).padding.bottom,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackground() {
    return Stack(
      children: [
        Container(color: AppTheme.surfaceColor),
        // Soft top glow – primary
        Positioned(
          top: -120,
          left: -80,
          right: -80,
          child: Container(
            height: 380,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topCenter,
                radius: 1.0,
                colors: [
                  AppTheme.primaryColor.withValues(alpha: 0.08),
                  AppTheme.primaryColor.withValues(alpha: 0.02),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
            ),
          ),
        ),
        // Soft bottom glow – purple
        Positioned(
          bottom: -80,
          left: -60,
          right: -60,
          child: Container(
            height: 280,
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.bottomCenter,
                radius: 1.2,
                colors: [
                  AppTheme.accentPurple.withValues(alpha: 0.06),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnimatedTitleSection(LocalizationService l10n, bool isCompact) {
    return Column(
      children: [
        FadeTransition(
          opacity: _titleFade,
          child: SlideTransition(
            position: _titleSlide,
            child: Text(
              l10n.tr('welcome_to_steamflow'),
              style: AppTheme.displayMedium.copyWith(
                fontSize: isCompact ? 26 : 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                height: 1.2,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        SizedBox(height: isCompact ? 10 : 14),
        FadeTransition(
          opacity: _subtitleFade,
          child: SlideTransition(
            position: _subtitleSlide,
            child: Text(
              l10n.tr('experiment_with_sound'),
              style: AppTheme.bodyLarge.copyWith(
                color: AppTheme.textSecondary,
                fontSize: isCompact ? 15 : 16,
                height: 1.45,
                fontWeight: FontWeight.w400,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFeaturePreview(bool isCompact, bool isNarrow) {
    final iconSize = isNarrow ? 44.0 : 56.0;
    final gap = isNarrow ? 8.0 : (isCompact ? 16.0 : 22.0);
    return FadeTransition(
      opacity: _featuresFade,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final needScroll = (4 * iconSize + 3 * gap) > (maxWidth - (isNarrow ? 24.0 : 40.0));
          final row = Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ScaleTransition(
                scale: _feature1Scale,
                child: _FeatureIcon(size: iconSize, icon: Icons.music_note_rounded, color: AppTheme.primaryColor, delay: 0),
              ),
              SizedBox(width: gap),
              ScaleTransition(
                scale: _feature2Scale,
                child: _FeatureIcon(size: iconSize, icon: Icons.auto_graph_rounded, color: AppTheme.accentPurple, delay: 80),
              ),
              SizedBox(width: gap),
              ScaleTransition(
                scale: _feature3Scale,
                child: _FeatureIcon(size: iconSize, icon: Icons.piano_rounded, color: AppTheme.accentBlue, delay: 160),
              ),
              SizedBox(width: gap),
              ScaleTransition(
                scale: _feature4Scale,
                child: _FeatureIcon(size: iconSize, icon: Icons.explore_rounded, color: AppTheme.accentPink, delay: 240),
              ),
            ],
          );
          return Container(
            padding: EdgeInsets.symmetric(
              horizontal: isNarrow ? 12 : (isCompact ? 16 : 20),
              vertical: isCompact ? 12 : 14,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.06),
                width: 1,
              ),
            ),
            child: needScroll
                ? SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: row,
                  )
                : row,
          );
        },
      ),
    );
  }

  Widget _buildAnimatedButtonsSection(
      LocalizationService l10n, bool isCompact) {
    return FadeTransition(
      opacity: _buttonsFade,
      child: SlideTransition(
        position: _buttonsSlide,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.all(isCompact ? 18 : 22),
          decoration: BoxDecoration(
            color: AppTheme.cardColor.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.06),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _PrimaryButton(
                      label: l10n.tr('log_in'),
                      icon: Icons.login_rounded,
                      onTap: _goToLogin,
                    ),
                  ),
                  SizedBox(width: isCompact ? 12 : 14),
                  Expanded(
                    child: _OutlineButton(
                      label: l10n.tr('register'),
                      icon: Icons.person_add_rounded,
                      onTap: _goToRegister,
                    ),
                  ),
                ],
              ),
              SizedBox(height: isCompact ? 12 : 14),
              FadeTransition(
                opacity: _guestFade,
                child: SlideTransition(
                  position: _guestSlide,
                  child: _GuestButton(
                    label: l10n.tr('continue_as_guest'),
                    onTap: _continueAsGuest,
                  ),
                ),
              ),
              SizedBox(height: isCompact ? 10 : 12),
              FadeTransition(
                opacity: _guestFade,
                child: SlideTransition(
                  position: _guestSlide,
                  child: _JugendForschtButton(
                    onTap: _startJugendForscht,
                    isLoading: _isSigningIn,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogo(bool isCompact) {
    return Hero(
      tag: 'steamflow_logo',
      child: Image.asset(
        'assets/images/logo2.png',
        height: isCompact ? 64 : 80,
        errorBuilder: (_, __, ___) => Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.primaryColor.withValues(alpha:0.15),
                AppTheme.accentPurple.withValues(alpha:0.15),
              ],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Icon(
            Icons.music_note_rounded,
            size: isCompact ? 40 : 48,
            color: AppTheme.primaryColor,
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageButton(LocalizationService l10n) {
    return AnimatedScaleTap(
      onTap: _showLanguageSelector,
      scaleDown: 0.97,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(AppTheme.radiusFull),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.07),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.language_rounded,
              size: 20,
              color: AppTheme.textSecondary.withValues(alpha: 0.9),
            ),
            const SizedBox(width: 10),
            Text(
              l10n.currentLanguage.displayName,
              style: AppTheme.bodySmall.copyWith(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: AppTheme.textSecondary.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== FEATURE ICON WIDGET ====================

class _FeatureIcon extends StatefulWidget {
  final double size;
  final IconData icon;
  final Color color;
  final int delay;

  const _FeatureIcon({
    this.size = 56,
    required this.icon,
    required this.color,
    required this.delay,
  });

  @override
  State<_FeatureIcon> createState() => _FeatureIconState();
}

class _FeatureIconState extends State<_FeatureIcon>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );

    // Start subtle pulse animation with staggered delay
    Future.delayed(Duration(milliseconds: 800 + widget.delay), () {
      if (mounted) {
        _pulseController.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        final size = widget.size;
        return Transform.scale(
          scale: _pulseAnimation.value,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: widget.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(size * 0.29),
              border: Border.all(
                color: widget.color.withValues(alpha: 0.2),
                width: 1,
              ),
            ),
            child: Icon(
              widget.icon,
              size: size * 0.46,
              color: widget.color,
            ),
          ),
        );
      },
    );
  }
}

// ==================== BUTTON WIDGETS ====================

class _PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  const _PrimaryButton({
    required this.label,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      scaleDown: 0.97,
      duration: AppTheme.fastAnimation,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: Colors.white),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutlineButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  const _OutlineButton({
    required this.label,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      scaleDown: 0.97,
      duration: AppTheme.fastAnimation,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          border: Border.all(
            color: AppTheme.primaryColor.withValues(alpha: 0.5),
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: AppTheme.primaryLight),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary.withValues(alpha: 0.95),
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuestButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _GuestButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      scaleDown: 0.98,
      duration: AppTheme.fastAnimation,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.08),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary,
                letterSpacing: 0.1,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.arrow_forward_rounded,
              size: 18,
              color: AppTheme.textSecondary.withValues(alpha: 0.9),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================== LANGUAGE BOTTOM SHEET ====================

class _LanguageBottomSheet extends StatelessWidget {
  const _LanguageBottomSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF151520),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(
          color: Colors.white.withValues(alpha:0.06),
        ),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.15),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),

          // Title
          Text(
            l10n.tr('language'),
            style: AppTheme.headlineMedium.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 20),

          // Language options
          ...AppLanguage.values.map((lang) => _LanguageOption(
                language: lang,
                isSelected: l10n.currentLanguage == lang,
                onTap: () {
                  AppHaptics.light();
                  l10n.setLanguage(lang);
                  Navigator.of(context).pop();
                },
              )),

          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  final AppLanguage language;
  final bool isSelected;
  final VoidCallback onTap;

  const _LanguageOption({
    required this.language,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor.withValues(alpha:0.12)
              : Colors.white.withValues(alpha:0.03),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? AppTheme.primaryColor.withValues(alpha:0.4)
                : Colors.white.withValues(alpha:0.04),
          ),
        ),
        child: Row(
          children: [
            Text(
              language.displayName,
              style: AppTheme.bodyLarge.copyWith(
                color:
                    isSelected ? AppTheme.primaryColor : AppTheme.textPrimary,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            const Spacer(),
            if (isSelected)
              Icon(
                Icons.check_rounded,
                color: AppTheme.primaryColor,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

// ==================== JUGEND FORSCHT BUTTON ====================

class _JugendForschtButton extends StatefulWidget {
  final VoidCallback onTap;
  final bool isLoading;

  const _JugendForschtButton({
    required this.onTap,
    this.isLoading = false,
  });

  @override
  State<_JugendForschtButton> createState() => _JugendForschtButtonState();
}

class _JugendForschtButtonState extends State<_JugendForschtButton> {
  bool _isHovered = false;

  static const Color _primaryColor = Color(0xFF00ACC1);
  static const Color _accentColor = Color(0xFF26C6DA);

  @override
  Widget build(BuildContext context) {
    final content = AnimatedContainer(
      duration: AppTheme.fastAnimation,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
      decoration: BoxDecoration(
        color: _isHovered
            ? _primaryColor.withValues(alpha: 0.1)
            : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        border: Border.all(
          color: _isHovered
              ? _primaryColor.withValues(alpha: 0.5)
              : _primaryColor.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: widget.isLoading
          ? Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _primaryColor,
                ),
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.science_rounded, size: 20, color: _accentColor),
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
            ),
    );

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: widget.isLoading
          ? content
          : AnimatedScaleTap(
              scaleDown: 0.98,
              onTap: widget.onTap,
              child: content,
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
                  color: _primaryColor.withValues(alpha:0.12),
                  boxShadow: [
                    BoxShadow(
                      color: _primaryColor.withValues(alpha:0.2),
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
                  color: Colors.white.withValues(alpha:0.7),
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
                        color: _primaryColor.withValues(alpha:0.15),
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
                          color: Colors.white.withValues(alpha:0.6),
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
                          color: Colors.white.withValues(alpha:0.5),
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
