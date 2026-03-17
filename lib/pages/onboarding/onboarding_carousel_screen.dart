// lib/pages/onboarding/onboarding_carousel_screen.dart
import 'dart:math' as math;
import 'dart:ui';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/localization_service.dart';
import '../../services/onboarding_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/haptics.dart';
import '../../widgets/app_avatar.dart';

/// Clean 4-slide onboarding carousel
/// Slide 1: Meet Dóri (focus ONLY on the AI assistant)
/// Slide 2: Connect Device
/// Slide 3: Control with Motion (with app screenshot mock + active tone row)
/// Slide 4: Learn & Explore (with app screenshot mock)
class OnboardingCarouselScreen extends StatefulWidget {
  final String? returnTo;
  final String mode;

  const OnboardingCarouselScreen({
    super.key,
    this.returnTo,
    this.mode = 'guest',
  });

  @override
  State<OnboardingCarouselScreen> createState() =>
      _OnboardingCarouselScreenState();
}

class _OnboardingCarouselScreenState extends State<OnboardingCarouselScreen>
    with TickerProviderStateMixin {
  late PageController _pageController;
  int _currentPage = 0;
  bool _isTransitioning = false;

  // Wider max width to match other pages
  static const double _maxContentWidth = 500.0;

  // Fixed phone mock dimensions
  static const double _phoneWidth = 220.0;
  static const double _phoneHeight = 340.0;

  // Smooth animation controllers
  late AnimationController _pulseController;
  late AnimationController _floatController;
  late AnimationController _entranceController;
  late AnimationController _buttonController;

  // Entrance animations
  late Animation<double> _fadeIn;
  late Animation<Offset> _slideUp;

  @override
  void initState() {
    super.initState();
    _skipOnboardingIfAlreadyCompleted();
    _pageController = PageController();

    // Gentle pulse animation
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    // Floating animation
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat(reverse: true);

    // Entrance animation - smooth fade and slide
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _fadeIn = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
    );

    _slideUp = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
    ));

    // Button press animation
    _buttonController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );

    // Start entrance animation
    _entranceController.forward();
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
  void dispose() {
    _pageController.dispose();
    _pulseController.dispose();
    _floatController.dispose();
    _entranceController.dispose();
    _buttonController.dispose();
    super.dispose();
  }

  void _onPageChanged(int page) {
    if (_currentPage == page) return;
    setState(() => _currentPage = page);
    AppHaptics.light();
  }

  Future<void> _nextPage() async {
    if (_isTransitioning) return;

    // Smooth button press feedback
    _buttonController.forward().then((_) => _buttonController.reverse());
    AppHaptics.medium();

    if (_currentPage < 3) {
      setState(() => _isTransitioning = true);
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
      if (mounted) setState(() => _isTransitioning = false);
    } else {
      _completeOnboarding();
    }
  }

  Future<void> _previousPage() async {
    if (_isTransitioning || _currentPage <= 0) return;

    AppHaptics.light();
    setState(() => _isTransitioning = true);
    await _pageController.previousPage(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeInOutCubic,
    );
    if (mounted) setState(() => _isTransitioning = false);
  }

  void _skip() {
    if (_isTransitioning) return;
    AppHaptics.light();
    _completeOnboarding();
  }

  Future<void> _completeOnboarding() async {
    // Smooth exit animation
    await _entranceController.reverse();

    // Mark completed first so cache is updated before navigation.
    // Router redirect uses hasSeenOnboardingSync() — it must see completed so we don't get sent back to onboarding.
    await OnboardingService.markOnboardingCompleted();
    if (!mounted) return;

    // Canonical destination: always a valid path so redirect doesn't send back to landing/onboarding
    String destination = widget.returnTo ?? '/';
    if (destination.isEmpty || !destination.startsWith('/')) {
      destination = '/';
    }
    if (destination == '/home') destination = '/';
    if (!mounted) return;
    context.go(destination);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final screenSize = MediaQuery.of(context).size;
    final isCompact = screenSize.height < 700;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: AnimatedBuilder(
        animation: _entranceController,
        builder: (context, child) => FadeTransition(
          opacity: _fadeIn,
          child: SlideTransition(
            position: _slideUp,
            child: child,
          ),
        ),
        child: Stack(
          children: [
            // Subtle animated background
            _buildBackground(),

            SafeArea(
              child: Column(
                children: [
                  // Top bar with skip (hidden on last slide)
                  _buildTopBar(l10n),

                  // Page content with smooth transitions
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      onPageChanged: _onPageChanged,
                      physics: _isTransitioning
                          ? const NeverScrollableScrollPhysics()
                          : const BouncingScrollPhysics(
                              decelerationRate: ScrollDecelerationRate.fast,
                            ),
                      children: [
                        _buildSlide1MeetDori(isCompact, l10n),
                        _buildSlide2Connect(isCompact, l10n),
                        _buildSlide3Control(isCompact, l10n),
                        _buildSlide4Learn(isCompact, l10n),
                      ],
                    ),
                  ),

                  // Bottom navigation
                  _buildBottomSection(isCompact, l10n),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackground() {
    return AnimatedBuilder(
      animation: _floatController,
      builder: (context, _) {
        final offset = _floatController.value * 20 - 10;

        return Stack(
          children: [
            Container(color: const Color(0xFF0A0A0F)),

            // Soft gradient orb - top right
            Positioned(
              top: -100 + offset,
              right: -80,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppTheme.primaryColor.withValues(alpha:0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Soft gradient orb - bottom left
            Positioned(
              bottom: -100 - offset,
              left: -80,
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppTheme.accentPurple.withValues(alpha:0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Blur overlay
            Positioned.fill(
              child: IgnorePointer(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 60, sigmaY: 60),
                  child: Container(color: Colors.transparent),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTopBar(LocalizationService l10n) {
    final isLastSlide = _currentPage == 3;

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth + 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            // Hide skip on last slide (Get Started is there)
            AnimatedOpacity(
              opacity: isLastSlide ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              child: AnimatedScale(
                scale: isLastSlide ? 0.8 : 1.0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: IgnorePointer(
                  ignoring: isLastSlide,
                  child: _PressableButton(
                    onTap: _skip,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha:0.05),
                        borderRadius: BorderRadius.circular(20),
                        border:
                            Border.all(color: Colors.white.withValues(alpha:0.08)),
                      ),
                      child: Text(
                        l10n.tr('skip'),
                        style: AppTheme.bodySmall.copyWith(
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== SLIDE 1: MEET DÓRI ====================
  Widget _buildSlide1MeetDori(bool isCompact, LocalizationService l10n) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final glowIntensity = 0.3 + 0.2 * _pulseController.value;
        final scale = 1.0 + 0.02 * math.sin(_pulseController.value * math.pi);

        return _ScrollableSlideContent(
          isCompact: isCompact,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Title
                Text(
                  l10n.tr('meet_dori'),
                  style: TextStyle(
                    fontSize: isCompact ? 28 : 34,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                // Subtitle
                Text(
                  l10n.tr('your_ai_assistant'),
                  style: TextStyle(
                    fontSize: isCompact ? 15 : 17,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha:0.6),
                  ),
                  textAlign: TextAlign.center,
                ),

                SizedBox(height: isCompact ? 28 : 44),

                // Large Dóri avatar with glow
                Transform.scale(
                  scale: scale,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color:
                              AppTheme.primaryColor.withValues(alpha:glowIntensity),
                          blurRadius: 40,
                          spreadRadius: 10,
                        ),
                      ],
                    ),
                    child: const AppAvatar(
                      size: 130,
                      mood: AvatarMood.happy,
                    ),
                  ),
                ),

                SizedBox(height: isCompact ? 28 : 44),

                // Dóri's introduction message
                _DoriMessageCard(
                  message: l10n.tr('dori_welcome_message'),
                  isCompact: isCompact,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==================== SLIDE 2: CONNECT DEVICE ====================
  Widget _buildSlide2Connect(bool isCompact, LocalizationService l10n) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        return _ScrollableSlideContent(
          isCompact: isCompact,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Title
                Text(
                  l10n.tr('connect_your_device'),
                  style: TextStyle(
                    fontSize: isCompact ? 28 : 34,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                Text(
                  l10n.tr('slide2_subtitle'),
                  style: TextStyle(
                    fontSize: isCompact ? 15 : 17,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha:0.6),
                  ),
                  textAlign: TextAlign.center,
                ),

                SizedBox(height: isCompact ? 28 : 44),

                // Clean BLE icon with pulse rings
                SizedBox(
                  width: 200,
                  height: 200,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Outer pulse ring
                      Transform.scale(
                        scale: 1.0 + 0.3 * _pulseController.value,
                        child: Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppTheme.primaryColor.withValues(alpha:
                                  0.2 * (1 - _pulseController.value)),
                              width: 2,
                            ),
                          ),
                        ),
                      ),

                      // Inner ring
                      Transform.scale(
                        scale: 1.0 + 0.15 * _pulseController.value,
                        child: Container(
                          width: 120,
                          height: 120,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppTheme.primaryColor.withValues(alpha:
                                  0.3 * (1 - _pulseController.value * 0.5)),
                              width: 2,
                            ),
                          ),
                        ),
                      ),

                      // Center icon container
                      Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              AppTheme.primaryColor.withValues(alpha:0.2),
                              AppTheme.primaryColor.withValues(alpha:0.1),
                            ],
                          ),
                          border: Border.all(
                            color: AppTheme.primaryColor.withValues(alpha:0.4),
                            width: 2,
                          ),
                        ),
                        child: Icon(
                          Icons.bluetooth_rounded,
                          size: 36,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: isCompact ? 28 : 44),

                // Dóri explains
                _DoriMessageCard(
                  message: l10n.tr('dori_connect_message'),
                  isCompact: isCompact,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==================== SLIDE 3: CONTROL WITH MOTION ====================
  Widget _buildSlide3Control(bool isCompact, LocalizationService l10n) {
    return AnimatedBuilder(
      animation: _floatController,
      builder: (context, _) {
        return _ScrollableSlideContent(
          isCompact: isCompact,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Title
                Text(
                  l10n.tr('control_with_movement'),
                  style: TextStyle(
                    fontSize: isCompact ? 28 : 34,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                Text(
                  l10n.tr('slide3_subtitle'),
                  style: TextStyle(
                    fontSize: isCompact ? 15 : 17,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha:0.6),
                  ),
                  textAlign: TextAlign.center,
                ),

                SizedBox(height: isCompact ? 20 : 32),

                // App screenshot mock - Control Page with Active Tone Row
                _MockPhoneFrame(
                  width: _phoneWidth,
                  height: _phoneHeight,
                  child: _MockControlPage(animation: _floatController),
                ),

                SizedBox(height: isCompact ? 20 : 32),

                // Dóri explains
                _DoriMessageCard(
                  message: l10n.tr('dori_control_message'),
                  isCompact: isCompact,
                  accentColor: AppTheme.accentPurple,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==================== SLIDE 4: LEARN & EXPLORE ====================
  Widget _buildSlide4Learn(bool isCompact, LocalizationService l10n) {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        return _ScrollableSlideContent(
          isCompact: isCompact,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Title
                Text(
                  l10n.tr('learn_by_doing'),
                  style: TextStyle(
                    fontSize: isCompact ? 28 : 34,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                Text(
                  l10n.tr('slide4_subtitle'),
                  style: TextStyle(
                    fontSize: isCompact ? 15 : 17,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha:0.6),
                  ),
                  textAlign: TextAlign.center,
                ),

                SizedBox(height: isCompact ? 20 : 32),

                // App screenshot mock - Learn Page
                _MockPhoneFrame(
                  width: _phoneWidth,
                  height: _phoneHeight,
                  child: _MockLearnPage(animation: _pulseController),
                ),

                SizedBox(height: isCompact ? 20 : 32),

                // Dóri explains
                _DoriMessageCard(
                  message: l10n.tr('dori_learn_message'),
                  isCompact: isCompact,
                  accentColor: const Color(0xFF4ECDC4),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomSection(bool isCompact, LocalizationService l10n) {
    final isLastSlide = _currentPage == 3;
    final isFirstSlide = _currentPage == 0;

    return Container(
      padding: EdgeInsets.fromLTRB(24, 16, 24, isCompact ? 20 : 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxContentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Progress dots (center) with glow effect
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (index) {
                  final isActive = index == _currentPage;
                  final isPast = index < _currentPage;
                  return GestureDetector(
                    onTap: () {
                      if (index != _currentPage && !_isTransitioning) {
                        AppHaptics.light();
                        _pageController.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeInOutCubic,
                        );
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: isActive ? 28 : 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: isActive
                            ? AppTheme.primaryColor
                            : isPast
                                ? AppTheme.primaryColor.withValues(alpha:0.4)
                                : Colors.white.withValues(alpha:0.15),
                        borderRadius: BorderRadius.circular(5),
                        boxShadow: isActive
                            ? [
                                BoxShadow(
                                  color: AppTheme.primaryColor.withValues(alpha:0.5),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  );
                }),
              ),

              const SizedBox(height: 20),

              // Main Continue button - centered and prominent with press animation
              _PressableButton(
                onTap: _nextPage,
                scaleFactor: 0.97,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  decoration: BoxDecoration(
                    gradient: isLastSlide
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Color(0xFF4ECDC4),
                              Color(0xFF44A08D),
                            ],
                          )
                        : AppTheme.primaryGradient,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: (isLastSlide
                                ? const Color(0xFF4ECDC4)
                                : AppTheme.primaryColor)
                            .withValues(alpha:0.4),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.3),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: Text(
                          isLastSlide
                              ? l10n.tr('get_started')
                              : l10n.tr('continue'),
                          key: ValueKey(isLastSlide ? 'start' : 'continue'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: Icon(
                          isLastSlide
                              ? Icons.rocket_launch_rounded
                              : Icons.arrow_forward_rounded,
                          key: ValueKey(isLastSlide ? 'rocket' : 'arrow'),
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Back button - subtle, only shows after first slide
              AnimatedOpacity(
                opacity: isFirstSlide ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: AnimatedSlide(
                  offset: isFirstSlide ? const Offset(0, 0.5) : Offset.zero,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: IgnorePointer(
                    ignoring: isFirstSlide,
                    child: _PressableButton(
                      onTap: _previousPage,
                      scaleFactor: 0.95,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white.withValues(alpha:0.5),
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              l10n.tr('back'),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha:0.5),
                              ),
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
        ),
      ),
    );
  }
}

// ==================== SCROLLABLE SLIDE WITH FADE INDICATORS ====================
class _ScrollableSlideContent extends StatefulWidget {
  final Widget child;
  final bool isCompact;

  const _ScrollableSlideContent({
    required this.child,
    required this.isCompact,
  });

  @override
  State<_ScrollableSlideContent> createState() =>
      _ScrollableSlideContentState();
}

class _ScrollableSlideContentState extends State<_ScrollableSlideContent> {
  final ScrollController _scrollController = ScrollController();
  bool _showTopFade = false;
  bool _showBottomFade = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateFades);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFades());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateFades);
    _scrollController.dispose();
    super.dispose();
  }

  void _updateFades() {
    if (!_scrollController.hasClients) return;

    final position = _scrollController.position;
    final atTop = position.pixels <= 10;
    final atBottom = position.pixels >= position.maxScrollExtent - 10;
    final canScroll = position.maxScrollExtent > 0;

    setState(() {
      _showTopFade = canScroll && !atTop;
      _showBottomFade = canScroll && !atBottom;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: 24,
            vertical: widget.isCompact ? 12 : 20,
          ),
          child: Center(child: widget.child),
        ),

        // Top fade indicator
        if (_showTopFade)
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

        // Bottom fade indicator
        if (_showBottomFade)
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

// ==================== DÓRI MESSAGE CARD ====================
class _DoriMessageCard extends StatelessWidget {
  final String message;
  final bool isCompact;
  final Color? accentColor;

  const _DoriMessageCard({
    required this.message,
    required this.isCompact,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final color = accentColor ?? AppTheme.primaryColor;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        // More transparent, cleaner background
        color: const Color(0xFF14141F).withValues(alpha:0.7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha:0.15),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Small Dóri avatar
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha:0.3),
                  blurRadius: 12,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: const AppAvatar(
              size: 48,
              mood: AvatarMood.happy,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Name badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha:0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 12,
                        color: color,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Dóri',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Bigger, more visible text
                Text(
                  message,
                  style: TextStyle(
                    fontSize: isCompact ? 16 : 17,
                    fontWeight: FontWeight.w400,
                    height: 1.55,
                    color: Colors.white.withValues(alpha:0.9),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== MOCK PHONE FRAME ====================
class _MockPhoneFrame extends StatelessWidget {
  final Widget child;
  final double width;
  final double height;

  const _MockPhoneFrame({
    required this.child,
    required this.width,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A25),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha:0.1),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha:0.4),
            blurRadius: 30,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          children: [
            // Status bar mock
            Container(
              height: 28,
              color: const Color(0xFF0F0F15),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '9:41',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha:0.8),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(Icons.signal_cellular_4_bar,
                          size: 11, color: Colors.white.withValues(alpha:0.6)),
                      const SizedBox(width: 4),
                      Icon(Icons.wifi,
                          size: 11, color: Colors.white.withValues(alpha:0.6)),
                      const SizedBox(width: 4),
                      Icon(Icons.battery_full,
                          size: 11, color: Colors.white.withValues(alpha:0.6)),
                    ],
                  ),
                ],
              ),
            ),
            // Content
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

// ==================== MOCK CONTROL PAGE WITH TONE ROW ====================
class _MockControlPage extends StatelessWidget {
  final AnimationController animation;

  const _MockControlPage({required this.animation});

  // Tone names like in actual app
  static const List<String> _leftTones = ['C3', 'D3', 'E3', 'F3'];
  static const List<String> _rightTones = ['G4', 'A4', 'B4', 'C5'];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final wave = math.sin(animation.value * math.pi * 2);

        // Simulate active tone moving (0-3 index)
        final activeLeftIndex = ((animation.value * 4) % 4).floor();
        final activeRightIndex = (((animation.value + 0.5) * 4) % 4).floor();

        return Container(
          color: const Color(0xFF0A0A0F),
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: AppTheme.accentPurple.withValues(alpha:0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 13,
                      color: AppTheme.accentPurple,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Control',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha:0.9),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Active Tone Row - Left Side
              _MockToneRow(
                label: 'Left',
                tones: _leftTones,
                activeIndex: activeLeftIndex,
                accentColor: const Color(0xFF4A90FF),
              ),

              const SizedBox(height: 10),

              // Active Tone Row - Right Side
              _MockToneRow(
                label: 'Right',
                tones: _rightTones,
                activeIndex: activeRightIndex,
                accentColor: const Color(0xFF9F6BFF),
              ),

              const SizedBox(height: 12),

              // Waveform visualization
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF14141F),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(10, (i) {
                      final delay = i * 0.1;
                      final height = 16 +
                          50 *
                              ((math.sin((animation.value + delay) *
                                          math.pi *
                                          2) +
                                      1) /
                                  2);
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 100),
                        width: 8,
                        height: height,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              AppTheme.primaryColor,
                              AppTheme.accentPurple,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // Volume slider mock
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF14141F),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Volume',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha:0.5),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha:0.1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: 0.3 + 0.4 * ((wave + 1) / 2),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: AppTheme.primaryGradient,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ==================== MOCK TONE ROW ====================
class _MockToneRow extends StatelessWidget {
  final String label;
  final List<String> tones;
  final int activeIndex;
  final Color accentColor;

  const _MockToneRow({
    required this.label,
    required this.tones,
    required this.activeIndex,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
              color: Colors.white.withValues(alpha:0.5),
            ),
          ),
        ),
        // Tone badges
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(tones.length, (i) {
            final isActive = i == activeIndex;
            final isPlaying = i == activeIndex;

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 36,
                height: 44,
                decoration: BoxDecoration(
                  color: isPlaying
                      ? accentColor.withValues(alpha:0.2)
                      : (isActive
                          ? accentColor.withValues(alpha:0.1)
                          : Colors.white.withValues(alpha:0.04)),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isPlaying
                        ? accentColor
                        : (isActive
                            ? accentColor.withValues(alpha:0.5)
                            : Colors.white.withValues(alpha:0.1)),
                    width: isPlaying ? 2 : 1,
                  ),
                  boxShadow: isPlaying
                      ? [
                          BoxShadow(
                            color: accentColor.withValues(alpha:0.3),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: Text(
                    tones[i],
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isPlaying
                          ? accentColor
                          : (isActive
                              ? Colors.white.withValues(alpha:0.9)
                              : Colors.white.withValues(alpha:0.5)),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

// ==================== MOCK LEARN PAGE ====================
class _MockLearnPage extends StatelessWidget {
  final AnimationController animation;

  const _MockLearnPage({required this.animation});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return Container(
          color: const Color(0xFF0A0A0F),
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4ECDC4).withValues(alpha:0.2),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(
                      Icons.school_rounded,
                      size: 15,
                      color: Color(0xFF4ECDC4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Learn',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha:0.9),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Lesson cards
              Expanded(
                child: Column(
                  children: [
                    _MockLessonCard(
                      title: 'Sound Waves',
                      progress: 0.8,
                      color: AppTheme.primaryColor,
                      icon: Icons.music_note_rounded,
                      animation: animation,
                      delay: 0,
                    ),
                    const SizedBox(height: 10),
                    _MockLessonCard(
                      title: 'Frequency',
                      progress: 0.5,
                      color: AppTheme.accentPurple,
                      icon: Icons.waves_rounded,
                      animation: animation,
                      delay: 0.2,
                    ),
                    const SizedBox(height: 10),
                    _MockLessonCard(
                      title: 'Sensors',
                      progress: 0.2,
                      color: const Color(0xFF4ECDC4),
                      icon: Icons.sensors_rounded,
                      animation: animation,
                      delay: 0.4,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MockLessonCard extends StatelessWidget {
  final String title;
  final double progress;
  final Color color;
  final IconData icon;
  final AnimationController animation;
  final double delay;

  const _MockLessonCard({
    required this.title,
    required this.progress,
    required this.color,
    required this.icon,
    required this.animation,
    required this.delay,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final pulse = math.sin((animation.value + delay) * math.pi * 2);
        final scale = 1.0 + 0.02 * pulse;

        return Transform.scale(
          scale: scale,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha:0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: color.withValues(alpha:0.2),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha:0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha:0.9),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha:0.1),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: progress,
                          child: Container(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ==================== PRESSABLE BUTTON WITH SMOOTH ANIMATION ====================
class _PressableButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double scaleFactor;

  const _PressableButton({
    required this.child,
    required this.onTap,
    this.scaleFactor = 0.95,
  });

  @override
  State<_PressableButton> createState() => _PressableButtonState();
}

class _PressableButtonState extends State<_PressableButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scaleFactor,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    ));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    if (!_isPressed) {
      _isPressed = true;
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails details) {
    if (_isPressed) {
      _isPressed = false;
      _controller.reverse();
      widget.onTap();
    }
  }

  void _onTapCancel() {
    if (_isPressed) {
      _isPressed = false;
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}
