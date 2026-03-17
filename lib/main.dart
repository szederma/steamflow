// lib/main.dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'services/user_data_service.dart';
import 'services/onboarding_service.dart';
import 'services/audio_service.dart';
import 'services/tone_range_service.dart';
import 'services/localization_service.dart';
import 'services/learning_progress_service.dart';
import 'services/ai_memory_service.dart';
import 'services/auth_service.dart';
import 'services/sound_preset_service.dart';
import 'services/push_notification_service.dart';
import 'services/analytics_service.dart';
import '../services/ai_personalization_service.dart';
import 'router/app_router.dart';
import 'router/shell_scaffold.dart';

Future<void> main() async {
  // Ensure Flutter is initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Use path-based URL strategy (removes # from URLs on web)
  usePathUrlStrategy();

  // Configure system UI overlay to match theme
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFF0D0D),
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Initialize Firebase with error handling
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('Firebase initialization error: $e');
  }

  // Run app with error boundary
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('Flutter Error: ${details.exception}');
  };

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  late final Future<bool> _initFuture;
  // Store the initial URL on web before anything can change it
  final String? _initialUrl = kIsWeb ? Uri.base.path : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initFuture = _initialize();
  }
  
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Update activity timestamp when app becomes active again
    // This keeps anonymous accounts from being deleted due to inactivity
    if (state == AppLifecycleState.resumed) {
      AuthService().updateLastActive();
    }
  }

  Future<bool> _initialize() async {
    // Initialize audio service early to avoid playback issues
    final audioInit = AudioService.instance.ensureInitialized();

    // Helper function to wrap service initialization with timeout and error handling
    Future<void> safeInit(String name, Future<void> Function() init) async {
      try {
        await init().timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            debugPrint('$name initialization timed out (non-fatal)');
          },
        );
      } catch (e) {
        debugPrint('$name initialization error (non-fatal): $e');
      }
    }

    // Initialize services with timeout protection (prevents hanging on web)
    await safeInit(
        'UserDataService', () => UserDataService.instance.initialize());
    await safeInit(
        'LocalizationService', () => LocalizationService.instance.initialize());
    await safeInit(
        'ToneRangeService', () => ToneRangeService.instance.initialize());
    await safeInit('LearningProgressService',
        () => LearningProgressService.instance.initialize());
    await safeInit(
        'AIMemoryService', () => AIMemoryService.instance.initialize());
    await safeInit(
        'SoundPresetService', () => SoundPresetService.instance.initialize());

    // Check and delete any expired unverified accounts on startup
    // This catches accounts that weren't deleted when browser was closed
    await safeInit('ExpiredAccountCheck',
        () => AuthService().checkAndDeleteExpiredAccount());

    // Force token refresh for logged-in users to ensure emailVerified claim is current
    await safeInit('TokenRefresh', () => AuthService().forceTokenRefresh());
    // Brief wait so Auth has restored session before we load profile onboarding
    await Future.delayed(const Duration(milliseconds: 200));

    // Update lastActiveAt for anonymous users to prevent inactive cleanup
    await safeInit('UpdateLastActive', () => AuthService().updateLastActive());

    // Initialize AI personalization service (sync, no timeout needed)
    try {
      AIPersonalizationService.instance.initialize();
    } catch (e) {
      debugPrint(
          'AIPersonalizationService initialization error (non-fatal): $e');
    }

    // Initialize push notifications (non-blocking)
    await safeInit('PushNotificationService',
        () => PushNotificationService().initialize());

    // Set user ID for analytics
    try {
      final user = AuthService().currentUser;
      if (user != null) {
        await AnalyticsService().setUserId(user.uid);
      }
    } catch (e) {
      debugPrint('Analytics user ID error (non-fatal): $e');
    }

    // Initialize onboarding service (needed for sync access in router)
    await safeInit('OnboardingService', () => OnboardingService.init());

    // Check if user has seen onboarding
    bool hasSeenOnboarding = false;
    try {
      hasSeenOnboarding = await OnboardingService.hasSeenOnboarding()
          .timeout(const Duration(seconds: 3), onTimeout: () => false);
    } catch (e) {
      debugPrint('OnboardingService check error (non-fatal): $e');
    }

    // Wait for audio initialization to complete
    try {
      await audioInit.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint('Audio initialization timed out (non-fatal)');
        },
      );
    } catch (e) {
      debugPrint('Audio initialization error (non-fatal): $e');
    }

    // Brief minimum splash for smooth transition (reduced for faster feel)
    await Future.delayed(const Duration(milliseconds: 280));

    return !hasSeenOnboarding;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          // Show splash while initializing
          return MaterialApp(
            title: 'STEAMflow',
            theme: AppTheme.build(),
            debugShowCheckedModeBanner: false,
            home: const STEAMflowSplash(),
          );
        }

        final showOnboarding = snapshot.data ?? false;

        return MaterialApp.router(
          title: 'STEAMflow',
          theme: AppTheme.build(),
          debugShowCheckedModeBanner: false,
          routerConfig: createAppRouter(
            // ignore: deprecated_member_use_from_same_package
            showOnboarding: showOnboarding,
            initialUrl: _initialUrl,
          ),
          builder: (context, child) {
            return FloatingDoriOverlay(
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
    );
  }
}

class STEAMflowSplash extends StatefulWidget {
  const STEAMflowSplash({super.key});

  @override
  State<STEAMflowSplash> createState() => _STEAMflowSplashState();
}

class _STEAMflowSplashState extends State<STEAMflowSplash>
    with TickerProviderStateMixin {
  static const _primaryBlue = Color(0xFF5B8FF9);

  late AnimationController _logoController;
  late AnimationController _textController;
  late AnimationController _dotsController;

  late Animation<double> _logoFade;
  late Animation<double> _logoScale;
  late Animation<double> _textFade;
  late Animation<Offset> _textSlide;

  @override
  void initState() {
    super.initState();

    // Smooth logo animation
    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _logoFade = CurvedAnimation(
      parent: _logoController,
      curve: Curves.easeOutCubic,
    );

    _logoScale = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(
        parent: _logoController,
        curve: Curves.easeOutCubic,
      ),
    );

    // Text animation — smooth, in parallel with logo
    _textController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );

    _textFade = CurvedAnimation(
      parent: _textController,
      curve: Curves.easeOutCubic,
    );

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _textController,
        curve: Curves.easeOutCubic,
      ),
    );

    // Loading dots — smooth pulse
    _dotsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _startAnimations();
  }

  void _startAnimations() {
    // Run all entrance animations in parallel for faster perceived load
    _logoController.forward();
    _textController.forward();
    _dotsController.repeat();
  }

  @override
  void dispose() {
    _logoController.dispose();
    _textController.dispose();
    _dotsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Logo
            FadeTransition(
              opacity: _logoFade,
              child: ScaleTransition(
                scale: _logoScale,
                child: Image.asset(
                  'assets/images/logo.png',
                  width: 120,
                  height: 120,
                  fit: BoxFit.contain,
                ),
              ),
            ),

            const SizedBox(height: 32),

            // App name — same font as app
            SlideTransition(
              position: _textSlide,
              child: FadeTransition(
                opacity: _textFade,
                child: Text(
                  'STEAMflow',
                  style: TextStyle(
                    fontFamily: 'LeagueSpartan',
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                    letterSpacing: 2.0,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 48),

            // Loading dots
            FadeTransition(
              opacity: _textFade,
              child: _buildLoadingDots(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingDots() {
    return AnimatedBuilder(
      animation: _dotsController,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final delay = index * 0.22;
            final animValue = (_dotsController.value - delay).clamp(0.0, 1.0);
            final opacity = (animValue < 0.5)
                ? (animValue * 2)
                : (1 - (animValue - 0.5) * 2);

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Opacity(
                opacity: opacity.clamp(0.4, 1.0),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: _primaryBlue,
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
