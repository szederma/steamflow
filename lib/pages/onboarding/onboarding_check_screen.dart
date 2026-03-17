// lib/pages/onboarding/onboarding_check_screen.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/onboarding_service.dart';
import '../../theme/app_theme.dart';

/// Lightweight gate: loads onboarding status from profile (Firestore) before
/// opening onboarding. Only navigates to carousel when we're sure the user needs it.
class OnboardingCheckScreen extends StatefulWidget {
  final String? returnTo;

  const OnboardingCheckScreen({super.key, this.returnTo});

  @override
  State<OnboardingCheckScreen> createState() => _OnboardingCheckScreenState();
}

class _OnboardingCheckScreenState extends State<OnboardingCheckScreen>
    with TickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.45, end: 0.85).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _checkAndNavigate();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _checkAndNavigate() async {
    final completed = await OnboardingService.hasSeenOnboarding();
    if (!mounted) return;
    // Canonical destination so redirect never sends back to onboarding/landing
    String dest = widget.returnTo ?? '/';
    if (dest.isEmpty || !dest.startsWith('/')) dest = '/';
    if (dest == '/home') dest = '/';
    if (completed) {
      context.go(dest);
      return;
    }
    final encoded = Uri.encodeComponent(dest);
    context.go('/onboarding/carousel?returnTo=$encoded&mode=guest');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Center(
          child: AnimatedBuilder(
            animation: _pulseAnimation,
            builder: (context, child) {
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppTheme.primaryColor.withValues(alpha: _pulseAnimation.value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Loading…',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
