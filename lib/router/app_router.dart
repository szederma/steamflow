// lib/router/app_router.dart
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../pages/home_page.dart';
import '../pages/control_page.dart';
import '../pages/settings_page.dart';
import '../pages/onboarding/onboarding_entry_screen.dart';
import '../pages/onboarding/onboarding_carousel_screen.dart';
import '../pages/onboarding/onboarding_check_screen.dart';
import '../pages/auth_page.dart';
import '../pages/recordings_page.dart';
import '../pages/email_verification_page.dart';
import '../pages/games_page.dart';
import '../pages/songs_page.dart';
import '../pages/song_tutorial_page.dart';
import '../pages/song_play_page.dart';
import '../pages/game_follow_pattern_page.dart';
import '../pages/game_distance_challenge_page.dart';
import '../pages/game_speed_test_page.dart';
import '../pages/learn/levels/grundschule_exercises_page.dart';
import '../pages/learn/levels/mittelstufe_exercises_page.dart';
import '../pages/learn/levels/oberstufe_exercises_page.dart';
import '../pages/learn/exercises/high_low_tones_exercise_page.dart';
import '../pages/learn/exercises/sound_propagation_exercise_page.dart';
import '../pages/learn/exercises/build_steamflow_exercise_page.dart';
import '../pages/learn/exercises/harmonics_exercise_page.dart';
import '../pages/learn/exercises/sound_speed_exercise_page.dart';
import '../pages/learn/exercises/beat_exercise_page.dart';
import '../pages/learn/exercise_builder/exercise_builder_list_page.dart';
import '../pages/learn/exercise_builder/exercise_builder_page.dart';
import '../pages/education/education_pages.dart';
import '../pages/education/my_class_page.dart';
import '../pages/education/assignments/assignment_create_edit_page.dart';
import '../pages/education/assignments/assignment_detail_teacher_page.dart';
import '../pages/education/assignments/student_assignments_page.dart';
import '../pages/education/assignments/student_assignment_detail_page.dart';
import '../pages/education/stats/student_stats_page.dart';
import '../ble/ble_controller.dart';
import '../models/song.dart';
import '../models/game_progress.dart';
import '../services/onboarding_service.dart';
import '../services/navigation_state_service.dart';
import '../services/exercise_builder_guard.dart';
import '../services/user_data_service.dart';
import '../widgets/auth_required_wrapper.dart';
import '../pages/not_found_page.dart';
import '../pages/tone_configuration_page.dart';
import 'shell_scaffold.dart';
import 'learn_main_page.dart';
import 'page_transitions.dart';

/// Route names for easy navigation
class AppRoutes {
  static const String home = '/';
  static const String control = '/control';
  static const String learn = '/learn';
  static const String settings = '/settings';
  static const String toneConfiguration = '/tone-configuration';

  // Fullscreen routes (outside shell)
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String recordings = '/recordings';
  static const String verifyEmail = '/verify-email';
  static const String upgradeAccount = '/upgrade-account';

  // Learn sub-routes
  static const String elementary = '/learn/elementary';
  static const String elementaryHighLowTones =
      '/learn/elementary/high_low_tones';
  static const String intermediate = '/learn/intermediate';
  static const String intermediateBuildSteamflow =
      '/learn/intermediate/build_steamflow';
  static const String intermediateSoundPropagation =
      '/learn/intermediate/sound-propagation';
  static const String intermediateHarmonics = '/learn/intermediate/harmonics';
  static const String intermediateSoundSpeed =
      '/learn/intermediate/sound-speed';
  static const String advanced = '/learn/advanced';
  static const String advancedBeat = '/learn/advanced/beat';

  // Games routes
  static const String games = '/learn/games';
  static const String gameFollowPattern = '/learn/games/follow-pattern';
  static const String gameDistanceChallenge = '/learn/games/distance-challenge';
  static const String gameSpeedTest = '/learn/games/speed-test';

  // Songs routes
  static const String songs = '/learn/songs';
  static const String songTutorial = '/learn/songs/tutorial';
  static const String songPlay = '/learn/songs/play';

  // Exercise Builder (custom exercises)
  static const String exerciseBuilder = '/learn/exercise-builder';

  // Class management routes
  static const String myClass = '/my-class';
  static const String classDetail = '/class'; // Use with /:classId

  /// Get class detail URL for a specific class
  static String classDetailUrl(String classId) => '/class/$classId';
}

/// Global navigator key for use outside of widget tree
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<NavigatorState> _shellNavigatorKey =
    GlobalKey<NavigatorState>();

/// Cached router instance
GoRouter? _cachedRouter;

/// Create the app router (cached to preserve URL state on web)
/// [initialUrl] - On web, this should be captured from Uri.base.path at app startup
///                before any MaterialApp can modify the browser history
GoRouter createAppRouter({
  @Deprecated('No longer used - onboarding status is checked dynamically')
  bool showOnboarding = false,
  String? initialUrl,
}) {
  // Suppress unused parameter warning
  // ignore: unused_local_variable
  final _ = showOnboarding;

  // Return cached router if it exists (important for web URL handling)
  if (_cachedRouter != null) {
    return _cachedRouter!;
  }

  // Determine initial location:
  // - On web: use the captured initial URL from browser
  // - On mobile: default to home
  String effectiveInitialLocation = AppRoutes.home;
  if (kIsWeb &&
      initialUrl != null &&
      initialUrl.isNotEmpty &&
      initialUrl != '/') {
    effectiveInitialLocation = initialUrl;
  }

  _cachedRouter = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: effectiveInitialLocation,
    debugLogDiagnostics: true,
    redirect: (context, state) {
      final path = state.uri.path;

      // If user is on the exercise builder with unsaved changes and is navigating away, show the leave dialog and stay.
      final guard = ExerciseBuilderGuard.instance;
      if (guard.isActive &&
          guard.hasUnsaved &&
          guard.registeredPath != null &&
          path != guard.registeredPath) {
        guard.requestShowDialogForPendingNavigation(path);
        return guard.registeredPath;
      }

      // NEVER redirect away from /login — AuthPage is the only one that navigates after success animation.
      // This guarantees the success animation is always visible; no race with auth state or refresh.
      if (path == AppRoutes.login) {
        return null;
      }

      final user = FirebaseAuth.instance.currentUser;

      debugPrint(
          'Router redirect: path=$path, user=${user?.uid}, isAnonymous=${user?.isAnonymous}, emailVerified=${user?.emailVerified}');

      // Track the current route in NavigationStateService for AI context
      // Update for ALL routes so AI always knows where user is
      if (!path.startsWith('/onboarding') && !path.startsWith('/login')) {
        NavigationStateService.instance.updateRoute(path);
      }

      // ========================================
      // VERIFY-EMAIL: Handle this FIRST before any other redirects
      // ========================================
      if (path == AppRoutes.verifyEmail) {
        // No user logged in - can't verify, go to login
        if (user == null) {
          debugPrint('Router: No user on verify-email, redirecting to login');
          return AppRoutes.login;
        }

        // Check if user has an email - if they do, they're not truly anonymous
        // even if isAnonymous flag is stale from before linking
        final hasEmail = user.email != null && user.email!.isNotEmpty;

        // Only redirect anonymous users who DON'T have an email
        // (truly anonymous users, not upgraded accounts with stale isAnonymous flag)
        if (user.isAnonymous && !hasEmail) {
          debugPrint(
              'Router: Truly anonymous user (no email) on verify-email, redirecting to home');
          return '/';
        }

        // Email already verified - redirect to destination
        if (user.emailVerified) {
          debugPrint('Router: Email already verified, redirecting away');
          final returnTo = state.uri.queryParameters['returnTo'];
          if (returnTo != null && returnTo.isNotEmpty) {
            try {
              final decoded = Uri.decodeComponent(returnTo);
              return decoded == '/home' ? '/' : decoded;
            } catch (_) {
              return returnTo == '/home' ? '/' : returnTo;
            }
          }
          return '/';
        }

        // User has an email that's not verified - ALLOW access to verify-email
        debugPrint(
            'Router: Allowing access to verify-email for user with unverified email: ${user.email}');
        return null;
      }

      // Redirect /home to / (canonical home path)
      if (path == '/home') {
        return '/';
      }

      // ========================================
      // EMAIL VERIFICATION CHECK - HIGHEST PRIORITY FOR REGISTERED USERS
      // ========================================
      // If user has an unverified email, they MUST go to verify-email
      // This applies even if they're currently on /register
      final hasEmail = user?.email != null && user!.email!.isNotEmpty;
      if (user != null &&
          hasEmail &&
          !user.emailVerified &&
          path != AppRoutes.verifyEmail) {
        debugPrint(
            'Router: User has unverified email on path=$path, redirecting to verify-email');
        return AppRoutes.verifyEmail;
      }

      // ========================================
      // AUTH GUARD: Redirect logged-in users away from auth pages (except /login)
      // ========================================
      // /login is never redirected from here — AuthPage navigates after success animation.
      // If user is logged in, they shouldn't access register/onboarding (unless upgrading).
      if (user != null) {
        // Redirect from register page (unless upgrading from anonymous or activating teacher-created account)
        if (path.startsWith(AppRoutes.register)) {
          final isUpgrade = state.uri.queryParameters['upgrade'] == 'true';
          // Allow upgrade flow for anonymous users
          if (user.isAnonymous && isUpgrade) {
            return null; // Allow access
          }
          // Non-anonymous logged in users shouldn't register again
          // EXCEPTION: Users with needsPasswordChange are activating teacher-created accounts
          if (!user.isAnonymous) {
            // Allow users activating teacher-created accounts to stay on register page
            if (UserDataService.instance.needsPasswordChange) {
              return null; // Allow access to complete activation
            }
            // If email not verified, go to verify (already handled above, but just in case)
            if (!user.emailVerified && hasEmail) {
              return AppRoutes.verifyEmail;
            }
            return '/';
          }
        }

        // Note: verify-email is handled at the top of this function
        // Note: /onboarding redirect is handled in its own route redirect below
      }

      // ========================================
      // TEACHER-CREATED ACCOUNT ACTIVATION CHECK
      // ========================================
      // Users with needsPasswordChange must complete activation at register page
      // IMPORTANT: Only check this for non-register paths to avoid redirect loops
      if (user != null && !path.startsWith(AppRoutes.register)) {
        final needsPasswordChange =
            UserDataService.instance.needsPasswordChange;
        debugPrint(
            'Router: Checking needsPasswordChange for path=$path, value=$needsPasswordChange');
        if (needsPasswordChange) {
          debugPrint(
              'Router: Redirecting to /register/student because needsPasswordChange=true');
          return '/register/student';
        }
      }

      // ========================================
      // ONBOARDING CHECK
      // ========================================
      // Don't redirect if already on onboarding, login, register (or sub-routes), or verify-email page
      if (path.startsWith(AppRoutes.onboarding) ||
          path == AppRoutes.login ||
          path.startsWith(AppRoutes.register) ||
          path == AppRoutes.verifyEmail) {
        return null;
      }

      // Not logged in (guest): only show onboarding entry if they haven't completed it on this device.
      // Guest completion is stored in device prefs; if already seen, allow destination (e.g. home).
      if (user == null) {
        final hasSeenOnboarding = OnboardingService.hasSeenOnboardingSync();
        if (hasSeenOnboarding) return null; // Guest already completed onboarding, stay on destination
        final returnPath = (path == '/' || path.isEmpty) ? '/' : path;
        final returnTo = Uri.encodeComponent(returnPath);
        return '${AppRoutes.onboarding}?returnTo=$returnTo';
      }
      // Logged in: only send to onboarding if profile says not completed.
      // After completing onboarding, markOnboardingCompleted() runs before context.go(destination),
      // so cache is updated and hasSeenOnboardingSync() is true — we never redirect back to onboarding.
      final hasSeenOnboarding = OnboardingService.hasSeenOnboardingSync();
      if (!hasSeenOnboarding) {
        final returnPath = (path == '/' || path.isEmpty) ? '/' : path;
        final returnTo = Uri.encodeComponent(returnPath);
        return '${AppRoutes.onboarding}/check?returnTo=$returnTo';
      }

      // NOTE: Auth check for /learn routes is handled by the LearnPage itself
      // which shows a "Login Required" screen with a login button
      // This allows users to see what they need to login for

      return null; // No redirect needed
    },
    routes: [
      // ========================================
      // FULLSCREEN ROUTES (outside the shell)
      // ========================================

      // Onboarding entry route (first screen with Guest/Login/Register)
      // Logged-in users skip this and go directly to carousel (if onboarding not done)
      // or to home (if onboarding already completed)
      GoRoute(
        path: AppRoutes.onboarding,
        redirect: (context, state) {
          final user = FirebaseAuth.instance.currentUser;
          final hasSeenOnboarding = OnboardingService.hasSeenOnboardingSync();

          // Parse returnTo; use canonical / for home
          final returnToParam = state.uri.queryParameters['returnTo'];
          String returnTo = '/';
          if (returnToParam != null && returnToParam.isNotEmpty) {
            try {
              returnTo = Uri.decodeComponent(returnToParam);
            } catch (_) {
              returnTo = returnToParam;
            }
            if (!returnTo.startsWith('/')) returnTo = '/$returnTo';
            if (returnTo == '/home') returnTo = '/';
          }

          // If user is logged in AND has completed onboarding, redirect to returnTo or home
          if (user != null && hasSeenOnboarding) {
            return returnTo;
          }

          // If user is logged in but hasn't seen onboarding, skip entry and go to carousel
          if (user != null) {
            return '/onboarding/carousel?returnTo=${Uri.encodeComponent(returnTo)}&mode=registered';
          }

          return null; // Show entry screen for non-logged-in users who need onboarding
        },
        pageBuilder: (context, state) {
          final returnToParam = state.uri.queryParameters['returnTo'];
          String? returnTo;
          if (returnToParam != null && returnToParam.isNotEmpty) {
            try {
              returnTo = Uri.decodeComponent(returnToParam);
            } catch (_) {
              returnTo = returnToParam;
            }
          }
          return fadeSlidePage(
            key: state.pageKey,
            child: OnboardingEntryScreen(returnTo: returnTo),
            slideFromBottom: true,
          );
        },
        routes: [
          // Gate: load onboarding status before opening carousel; only show onboarding if needed
          GoRoute(
            path: 'check',
            builder: (context, state) {
              final returnToParam = state.uri.queryParameters['returnTo'];
              String? returnTo;
              if (returnToParam != null && returnToParam.isNotEmpty) {
                try {
                  returnTo = Uri.decodeComponent(returnToParam);
                } catch (_) {
                  returnTo = returnToParam;
                }
              }
              return OnboardingCheckScreen(returnTo: returnTo);
            },
          ),
        ],
      ),

      // Onboarding carousel route (4-slide Dóri-led tour)
      // If user has already completed onboarding, redirect to destination (never back to onboarding/landing)
      GoRoute(
        path: '/onboarding/carousel',
        redirect: (context, state) {
          final hasSeenOnboarding = OnboardingService.hasSeenOnboardingSync();

          // If onboarding already completed, redirect to returnTo or home (canonical path)
          if (hasSeenOnboarding) {
            final returnToParam = state.uri.queryParameters['returnTo'];
            if (returnToParam != null && returnToParam.isNotEmpty) {
              try {
                String decoded = Uri.decodeComponent(returnToParam);
                if (!decoded.startsWith('/')) decoded = '/$decoded';
                if (decoded == '/home') decoded = '/';
                return decoded;
              } catch (_) {
                final p = returnToParam.startsWith('/') ? returnToParam : '/$returnToParam';
                return p == '/home' ? '/' : p;
              }
            }
            return '/';
          }
          return null; // Allow access to carousel
        },
        pageBuilder: (context, state) {
          final returnToParam = state.uri.queryParameters['returnTo'];
          String? returnTo;
          if (returnToParam != null && returnToParam.isNotEmpty) {
            try {
              returnTo = Uri.decodeComponent(returnToParam);
            } catch (_) {
              returnTo = returnToParam;
            }
          }
          final mode = state.uri.queryParameters['mode'] ?? 'guest';

          return fadeSlidePage(
            key: state.pageKey,
            child: OnboardingCarouselScreen(
              returnTo: returnTo,
              mode: mode,
            ),
            slideFromBottom: true,
          );
        },
      ),

      // Login/Auth route (fullscreen) – smooth transition
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) {
          final returnTo = state.uri.queryParameters['returnTo'];
          final fromOnboarding =
              state.uri.queryParameters['fromOnboarding'] == 'true';
          return slideFromRightPage(
            key: state.pageKey,
            child: AuthPage(
              returnTo: returnTo,
              fromOnboarding: fromOnboarding,
            ),
          );
        },
      ),

      // Registration route – all flows go through role selection (no non-role registration)
      // /register and /register?upgrade=true both redirect to /register/role with query params
      GoRoute(
        path: AppRoutes.register,
        redirect: (context, state) {
          final fullPath = state.uri.path;
          if (fullPath != '/register') return null;

          final q = state.uri.queryParameters;
          final upgrade = q['upgrade'] == 'true' ? 'upgrade=true' : '';
          final returnTo = q['returnTo'] != null && q['returnTo']!.isNotEmpty
              ? 'returnTo=${Uri.encodeComponent(q['returnTo']!)}'
              : '';
          final query = [upgrade, returnTo].where((e) => e.isNotEmpty).join('&');
          return '/register/role${query.isEmpty ? '' : '?$query'}';
        },
        routes: [
          GoRoute(
            path: 'role',
            pageBuilder: (context, state) => fadeSlidePage(
              key: state.pageKey,
              child: RoleSelectionPage(
                returnTo: state.uri.queryParameters['returnTo'],
                isUpgrade: state.uri.queryParameters['upgrade'] == 'true',
              ),
            ),
          ),
          GoRoute(
            path: 'personal',
            pageBuilder: (context, state) => slideFromRightPage(
              key: state.pageKey,
              child: PersonalRegistrationPage(
                returnTo: state.uri.queryParameters['returnTo'],
                isUpgrade: state.uri.queryParameters['upgrade'] == 'true',
              ),
            ),
          ),
          GoRoute(
            path: 'teacher',
            pageBuilder: (context, state) => slideFromRightPage(
              key: state.pageKey,
              child: TeacherRegistrationPage(
                returnTo: state.uri.queryParameters['returnTo'],
                isUpgrade: state.uri.queryParameters['upgrade'] == 'true',
              ),
            ),
          ),
          GoRoute(
            path: 'student',
            pageBuilder: (context, state) => slideFromRightPage(
              key: state.pageKey,
              child: StudentRegistrationPage(
                returnTo: state.uri.queryParameters['returnTo'],
                isUpgrade: state.uri.queryParameters['upgrade'] == 'true',
              ),
            ),
          ),
        ],
      ),

      // Email verification route (fullscreen - blocks unverified users)
      GoRoute(
        path: AppRoutes.verifyEmail,
        pageBuilder: (context, state) {
          final returnTo = state.uri.queryParameters['returnTo'];
          return fadeSlidePage(
            key: state.pageKey,
            child: EmailVerificationPage(returnTo: returnTo),
          );
        },
      ),

      // Recordings route (fullscreen)
      GoRoute(
        path: AppRoutes.recordings,
        builder: (context, state) => RecordingsPage(
          onBack: () => context.go(AppRoutes.settings),
        ),
      ),

      // Tone Configuration route (fullscreen, requires auth)
      GoRoute(
        path: AppRoutes.toneConfiguration,
        builder: (context, state) => AuthRequiredWrapper(
          onBack: () => context.go(AppRoutes.settings),
          child: const ToneConfigurationPage(),
        ),
      ),

      // Upgrade account route - redirects to registration with upgrade=true
      GoRoute(
        path: AppRoutes.upgradeAccount,
        redirect: (context, state) =>
            '${AppRoutes.register}?upgrade=true&returnTo=${Uri.encodeComponent('/home')}',
      ),

      // ========================================
      // EDUCATION ROUTES (Teacher & Student)
      // ========================================

      // Teacher dashboard and class management
      GoRoute(
        path: '/teacher',
        builder: (context, state) => AuthRequiredWrapper(
          onBack: () => context.go('/'),
          child: const TeacherDashboardPage(),
        ),
        routes: [
          GoRoute(
            path: 'class/:classId',
            builder: (context, state) {
              final classId = state.pathParameters['classId']!;
              return AuthRequiredWrapper(
                onBack: () => context.go('/teacher'),
                child: ClassDetailPage(classId: classId),
              );
            },
            routes: [
              GoRoute(
                path: 'settings',
                builder: (context, state) {
                  final classId = state.pathParameters['classId']!;
                  // TODO: Implement class settings page
                  return AuthRequiredWrapper(
                    onBack: () => context.go('/teacher/class/$classId'),
                    child: ClassDetailPage(classId: classId),
                  );
                },
              ),
              // Assignment create
              GoRoute(
                path: 'assignment/new',
                builder: (context, state) {
                  final classId = state.pathParameters['classId']!;
                  return AuthRequiredWrapper(
                    onBack: () => context.go('/teacher/class/$classId'),
                    child: AssignmentCreateEditPage(classId: classId),
                  );
                },
              ),
              // Assignment detail (teacher view with stats)
              GoRoute(
                path: 'assignment/:assignmentId',
                builder: (context, state) {
                  final classId = state.pathParameters['classId']!;
                  final assignmentId = state.pathParameters['assignmentId']!;
                  return AuthRequiredWrapper(
                    onBack: () => context.go('/teacher/class/$classId'),
                    child: AssignmentDetailTeacherPage(
                      classId: classId,
                      assignmentId: assignmentId,
                      onStudentTap: (studentUid) {
                        context.go(
                            '/teacher/class/$classId/assignment/$assignmentId/student/$studentUid');
                      },
                    ),
                  );
                },
                routes: [
                  // Assignment edit
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) {
                      final classId = state.pathParameters['classId']!;
                      final assignmentId =
                          state.pathParameters['assignmentId']!;
                      // TODO: Load assignment and pass to edit page
                      return AuthRequiredWrapper(
                        onBack: () => context.go(
                            '/teacher/class/$classId/assignment/$assignmentId'),
                        child: AssignmentCreateEditPage(classId: classId),
                      );
                    },
                  ),
                  // Student detail view (teacher drilling into student's work)
                  GoRoute(
                    path: 'student/:studentUid',
                    builder: (context, state) {
                      final classId = state.pathParameters['classId']!;
                      final assignmentId =
                          state.pathParameters['assignmentId']!;
                      // final studentUid = state.pathParameters['studentUid']!;
                      // TODO: Implement StudentDetailPage for teacher view
                      return AuthRequiredWrapper(
                        onBack: () => context.go(
                            '/teacher/class/$classId/assignment/$assignmentId'),
                        child: AssignmentDetailTeacherPage(
                          classId: classId,
                          assignmentId: assignmentId,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),

      // Student dashboard and class features
      GoRoute(
        path: '/student',
        builder: (context, state) => AuthRequiredWrapper(
          onBack: () => context.go('/'),
          child: const StudentDashboardPage(),
        ),
        routes: [
          GoRoute(
            path: 'onboarding',
            redirect: (context, state) {
              // Teacher-created accounts should complete activation through register page
              return '/register/student';
            },
            builder: (context, state) => const Scaffold(),
          ),
          GoRoute(
            path: 'join-class',
            redirect: (context, state) {
              // Redirect to class management in settings for logged-in users
              return '/settings/classes';
            },
            builder: (context, state) => const Scaffold(),
          ),
          GoRoute(
            path: 'assignments',
            builder: (context, state) => AuthRequiredWrapper(
              onBack: () => context.go('/student'),
              child: StudentAssignmentsPage(
                onAssignmentTap: (classId, assignment) {
                  context.go(
                      '/student/class/$classId/assignment/${assignment.id}');
                },
              ),
            ),
          ),
          // Student class-specific routes
          GoRoute(
            path: 'class/:classId/assignment/:assignmentId',
            builder: (context, state) {
              final classId = state.pathParameters['classId']!;
              final assignmentId = state.pathParameters['assignmentId']!;
              return AuthRequiredWrapper(
                onBack: () => context.go('/student/assignments'),
                child: StudentAssignmentDetailPage(
                  classId: classId,
                  assignmentId: assignmentId,
                  onExerciseTap: (exerciseId) {
                    // Navigate to exercise with assignment context
                    context.go(
                        '/learn?exercise=$exerciseId&level=mittelstufe&assignmentId=$assignmentId&classId=$classId');
                  },
                ),
              );
            },
          ),
          // Student stats page
          GoRoute(
            path: 'stats',
            builder: (context, state) => AuthRequiredWrapper(
              onBack: () => context.go('/student'),
              child: const StudentStatsPage(),
            ),
          ),
          GoRoute(
            path: 'assignment/:assignmentId',
            builder: (context, state) {
              // TODO: Use assignmentId when implementing assignment detail page
              // final assignmentId = state.pathParameters['assignmentId']!;
              return AuthRequiredWrapper(
                onBack: () => context.go('/student/assignments'),
                child: const StudentDashboardPage(),
              );
            },
          ),
          GoRoute(
            path: 'recommendations',
            builder: (context, state) => AuthRequiredWrapper(
              onBack: () => context.go('/student'),
              child:
                  const StudentDashboardPage(), // TODO: Create recommendations page
            ),
          ),
        ],
      ),

      // ========================================
      // SHELL ROUTES (with navigation bar)
      // ========================================

      // Shell route with navigation bar
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) {
          // Determine current tab index from location
          final location = state.uri.path;
          int currentIndex = 0;
          if (location.startsWith('/control')) {
            currentIndex = 1;
          } else if (location.startsWith('/learn')) {
            currentIndex = 2;
          } else if (location.startsWith('/my-class') ||
              location.startsWith('/class')) {
            currentIndex = 3;
          } else if (location.startsWith('/settings')) {
            currentIndex = 4;
          }

          return ShellScaffold(
            currentIndex: currentIndex,
            child: child,
          );
        },
        routes: [
          // Home
          GoRoute(
            path: '/',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: HomePage(key: ValueKey('home')),
            ),
          ),

          // Control
          GoRoute(
            path: '/control',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: ControlPage(key: ValueKey('control'), isVisible: true),
            ),
          ),

          // Settings
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) => const NoTransitionPage(
              child: SettingsPage(key: ValueKey('settings')),
            ),
          ),

          // My Class - class management for teachers, students, personal users
          GoRoute(
            path: '/my-class',
            pageBuilder: (context, state) => NoTransitionPage(
              child: AuthRequiredWrapper(
                onBack: () => context.go('/'),
                child: const MyClassPage(key: ValueKey('my-class')),
              ),
            ),
          ),

          // Class detail page (accessible from my-class)
          // URL: /class/{classId} - allows direct linking and refresh
          GoRoute(
            path: '/class/:classId',
            pageBuilder: (context, state) {
              final classId = state.pathParameters['classId']!;
              return NoTransitionPage(
                key: ValueKey('class-$classId'),
                child: AuthRequiredWrapper(
                  onBack: () => context.go('/my-class'),
                  child: ClassDetailPage(
                    key: ValueKey('class-detail-$classId'),
                    classId: classId,
                  ),
                ),
              );
            },
            routes: [
              // Create new assignment from class detail
              GoRoute(
                path: 'assignment/new',
                builder: (context, state) {
                  final classId = state.pathParameters['classId']!;
                  return AuthRequiredWrapper(
                    onBack: () => context.go('/class/$classId'),
                    child: AssignmentCreateEditPage(classId: classId),
                  );
                },
              ),
              // View assignment detail (teacher view)
              GoRoute(
                path: 'assignment/:assignmentId',
                builder: (context, state) {
                  final classId = state.pathParameters['classId']!;
                  final assignmentId = state.pathParameters['assignmentId']!;
                  return AuthRequiredWrapper(
                    onBack: () => context.go('/class/$classId'),
                    child: AssignmentDetailTeacherPage(
                      classId: classId,
                      assignmentId: assignmentId,
                      onStudentTap: (studentUid) {
                        context.go(
                            '/class/$classId/assignment/$assignmentId/student/$studentUid');
                      },
                    ),
                  );
                },
                routes: [
                  // Edit assignment
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) {
                      final classId = state.pathParameters['classId']!;
                      // TODO: Load existing assignment for edit
                      return AuthRequiredWrapper(
                        onBack: () => context.go('/class/$classId'),
                        child: AssignmentCreateEditPage(classId: classId),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),

          // Learn - main page and sub-routes (sub-paths like /learn/exercise-builder must keep their URL)
          GoRoute(
            path: '/learn',
            redirect: (context, state) {
              final path = state.uri.path;
              // Only run query-param redirect when we're exactly on /learn (no sub-path)
              if (path != '/learn' && path != '/learn/') return null;

              // Check for exercise and level query parameters to navigate directly
              final exerciseId = state.uri.queryParameters['exercise'];
              final levelId = state.uri.queryParameters['level'];

              if (exerciseId != null && levelId != null) {
                // Map exercise IDs to routes
                switch (exerciseId) {
                  case 'high_low_tones':
                    return AppRoutes.elementaryHighLowTones;
                  case 'build_steamflow':
                    return AppRoutes.intermediateBuildSteamflow;
                  case 'sound-propagation':
                    return AppRoutes.intermediateSoundPropagation;
                  case 'harmonics':
                    return AppRoutes.intermediateHarmonics;
                  case 'sound-speed':
                    return AppRoutes.intermediateSoundSpeed;
                  case 'beat':
                    return AppRoutes.advancedBeat;
                  default:
                    // If exercise not found, go to level page
                    if (levelId == 'grundschule') {
                      return AppRoutes.elementary;
                    } else if (levelId == 'mittelstufe') {
                      return AppRoutes.intermediate;
                    } else if (levelId == 'oberstufe') {
                      return AppRoutes.advanced;
                    }
                }
              }
              return null; // No redirect, show learn page
            },
            pageBuilder: (context, state) => NoTransitionPage(
              child: LearnMainPage(
                key: const ValueKey('learn'),
                onNavigateToSettings: () => context.go(AppRoutes.settings),
              ),
            ),
            routes: [
              // Elementary (Grundschule)
              GoRoute(
                path: 'elementary',
                builder: (context, state) => AuthRequiredWrapper(
                  onBack: () => context.go(AppRoutes.learn),
                  child: GrundschuleExercisesPage(
                    onBack: () => context.go(AppRoutes.learn),
                    onExerciseSelected: (exerciseId) {
                      if (exerciseId == 'high_low_tones') {
                        context.go(AppRoutes.elementaryHighLowTones);
                      }
                    },
                  ),
                ),
                routes: [
                  // High Low Tones exercise with slide support
                  GoRoute(
                    path: 'high_low_tones',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.elementary),
                      child: HighLowTonesExercisePage(
                        onBack: () => context.go(AppRoutes.elementary),
                        bleController: BleController.I,
                        isVisible: true,
                      ),
                    ),
                    routes: [
                      // Slide-based navigation: /learn/elementary/high_low_tones/:slide
                      // slide can be: 1-8 for lesson steps, or "exercise" for exercise mode
                      GoRoute(
                        path: ':slide',
                        builder: (context, state) {
                          final slide = state.pathParameters['slide'] ?? '';
                          return AuthRequiredWrapper(
                            onBack: () => context.go(AppRoutes.elementary),
                            child: HighLowTonesExercisePage(
                              onBack: () => context.go(AppRoutes.elementary),
                              bleController: BleController.I,
                              isVisible: true,
                              initialSlide: slide,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),

              // Intermediate (Mittelstufe)
              GoRoute(
                path: 'intermediate',
                builder: (context, state) => AuthRequiredWrapper(
                  onBack: () => context.go(AppRoutes.learn),
                  child: MittelstufeExercisesPage(
                    onBack: () => context.go(AppRoutes.learn),
                    onExerciseSelected: (exerciseId) {
                      if (exerciseId == 'build_steamflow') {
                        context.go(AppRoutes.intermediateBuildSteamflow);
                      } else if (exerciseId == 'sound-propagation') {
                        context.go(AppRoutes.intermediateSoundPropagation);
                      } else if (exerciseId == 'harmonics') {
                        context.go(AppRoutes.intermediateHarmonics);
                      } else if (exerciseId == 'sound-speed') {
                        context.go(AppRoutes.intermediateSoundSpeed);
                      }
                    },
                  ),
                ),
                routes: [
                  // Build STEAMflow exercise with slide support
                  GoRoute(
                    path: 'build_steamflow',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.intermediate),
                      child: BuildSteamflowExercisePage(
                        onBack: () => context.go(AppRoutes.intermediate),
                      ),
                    ),
                    routes: [
                      // Slide-based navigation: /learn/intermediate/build_steamflow/:slide
                      // slide can be: 1-7 for building guide steps, or "config" for configuration
                      GoRoute(
                        path: ':slide',
                        builder: (context, state) {
                          final slide = state.pathParameters['slide'] ?? '';
                          return AuthRequiredWrapper(
                            onBack: () => context.go(AppRoutes.intermediate),
                            child: BuildSteamflowExercisePage(
                              onBack: () => context.go(AppRoutes.intermediate),
                              initialSlide: slide,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  // Sound Propagation exercise with slide support
                  GoRoute(
                    path: 'sound-propagation',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.intermediate),
                      child: SchallausbreitungExercisePage(
                        onBack: () => context.go(AppRoutes.intermediate),
                        bleController: BleController.I,
                        isVisible: true,
                      ),
                    ),
                    routes: [
                      // Slide-based navigation: /learn/intermediate/sound-propagation/:slide
                      // slide can be: 1-6 for lesson steps, or "exercise" for exercise mode
                      GoRoute(
                        path: ':slide',
                        builder: (context, state) {
                          final slide = state.pathParameters['slide'] ?? '';
                          return AuthRequiredWrapper(
                            onBack: () => context.go(AppRoutes.intermediate),
                            child: SchallausbreitungExercisePage(
                              onBack: () => context.go(AppRoutes.intermediate),
                              bleController: BleController.I,
                              isVisible: true,
                              initialSlide: slide,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  // Harmonics exercise with slide support
                  GoRoute(
                    path: 'harmonics',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.intermediate),
                      child: HarmonicsExercisePage(
                        onBack: () => context.go(AppRoutes.intermediate),
                        bleController: BleController.I,
                        isVisible: true,
                      ),
                    ),
                    routes: [
                      // Slide-based navigation: /learn/intermediate/harmonics/:slide
                      // slide can be: 1-7 for lesson steps, or "exercise" for all exercise stages
                      GoRoute(
                        path: ':slide',
                        builder: (context, state) {
                          final slide = state.pathParameters['slide'] ?? '';
                          return AuthRequiredWrapper(
                            onBack: () => context.go(AppRoutes.intermediate),
                            child: HarmonicsExercisePage(
                              onBack: () => context.go(AppRoutes.intermediate),
                              bleController: BleController.I,
                              isVisible: true,
                              initialSlide: slide,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  // Speed of Sound exercise (single URL, no sub-routes)
                  GoRoute(
                    path: 'sound-speed',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.intermediate),
                      child: SoundSpeedExercisePage(
                        onBack: () => context.go(AppRoutes.intermediate),
                        bleController: BleController.I,
                        isVisible: true,
                      ),
                    ),
                  ),
                ],
              ),

              // Advanced (Oberstufe)
              GoRoute(
                path: 'advanced',
                builder: (context, state) => AuthRequiredWrapper(
                  onBack: () => context.go(AppRoutes.learn),
                  child: OberstufeExercisesPage(
                    onBack: () => context.go(AppRoutes.learn),
                    onExerciseSelected: (exerciseId) {
                      if (exerciseId == 'beat') {
                        context.go(AppRoutes.advancedBeat);
                      }
                    },
                  ),
                ),
                routes: [
                  // Beat (Schwebung) exercise with slide support
                  GoRoute(
                    path: 'beat',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.advanced),
                      child: BeatExercisePage(
                        onBack: () => context.go(AppRoutes.advanced),
                        bleController: BleController.I,
                        isVisible: true,
                      ),
                    ),
                    routes: [
                      // Slide-based navigation: /learn/advanced/beat/:slide
                      // slide can be: 1-5 for lesson steps, or "exercise" for exercise mode
                      GoRoute(
                        path: ':slide',
                        builder: (context, state) {
                          final slide = state.pathParameters['slide'] ?? '';
                          return AuthRequiredWrapper(
                            onBack: () => context.go(AppRoutes.advanced),
                            child: BeatExercisePage(
                              onBack: () => context.go(AppRoutes.advanced),
                              bleController: BleController.I,
                              isVisible: true,
                              initialSlide: slide,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),

              // Games
              GoRoute(
                path: 'games',
                builder: (context, state) => AuthRequiredWrapper(
                  onBack: () => context.go(AppRoutes.learn),
                  child: GamesPage(
                    onBack: () => context.go(AppRoutes.learn),
                    onGameSelected: (gameType) {
                      final route = switch (gameType) {
                        GameType.followPattern => AppRoutes.gameFollowPattern,
                        GameType.distanceChallenge =>
                          AppRoutes.gameDistanceChallenge,
                        GameType.speedTest => AppRoutes.gameSpeedTest,
                      };
                      context.go(route);
                    },
                  ),
                ),
                routes: [
                  GoRoute(
                    path: 'follow-pattern',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.games),
                      child: GameFollowPatternPage(
                        onBack: () => context.go(AppRoutes.games),
                        isVisible: true,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'distance-challenge',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.games),
                      child: GameDistanceChallengePage(
                        onBack: () => context.go(AppRoutes.games),
                        isVisible: true,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'speed-test',
                    builder: (context, state) => AuthRequiredWrapper(
                      onBack: () => context.go(AppRoutes.games),
                      child: GameSpeedTestPage(
                        onBack: () => context.go(AppRoutes.games),
                        isVisible: true,
                      ),
                    ),
                  ),
                ],
              ),

              // Exercise Builder: list + new + :id (each has its own URL: /learn/exercise-builder, /learn/exercise-builder/new, /learn/exercise-builder/:id)
              GoRoute(
                path: 'exercise-builder',
                pageBuilder: (context, state) => NoTransitionPage(
                  key: ValueKey('exercise-builder-list-${state.uri.path}'),
                  child: AuthRequiredWrapper(
                    onBack: () => context.go(AppRoutes.learn),
                    child: ExerciseBuilderListPage(
                      onBack: () => context.go(AppRoutes.learn),
                    ),
                  ),
                ),
                routes: [
                  GoRoute(
                    path: 'new',
                    pageBuilder: (context, state) => NoTransitionPage(
                      key: const ValueKey('exercise-builder-new'),
                      child: AuthRequiredWrapper(
                        onBack: () => context.go(AppRoutes.exerciseBuilder),
                        child: ExerciseBuilderPage(
                          onBack: () => context.go(AppRoutes.exerciseBuilder),
                          exerciseId: null,
                        ),
                      ),
                    ),
                  ),
                  GoRoute(
                    path: ':id',
                    pageBuilder: (context, state) {
                      final id = state.pathParameters['id']!;
                      return NoTransitionPage(
                        key: ValueKey('exercise-builder-$id'),
                        child: AuthRequiredWrapper(
                          onBack: () => context.go(AppRoutes.exerciseBuilder),
                          child: ExerciseBuilderPage(
                            onBack: () => context.go(AppRoutes.exerciseBuilder),
                            exerciseId: id,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),

              // Songs
              GoRoute(
                path: 'songs',
                builder: (context, state) => AuthRequiredWrapper(
                  onBack: () => context.go(AppRoutes.learn),
                  child: SongsPage(
                    onBack: () => context.go(AppRoutes.learn),
                    onSongSelected: (song, mode) {
                      // Store song in extra and navigate
                      if (mode == SongMode.learn) {
                        context.go(AppRoutes.songTutorial, extra: song);
                      } else {
                        context.go(AppRoutes.songPlay, extra: song);
                      }
                    },
                  ),
                ),
                routes: [
                  GoRoute(
                    path: 'tutorial',
                    builder: (context, state) {
                      final song = state.extra as Song?;
                      if (song == null) {
                        // Redirect to songs if no song selected
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          context.go(AppRoutes.songs);
                        });
                        return const Center(child: CircularProgressIndicator());
                      }
                      return AuthRequiredWrapper(
                        onBack: () => context.go(AppRoutes.songs),
                        child: SongTutorialPage(
                          song: song,
                          onBack: () => context.go(AppRoutes.songs),
                          isVisible: true,
                        ),
                      );
                    },
                  ),
                  GoRoute(
                    path: 'play',
                    builder: (context, state) {
                      final song = state.extra as Song?;
                      if (song == null) {
                        // Redirect to songs if no song selected
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          context.go(AppRoutes.songs);
                        });
                        return const Center(child: CircularProgressIndicator());
                      }
                      return AuthRequiredWrapper(
                        onBack: () => context.go(AppRoutes.songs),
                        child: SongPlayPage(
                          song: song,
                          onBack: () => context.go(AppRoutes.songs),
                          isVisible: true,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => NotFoundPage(
      attemptedPath: state.uri.toString(),
    ),
  );

  return _cachedRouter!;
}
