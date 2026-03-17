// lib/pages/learn/exercises/build_steamflow_exercise_page.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';
import 'dart:math' as math;
import '../../../models/tone_configuration.dart';
import '../../../services/tone_range_service.dart';
import '../../../services/localization_service.dart';
import '../../../services/learning_progress_service.dart';
import '../../../utils/haptics.dart';

/// Redesigned Build STEAMflow Exercise Page
/// Clean, professional, smooth user experience
///
/// Flow:
/// 1. Welcome slide - what STEAMflow is
/// 2. Layout slide - tone arrangement
/// 3. Dimensions slide - size recommendations
/// 4. Materials slide - what to build with
/// 5. Summary & Go slide - recap and start building
///
/// After slides: Optional tone width configuration
class BuildSteamflowExercisePage extends StatefulWidget {
  final VoidCallback onBack;
  final String? initialSlide;

  const BuildSteamflowExercisePage({
    super.key,
    required this.onBack,
    this.initialSlide,
  });

  @override
  State<BuildSteamflowExercisePage> createState() =>
      _BuildSteamflowExercisePageState();
}

class _BuildSteamflowExercisePageState extends State<BuildSteamflowExercisePage>
    with TickerProviderStateMixin {
  // Phase state: 0 = intro questions, 1 = guide slides
  int _phase = 0;
  int _introStep = 0; // 0 = hardware question, 1 = build method question

  // Page state
  late PageController _pageController;
  int _currentPage = 0;

  // Total guide pages
  static const int _totalPages = 5;

  // Tone configuration state
  ToneConfiguration _toneConfig = ToneConfiguration();
  StreamSubscription<ToneConfiguration>? _configSub;

  // Animation controllers
  late AnimationController _pulseController;
  late AnimationController _waveController;
  late AnimationController _floatController;

  @override
  void initState() {
    super.initState();
    _parseInitialSlide();

    _pageController = PageController(initialPage: _currentPage);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    )..repeat();

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat(reverse: true);

    // Initialize tone configuration
    _toneConfig = ToneRangeService.instance.configuration;
    _configSub = ToneRangeService.instance.configurationStream.listen((config) {
      if (mounted) setState(() => _toneConfig = config);
    });
  }

  void _parseInitialSlide() {
    final slide = widget.initialSlide;
    if (slide == null || slide.isEmpty) return;

    // If we have a slide number, skip intro and go directly to slides
    final pageNum = int.tryParse(slide);
    if (pageNum != null && pageNum >= 1 && pageNum <= _totalPages) {
      _phase = 1;
      _currentPage = pageNum - 1;
    }
  }

  void _updateUrl() {
    if (!mounted) return;

    String newPath = '/learn/intermediate/build_steamflow';
    if (_phase == 1 && _currentPage > 0) {
      newPath = '$newPath/${_currentPage + 1}';
    }

    final currentPath = GoRouterState.of(context).uri.path;
    if (currentPath != newPath) {
      context.go(newPath);
    }
  }

  @override
  void dispose() {
    _configSub?.cancel();
    _pageController.dispose();
    _pulseController.dispose();
    _waveController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (_phase == 1) {
      if (_currentPage > 0) {
        _pageController.previousPage(
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutQuart,
        );
      } else {
        // Go back to intro
        setState(() {
          _phase = 0;
          _introStep = 1;
        });
      }
    } else if (_phase == 0) {
      if (_introStep > 0) {
        setState(() => _introStep--);
      } else {
        widget.onBack();
      }
    }
  }

  void _goToNextPage() {
    if (_currentPage < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutQuart,
      );
    } else {
      // Last page - show configuration bottom sheet
      _showConfigBottomSheet();
    }
  }

  void _showConfigBottomSheet() {
    final l10n = LocalizationService.instance;
    int leftWidth = (_toneConfig.getWidth('C3')).round().clamp(1, 15);
    int rightWidth = (_toneConfig.getWidth('C4')).round().clamp(1, 15);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            decoration: const BoxDecoration(
              color: Color(0xFF1A1A1A),
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Drag handle
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.tr('configure_your_tones'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              leftWidth = 5;
                              rightWidth = 5;
                            });
                            AppHaptics.light();
                          },
                          child: Text(
                            l10n.tr('reset'),
                            style: const TextStyle(
                              color: Color(0xFF9F6BFF),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Subtitle
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      l10n.tr('config_info_text'),
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Two pickers side by side
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        // Left tones picker
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                l10n.tr('left_side_tones'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF9F6BFF),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                height: 150,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: CupertinoPicker(
                                  itemExtent: 40,
                                  scrollController: FixedExtentScrollController(
                                    initialItem: leftWidth - 1,
                                  ),
                                  onSelectedItemChanged: (index) {
                                    setSheetState(() => leftWidth = index + 1);
                                    AppHaptics.selection();
                                  },
                                  children: List.generate(
                                    15,
                                    (i) => Center(
                                      child: Text(
                                        '${i + 1} cm',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 16),

                        // Right tones picker
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                l10n.tr('right_side_tones'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF4A90FF),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                height: 150,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: CupertinoPicker(
                                  itemExtent: 40,
                                  scrollController: FixedExtentScrollController(
                                    initialItem: rightWidth - 1,
                                  ),
                                  onSelectedItemChanged: (index) {
                                    setSheetState(() => rightWidth = index + 1);
                                    AppHaptics.selection();
                                  },
                                  children: List.generate(
                                    15,
                                    (i) => Center(
                                      child: Text(
                                        '${i + 1} cm',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                        ),
                                      ),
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

                  const SizedBox(height: 24),

                  // Buttons
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                    child: Row(
                      children: [
                        // Skip button
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              Navigator.pop(context);
                              _finishExercise();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white70,
                              side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.2)),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(l10n.tr('skip')),
                          ),
                        ),

                        const SizedBox(width: 12),

                        // Save button
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: () {
                              // Save configuration
                              _saveConfiguration(
                                  leftWidth.toDouble(), rightWidth.toDouble());
                              Navigator.pop(context);
                              _finishExercise();
                            },
                            icon: const Icon(Icons.check_rounded, size: 20),
                            label: Text(l10n.tr('save')),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF4CAF50),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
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
      ),
    );
  }

  void _saveConfiguration(double leftWidth, double rightWidth) {
    // Set all left tones to the same width
    for (final tone in ToneConfiguration.leftTones) {
      ToneRangeService.instance.setToneWidth(tone, leftWidth);
    }
    // Set all right tones to the same width
    for (final tone in ToneConfiguration.rightTones) {
      ToneRangeService.instance.setToneWidth(tone, rightWidth);
    }
    AppHaptics.success();
  }

  void _finishExercise() {
    LearningProgressService.instance.completeExercise(
      exerciseId: 'build_steamflow',
      levelId: 'intermediate',
    );
    AppHaptics.success();
    widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;
    final hasBottomNavbar = bottomPadding > 0 ||
        screenHeight < 800 ||
        (screenWidth < 600 && screenHeight < 1000);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        bottom: false,
        child: _phase == 0
            ? _buildIntroView(hasBottomNavbar)
            : _buildGuideView(hasBottomNavbar),
      ),
    );
  }

  // ============================================================
  // INTRO VIEW - Initial Questions
  // ============================================================

  Widget _buildIntroView(bool hasBottomNavbar) {
    final l10n = LocalizationService.instance;
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final bottomPadding =
        hasBottomNavbar ? 90.0 + safeBottom : math.max(24.0, safeBottom + 16);

    return Column(
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
          child: Row(
            children: [
              IconButton(
                icon:
                    const Icon(Icons.arrow_back_rounded, color: Colors.white70),
                onPressed: _handleBack,
              ),
              const SizedBox(width: 8),
              Text(
                l10n.tr('build_steamflow'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),

        // Content with max width
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                switchInCurve: Curves.easeOutQuart,
                switchOutCurve: Curves.easeInQuart,
                transitionBuilder: (child, animation) {
                  final offsetAnimation = Tween<Offset>(
                    begin: const Offset(0.08, 0),
                    end: Offset.zero,
                  ).animate(CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutQuart,
                  ));
                  final scaleAnimation = Tween<double>(
                    begin: 0.95,
                    end: 1.0,
                  ).animate(CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutQuart,
                  ));
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: offsetAnimation,
                      child: ScaleTransition(
                        scale: scaleAnimation,
                        child: child,
                      ),
                    ),
                  );
                },
                child: _introStep == 0
                    ? _buildHardwareQuestion(l10n)
                    : _buildMethodQuestion(l10n),
              ),
            ),
          ),
        ),

        // Bottom padding
        SizedBox(height: bottomPadding),
      ],
    );
  }

  Widget _buildHardwareQuestion(LocalizationService l10n) {
    return SingleChildScrollView(
      key: const ValueKey('hardware'),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 20),

          // Animation
          Container(
            height: 180,
            margin: const EdgeInsets.only(bottom: 32),
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return CustomPaint(
                  painter: _SensorUnitPainter(pulse: _pulseController.value),
                  size: Size.infinite,
                );
              },
            ),
          ),

          // Title
          Text(
            l10n.tr('build_intro_hardware_title'),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),

          // Description
          Text(
            l10n.tr('build_intro_hardware_desc'),
            style: TextStyle(
              fontSize: 15,
              height: 1.6,
              color: Colors.white.withValues(alpha:0.7),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // Options
          _buildOptionCard(
            title: l10n.tr('build_intro_hardware_yes'),
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF4CAF50),
            isEnabled: true,
            onTap: () {
              AppHaptics.selection();
              setState(() => _introStep = 1);
            },
          ),
          const SizedBox(height: 12),
          _buildOptionCard(
            title: l10n.tr('build_intro_hardware_no'),
            subtitle: l10n.tr('build_intro_hardware_no_desc'),
            icon: Icons.timer_outlined,
            color: Colors.white.withValues(alpha:0.3),
            isEnabled: false,
            onTap: null,
          ),
        ],
      ),
    );
  }

  Widget _buildMethodQuestion(LocalizationService l10n) {
    return SingleChildScrollView(
      key: const ValueKey('method'),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 20),

          // Animation
          Container(
            height: 180,
            margin: const EdgeInsets.only(bottom: 32),
            child: AnimatedBuilder(
              animation: _waveController,
              builder: (context, child) {
                return CustomPaint(
                  painter:
                      _BuildMethodsPainter(progress: _waveController.value),
                  size: Size.infinite,
                );
              },
            ),
          ),

          // Title
          Text(
            l10n.tr('build_intro_method_title'),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),

          // Description
          Text(
            l10n.tr('build_intro_method_desc'),
            style: TextStyle(
              fontSize: 15,
              height: 1.6,
              color: Colors.white.withValues(alpha:0.7),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // Options
          _buildOptionCard(
            title: l10n.tr('build_intro_method_own'),
            subtitle: l10n.tr('build_intro_method_own_desc'),
            icon: Icons.handyman_rounded,
            color: const Color(0xFF9F6BFF),
            isEnabled: true,
            onTap: () {
              AppHaptics.selection();
              setState(() => _phase = 1);
              _updateUrl();
            },
          ),
          const SizedBox(height: 12),
          _buildOptionCard(
            title: l10n.tr('build_intro_method_3d'),
            subtitle: l10n.tr('build_intro_method_3d_desc'),
            icon: Icons.view_in_ar_rounded,
            color: Colors.white.withValues(alpha:0.3),
            isEnabled: false,
            onTap: null,
          ),
          const SizedBox(height: 12),
          _buildOptionCard(
            title: l10n.tr('build_intro_method_prebuilt'),
            subtitle: l10n.tr('build_intro_method_prebuilt_desc'),
            icon: Icons.inventory_2_rounded,
            color: Colors.white.withValues(alpha:0.3),
            isEnabled: false,
            onTap: null,
          ),
        ],
      ),
    );
  }

  Widget _buildOptionCard({
    required String title,
    String? subtitle,
    required IconData icon,
    required Color color,
    required bool isEnabled,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: isEnabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isEnabled
              ? color.withValues(alpha:0.15)
              : Colors.white.withValues(alpha:0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isEnabled
                ? color.withValues(alpha:0.4)
                : Colors.white.withValues(alpha:0.1),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha:isEnabled ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isEnabled
                          ? Colors.white
                          : Colors.white.withValues(alpha:0.5),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha:isEnabled ? 0.6 : 0.4),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (isEnabled)
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: color,
                size: 18,
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha:0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  l10n.tr('coming_soon_label'),
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha:0.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  LocalizationService get l10n => LocalizationService.instance;

  // ============================================================
  // GUIDE VIEW
  // ============================================================

  Widget _buildGuideView(bool hasBottomNavbar) {
    final l10n = LocalizationService.instance;
    final safeBottom = MediaQuery.of(context).padding.bottom;
    final bottomPadding =
        hasBottomNavbar ? 90.0 + safeBottom : math.max(24.0, safeBottom + 16);

    return Column(
      children: [
        // Minimal header
        _buildMinimalHeader(),

        // Animated progress indicator
        _buildAnimatedProgressBar(),

        // Page content with custom smooth transitions
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            onPageChanged: (index) {
              setState(() => _currentPage = index);
              _updateUrl();
            },
            itemCount: _totalPages,
            itemBuilder: (context, index) {
              return AnimatedBuilder(
                animation: _pageController,
                builder: (context, child) {
                  double value = 1.0;
                  if (_pageController.position.haveDimensions) {
                    value = _pageController.page! - index;
                    value = (1 - (value.abs() * 0.3)).clamp(0.0, 1.0);
                  }
                  return Opacity(
                    opacity: value.clamp(0.5, 1.0),
                    child: Transform.scale(
                      scale: value.clamp(0.92, 1.0),
                      child: child,
                    ),
                  );
                },
                child: _buildPageForIndex(index),
              );
            },
          ),
        ),

        // Navigation bar
        _buildNavigationBar(bottomPadding, l10n),
      ],
    );
  }

  Widget _buildMinimalHeader() {
    final l10n = LocalizationService.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white70),
            onPressed: _handleBack,
          ),
          const SizedBox(width: 8),
          Text(
            l10n.tr('build_steamflow'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const Spacer(),
          // Page counter
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha:0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${_currentPage + 1} / $_totalPages',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha:0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimatedProgressBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: TweenAnimationBuilder<double>(
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          tween: Tween<double>(
            begin: (_currentPage) / _totalPages,
            end: (_currentPage + 1) / _totalPages,
          ),
          builder: (context, value, child) {
            return Stack(
              children: [
                // Background
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha:0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                // Animated fill
                FractionallySizedBox(
                  widthFactor: value,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF7C3AED), Color(0xFF9F6BFF), Color(0xFFB794F6)],
                      ),
                      borderRadius: BorderRadius.circular(4),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF9F6BFF).withValues(alpha:0.4),
                          blurRadius: 8,
                          offset: const Offset(0, 0),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPageForIndex(int index) {
    switch (index) {
      case 0:
        return _buildWelcomePage();
      case 1:
        return _buildLayoutPage();
      case 2:
        return _buildDimensionsPage();
      case 3:
        return _buildMaterialsPage();
      case 4:
        return _buildSummaryPage();
      default:
        return const SizedBox();
    }
  }

  Widget _buildNavigationBar(double bottomPadding, LocalizationService l10n) {
    final isLastPage = _currentPage == _totalPages - 1;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottomPadding),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF0A0A0A).withValues(alpha:0.0),
            const Color(0xFF0A0A0A),
          ],
          stops: const [0.0, 0.3],
        ),
      ),
      child: Row(
        children: [
          // Skip / Back button
          if (_currentPage > 0)
            TextButton.icon(
              onPressed: () => _pageController.previousPage(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeOutCubic,
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: Text(l10n.tr('back')),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white60,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            )
          else
            const SizedBox(width: 100),

          const Spacer(),

          // Next / Configure button
          FilledButton.icon(
            onPressed: _goToNextPage,
            icon: Icon(
              isLastPage ? Icons.tune_rounded : Icons.arrow_forward_rounded,
              size: 20,
            ),
            label: Text(
              isLastPage ? l10n.tr('configure_tones_short') : l10n.tr('next'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF9F6BFF),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PAGE 1: WELCOME
  // ============================================================

  Widget _buildWelcomePage() {
    final l10n = LocalizationService.instance;

    return _buildPageLayout(
      animation: _WelcomeAnimation(
        pulseController: _pulseController,
        waveController: _waveController,
      ),
      title: l10n.tr('build_welcome_title'),
      content: l10n.tr('build_welcome_desc'),
    );
  }

  // ============================================================
  // PAGE 2: LAYOUT
  // ============================================================

  Widget _buildLayoutPage() {
    final l10n = LocalizationService.instance;

    return _buildPageLayout(
      animation: _LayoutAnimation(
        waveController: _waveController,
        leftLabel: l10n.tr('build_anim_octave_3'),
        rightLabel: l10n.tr('build_anim_octave_4'),
      ),
      title: l10n.tr('build_layout_title'),
      content: l10n.tr('build_layout_desc'),
    );
  }

  // ============================================================
  // PAGE 3: DIMENSIONS
  // ============================================================

  Widget _buildDimensionsPage() {
    final l10n = LocalizationService.instance;

    return _buildPageLayout(
      animation: _DimensionsAnimation(
        floatController: _floatController,
        widthLabel: l10n.tr('build_anim_5cm'),
        depthLabel: l10n.tr('build_anim_15cm_depth'),
        totalLabel: l10n.tr('build_anim_tones_per_side'),
      ),
      title: l10n.tr('build_dimensions_title'),
      content: l10n.tr('build_dimensions_desc'),
    );
  }

  // ============================================================
  // PAGE 4: MATERIALS
  // ============================================================

  Widget _buildMaterialsPage() {
    final l10n = LocalizationService.instance;

    return _buildPageLayout(
      animation: _MaterialsAnimation(
        waveController: _waveController,
      ),
      title: l10n.tr('build_materials_title'),
      content: l10n.tr('build_materials_desc'),
      showMaterialChips: true,
    );
  }

  // ============================================================
  // PAGE 5: SUMMARY
  // ============================================================

  Widget _buildSummaryPage() {
    final l10n = LocalizationService.instance;

    return _buildPageLayout(
      animation: _SummaryAnimation(
        pulseController: _pulseController,
        waveController: _waveController,
      ),
      title: l10n.tr('build_summary_title'),
      content: l10n.tr('build_summary_desc'),
      isSummary: true,
    );
  }

  // ============================================================
  // SHARED PAGE LAYOUT
  // ============================================================

  Widget _buildPageLayout({
    required Widget animation,
    required String title,
    required String content,
    bool showMaterialChips = false,
    bool isSummary = false,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 600;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 48 : 24,
            vertical: 16,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.maxHeight - 32,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Animation area with subtle entrance
                TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  tween: Tween(begin: 0.0, end: 1.0),
                  builder: (context, value, child) {
                    return Transform.translate(
                      offset: Offset(0, 20 * (1 - value)),
                      child: Opacity(
                        opacity: value,
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    height: isWide ? 280 : 220,
                    margin: const EdgeInsets.only(bottom: 32),
                    child: animation,
                  ),
                ),

                // Title with staggered entrance
                TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  tween: Tween(begin: 0.0, end: 1.0),
                  builder: (context, value, child) {
                    return Transform.translate(
                      offset: Offset(0, 15 * (1 - value)),
                      child: Opacity(
                        opacity: value,
                        child: child,
                      ),
                    );
                  },
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: isWide ? 28 : 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.2,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),

                // Content with staggered entrance
                TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 550),
                  curve: Curves.easeOutCubic,
                  tween: Tween(begin: 0.0, end: 1.0),
                  builder: (context, value, child) {
                    return Transform.translate(
                      offset: Offset(0, 12 * (1 - value)),
                      child: Opacity(
                        opacity: value,
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: Text(
                      content,
                      style: TextStyle(
                        fontSize: isWide ? 16 : 15,
                        height: 1.6,
                        color: Colors.white.withValues(alpha:0.75),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),

                // Material chips (only on materials page)
                if (showMaterialChips) ...[
                  const SizedBox(height: 24),
                  _buildMaterialChips(),
                ],

                // Summary checklist
                if (isSummary) ...[
                  const SizedBox(height: 24),
                  _buildSummaryChecklist(),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMaterialChips() {
    final materials = [
      ('🧱', 'LEGO'),
      ('🪵', 'Wood'),
      ('📦', 'Cardboard'),
      ('🖨️', '3D Print'),
      ('🧵', 'Fabric'),
    ];

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: materials
          .map((m) => Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha:0.06),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withValues(alpha:0.1)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(m.$1, style: const TextStyle(fontSize: 16)),
                    const SizedBox(width: 6),
                    Text(
                      m.$2,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha:0.8),
                      ),
                    ),
                  ],
                ),
              ))
          .toList(),
    );
  }

  Widget _buildSummaryChecklist() {
    final l10n = LocalizationService.instance;
    final items = [
      l10n.tr('build_check_1'),
      l10n.tr('build_check_2'),
      l10n.tr('build_check_3'),
      l10n.tr('build_check_4'),
    ];

    return Container(
      constraints: const BoxConstraints(maxWidth: 400),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF9F6BFF).withValues(alpha:0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF9F6BFF).withValues(alpha:0.3)),
      ),
      child: Column(
        children: items
            .map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF9F6BFF),
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha:0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }
}

// ============================================================
// INTRO ANIMATION PAINTERS
// ============================================================

/// Paints the sensor unit for hardware question
class _SensorUnitPainter extends CustomPainter {
  final double pulse;

  _SensorUnitPainter({required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Pulsing glow
    for (int i = 3; i >= 0; i--) {
      final radius = 50.0 + i * 15 + pulse * 8;
      canvas.drawCircle(
        Offset(centerX, centerY),
        radius,
        Paint()..color = const Color(0xFF4CAF50).withValues(alpha:0.1 - i * 0.02),
      );
    }

    // Main box (sensor unit)
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(centerX, centerY), width: 80, height: 100),
      const Radius.circular(12),
    );
    canvas.drawRRect(boxRect, Paint()..color = const Color(0xFF64748B));

    // Screen/display area
    final screenRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: Offset(centerX, centerY - 15), width: 50, height: 30),
      const Radius.circular(4),
    );
    canvas.drawRRect(screenRect, Paint()..color = const Color(0xFF1E293B));

    // Sensors (two circles)
    canvas.drawCircle(
      Offset(centerX - 15, centerY + 25),
      10,
      Paint()..color = const Color(0xFF4CAF50).withValues(alpha:0.8 + pulse * 0.2),
    );
    canvas.drawCircle(
      Offset(centerX + 15, centerY + 25),
      10,
      Paint()..color = const Color(0xFF4A90FF).withValues(alpha:0.8 + pulse * 0.2),
    );

    // Connection cables hint
    final cablePaint = Paint()
      ..color = Colors.white.withValues(alpha:0.3)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(centerX, centerY + 50),
      Offset(centerX, centerY + 70),
      cablePaint,
    );

    // Label
    final textPainter = TextPainter(
      text: const TextSpan(
        text: '🔌',
        style: TextStyle(fontSize: 20),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(canvas, Offset(centerX - 10, centerY + 65));
  }

  @override
  bool shouldRepaint(covariant _SensorUnitPainter oldDelegate) =>
      oldDelegate.pulse != pulse;
}

/// Paints build method options
class _BuildMethodsPainter extends CustomPainter {
  final double progress;

  _BuildMethodsPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Show different materials floating
    final materials = [
      ('🧱', const Color(0xFFE57373), -60.0, -20.0),
      ('🪵', const Color(0xFFBCAAA4), 0.0, -40.0),
      ('📦', const Color(0xFFFFCC80), 60.0, -20.0),
      ('🔧', const Color(0xFF90CAF9), -40.0, 30.0),
      ('✂️', const Color(0xFFCE93D8), 40.0, 30.0),
    ];

    for (int i = 0; i < materials.length; i++) {
      final m = materials[i];
      final floatOffset = math.sin((progress + i * 0.2) * 2 * math.pi) * 8;

      final x = centerX + m.$3;
      final y = centerY + m.$4 + floatOffset;

      // Background circle
      canvas.drawCircle(
        Offset(x, y),
        28,
        Paint()..color = m.$2.withValues(alpha:0.2),
      );

      // Emoji
      final textPainter = TextPainter(
        text: TextSpan(
          text: m.$1,
          style: const TextStyle(fontSize: 24),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(x - 12, y - 12));
    }
  }

  @override
  bool shouldRepaint(covariant _BuildMethodsPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

// ============================================================
// ANIMATION WIDGETS
// ============================================================

/// Welcome animation - pulsing STEAMflow icon
class _WelcomeAnimation extends StatelessWidget {
  final AnimationController pulseController;
  final AnimationController waveController;

  const _WelcomeAnimation({
    required this.pulseController,
    required this.waveController,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([pulseController, waveController]),
      builder: (context, child) {
        return CustomPaint(
          painter: _WelcomePainter(
            pulse: pulseController.value,
            wave: waveController.value,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _WelcomePainter extends CustomPainter {
  final double pulse;
  final double wave;

  _WelcomePainter({required this.pulse, required this.wave});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Draw pulsing circles
    for (int i = 3; i >= 0; i--) {
      final radius = 60.0 + i * 25 + pulse * 10;
      final opacity = (0.15 - i * 0.03) * (1 - pulse * 0.3);
      canvas.drawCircle(
        Offset(centerX, centerY),
        radius,
        Paint()..color = const Color(0xFF9F6BFF).withValues(alpha:opacity),
      );
    }

    // Draw STEAMflow instrument silhouette
    _drawInstrument(canvas, centerX, centerY, pulse);

    // Draw floating music notes
    _drawMusicNotes(canvas, size, wave);
  }

  void _drawInstrument(Canvas canvas, double cx, double cy, double pulse) {
    final scale = 0.95 + pulse * 0.05;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(scale);
    canvas.translate(-cx, -cy);

    // Left wing
    final leftWing = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - 120, cy - 20, 90, 40),
      const Radius.circular(6),
    );
    canvas.drawRRect(
        leftWing, Paint()..color = const Color(0xFF9F6BFF).withValues(alpha:0.4));

    // Right wing
    final rightWing = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx + 30, cy - 20, 90, 40),
      const Radius.circular(6),
    );
    canvas.drawRRect(
        rightWing, Paint()..color = const Color(0xFF4A90FF).withValues(alpha:0.4));

    // Center sensor unit
    final center = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - 20, cy - 30, 40, 60),
      const Radius.circular(8),
    );
    canvas.drawRRect(center, Paint()..color = const Color(0xFF64748B));

    // Sensor glow
    canvas.drawCircle(
      Offset(cx, cy + 5),
      8,
      Paint()..color = const Color(0xFF4CAF50).withValues(alpha:0.5 + pulse * 0.3),
    );

    canvas.restore();
  }

  void _drawMusicNotes(Canvas canvas, Size size, double wave) {
    final positions = [
      Offset(size.width * 0.15, size.height * 0.3),
      Offset(size.width * 0.85, size.height * 0.25),
      Offset(size.width * 0.2, size.height * 0.7),
      Offset(size.width * 0.8, size.height * 0.75),
    ];

    for (int i = 0; i < positions.length; i++) {
      final offset = math.sin((wave + i * 0.25) * 2 * math.pi) * 8;
      final opacity = 0.3 + math.sin((wave + i * 0.3) * 2 * math.pi) * 0.15;

      final textPainter = TextPainter(
        text: TextSpan(
          text: '♪',
          style: TextStyle(
            fontSize: 20,
            color: const Color(0xFF9F6BFF).withValues(alpha:opacity),
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(canvas, positions[i] + Offset(0, offset));
    }
  }

  @override
  bool shouldRepaint(covariant _WelcomePainter oldDelegate) =>
      oldDelegate.pulse != pulse || oldDelegate.wave != wave;
}

/// Layout animation - shows tone arrangement
class _LayoutAnimation extends StatelessWidget {
  final AnimationController waveController;
  final String leftLabel;
  final String rightLabel;

  const _LayoutAnimation({
    required this.waveController,
    required this.leftLabel,
    required this.rightLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: waveController,
      builder: (context, child) {
        final eased =
            Curves.easeInOutSine.transform(waveController.value.clamp(0, 1));
        return CustomPaint(
          painter: _LayoutPainter(
            progress: eased,
            leftLabel: leftLabel,
            rightLabel: rightLabel,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _LayoutPainter extends CustomPainter {
  final double progress;
  final String leftLabel;
  final String rightLabel;

  static const leftTones = ['C3', 'D3', 'E3', 'F3', 'G3', 'A3', 'H3'];
  static const rightTones = ['C4', 'D4', 'E4', 'F4', 'G4', 'A4', 'H4'];

  _LayoutPainter({
    required this.progress,
    required this.leftLabel,
    required this.rightLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2 + 8;

    // Base sizing tuned to the real device look
    const baseModuleW = 30.0;
    const baseModuleH = 54.0;
    const baseGap = 2.0;
    const baseSensorW = 46.0;
    const baseSensorH = 76.0;
    const baseFramePad = 6.0;

    final baseLeftWidth = baseModuleW * 7 + baseGap * 6;
    final baseRightWidth = baseModuleW * 7 + baseGap * 6;
    final baseTotalWidth =
        baseLeftWidth + baseRightWidth + baseSensorW + baseGap * 2;
    final baseTotalHeight = baseModuleH + baseFramePad * 2;

    final scale = math.min(
      (size.width * 0.92) / (baseTotalWidth + baseFramePad * 2),
      (size.height * 0.7) / (baseTotalHeight + 16),
    );

    final moduleW = baseModuleW * scale;
    final moduleH = baseModuleH * scale;
    final gap = baseGap * scale;
    final sensorW = baseSensorW * scale;
    final sensorH = baseSensorH * scale;
    final framePad = baseFramePad * scale;

    final leftWidth = moduleW * 7 + gap * 6;
    final rightWidth = moduleW * 7 + gap * 6;
    final totalWidth = leftWidth + sensorW + rightWidth + gap * 2;

    final startX = centerX - totalWidth / 2;
    final topY = centerY - moduleH / 2;

    const totalModules = 14;
    final revealProgress = progress * (totalModules + 1);
    final highlightIdx = ((progress * totalModules) % totalModules).floor();

    // Colors approximating the real device
    const frameLight = Color(0xFFD2D6DC);
    const frameDark = Color(0xFF9CA3AF);
    const keyFill = Color(0xFFC2C8CF);
    const keyBorder = Color(0xFF8B939E);
    const keyInner = Color(0xFFB5BBC3);
    const textColor = Color(0xFF3B3F45);
    const sensorBody = Color(0xFFB0B6BE);
    const sensorBorder = Color(0xFF7A828D);

    // ===== OUTER FRAME =====
    final frameRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        startX - framePad,
        topY - framePad,
        totalWidth + framePad * 2,
        moduleH + framePad * 2,
      ),
      Radius.circular(8 * scale),
    );
    canvas.drawRRect(
      frameRect.shift(Offset(0, 2 * scale)),
      Paint()
        ..color = Colors.black.withValues(alpha:0.25)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * scale),
    );
    canvas.drawRRect(frameRect, Paint()..color = frameLight);
    canvas.drawRRect(
      frameRect,
      Paint()
        ..color = frameDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * scale,
    );

    // Top highlight line for subtle bevel
    canvas.drawLine(
      Offset(startX - framePad + 4 * scale, topY - framePad + 4 * scale),
      Offset(startX + totalWidth + framePad - 4 * scale, topY - framePad + 4 * scale),
      Paint()
        ..color = Colors.white.withValues(alpha:0.35)
        ..strokeWidth = 1.2 * scale,
    );

    // ===== LEFT SIDE MODULES (C3-H3) =====
    for (int i = 0; i < 7; i++) {
      final x = startX + i * (moduleW + gap);
      final globalIndex = i;
      final appear =
          _easeCurve((revealProgress - globalIndex).clamp(0.0, 1.0));
      final isHl = i == highlightIdx;
      final moduleScaleX = 0.85 + appear * 0.15;
      final moduleScaleY = 0.9 + appear * 0.1;
      final fillOpacity = 0.35 + appear * 0.6;
      final innerOpacity = 0.2 + appear * 0.75;
      final labelOpacity = 0.1 + appear * 0.85;

      canvas.save();
      canvas.translate(x + moduleW / 2, topY + moduleH / 2);
      canvas.scale(moduleScaleX, moduleScaleY);
      canvas.translate(-(x + moduleW / 2), -(topY + moduleH / 2));

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, topY, moduleW, moduleH),
        Radius.circular(3 * scale),
      );
      canvas.drawRRect(rect, Paint()..color = keyFill.withValues(alpha:fillOpacity));
      canvas.drawRRect(
        rect,
        Paint()
          ..color = keyBorder.withValues(alpha:0.3 + appear * 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 * scale,
      );

      // Inner surface
      final innerRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x + 2.2 * scale,
          topY + 2.2 * scale,
          moduleW - 4.4 * scale,
          moduleH - 6.8 * scale,
        ),
        Radius.circular(2.2 * scale),
      );
      canvas.drawRRect(
        innerRect,
        Paint()..color = keyInner.withValues(alpha:innerOpacity),
      );

      if (isHl && appear > 0.6) {
        canvas.drawRRect(
          innerRect,
          Paint()..color = const Color(0xFF9F6BFF).withValues(alpha:0.18),
        );
      }

      final sheenRect = Rect.fromLTWH(
        x + 2.5 * scale,
        topY + 2.5 * scale,
        moduleW - 5 * scale,
        6 * scale,
      );
      canvas.drawRect(
        sheenRect,
        Paint()..color = Colors.white.withValues(alpha:0.18 + appear * 0.2),
      );

      // Label at top
      final tp = TextPainter(
        text: TextSpan(
          text: leftTones[i],
          style: TextStyle(
            fontSize: 10.5 * scale,
            fontWeight: FontWeight.w700,
            color: textColor.withValues(alpha:labelOpacity),
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      tp.paint(
        canvas,
        Offset(
          x + moduleW / 2 - tp.width / 2,
          topY + 4 * scale,
        ),
      );

      canvas.restore();
    }

    // ===== CENTER: SENSOR UNIT =====
    final sensorX = startX + leftWidth + gap;
    final sensorY = topY - (sensorH - moduleH) / 2;
    final sensorRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(sensorX, sensorY, sensorW, sensorH),
      Radius.circular(6 * scale),
    );
    canvas.drawRRect(
      sensorRect.shift(Offset(0, 1.5 * scale)),
      Paint()
        ..color = Colors.black.withValues(alpha:0.2)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * scale),
    );
    canvas.drawRRect(sensorRect, Paint()..color = sensorBody);
    canvas.drawRRect(
      sensorRect,
      Paint()
        ..color = sensorBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * scale,
    );

    // Top panel on sensor
    final sensorTop = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        sensorX + 4 * scale,
        sensorY + 5 * scale,
        sensorW - 8 * scale,
        sensorH * 0.45,
      ),
      Radius.circular(4 * scale),
    );
    canvas.drawRRect(sensorTop, Paint()..color = const Color(0xFFDEE2E7));
    canvas.drawRRect(
      sensorTop,
      Paint()
        ..color = sensorBorder.withValues(alpha:0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 * scale,
    );

    final steamTp = TextPainter(
      text: const TextSpan(
        text: 'STEAMflow',
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: Color(0xFF6B7280),
          letterSpacing: 0.3,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    steamTp.layout();
    steamTp.paint(
      canvas,
      Offset(
        sensorX + sensorW / 2 - steamTp.width / 2,
        sensorY + sensorH * 0.2 - steamTp.height / 2,
      ),
    );

    // Sensor hole and LED
    final holeY = sensorY + sensorH - 18 * scale;
    canvas.drawCircle(
      Offset(sensorX + sensorW * 0.35, holeY),
      6.5 * scale,
      Paint()..color = const Color(0xFF8A9098),
    );
    canvas.drawCircle(
      Offset(sensorX + sensorW * 0.35, holeY),
      5 * scale,
      Paint()..color = const Color(0xFF2B2F36),
    );
    final sensorGlow = (math.sin(progress * 2 * math.pi) * 0.5 + 0.5);
    canvas.drawCircle(
      Offset(sensorX + sensorW * 0.62, holeY),
      2.6 * scale,
      Paint()
        ..color = Color.lerp(
          const Color(0xFF16A34A),
          const Color(0xFF4ADE80),
          0.3 + sensorGlow * 0.7,
        )!,
    );

    // ===== RIGHT SIDE MODULES (C4-H4) =====
    final rightStartX = sensorX + sensorW + gap;
    for (int i = 0; i < 7; i++) {
      final x = rightStartX + i * (moduleW + gap);
      final globalIndex = 7 + i;
      final appear =
          _easeCurve((revealProgress - globalIndex).clamp(0.0, 1.0));
      final isHl = (7 + i) == highlightIdx;
      final moduleScaleX = 0.85 + appear * 0.15;
      final moduleScaleY = 0.9 + appear * 0.1;
      final fillOpacity = 0.35 + appear * 0.6;
      final innerOpacity = 0.2 + appear * 0.75;
      final labelOpacity = 0.1 + appear * 0.85;

      canvas.save();
      canvas.translate(x + moduleW / 2, topY + moduleH / 2);
      canvas.scale(moduleScaleX, moduleScaleY);
      canvas.translate(-(x + moduleW / 2), -(topY + moduleH / 2));

      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, topY, moduleW, moduleH),
        Radius.circular(3 * scale),
      );
      canvas.drawRRect(rect, Paint()..color = keyFill.withValues(alpha:fillOpacity));
      canvas.drawRRect(
        rect,
        Paint()
          ..color = keyBorder.withValues(alpha:0.3 + appear * 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 * scale,
      );

      final innerRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x + 2.2 * scale,
          topY + 2.2 * scale,
          moduleW - 4.4 * scale,
          moduleH - 6.8 * scale,
        ),
        Radius.circular(2.2 * scale),
      );
      canvas.drawRRect(
        innerRect,
        Paint()..color = keyInner.withValues(alpha:innerOpacity),
      );
      if (isHl && appear > 0.6) {
        canvas.drawRRect(
          innerRect,
          Paint()..color = const Color(0xFF60A5FA).withValues(alpha:0.15),
        );
      }

      final sheenRect = Rect.fromLTWH(
        x + 2.5 * scale,
        topY + 2.5 * scale,
        moduleW - 5 * scale,
        6 * scale,
      );
      canvas.drawRect(
        sheenRect,
        Paint()..color = Colors.white.withValues(alpha:0.16 + appear * 0.22),
      );

      final tp = TextPainter(
        text: TextSpan(
          text: rightTones[i],
          style: TextStyle(
            fontSize: 10.5 * scale,
            fontWeight: FontWeight.w700,
            color: textColor.withValues(alpha:labelOpacity),
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      tp.paint(
        canvas,
        Offset(
          x + moduleW / 2 - tp.width / 2,
          topY + 4 * scale,
        ),
      );

      canvas.restore();
    }

    // ===== LABELS ABOVE =====
    final leftLabelTp = TextPainter(
      text: TextSpan(
        text: leftLabel,
        style: TextStyle(
          fontSize: 11 * scale,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF9F6BFF),
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    leftLabelTp.layout();
    leftLabelTp.paint(
      canvas,
      Offset(startX + leftWidth / 2 - leftLabelTp.width / 2, topY - 20 * scale),
    );

    final rightLabelTp = TextPainter(
      text: TextSpan(
        text: rightLabel,
        style: TextStyle(
          fontSize: 11 * scale,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF60A5FA),
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    rightLabelTp.layout();
    rightLabelTp.paint(
      canvas,
      Offset(rightStartX + rightWidth / 2 - rightLabelTp.width / 2,
          topY - 20 * scale),
    );

    // ===== ARROWS BELOW =====
    final arrowY = topY + moduleH + 12 * scale;
    _drawArrow(
        canvas, startX, arrowY, leftWidth, const Color(0xFF9F6BFF), scale);
    _drawArrow(canvas, rightStartX, arrowY, rightWidth,
        const Color(0xFF60A5FA), scale);
  }

  void _drawArrow(
      Canvas canvas, double x, double y, double w, Color color, double scale) {
    final p = Paint()
      ..color = color.withValues(alpha:0.5)
      ..strokeWidth = 1.4 * scale
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x, y), Offset(x + w, y), p);
    canvas.drawLine(
        Offset(x + w, y), Offset(x + w - 6 * scale, y - 4 * scale), p);
    canvas.drawLine(
        Offset(x + w, y), Offset(x + w - 6 * scale, y + 4 * scale), p);

    final tp = TextPainter(
      text: TextSpan(
        text: 'low to high',
        style:
            TextStyle(fontSize: 9 * scale, color: color.withValues(alpha:0.6)),
      ),
      textDirection: TextDirection.ltr,
    );
    tp.layout();
    tp.paint(canvas, Offset(x + w / 2 - tp.width / 2, y + 6 * scale));
  }

  double _easeCurve(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return t * t * (3 - 2 * t);
  }

  @override
  bool shouldRepaint(covariant _LayoutPainter oldDelegate) => oldDelegate.progress != progress;
}

/// Dimensions animation - shows measurements
class _DimensionsAnimation extends StatelessWidget {
  final AnimationController floatController;
  final String widthLabel;
  final String depthLabel;
  final String totalLabel;

  const _DimensionsAnimation({
    required this.floatController,
    required this.widthLabel,
    required this.depthLabel,
    required this.totalLabel,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: floatController,
      builder: (context, child) {
        return CustomPaint(
          painter: _DimensionsPainter(
            float: floatController.value,
            widthLabel: widthLabel,
            depthLabel: depthLabel,
            totalLabel: totalLabel,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _DimensionsPainter extends CustomPainter {
  final double float;
  final String widthLabel;
  final String depthLabel;
  final String totalLabel;

  _DimensionsPainter({
    required this.float,
    required this.widthLabel,
    required this.depthLabel,
    required this.totalLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2 + 20;

    // Tone module dimensions with more depth (3D isometric look)
    final moduleWidth = 48.0;
    final moduleHeight = 18.0; // Front face height
    // final moduleDepth = 55.0; // Depth going back (more depth now) - unused
    final perspectiveX = 20.0; // How far right the back goes
    final perspectiveY = 18.0; // How far up the back goes
    final gap = 4.0;
    final startX = centerX - (moduleWidth * 3 + gap * 2) / 2 - 10;
    final baseY = centerY + 5;

    // Draw 3 tone modules with proper 3D depth
    for (int i = 0; i < 3; i++) {
      final x = startX + i * (moduleWidth + gap);
      final isCenter = i == 1;
      final floatOffset = isCenter ? math.sin(float * 2 * math.pi) * 3 : 0.0;

      final baseColor = isCenter ? const Color(0xFF9F6BFF) : const Color(0xFF6B7280);

      // Back face (furthest, darkest)
      final backPath = Path()
        ..moveTo(x + perspectiveX, baseY - perspectiveY - floatOffset)
        ..lineTo(x + moduleWidth + perspectiveX, baseY - perspectiveY - floatOffset)
        ..lineTo(x + moduleWidth + perspectiveX, baseY - perspectiveY + moduleHeight - floatOffset)
        ..lineTo(x + perspectiveX, baseY - perspectiveY + moduleHeight - floatOffset)
        ..close();
      canvas.drawPath(backPath, Paint()..color = baseColor.withValues(alpha:0.15));

      // Top face (shows depth)
      final topPath = Path()
        ..moveTo(x, baseY - floatOffset)
        ..lineTo(x + perspectiveX, baseY - perspectiveY - floatOffset)
        ..lineTo(x + moduleWidth + perspectiveX, baseY - perspectiveY - floatOffset)
        ..lineTo(x + moduleWidth, baseY - floatOffset)
        ..close();
      canvas.drawPath(topPath, Paint()..color = baseColor.withValues(alpha:isCenter ? 0.5 : 0.3));
      
      // Top highlight
      final topHighlight = Path()
        ..moveTo(x + 2, baseY - floatOffset - 1)
        ..lineTo(x + perspectiveX + 2, baseY - perspectiveY - floatOffset + 1)
        ..lineTo(x + moduleWidth + perspectiveX - 4, baseY - perspectiveY - floatOffset + 1)
        ..lineTo(x + moduleWidth - 4, baseY - floatOffset - 1)
        ..close();
      canvas.drawPath(topHighlight, Paint()..color = Colors.white.withValues(alpha:isCenter ? 0.2 : 0.1));

      // Right face (shows depth)
      final rightPath = Path()
        ..moveTo(x + moduleWidth, baseY - floatOffset)
        ..lineTo(x + moduleWidth + perspectiveX, baseY - perspectiveY - floatOffset)
        ..lineTo(x + moduleWidth + perspectiveX, baseY - perspectiveY + moduleHeight - floatOffset)
        ..lineTo(x + moduleWidth, baseY + moduleHeight - floatOffset)
        ..close();
      canvas.drawPath(rightPath, Paint()..color = baseColor.withValues(alpha:isCenter ? 0.35 : 0.2));

      // Front face (closest, brightest)
      final frontRect = Rect.fromLTWH(x, baseY - floatOffset, moduleWidth, moduleHeight);
      canvas.drawRect(frontRect, Paint()..color = baseColor.withValues(alpha:isCenter ? 0.65 : 0.4));
      
      // Front face inner highlight
      final frontHighlight = Rect.fromLTWH(x + 2, baseY - floatOffset + 2, moduleWidth - 4, 3);
      canvas.drawRect(frontHighlight, Paint()..color = Colors.white.withValues(alpha:isCenter ? 0.15 : 0.08));

      // Tone label on top surface
      final tones = ['E3', 'F3', 'G3'];
      final textPainter = TextPainter(
        text: TextSpan(
          text: tones[i],
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Colors.white.withValues(alpha:isCenter ? 1.0 : 0.6),
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(x + moduleWidth / 2 + perspectiveX / 2 - textPainter.width / 2,
            baseY - perspectiveY / 2 - textPainter.height / 2 - floatOffset),
      );
    }

    // Width measurement arrow (below modules)
    final measureY = baseY + moduleHeight + 28;
    final measurePaint = Paint()
      ..color = Colors.white.withValues(alpha:0.6)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Width line with arrows (measuring center module)
    final widthStart = startX + moduleWidth + gap;
    final widthEnd = widthStart + moduleWidth;
    
    canvas.drawLine(Offset(widthStart, measureY), Offset(widthEnd, measureY), measurePaint);
    // Arrow heads
    canvas.drawLine(Offset(widthStart, measureY), Offset(widthStart + 6, measureY - 3), measurePaint);
    canvas.drawLine(Offset(widthStart, measureY), Offset(widthStart + 6, measureY + 3), measurePaint);
    canvas.drawLine(Offset(widthEnd, measureY), Offset(widthEnd - 6, measureY - 3), measurePaint);
    canvas.drawLine(Offset(widthEnd, measureY), Offset(widthEnd - 6, measureY + 3), measurePaint);

    // Width label
    final widthTextPainter = TextPainter(
      text: TextSpan(
        text: widthLabel,
        style: const TextStyle(
            fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    );
    widthTextPainter.layout();
    widthTextPainter.paint(
        canvas, Offset(widthStart + moduleWidth / 2 - widthTextPainter.width / 2, measureY + 6));

    // Depth measurement (diagonal along the top, showing actual depth)
    final depthStartX = startX + moduleWidth * 2 + gap * 2 + moduleWidth + 8;
    final depthStartY = baseY;
    final depthEndX = depthStartX + perspectiveX + 5;
    final depthEndY = baseY - perspectiveY - 5;
    
    canvas.drawLine(Offset(depthStartX, depthStartY), Offset(depthEndX, depthEndY), measurePaint);
    // Arrow heads for depth
    canvas.drawLine(Offset(depthStartX, depthStartY), Offset(depthStartX + 4, depthStartY - 5), measurePaint);
    canvas.drawLine(Offset(depthStartX, depthStartY), Offset(depthStartX + 6, depthStartY + 2), measurePaint);
    canvas.drawLine(Offset(depthEndX, depthEndY), Offset(depthEndX - 6, depthEndY + 2), measurePaint);
    canvas.drawLine(Offset(depthEndX, depthEndY), Offset(depthEndX - 2, depthEndY + 6), measurePaint);

    // Depth label
    final depthTextPainter = TextPainter(
      text: TextSpan(
        text: depthLabel,
        style: const TextStyle(
            fontSize: 10, fontWeight: FontWeight.w500, color: Colors.white70),
      ),
      textDirection: TextDirection.ltr,
    );
    depthTextPainter.layout();
    canvas.save();
    canvas.translate(depthEndX + 8, depthEndY + 12);
    canvas.rotate(-math.pi / 4);
    depthTextPainter.paint(canvas, Offset.zero);
    canvas.restore();

    // Draw realistic hand above center module
    _drawRealisticHand(canvas, centerX + 5, baseY - 50 - math.sin(float * 2 * math.pi) * 5);
  }

  void _drawRealisticHand(Canvas canvas, double x, double y) {
    // Hand colors
    final skinColor = const Color(0xFFE8C4A0);
    final skinDark = const Color(0xFFD4A574);
    final skinHighlight = const Color(0xFFF5DCC4);
    
    final skinPaint = Paint()
      ..color = skinColor
      ..style = PaintingStyle.fill;
    
    // final skinDarkPaint = Paint()
    //   ..color = skinDark
    //   ..style = PaintingStyle.fill;
    
    final outlinePaint = Paint()
      ..color = skinDark.withValues(alpha:0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Scale factor for the hand
    final scale = 0.85;

    // Palm (rounded rectangle shape)
    final palmPath = Path();
    palmPath.moveTo(x - 18 * scale, y + 8 * scale);
    palmPath.quadraticBezierTo(x - 22 * scale, y - 5 * scale, x - 16 * scale, y - 12 * scale);
    palmPath.lineTo(x + 16 * scale, y - 12 * scale);
    palmPath.quadraticBezierTo(x + 22 * scale, y - 5 * scale, x + 18 * scale, y + 8 * scale);
    palmPath.quadraticBezierTo(x, y + 14 * scale, x - 18 * scale, y + 8 * scale);
    palmPath.close();
    
    canvas.drawPath(palmPath, skinPaint);
    
    // Palm shadow on left side
    final palmShadow = Path();
    palmShadow.moveTo(x - 18 * scale, y + 8 * scale);
    palmShadow.quadraticBezierTo(x - 22 * scale, y - 5 * scale, x - 16 * scale, y - 12 * scale);
    palmShadow.lineTo(x - 10 * scale, y - 12 * scale);
    palmShadow.quadraticBezierTo(x - 16 * scale, y - 5 * scale, x - 12 * scale, y + 6 * scale);
    palmShadow.close();
    canvas.drawPath(palmShadow, Paint()..color = skinDark.withValues(alpha:0.3));

    // Finger data: [xOffset, length, width]
    final fingers = [
      [-14.0, 22.0, 7.0],  // Pinky
      [-7.0, 30.0, 7.5],   // Ring
      [0.0, 34.0, 8.0],    // Middle
      [7.0, 30.0, 7.5],    // Index
      [15.0, 20.0, 8.0],   // Thumb (angled differently)
    ];

    // Draw fingers
    for (int i = 0; i < 5; i++) {
      final fingerX = x + fingers[i][0] * scale;
      final fingerLength = fingers[i][1] * scale;
      final fingerWidth = fingers[i][2] * scale;
      
      if (i == 4) {
        // Thumb - angled outward
        final thumbPath = Path();
        thumbPath.moveTo(fingerX - 2 * scale, y - 8 * scale);
        thumbPath.quadraticBezierTo(
          fingerX + 8 * scale, y - 18 * scale,
          fingerX + 14 * scale, y - 22 * scale
        );
        thumbPath.quadraticBezierTo(
          fingerX + 18 * scale, y - 20 * scale,
          fingerX + 16 * scale, y - 16 * scale
        );
        thumbPath.quadraticBezierTo(
          fingerX + 10 * scale, y - 10 * scale,
          fingerX + 4 * scale, y - 6 * scale
        );
        thumbPath.close();
        canvas.drawPath(thumbPath, skinPaint);
        canvas.drawPath(thumbPath, outlinePaint);
        
        // Thumb highlight
        final thumbHighlight = Path();
        thumbHighlight.moveTo(fingerX + 4 * scale, y - 14 * scale);
        thumbHighlight.quadraticBezierTo(
          fingerX + 10 * scale, y - 18 * scale,
          fingerX + 12 * scale, y - 20 * scale
        );
        canvas.drawPath(thumbHighlight, Paint()
          ..color = skinHighlight.withValues(alpha:0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round);
      } else {
        // Regular fingers
        final fingerPath = Path();
        final fingerTop = y - 12 * scale - fingerLength;
        
        // Finger shape with rounded tip
        fingerPath.moveTo(fingerX - fingerWidth / 2, y - 12 * scale);
        fingerPath.lineTo(fingerX - fingerWidth / 2, fingerTop + fingerWidth / 2);
        fingerPath.quadraticBezierTo(
          fingerX - fingerWidth / 2, fingerTop,
          fingerX, fingerTop
        );
        fingerPath.quadraticBezierTo(
          fingerX + fingerWidth / 2, fingerTop,
          fingerX + fingerWidth / 2, fingerTop + fingerWidth / 2
        );
        fingerPath.lineTo(fingerX + fingerWidth / 2, y - 12 * scale);
        fingerPath.close();
        
        canvas.drawPath(fingerPath, skinPaint);
        canvas.drawPath(fingerPath, outlinePaint);
        
        // Finger joint lines
        final jointPaint = Paint()
          ..color = skinDark.withValues(alpha:0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8;
        
        // Two knuckle lines per finger
        canvas.drawLine(
          Offset(fingerX - fingerWidth / 2 + 1, fingerTop + fingerLength * 0.35),
          Offset(fingerX + fingerWidth / 2 - 1, fingerTop + fingerLength * 0.35),
          jointPaint,
        );
        canvas.drawLine(
          Offset(fingerX - fingerWidth / 2 + 1, fingerTop + fingerLength * 0.6),
          Offset(fingerX + fingerWidth / 2 - 1, fingerTop + fingerLength * 0.6),
          jointPaint,
        );
        
        // Finger highlight (center line)
        canvas.drawLine(
          Offset(fingerX, fingerTop + 4 * scale),
          Offset(fingerX, fingerTop + fingerLength * 0.5),
          Paint()
            ..color = skinHighlight.withValues(alpha:0.4)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    
    // Palm outline
    canvas.drawPath(palmPath, outlinePaint);
    
    // Palm highlight
    final highlightPath = Path();
    highlightPath.moveTo(x - 8 * scale, y - 8 * scale);
    highlightPath.quadraticBezierTo(x, y - 4 * scale, x + 8 * scale, y - 8 * scale);
    canvas.drawPath(highlightPath, Paint()
      ..color = skinHighlight.withValues(alpha:0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _DimensionsPainter oldDelegate) =>
      oldDelegate.float != float;
}

/// Materials animation - cycling through material options
class _MaterialsAnimation extends StatelessWidget {
  final AnimationController waveController;

  const _MaterialsAnimation({required this.waveController});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: waveController,
      builder: (context, child) {
        return CustomPaint(
          painter: _MaterialsPainter(progress: waveController.value),
          size: Size.infinite,
        );
      },
    );
  }
}

class _MaterialsPainter extends CustomPainter {
  final double progress;

  static const materials = [
    ('🧱', Color(0xFFE57373), 'LEGO'),
    ('🪵', Color(0xFFBCAAA4), 'Wood'),
    ('📦', Color(0xFFFFCC80), 'Cardboard'),
    ('🖨️', Color(0xFF90CAF9), '3D Print'),
    ('🧵', Color(0xFFCE93D8), 'Fabric'),
  ];

  _MaterialsPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Draw rotating material cards
    final currentIndex =
        ((progress * materials.length * 0.5) % materials.length).floor();

    for (int i = 0; i < materials.length; i++) {
      final offset = (i - currentIndex + materials.length) % materials.length;
      final normalizedOffset = offset / materials.length;

      // Calculate position in circle
      final angle = normalizedOffset * 2 * math.pi - math.pi / 2;
      final radius = 80.0;
      final x = centerX + math.cos(angle) * radius;
      final y = centerY + math.sin(angle) * radius * 0.4; // Elliptical

      // Scale based on position (front is larger)
      final scale = 0.6 + (1 - normalizedOffset.abs()) * 0.4;
      final opacity = 0.3 + (1 - normalizedOffset) * 0.7;

      // Draw card
      final cardWidth = 70.0 * scale;
      final cardHeight = 80.0 * scale;

      canvas.save();
      canvas.translate(x, y);

      final cardRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
            center: Offset.zero, width: cardWidth, height: cardHeight),
        Radius.circular(8 * scale),
      );
      canvas.drawRRect(
        cardRect,
        Paint()..color = materials[i].$2.withValues(alpha:opacity * 0.3),
      );
      canvas.drawRRect(
        cardRect,
        Paint()
          ..color = materials[i].$2.withValues(alpha:opacity * 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

      // Emoji
      final emojiPainter = TextPainter(
        text: TextSpan(
          text: materials[i].$1,
          style: TextStyle(fontSize: 28 * scale),
        ),
        textDirection: TextDirection.ltr,
      );
      emojiPainter.layout();
      emojiPainter.paint(canvas,
          Offset(-emojiPainter.width / 2, -cardHeight / 2 + 12 * scale));

      // Label
      final labelPainter = TextPainter(
        text: TextSpan(
          text: materials[i].$3,
          style: TextStyle(
            fontSize: 10 * scale,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha:opacity),
          ),
        ),
        textDirection: TextDirection.ltr,
      );
      labelPainter.layout();
      labelPainter.paint(
          canvas, Offset(-labelPainter.width / 2, cardHeight / 2 - 20 * scale));

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _MaterialsPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Summary animation - complete instrument with celebration
class _SummaryAnimation extends StatelessWidget {
  final AnimationController pulseController;
  final AnimationController waveController;

  const _SummaryAnimation({
    required this.pulseController,
    required this.waveController,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([pulseController, waveController]),
      builder: (context, child) {
        return CustomPaint(
          painter: _SummaryPainter(
            pulse: pulseController.value,
            wave: waveController.value,
          ),
          size: Size.infinite,
        );
      },
    );
  }
}

class _SummaryPainter extends CustomPainter {
  final double pulse;
  final double wave;

  _SummaryPainter({required this.pulse, required this.wave});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Celebration particles
    for (int i = 0; i < 12; i++) {
      final angle = (i / 12) * 2 * math.pi + wave * math.pi;
      final radius = 100 + math.sin((wave + i * 0.1) * 2 * math.pi) * 20;
      final x = centerX + math.cos(angle) * radius;
      final y = centerY + math.sin(angle) * radius * 0.6;

      final colors = [
        const Color(0xFF9F6BFF),
        const Color(0xFF4A90FF),
        const Color(0xFF4CAF50),
        const Color(0xFFFFB74D),
      ];

      canvas.drawCircle(
        Offset(x, y),
        4 + pulse * 2,
        Paint()
          ..color = colors[i % colors.length].withValues(alpha:0.5 + pulse * 0.3),
      );
    }

    // Draw complete instrument
    final scale = 0.9 + pulse * 0.1;
    canvas.save();
    canvas.translate(centerX, centerY);
    canvas.scale(scale);
    canvas.translate(-centerX, -centerY);

    // Left wing
    final leftWing = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX - 130, centerY - 25, 100, 50),
      const Radius.circular(8),
    );
    canvas.drawRRect(
        leftWing, Paint()..color = const Color(0xFF9F6BFF).withValues(alpha:0.5));

    // Right wing
    final rightWing = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX + 30, centerY - 25, 100, 50),
      const Radius.circular(8),
    );
    canvas.drawRRect(
        rightWing, Paint()..color = const Color(0xFF4A90FF).withValues(alpha:0.5));

    // Center
    final center = RRect.fromRectAndRadius(
      Rect.fromLTWH(centerX - 22, centerY - 35, 44, 70),
      const Radius.circular(10),
    );
    canvas.drawRRect(center, Paint()..color = const Color(0xFF64748B));

    // Glowing sensor
    for (int i = 3; i >= 0; i--) {
      canvas.drawCircle(
        Offset(centerX, centerY + 8),
        6 + i * 4 + pulse * 3,
        Paint()..color = const Color(0xFF4CAF50).withValues(alpha:0.15 - i * 0.03),
      );
    }
    canvas.drawCircle(
      Offset(centerX, centerY + 8),
      6,
      Paint()..color = const Color(0xFF4CAF50),
    );

    canvas.restore();

    // "Ready!" text
    final textPainter = TextPainter(
      text: TextSpan(
        text: '🎉',
        style: TextStyle(fontSize: 32 + pulse * 4),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
        canvas, Offset(centerX - textPainter.width / 2, centerY - 80));
  }

  @override
  bool shouldRepaint(covariant _SummaryPainter oldDelegate) =>
      oldDelegate.pulse != pulse || oldDelegate.wave != wave;
}
