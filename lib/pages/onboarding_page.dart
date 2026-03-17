// lib/pages/onboarding_page.dart
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../services/onboarding_service.dart';
import '../services/localization_service.dart';
import '../widgets/app_avatar.dart';
import '../utils/haptics.dart';
import '../theme/app_theme.dart';

class OnboardingPage extends StatefulWidget {
  final bool showSkip;
  final Function(int targetTab)? onComplete;
  final String? returnTo;
  final int initialSlide;

  const OnboardingPage({
    super.key,
    this.showSkip = true,
    this.onComplete,
    this.returnTo,
    this.initialSlide = 0,
  });

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with TickerProviderStateMixin {
  late PageController _pageController;
  int _currentPage = 0;
  double _pageOffset = 0;

  // Animation controllers
  late AnimationController _backgroundController;
  late AnimationController _contentController;
  late AnimationController _pulseController;
  late AnimationController _floatController;

  // Animations
  late Animation<double> _contentFade;
  late Animation<Offset> _contentSlide;
  late Animation<double> _scaleAnimation;

  // Dóri avatar key
  final GlobalKey<AppAvatarState> _doriAvatarKey = GlobalKey<AppAvatarState>();

  @override
  void initState() {
    super.initState();

    final validInitialSlide = widget.initialSlide.clamp(0, 3);
    _currentPage = validInitialSlide;
    _pageOffset = validInitialSlide.toDouble();
    _pageController = PageController(initialPage: validInitialSlide);
    _pageController.addListener(_onPageScroll);

    // Background animation - slow rotation
    _backgroundController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 30),
    )..repeat();

    // Content animation
    _contentController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _contentFade = CurvedAnimation(
      parent: _contentController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
    );

    _contentSlide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _contentController,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOutCubic),
    ));

    _scaleAnimation = Tween<double>(
      begin: 0.95,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _contentController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOutBack),
    ));

    // Pulse animation for buttons
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    // Float animation for illustrations
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat(reverse: true);

    _contentController.forward();
  }

  @override
  void dispose() {
    _pageController.removeListener(_onPageScroll);
    _pageController.dispose();
    _backgroundController.dispose();
    _contentController.dispose();
    _pulseController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  void _onPageScroll() {
    setState(() {
      _pageOffset = _pageController.page ?? 0;
    });
  }

  void _onPageChanged(int page) {
    if (_currentPage == page) return;
    setState(() => _currentPage = page);
    AppHaptics.light();

    _contentController.reset();
    _contentController.forward();
  }

  Future<void> _completeOnboarding() async {
    await OnboardingService.markOnboardingCompleted();
  }

  void _navigateToLogin() async {
    if (!mounted) return;

    String returnTo = widget.returnTo ?? '/home';
    if (!returnTo.startsWith('/')) {
      returnTo = '/$returnTo';
    }
    final encodedReturnTo = Uri.encodeComponent(returnTo);
    context.go('/login?returnTo=$encodedReturnTo&fromOnboarding=true');
  }

  void _skipToHome() async {
    await _completeOnboarding();
    if (!mounted) return;

    String returnTo = widget.returnTo ?? '/home';
    if (!returnTo.startsWith('/')) {
      returnTo = '/$returnTo';
    }
    context.go(returnTo);
  }

  void _nextPage() {
    if (_currentPage < 3) {
      AppHaptics.medium();
      _pageController.nextPage(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      AppHaptics.light();
      _pageController.previousPage(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = FirebaseAuth.instance.currentUser != null;
    final screenSize = MediaQuery.of(context).size;
    final isLargeScreen = screenSize.width > 900;
    final isCompact = screenSize.height < 700;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: Stack(
        children: [
          // Animated background
          _buildAnimatedBackground(),

          // Main content
          SafeArea(
            child: Center(
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: isLargeScreen ? 900 : double.infinity,
                ),
                child: Column(
                  children: [
                    // Top bar with logo and skip
                    _buildTopBar(isCompact),

                    // Page view
                    Expanded(
                      child: PageView(
                        controller: _pageController,
                        onPageChanged: _onPageChanged,
                        physics: const BouncingScrollPhysics(),
                        children: [
                          _ScrollableSlide(
                              child: _buildWelcomeSlide(isCompact)),
                          _ScrollableSlide(child: _buildDoriSlide(isCompact)),
                          _ScrollableSlide(
                              child: _buildFeaturesSlide(isCompact)),
                          _ScrollableSlide(
                              child:
                                  _buildGetStartedSlide(isCompact, isLoggedIn)),
                        ],
                      ),
                    ),

                    // Bottom section with indicators and buttons
                    _buildBottomSection(isCompact, isLoggedIn),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedBackground() {
    return AnimatedBuilder(
      animation: _backgroundController,
      builder: (context, _) {
        final angle = _backgroundController.value * 2 * math.pi;

        // Interpolate colors based on current page
        final colors = _getColorsForPage(_pageOffset);

        return Stack(
          children: [
            // Base gradient
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF0A0A0F),
                    Color(0xFF12121A),
                    Color(0xFF0A0A0F),
                  ],
                ),
              ),
            ),

            // Primary orb - subtle
            Positioned(
              top: -150 + math.sin(angle) * 20,
              right: -100 + math.cos(angle) * 15,
              child: Container(
                width: 400,
                height: 400,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      colors[0].withValues(alpha:0.2),
                      colors[0].withValues(alpha:0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Secondary orb - subtle
            Positioned(
              bottom: -100 + math.cos(angle * 0.7) * 15,
              left: -120 + math.sin(angle * 0.7) * 10,
              child: Container(
                width: 350,
                height: 350,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      colors[1].withValues(alpha:0.15),
                      colors[1].withValues(alpha:0.04),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Blur overlay
            Positioned.fill(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 100, sigmaY: 100),
                child: Container(
                  color: Colors.black.withValues(alpha:0.2),
                ),
              ),
            ),

            // Subtle grid pattern
            Positioned.fill(
              child: CustomPaint(
                painter: _GridPatternPainter(
                  opacity: 0.03,
                  color: colors[0],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  List<Color> _getColorsForPage(double page) {
    const pageColors = [
      [AppTheme.primaryColor, AppTheme.accentPurple], // Welcome
      [AppTheme.accentPurple, AppTheme.accentPink], // Dóri
      [AppTheme.accentBlue, AppTheme.accentGreen], // Features
      [AppTheme.accentYellow, AppTheme.primaryColor], // Get Started
    ];

    final fromIndex = page.floor().clamp(0, 3);
    final toIndex = page.ceil().clamp(0, 3);
    final t = page - fromIndex;

    return [
      Color.lerp(pageColors[fromIndex][0], pageColors[toIndex][0], t)!,
      Color.lerp(pageColors[fromIndex][1], pageColors[toIndex][1], t)!,
    ];
  }

  Widget _buildTopBar(bool isCompact) {
    final l10n = LocalizationService.instance;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: isCompact ? 12 : 20,
      ),
      child: SizedBox(
        height: isCompact ? 40 : 48,
        child: Stack(
          children: [
            // Logo - absolutely centered on screen
            Center(
              child: Hero(
                tag: 'steamflow_logo',
                child: Image.asset(
                  'assets/images/logo2.png',
                  height: isCompact ? 32 : 40,
                  errorBuilder: (_, __, ___) => Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.primaryColor.withValues(alpha:0.3),
                          AppTheme.accentPurple.withValues(alpha:0.3),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.music_note_rounded,
                      size: isCompact ? 20 : 24,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
              ),
            ),
            // Row with buttons at edges
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Back button - left aligned
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: _currentPage > 0 ? 1.0 : 0.0,
                  child: _IconButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: _currentPage > 0 ? _previousPage : null,
                  ),
                ),
                // Skip button - right aligned
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: widget.showSkip && _currentPage < 3 ? 1.0 : 0.0,
                  child: GestureDetector(
                    onTap: widget.showSkip && _currentPage < 3 ? _skipToHome : null,
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha:0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withValues(alpha:0.1),
                        ),
                      ),
                      child: Text(
                        l10n.tr('skip'),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha:0.7),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // =============================================================================
  // SLIDE 1: Welcome
  // =============================================================================
  Widget _buildWelcomeSlide(bool isCompact) {
    final l10n = LocalizationService.instance;
    final colors = _getColorsForPage(0);

    return FadeTransition(
      opacity: _contentFade,
      child: SlideTransition(
        position: _contentSlide,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 24 : 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Animated logo illustration
                _WelcomeIllustration(
                  floatAnimation: _floatController,
                  size: isCompact ? 160 : 220,
                  primaryColor: colors[0],
                  secondaryColor: colors[1],
                ),

                SizedBox(height: isCompact ? 32 : 48),

                // Title
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [Colors.white, Colors.white.withValues(alpha:0.8)],
                  ).createShader(bounds),
                  child: Text(
                    l10n.tr('onboarding_welcome_title'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 36 : 48,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.1,
                      letterSpacing: -1,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Subtitle badge
                _SubtleBadge(
                  text: l10n.tr('onboarding_welcome_subtitle'),
                  color: colors[0],
                ),

                SizedBox(height: isCompact ? 20 : 28),

                // Description
                Container(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Text(
                    l10n.tr('onboarding_welcome_desc'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 15 : 17,
                      fontWeight: FontWeight.w400,
                      color: Colors.white.withValues(alpha:0.6),
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =============================================================================
  // SLIDE 2: Meet Dóri
  // =============================================================================
  Widget _buildDoriSlide(bool isCompact) {
    final l10n = LocalizationService.instance;
    final colors = _getColorsForPage(1);

    return FadeTransition(
      opacity: _contentFade,
      child: SlideTransition(
        position: _contentSlide,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 24 : 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Dóri Avatar with subtle background
                Stack(
                  alignment: Alignment.center,
                  children: [
                    // Subtle background behind avatar
                    Container(
                      width: isCompact ? 170 : 210,
                      height: isCompact ? 170 : 210,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            colors[0].withValues(alpha:0.12),
                            colors[1].withValues(alpha:0.04),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    // Actual avatar
                    AppAvatar(
                      key: _doriAvatarKey,
                      size: isCompact ? 140 : 180,
                      mood: AvatarMood.excited,
                      action: AvatarAction.waving,
                      showSpeechBubble: false,
                      enableAIChat: false,
                      enableEyeTracking: true,
                    ),
                  ],
                ),

                SizedBox(height: isCompact ? 28 : 40),

                // Title
                Text(
                  l10n.tr('onboarding_dori_title'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isCompact ? 36 : 44,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.1,
                    letterSpacing: -1,
                  ),
                ),

                const SizedBox(height: 12),

                // Subtitle badge
                _SubtleBadge(
                  text: l10n.tr('onboarding_dori_subtitle'),
                  color: colors[0],
                ),

                SizedBox(height: isCompact ? 16 : 24),

                // Description
                Container(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Text(
                    l10n.tr('onboarding_dori_desc'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 14 : 16,
                      fontWeight: FontWeight.w400,
                      color: Colors.white.withValues(alpha:0.6),
                      height: 1.5,
                    ),
                  ),
                ),

                SizedBox(height: isCompact ? 20 : 32),

                // Features
                _FeaturesList(
                  features: [
                    _Feature(
                      icon: Icons.chat_bubble_rounded,
                      text: l10n.tr('onboarding_dori_feature_1'),
                    ),
                    _Feature(
                      icon: Icons.lightbulb_rounded,
                      text: l10n.tr('onboarding_dori_feature_2'),
                    ),
                    _Feature(
                      icon: Icons.school_rounded,
                      text: l10n.tr('onboarding_dori_feature_3'),
                    ),
                  ],
                  accentColor: colors[0],
                  isCompact: isCompact,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =============================================================================
  // SLIDE 3: Features
  // =============================================================================
  Widget _buildFeaturesSlide(bool isCompact) {
    final l10n = LocalizationService.instance;
    final colors = _getColorsForPage(2);

    return FadeTransition(
      opacity: _contentFade,
      child: SlideTransition(
        position: _contentSlide,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 24 : 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Feature cards illustration
                _FeaturesIllustration(
                  floatAnimation: _floatController,
                  size: isCompact ? 160 : 200,
                  primaryColor: colors[0],
                  secondaryColor: colors[1],
                ),

                SizedBox(height: isCompact ? 28 : 40),

                // Title
                Text(
                  l10n.tr('onboarding_connect_title'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isCompact ? 36 : 44,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.1,
                    letterSpacing: -1,
                  ),
                ),

                const SizedBox(height: 12),

                // Subtitle badge
                _SubtleBadge(
                  text: l10n.tr('onboarding_connect_subtitle'),
                  color: colors[0],
                ),

                SizedBox(height: isCompact ? 16 : 24),

                // Description
                Container(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: Text(
                    l10n.tr('onboarding_connect_desc'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 14 : 16,
                      fontWeight: FontWeight.w400,
                      color: Colors.white.withValues(alpha:0.6),
                      height: 1.5,
                    ),
                  ),
                ),

                SizedBox(height: isCompact ? 20 : 32),

                // Feature cards row
                _FeatureCardsRow(
                  cards: [
                    _FeatureCard(
                      icon: Icons.bluetooth_connected_rounded,
                      title: l10n.tr('onboarding_connect_feature_1'),
                      color: colors[0],
                    ),
                    _FeatureCard(
                      icon: Icons.music_note_rounded,
                      title: l10n.tr('onboarding_connect_feature_2'),
                      color: colors[1],
                    ),
                    _FeatureCard(
                      icon: Icons.sensors_rounded,
                      title: l10n.tr('onboarding_connect_feature_3'),
                      color: AppTheme.accentGreen,
                    ),
                  ],
                  isCompact: isCompact,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =============================================================================
  // SLIDE 4: Get Started
  // =============================================================================
  Widget _buildGetStartedSlide(bool isCompact, bool isLoggedIn) {
    final l10n = LocalizationService.instance;
    final colors = _getColorsForPage(3);

    return FadeTransition(
      opacity: _contentFade,
      child: SlideTransition(
        position: _contentSlide,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 24 : 40),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Celebration illustration
                _CelebrationIllustration(
                  floatAnimation: _floatController,
                  pulseAnimation: _pulseController,
                  size: isCompact ? 160 : 200,
                  primaryColor: colors[0],
                  secondaryColor: colors[1],
                ),

                SizedBox(height: isCompact ? 32 : 48),

                // Title
                ShaderMask(
                  shaderCallback: (bounds) => LinearGradient(
                    colors: [colors[0], colors[1]],
                  ).createShader(bounds),
                  child: Text(
                    l10n.tr('onboarding_start_title'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 40 : 52,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.1,
                      letterSpacing: -1,
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Subtitle badge
                _SubtleBadge(
                  text: l10n.tr('onboarding_start_subtitle'),
                  color: colors[0],
                ),

                SizedBox(height: isCompact ? 20 : 28),

                // Description
                Container(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Text(
                    l10n.tr('onboarding_start_desc'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: isCompact ? 15 : 17,
                      fontWeight: FontWeight.w400,
                      color: Colors.white.withValues(alpha:0.6),
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // =============================================================================
  // Bottom Section
  // =============================================================================
  Widget _buildBottomSection(bool isCompact, bool isLoggedIn) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, isCompact ? 24 : 40),
      child: Column(
        children: [
          // Page indicators
          _buildPageIndicators(),

          SizedBox(height: isCompact ? 24 : 32),

          // Action buttons
          if (_currentPage == 3)
            _buildFinalButtons(isLoggedIn, isCompact)
          else
            _buildContinueButton(isCompact),
        ],
      ),
    );
  }

  Widget _buildPageIndicators() {
    final colors = _getColorsForPage(_pageOffset);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (index) {
        final isActive = index == _currentPage;
        final distance = (_pageOffset - index).abs();
        final scale = 1.0 - (distance * 0.1).clamp(0.0, 0.3);

        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 5),
          height: 6,
          width: isActive ? 28 : 6,
          transform: Matrix4.identity()..scale(scale, scale),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: isActive ? colors[0] : Colors.white.withValues(alpha:0.15),
          ),
        );
      }),
    );
  }

  Widget _buildContinueButton(bool isCompact) {
    final colors = _getColorsForPage(_pageOffset);
    final l10n = LocalizationService.instance;

    return _PrimaryButton(
      label: l10n.tr('continue'),
      gradientColors: [colors[0], colors[1]],
      onTap: _nextPage,
      isCompact: isCompact,
    );
  }

  Widget _buildFinalButtons(bool isLoggedIn, bool isCompact) {
    final l10n = LocalizationService.instance;
    final colors = _getColorsForPage(3);

    if (isLoggedIn) {
      return _PrimaryButton(
        label: l10n.tr('get_started'),
        gradientColors: [colors[0], colors[1]],
        onTap: () {
          AppHaptics.medium();
          _skipToHome();
        },
        isCompact: isCompact,
      );
    }

    return Column(
      children: [
        _PrimaryButton(
          label: l10n.tr('login_create_account'),
          gradientColors: [colors[0], colors[1]],
          onTap: () async {
            AppHaptics.medium();
            await _completeOnboarding();
            if (!mounted) return;
            _navigateToLogin();
          },
          isCompact: isCompact,
        ),
        SizedBox(height: isCompact ? 12 : 16),
        _SecondaryButton(
          label: l10n.tr('continue_as_guest'),
          onTap: () {
            AppHaptics.light();
            _skipToHome();
          },
          isCompact: isCompact,
        ),
      ],
    );
  }
}

// =============================================================================
// CUSTOM WIDGETS
// =============================================================================

class _IconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _IconButton({
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha:0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha:0.1),
          ),
        ),
        child: Icon(
          icon,
          size: 20,
          color: Colors.white.withValues(alpha:0.7),
        ),
      ),
    );
  }
}

// =============================================================================
// Scrollable Slide with gradient indicators
// =============================================================================
class _ScrollableSlide extends StatefulWidget {
  final Widget child;

  const _ScrollableSlide({required this.child});

  @override
  State<_ScrollableSlide> createState() => _ScrollableSlideState();
}

class _ScrollableSlideState extends State<_ScrollableSlide> {
  final ScrollController _scrollController = ScrollController();
  bool _showTopGradient = false;
  bool _showBottomGradient = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateGradients);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkIfScrollable());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateGradients);
    _scrollController.dispose();
    super.dispose();
  }

  void _checkIfScrollable() {
    if (!mounted || !_scrollController.hasClients) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    if (maxScroll > 0) {
      setState(() {
        _showBottomGradient = true;
      });
    }
  }

  void _updateGradients() {
    if (!mounted || !_scrollController.hasClients) return;
    final offset = _scrollController.offset;
    final maxScroll = _scrollController.position.maxScrollExtent;

    setState(() {
      _showTopGradient = offset > 10;
      _showBottomGradient = offset < maxScroll - 10;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.of(context).size.height * 0.5,
            ),
            child: Center(child: widget.child),
          ),
        ),
        // Top gradient indicator
        if (_showTopGradient)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF0A0A0F),
                      const Color(0xFF0A0A0F).withValues(alpha:0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        // Bottom gradient indicator
        if (_showBottomGradient)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      const Color(0xFF0A0A0F),
                      const Color(0xFF0A0A0F).withValues(alpha:0),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SubtleBadge extends StatelessWidget {
  final String text;
  final Color color;

  const _SubtleBadge({
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha:0.2),
          width: 1,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: color,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatefulWidget {
  final String label;
  final List<Color> gradientColors;
  final VoidCallback onTap;
  final bool isCompact;

  const _PrimaryButton({
    required this.label,
    required this.gradientColors,
    required this.onTap,
    this.isCompact = false,
  });

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 340),
          padding: EdgeInsets.symmetric(
            vertical: widget.isCompact ? 16 : 18,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: widget.gradientColors,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: widget.isCompact ? 16 : 17,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 20,
                color: Colors.white,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecondaryButton extends StatefulWidget {
  final String label;
  final VoidCallback onTap;
  final bool isCompact;

  const _SecondaryButton({
    required this.label,
    required this.onTap,
    this.isCompact = false,
  });

  @override
  State<_SecondaryButton> createState() => _SecondaryButtonState();
}

class _SecondaryButtonState extends State<_SecondaryButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 100),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 340),
          padding: EdgeInsets.symmetric(
            vertical: widget.isCompact ? 14 : 16,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha:0.15),
              width: 1.5,
            ),
          ),
          child: Text(
            widget.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: widget.isCompact ? 15 : 16,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha:0.8),
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature {
  final IconData icon;
  final String text;

  const _Feature({required this.icon, required this.text});
}

class _FeaturesList extends StatelessWidget {
  final List<_Feature> features;
  final Color accentColor;
  final bool isCompact;

  const _FeaturesList({
    required this.features,
    required this.accentColor,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Column(
        children: features.map((feature) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha:0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: accentColor.withValues(alpha:0.2),
                    ),
                  ),
                  child: Icon(
                    feature.icon,
                    color: accentColor,
                    size: isCompact ? 18 : 20,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    feature.text,
                    style: TextStyle(
                      fontSize: isCompact ? 14 : 15,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha:0.8),
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FeatureCard {
  final IconData icon;
  final String title;
  final Color color;

  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.color,
  });
}

class _FeatureCardsRow extends StatelessWidget {
  final List<_FeatureCard> cards;
  final bool isCompact;

  const _FeatureCardsRow({
    required this.cards,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 380),
      child: IntrinsicHeight(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: cards.asMap().entries.map((entry) {
            final index = entry.key;
            final card = entry.value;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  left: index == 0 ? 0 : 6,
                  right: index == cards.length - 1 ? 0 : 6,
                ),
                child: Container(
                  padding: EdgeInsets.all(isCompact ? 12 : 14),
                  decoration: BoxDecoration(
                    color: card.color.withValues(alpha:0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: card.color.withValues(alpha:0.2),
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        card.icon,
                        color: card.color,
                        size: isCompact ? 26 : 30,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        card.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: isCompact ? 11 : 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha:0.8),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

// =============================================================================
// ILLUSTRATIONS
// =============================================================================

class _WelcomeIllustration extends StatelessWidget {
  final Animation<double> floatAnimation;
  final double size;
  final Color primaryColor;
  final Color secondaryColor;

  const _WelcomeIllustration({
    required this.floatAnimation,
    required this.size,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: floatAnimation,
      builder: (context, child) {
        final float = math.sin(floatAnimation.value * math.pi) * 8;
        return Transform.translate(
          offset: Offset(0, float),
          child: child,
        );
      },
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Outer ring
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: primaryColor.withValues(alpha:0.3),
                  width: 2,
                ),
              ),
            ),
            // Middle ring
            Container(
              width: size * 0.75,
              height: size * 0.75,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: secondaryColor.withValues(alpha:0.3),
                  width: 2,
                ),
              ),
            ),
            // Center icon
            Container(
              padding: EdgeInsets.all(size * 0.15),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primaryColor.withValues(alpha:0.3),
                    secondaryColor.withValues(alpha:0.2),
                  ],
                ),
                border: Border.all(
                  color: primaryColor.withValues(alpha:0.4),
                  width: 2,
                ),
              ),
              child: Icon(
                Icons.music_note_rounded,
                size: size * 0.25,
                color: Colors.white,
              ),
            ),
            // Floating dots
            ...List.generate(6, (index) {
              final angle = (index / 6) * 2 * math.pi;
              final radius = size * 0.42;
              return Positioned(
                left: size / 2 + math.cos(angle) * radius - 5,
                top: size / 2 + math.sin(angle) * radius - 5,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (index.isEven ? primaryColor : secondaryColor)
                        .withValues(alpha:0.8),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _FeaturesIllustration extends StatelessWidget {
  final Animation<double> floatAnimation;
  final double size;
  final Color primaryColor;
  final Color secondaryColor;

  const _FeaturesIllustration({
    required this.floatAnimation,
    required this.size,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: floatAnimation,
      builder: (context, child) {
        final float = math.sin(floatAnimation.value * math.pi) * 8;
        return Transform.translate(
          offset: Offset(0, float),
          child: child,
        );
      },
      child: SizedBox(
        width: size * 1.2,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Bluetooth icon card
            Positioned(
              left: 0,
              top: size * 0.2,
              child: _FloatingCard(
                icon: Icons.bluetooth_rounded,
                color: primaryColor,
                size: size * 0.35,
              ),
            ),
            // Music note card
            Positioned(
              right: 0,
              top: size * 0.1,
              child: _FloatingCard(
                icon: Icons.music_note_rounded,
                color: secondaryColor,
                size: size * 0.35,
              ),
            ),
            // Sensor card
            Positioned(
              bottom: 0,
              child: _FloatingCard(
                icon: Icons.sensors_rounded,
                color: AppTheme.accentGreen,
                size: size * 0.4,
              ),
            ),
            // Connection lines
            CustomPaint(
              size: Size(size * 1.2, size),
              painter: _ConnectionLinesPainter(
                color: primaryColor.withValues(alpha:0.3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloatingCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const _FloatingCard({
    required this.icon,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(size * 0.25),
        border: Border.all(
          color: color.withValues(alpha:0.2),
          width: 1.5,
        ),
      ),
      child: Icon(
        icon,
        color: color,
        size: size * 0.45,
      ),
    );
  }
}

class _CelebrationIllustration extends StatelessWidget {
  final Animation<double> floatAnimation;
  final Animation<double> pulseAnimation;
  final double size;
  final Color primaryColor;
  final Color secondaryColor;

  const _CelebrationIllustration({
    required this.floatAnimation,
    required this.pulseAnimation,
    required this.size,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: floatAnimation,
      builder: (context, child) {
        final float = math.sin(floatAnimation.value * math.pi) * 6;

        return Transform.translate(
          offset: Offset(0, float),
          child: child,
        );
      },
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Subtle background
            Container(
              width: size * 0.8,
              height: size * 0.8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    primaryColor.withValues(alpha:0.15),
                    secondaryColor.withValues(alpha:0.05),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            // Main circle
            Container(
              width: size * 0.6,
              height: size * 0.6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    primaryColor.withValues(alpha:0.2),
                    secondaryColor.withValues(alpha:0.12),
                  ],
                ),
                border: Border.all(
                  color: primaryColor.withValues(alpha:0.25),
                  width: 2,
                ),
              ),
              child: Icon(
                Icons.rocket_launch_rounded,
                size: size * 0.25,
                color: Colors.white,
              ),
            ),
            // Subtle particles
            ...List.generate(8, (index) {
              final angle = (index / 8) * 2 * math.pi;
              final radius = size * 0.4;
              final particleColor =
                  index.isEven ? primaryColor : secondaryColor;
              return Positioned(
                left: size / 2 + math.cos(angle) * radius - 6,
                top: size / 2 + math.sin(angle) * radius - 6,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape:
                        index % 3 == 0 ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius:
                        index % 3 != 0 ? BorderRadius.circular(3) : null,
                    color: particleColor.withValues(alpha:0.6),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// CUSTOM PAINTERS
// =============================================================================

class _GridPatternPainter extends CustomPainter {
  final double opacity;
  final Color color;

  _GridPatternPainter({required this.opacity, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha:opacity)
      ..strokeWidth = 0.5;

    const spacing = 40.0;

    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        paint,
      );
    }

    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ConnectionLinesPainter extends CustomPainter {
  final Color color;

  _ConnectionLinesPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final path = Path();

    // Draw curved connection lines
    path.moveTo(size.width * 0.25, size.height * 0.4);
    path.quadraticBezierTo(
      size.width * 0.5,
      size.height * 0.3,
      size.width * 0.75,
      size.height * 0.35,
    );

    path.moveTo(size.width * 0.5, size.height * 0.5);
    path.quadraticBezierTo(
      size.width * 0.4,
      size.height * 0.7,
      size.width * 0.5,
      size.height * 0.85,
    );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
