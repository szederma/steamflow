// lib/services/localization_service.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supported languages in the app
enum AppLanguage {
  english('en', 'English'),
  german('de', 'Deutsch'),
  hungarian('hu', 'Magyar');

  final String code;
  final String displayName;
  const AppLanguage(this.code, this.displayName);

  static AppLanguage fromCode(String code) {
    return AppLanguage.values.firstWhere(
      (lang) => lang.code == code,
      orElse: () => AppLanguage.english,
    );
  }
}

/// Singleton service for managing app localization
class LocalizationService extends ChangeNotifier {
  static final LocalizationService _instance = LocalizationService._internal();
  static LocalizationService get instance => _instance;
  factory LocalizationService() => _instance;

  LocalizationService._internal();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  AppLanguage _currentLanguage = AppLanguage.english;
  bool _initialized = false;

  /// Temporary override for preview mode (e.g. exercise with fixed language).
  /// When non-null, [tr] / [translate] use this language code instead of [_currentLanguage].
  String? _previewLanguageOverride;

  /// Current language
  AppLanguage get currentLanguage => _currentLanguage;

  /// Current language code
  String get languageCode => _currentLanguage.code;

  /// The language code actually used for translations (respects preview override).
  String get effectiveLanguageCode => _previewLanguageOverride ?? _currentLanguage.code;

  /// Set a temporary language override used by [tr] during exercise preview.
  /// Pass `null` to clear. Does **not** persist to storage.
  void setPreviewLanguageOverride(String? langCode) {
    if (_previewLanguageOverride == langCode) return;
    _previewLanguageOverride = langCode;
  }

  /// Whether the service is initialized
  bool get isInitialized => _initialized;

  /// Initialize the localization service
  Future<void> initialize() async {
    if (_initialized) return;

    // First, try to load from local storage (for offline/fast access)
    final prefs = await SharedPreferences.getInstance();
    final savedCode = prefs.getString('app_language');
    if (savedCode != null) {
      _currentLanguage = AppLanguage.fromCode(savedCode);
    }

    // If user is logged in, try to load from Firestore
    final user = _auth.currentUser;
    if (user != null) {
      try {
        final doc = await _db
            .collection('users')
            .doc(user.uid)
            .collection('settings')
            .doc('preferences')
            .get();

        if (doc.exists) {
          final langCode = doc.data()?['language'] as String?;
          if (langCode != null) {
            _currentLanguage = AppLanguage.fromCode(langCode);
            // Sync to local storage
            await prefs.setString('app_language', _currentLanguage.code);
          }
        }
      } catch (e) {
        debugPrint('Error loading language preference: $e');
      }
    }

    _initialized = true;
    notifyListeners();
  }

  /// Set the app language
  Future<void> setLanguage(AppLanguage language) async {
    if (_currentLanguage == language) return;

    _currentLanguage = language;
    notifyListeners();

    // Save to local storage
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_language', language.code);

    // If user is logged in AND verified, save to Firestore
    // (Unverified users can also save language preference per Firestore rules)
    final user = _auth.currentUser;
    if (user != null) {
      try {
        await _db
            .collection('users')
            .doc(user.uid)
            .collection('settings')
            .doc('preferences')
            .set({
          'language': language.code,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Error saving language preference: $e');
      }
    }
  }

  /// Sync language preference from Firebase when user logs in
  /// This should be called after successful login/sign in
  Future<void> syncLanguageFromAccount() async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      final doc = await _db
          .collection('users')
          .doc(user.uid)
          .collection('settings')
          .doc('preferences')
          .get();

      if (doc.exists) {
        final langCode = doc.data()?['language'] as String?;
        if (langCode != null) {
          final language = AppLanguage.fromCode(langCode);
          if (_currentLanguage != language) {
            _currentLanguage = language;
            // Also save to local storage for consistency
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('app_language', language.code);
            notifyListeners();
            debugPrint('Language synced from account: ${language.displayName}');
          }
        }
      }
    } catch (e) {
      debugPrint('Error syncing language from account: $e');
    }
  }

  /// Get a translated string by key (respects preview override).
  String translate(String key) {
    final code = _previewLanguageOverride ?? _currentLanguage.code;
    final translations = _translations[code];
    return translations?[key] ?? _translations['en']?[key] ?? key;
  }

  /// Shorthand for translate
  String tr(String key) => translate(key);

  /// Get translations map for current language (respects preview override).
  Map<String, String> get translations =>
      _translations[_previewLanguageOverride ?? _currentLanguage.code] ?? _translations['en']!;

  // ============================================
  // TRANSLATIONS
  // ============================================

  static final Map<String, Map<String, String>> _translations = {
    'en': _englishTranslations,
    'de': _germanTranslations,
    'hu': _hungarianTranslations,
  };

  static const Map<String, String> _englishTranslations = {
    // ============================================
    // GENERAL / COMMON
    // ============================================
    'app_name': 'STEAMflow',
    'back': 'Back',
    'cancel': 'Cancel',
    'save': 'Save',
    'delete': 'Delete',
    'confirm': 'Confirm',
    'ok': 'OK',
    'yes': 'Yes',
    'no': 'No',
    'error': 'Error',
    'success': 'Success',
    'loading': 'Loading...',
    'retry': 'Retry',
    'close': 'Close',
    'done': 'Done',
    'next': 'Next',
    'skip': 'Skip',
    'continue': 'Continue',
    'get_started': 'Get Started',
    'login_create_account': 'Log In / Create Account',
    'continue_as_guest': 'Continue as Guest',
    'log_in': 'Log in',
    'register': 'Register',
    'language': 'Language',
    'start_exploring': 'Start exploring',
    'experiment_with_sound': 'Experiment with sound, motion, and real science.',
    'meet_dori': 'Meet Dóri',
    'connect_your_instrument': 'Connect your instrument',
    'control_sound_with_movement': 'Control sound with movement',
    'learn_with_short_missions': 'Learn with short missions',

    // Onboarding slide titles
    'meet_your_ai_guide': 'Meet Your AI Guide',
    'connect_your_device': 'Connect Your Device',
    'control_with_movement': 'Control With Movement',
    'learn_by_doing': 'Learn By Doing',

    // Dóri AI assistant messages
    'dori_intro_message':
        "Hi, I'm Dóri — your personal AI assistant! 👋 I'll be here whenever you need help understanding sound, physics, or how to use STEAMflow. Just tap 'Ask Dóri' anytime!",
    'dori_connect_message':
        "Let's connect your STEAMflow instrument via Bluetooth. Once connected, you'll be able to control sound with your hands! If you run into any issues, I'm here to help.",
    'dori_control_message':
        "This is where the magic happens! Move your hand closer or farther from the sensor to change pitch and volume. It's like conducting your own orchestra with physics!",
    'dori_learn_message':
        "In the Learn section, you'll complete fun missions: predict what will happen, test it out, observe the results, and explain what you discovered. Science made fun!",

    // Slide subtitles
    'slide1_subtitle': 'Your personal learning companion',
    'slide2_subtitle': 'Wireless Bluetooth connection',
    'slide3_subtitle': 'Turn motion into music',
    'slide4_subtitle': 'Explore, experiment, discover',

    // Additional onboarding keys
    'your_ai_assistant': 'Your AI Assistant',
    'dori_welcome_message':
        "Hello! 👋 I'm Dóri, your personal AI learning companion. I'm here to guide you through the fascinating world of sound, music, and physics. Ask me anything, anytime!",
    'sound': 'Sound',
    'physics': 'Physics',
    'tech': 'Tech',

    'refresh': 'Refresh',
    'replay_note': 'Replay Note',
    'failed_update_username': 'Failed to update username. Please try again.',
    'failed_change_password': 'Failed to change password. Please try again.',
    'failed_delete_account': 'Failed to delete account. Please try again.',
    'search': 'Search',
    'settings': 'Settings',
    'version': 'Version',

    // ============================================
    // NAVIGATION
    // ============================================
    'nav_home': 'Home',
    'nav_control': 'Play',
    'nav_learn': 'Learn',
    'nav_settings': 'Settings',
    'nav_class': 'Class',

    // ============================================
    // HOME PAGE
    // ============================================
    'hello': 'Hello',
    'good_morning': 'Good morning',
    'good_afternoon': 'Good afternoon',
    'good_evening': 'Good evening',
    'welcome_to_steamflow': 'Welcome to STEAMflow',
    'ready_to_explore': 'Ready to explore?',
    'lets_get_started': 'Let\'s get started',
    'explore': 'Explore',
    'steamflow_device': 'STEAMflow Device',
    'connected_to_steamflow': 'Connected to STEAMflow.',
    'scanning_for_steamflow': 'Scanning for STEAMflow...',
    'connecting': 'Connecting...',
    'turn_on_bluetooth': 'Please turn on Bluetooth.',
    'could_not_connect_tap_retry': 'Could not connect. Tap to retry.',
    'tap_to_connect': 'Tap to connect to STEAMflow.',
    'your_device': 'Your Device',
    'connect_to_play': 'Connect to start playing',
    'explore_description': 'Control & Learn with STEAMflow',
    'your_learning': 'Your Learning',

    // Explore cards
    'control_title': 'Play',
    'control_subtitle': 'Make Music & Experiment',
    'learn_title': 'Learn',
    'learn_subtitle': 'Exercises & Games',
    'games_title': 'Games',
    'games_subtitle': 'Challenge Yourself',
    'songs_title': 'Songs',
    'songs_subtitle': 'Play Music',

    // Sign in prompt
    'sign_in_to_save': 'Sign In to Save Progress',
    'sign_in_benefit': 'Track your learning journey across devices',
    'sign_in': 'Sign In',
    'create_account': 'Create Account',
    'guest_mode': 'Continue as Guest',

    // Registration flow
    'step_email': 'Step 1: Your Email',
    'step_password': 'Step 2: Create Password',
    'step_name': 'Step 3: Your Name',
    'step_username': 'Step 4: Choose Username',
    'step_language': 'Step 5: Language',
    'whats_your_email': 'What\'s your email?',
    'email_explanation':
        'We\'ll use this to secure your account and send important updates.',
    'email_available': 'This email is available',
    'email_already_in_use': 'This email is already registered',
    'email_check_failed': 'Could not verify email. Please try again.',
    'create_password': 'Create a secure password',
    'password_explanation': 'Choose a strong password to protect your account.',
    'passwords_dont_match': 'Passwords don\'t match',
    'password_min_8_chars': 'At least 8 characters',
    'password_uppercase': 'Contains uppercase letter',
    'password_number': 'Contains a number',
    'passwords_match': 'Passwords match',
    'whats_your_name': "What's your name?",
    'name_explanation': 'This helps us personalize your experience.',
    'first_name': 'First Name',
    'last_name': 'Last Name',
    'name': 'Name',
    'class': 'Class',
    'first_name_required': 'First name is required',
    'last_name_required': 'Last name is required',
    'select_grade': 'What grade are you in?',
    'grade_explanation':
        'This helps us recommend the right exercises and adjust explanations to your level.',
    'grades': 'Grades',
    'grade': 'Grade',
    'not_in_school': 'Not in school',
    'not_in_school_desc': 'Show all levels without filtering',
    'choose_username': 'Choose a username',
    'username_explanation': 'This is how other users will see you.',
    'username_available': 'Username is available',
    'username_taken': 'This username is taken',
    'username_rules': '3-20 characters, letters, numbers, dots, dashes only',
    'choose_language': 'Choose your language',
    'language_explanation': 'Select your preferred language for the app.',
    'welcome_aboard': 'Welcome aboard! 🎉',
    'account_created_message':
        'Your account has been created, {name}! Let\'s start your musical journey.',
    'already_have_account': 'Already have an account? Sign in',
    'registration_failed': 'Registration failed. Please try again.',
    'hello_user': 'Hello, {name}',

    // Auth errors
    'auth_could_not_create': 'Could not create account.',
    'auth_username_taken': 'That username is already taken.',
    'auth_registration_failed_username':
        'Registration failed. Please try a different username or email.',
    'auth_registration_failed': 'Registration failed. Please try again.',
    'auth_not_signed_in': 'Not signed in.',
    'auth_not_anonymous': 'This action requires an anonymous account.',
    'auth_could_not_change_username': 'Could not change username.',
    'auth_could_not_delete': 'Could not delete account.',
    'auth_invalid_email': 'Please enter a valid email address.',
    'auth_weak_password': 'Password must be at least 6 characters long.',
    'auth_email_in_use': 'That email is already registered.',
    'auth_incorrect_credentials': 'Incorrect email or password.',
    'auth_requires_reauth': 'Please re-authenticate and retry.',
    'auth_too_many_requests': 'Too many attempts. Try again later.',
    'auth_error': 'Auth error',

    // Role-based registration
    'personal_account': 'Personal Account',
    'teacher_account': 'Teacher Account',
    'student_account': 'Student Account',
    'learn_at_own_pace': 'Learn at your own pace',
    'create_classes_manage_students': 'Create classes and manage students',
    'join_class_track_progress': 'Join a class and track progress',
    'enter_your_email': 'Enter your email',
    'we_will_send_verification': 'We\'ll send you a verification link.',
    'use_school_email': 'Use your school email if possible for verification.',
    'use_accessible_email':
        'Use an email you have access to - we\'ll send a verification link.',
    'password_requirements_hint':
        'Make sure your password is strong and secure.',
    'min_8_characters': 'At least 8 characters',
    'one_uppercase': 'One uppercase letter',
    'one_number': 'One number',
    'display_name': 'Display Name',
    'display_name_hint': 'This will be shown to others.',
    'display_name_example': 'John Doe',
    'username_hint': 'Choose a unique username.',
    'language_hint': 'You can change this anytime in settings.',
    'please_wait': 'Please wait',
    'try_without_account': 'Try without an account',
    'have_class_code': 'Have a Class Code?',
    'class_code_hint':
        'If your teacher gave you a class code, enter it here to join their class. This is optional - you can always join a class later.',
    'class_code_label': 'Class Code',
    'class_code_optional': 'Class Code (Optional)',
    'join_classes_later':
        'You can join or create classes anytime from Settings.',
    'where_do_you_teach': 'Where do you teach?',
    'enter_school_name': 'Enter your school or institution name.',
    'school_name': 'School Name',
    'school_name_hint': 'Springfield Elementary School',
    'create_classes_after':
        'You can create classes and invite students after registration.',
    'setting_up_teacher': 'Setting up your teacher profile...',
    'how_would_you_join': 'How would you like to join?',
    'choose_how_to_start': 'Choose how you want to get started.',
    'join_with_class_code': 'Join with Class Code',
    'teacher_gave_code': 'My teacher gave me a code to join their class.',
    'create_account_first': 'Create Account First',
    'join_class_later': 'I\'ll join a class later or learn on my own.',
    'name_visible_to_teacher': 'Your name will be visible to your teacher.',
    'what_grade': 'What grade are you in?',
    'grade_helps_personalize':
        'This helps us personalize your learning experience.',
    'enter_class_code': 'Enter Your Class Code',
    'enter_6_char_code': 'Enter the 6-character code your teacher gave you.',
    'setting_up_student': 'Setting up your student profile...',
    'step_x_of_y': 'Step {current} of {total}',
    'account_exists_error': 'An account with this email already exists.',
    'invalid_email_error': 'Please enter a valid email address.',
    'weak_password_error': 'Please choose a stronger password.',
    'network_error': 'Network error. Please check your connection.',
    'something_went_wrong': 'Something went wrong. Please try again.',
    'could_not_continue': 'Could not continue',

    // Anonymous / Temporary account
    'guest_user': 'Guest',
    'temporary_account': 'Temporary Account',
    'temporary_account_desc':
        'Your progress is saved but will be lost if you sign out or clear app data.',
    'create_account_to_keep': 'Create Account to Keep Progress',
    'upgrade_account': 'Create Full Account',
    'upgrade_account_desc':
        'Keep your progress forever by creating a full account',
    'upgrade_account_button': 'Upgrade to Full Account',
    'account_upgraded': 'Account upgraded successfully!',
    'using_temporary_account': 'Using temporary account',
    'data_will_be_kept': 'Your existing progress will be kept',

    // Jugend Forscht event
    'jugend_forscht_title': 'Jugend Forscht Demo',
    'temporary_session': 'Temporary Session',
    'jugend_forscht_desc':
        'Try out STEAMflow at the Jugend Forscht event! You can explore all features and your progress will be saved during this session.',
    'jugend_forscht_warning':
        'Your data may be deleted after the event. Create a full account to keep your progress permanently.',
    'start_demo': 'Start Demo',

    // About section
    'about_steamflow': 'About STEAMflow',
    'about_steamflow_description':
        'STEAMflow is an innovative music learning platform that combines Science, Technology, Engineering, Arts, and Mathematics. Using distance sensors and Bluetooth connectivity, it transforms learning into an interactive experience.',
    'learn_more': 'Learn More',

    // Dóri assistant messages
    'dori_greeting': "Hi there! 👋 I'm Dóri, your friendly STEAMflow guide!",
    'dori_help': "I'm here to help you explore sound and science! ✨",
    'dori_connect': "Tap the device card above to connect your STEAMflow! 🔗",
    'dori_instruments':
        "Try the instruments section - make music with sensors! 🎵",
    'dori_questions': "Have questions? Tap on me anytime! 💜",
    'dori_ready': "Ready to create something cool? Let's go! 🚀",

    // ============================================
    // CONTROL PAGE
    // ============================================
    'left_sensor': 'Left Sensor',
    'right_sensor': 'Right Sensor',
    'volume': 'Volume',
    'mute': 'Mute',
    'unmute': 'Unmute',
    'instrument': 'Instrument',
    'select_instrument': 'Select Instrument',
    'select_instruments': 'Select Instruments',
    'instrument_piano': 'Piano',
    'instrument_simple': 'Simple',
    'instrument_flute': 'Flute',
    // Sound presets
    'built_in_sounds': 'BUILT-IN SOUNDS',
    'my_sound_modes': 'MY SOUND MODES',
    'create_new': 'Create New',
    'no_custom_presets_hint':
        'Create custom sound presets with your own harmonic mix and effects',
    'create_preset': 'Create Preset',
    'edit_preset': 'Edit Preset',
    'rename_preset': 'Rename Preset',
    'delete_preset': 'Delete Preset',
    'delete_preset_confirm':
        'Are you sure you want to delete "{name}"? This cannot be undone.',
    'preset_name': 'Preset Name',
    'enter_preset_name': 'Enter a name for your preset',
    'preset_name_required': 'Please enter a name',
    'preset_name_too_long': 'Name must be 50 characters or less',
    'save_changes': 'Save Changes',
    'harmonic_levels': 'Harmonic Levels',
    'sound_effects': 'Sound Effects',
    'effect_beating_short': 'Beat',
    'effect_inharmonicity_short': 'Inh',
    'effect_attack_sweep': 'Attack Sweep',
    'effect_attack_sweep_desc': 'Low-pass filter sweep on note attack',
    'effect_attack_short': 'Atk',
    'effect_breath_noise': 'Breath Noise',
    'effect_breath_noise_desc': 'Flute-like breathy air sound',
    'effect_breath_short': 'Breath',
    'no_effects': 'No effects',
    'save_as_preset': 'Save as My Sound',
    'save_as_preset_desc':
        'Save current harmonic mix as a custom preset for the instrument selector',
    'save_my_sound': 'Save My Sound',
    'preset_saved': '"{name}" saved to My Sound Modes',
    'modify': 'Modify',
    'rename': 'Rename',
    'left_side': 'Left Side',
    'right_side': 'Right Side',
    'left_short': 'L',
    'right_short': 'R',
    'left_tones_range': 'Left (C3-H3)',
    'right_tones_range': 'Right (C4-H4)',
    'apply': 'Apply',
    'undo': 'Undo',
    'redo': 'Redo',
    'record': 'Record',
    'recording': 'Recording',
    'start_recording': 'Start Recording',
    'stop_recording': 'Stop Recording',
    'recording_saved': 'Recording "{name}" saved',
    'recording_failed_no_events':
        'Failed to save recording: No events recorded',
    'error_saving_recording': 'Error saving recording',
    'save_recording': 'Save Recording',
    'recording_name': 'Recording Name',
    'enter_recording_name': 'Enter a name for your recording',
    'discard': 'Discard',
    'not_connected': 'Not Connected',
    'connect_device_to_play': 'Connect your STEAMflow device to start playing',
    'connect_steamflow_prompt':
        'Connect your STEAMflow to start\nmeasuring distances and playing tones.',
    'connect_device': 'Connect Device',
    'connect_now': 'Connect Now',

    // Guidance strings for Play page
    'ready_to_play': 'Ready to Play!',
    'connect_to_make_music':
        'Connect your STEAMflow device and start making music with your hands.',
    'quick_setup': 'Quick Setup',
    'step_turn_on_device': 'Turn on your STEAMflow device',
    'step_enable_bluetooth': 'Make sure Bluetooth is enabled',
    'step_tap_connect': 'Tap the button below to connect',
    'connect_my_device': 'Connect My Device',
    'having_trouble': 'Having trouble connecting?',
    'troubleshooting': 'Troubleshooting',
    'restart_device': 'Restart the device',
    'restart_device_desc': 'Turn your STEAMflow device off and on again',
    'check_bluetooth': 'Check Bluetooth',
    'check_bluetooth_desc': 'Make sure Bluetooth is enabled on this device',
    'check_battery': 'Check the battery',
    'check_battery_desc': 'Ensure your device has enough charge',
    'stay_close': 'Stay close',
    'stay_close_desc': 'Keep your device within 3 meters for best connection',

    // Hero card action buttons
    'go_play': 'Go Play',
    'searching': 'Searching...',

    // First-time guidance tips
    'play_page_tip':
        'Wave your hands over the sensors to play different notes! Move closer for higher notes, farther for lower ones.',

    // ============================================
    // LEARN PAGE
    // ============================================
    'choose_your_path': 'Choose Your Path',
    'start_learning_description':
        'Start your musical journey with structured lessons',

    // Login required state
    'login_required': 'Login Required',
    'login_required_desc':
        'Please log in to access STEAMflow Learn and track your progress.',
    'login_required_for_ai':
        'Please log in to chat with Dóri, your AI assistant. Dóri can help you learn about music, sound waves, and guide you through the app!',
    'go_to_login': 'Go to Login',
    'create_account_info':
        'Create an account to save your learning progress and unlock all features',
    'create_account_benefits':
        'Create an account to save your learning progress and unlock all features',

    // Learning levels
    'beginner': 'Beginner',
    'beginner_desc': 'Start your journey',
    'intermediate': 'Intermediate',
    'intermediate_desc': 'Build your skills',
    'advanced': 'Advanced',
    'advanced_desc': 'Master the art',
    'coming_soon': 'Coming Soon',

    // Exercise categories
    'exercises': 'Exercises',
    'exercises_desc': 'Practice specific skills',
    'games': 'Games',
    'games_desc': 'Learn while playing',
    'songs': 'Songs',
    'songs_desc': 'Play your favorites',

    // Individual exercises
    'tone_matching': 'Tone Matching',
    'tone_matching_desc': 'Learn to identify and match different tones',
    'schallausbreitung': 'Sound Propagation',
    'schallausbreitung_desc': 'Learn how sound waves travel through the air',
    'build_steamflow': 'Build STEAMflow',
    'build_steamflow_desc': 'Learn about the components and assembly',

    // AI Assistant (Dóri)
    'ai_assistant_subtitle': 'Your STEAMflow Assistant',
    'ask_dori': 'Ask Dóri anything...',
    'clear_chat': 'Clear chat',
    'try_asking': 'TRY ASKING',
    'suggestion_what_is_steamflow': 'What is STEAMflow?',
    'suggestion_how_sensors_work': 'How do the sensors work?',
    'suggestion_high_low_tones': 'What are high and low tones?',
    'suggestion_connect_device': 'How do I connect my device?',
    'ai_disclaimer':
        'Dóri can make mistakes. Please verify important information.',

    // Learning progress
    'your_progress': 'Your Progress',
    'continue_your_journey': 'Continue your learning journey',
    'start_learning_physics': 'Start your physics learning journey',
    'learning_levels': 'Learning Levels',
    'choose_your_level': 'Choose your learning level',
    'practice_and_play': 'Practice & Play',
    'practice_description': 'Songs and games to practice your skills',
    'track_your_learning': 'Track your learning progress',
    'continue_where_you_left': 'Continue where you left off',
    'recommended_for_you': 'Recommended for you',
    'day_streak': 'Day Streak',
    'completed': 'Completed',
    'remaining': 'Remaining',
    'in_progress': 'In Progress',
    'streak': 'Streak',
    'just_now': 'Just now',
    'minutes_ago': '{n} min ago',
    'hours_ago': '{n}h ago',
    'yesterday': 'Yesterday',
    'days_ago': '{n} days ago',
    'last_week': 'Last week',
    'level_completed': 'Level Completed!',
    'mark_as_incomplete': 'Mark as Incomplete',
    'mark_as_incomplete_confirm':
        'Are you sure you want to mark this exercise as incomplete? This will reset your completion status.',
    'continue_learning': 'Continue Learning',
    'resume_progress': 'Resume your progress',
    'all_exercises': 'All Exercises',
    'min': 'min',
    'start_learning': 'Start Learning',
    'recommended_next': 'Recommended Next',
    'recommended': 'Recommended',
    'continue_exercise_reason': 'Continue where you left off',
    'next_exercise_reason': 'Next exercise in your learning path',
    'start_level_reason': 'Begin this level\'s exercises',
    'attempts': 'Attempts',
    'best_result': 'Best Result',

    // Locked state
    'sign_in_required': 'Sign In Required',
    'sign_in_to_access_learn':
        'Sign in to access learning content, save your progress, and track your achievements.',

    // ============================================
    // GAMES PAGE
    // ============================================
    'choose_a_game': 'Choose a Game',
    'practice_distance_skills': 'Practice your distance measurement skills',

    'follow_pattern': 'Follow the Pattern',
    'follow_pattern_desc': 'Simon Says style - repeat the sequence',
    'distance_challenge': 'Distance Challenge',
    'distance_challenge_desc': 'Hit specific tones in the right order',
    'speed_test': 'Speed Test',
    'speed_test_desc': 'React as fast as you can',

    // Game stats
    'high_score': 'High Score',
    'games_played': 'Games Played',
    'best_accuracy': 'Best Accuracy',
    'total_score': 'Total Score',
    'average_accuracy': 'Average Accuracy',
    'level': 'Level',
    'score': 'Score',
    'accuracy': 'Accuracy',
    'time': 'Time',
    'round': 'Round',
    'game_over': 'Game Over',
    'new_high_score': 'New High Score!',
    'play_again': 'Play Again',
    'final_score': 'Final Score',

    // ============================================
    // SONGS PAGE
    // ============================================
    'choose_a_song': 'Choose a Song',
    'learn_and_play': 'Learn and play popular melodies',
    'learn_songs': 'Learn Songs',
    'learn_songs_desc': 'Master classic melodies step by step',
    'choose_practice_mode': 'Choose how you want to practice',
    'learn_mode': 'Learn Mode',
    'learn_mode_desc': 'Hear each note before you play',
    'play_mode': 'Play Mode',
    'play_mode_desc': 'Play on your own and see your score',
    'preview': 'Preview',
    'difficulty': 'Difficulty',
    'easy': 'Easy',
    'medium': 'Medium',
    'hard': 'Hard',
    'notes': 'notes',

    // Song tutorial
    'listen_carefully': 'Listen Carefully',
    'now_your_turn': 'Now Your Turn',
    'great_job': 'Great Job!',
    'release_to_continue': 'Release to continue',
    'try_again': 'Try Again',
    'song_complete': 'Song Complete!',
    'your_score': 'Your Score',

    // ============================================
    // RECORDINGS PAGE
    // ============================================
    'my_recordings': 'My Recordings',
    'no_recordings': 'No Recordings Yet',
    'no_recordings_yet': 'No Recordings Yet',
    'no_recordings_desc':
        'Start recording in Control mode to save your performances here.',
    'start_recording_prompt':
        'Start recording your performances\non the Control page',
    'go_to_control': 'Go to Control',
    'delete_recording': 'Delete Recording',
    'delete_recording_confirm':
        'Are you sure you want to delete this recording?',
    'confirm_delete_recording': 'Are you sure you want to delete "{name}"?',
    'recording_deleted': 'Recording deleted',
    'error_deleting_recording': 'Error deleting recording',
    'failed_load_cloud': 'Failed to load cloud recordings',
    'play': 'Play',
    'stop': 'Stop',
    'pause': 'Pause',
    'duration': 'Duration',
    'created': 'Created',
    'cloud_sync_failed': 'Cloud sync failed. Showing local recordings only.',
    'not_signed_in_local_only': 'Not signed in. Showing local recordings only.',

    // ============================================
    // SETTINGS PAGE
    // ============================================
    'account': 'Account',
    'profile': 'Profile',
    'email': 'Email',
    'username': 'Username',
    'change_username': 'Change Username',
    'change_name': 'Change Name',
    'name_updated': 'Name updated successfully',
    'failed_update_name': 'Failed to update name. Please try again.',
    'enter_your_name': 'Enter your first and last name',
    'sign_out': 'Sign Out',
    'sign_out_confirm': 'Are you sure you want to sign out?',
    'delete_account': 'Delete Account',
    'delete_account_confirm':
        'Are you sure you want to delete your account? This action cannot be undone.',

    // Settings sections
    'app_settings': 'App Settings',
    'configure_tones': 'Configure Tones',
    'configure_tones_desc': 'Customize tone widths for your instrument',
    'discover_features': 'Discover Features',
    'language_desc': 'Choose your preferred language',
    'manage_your_account': 'Manage your account and preferences',
    'preferences': 'Preferences',
    'my_content': 'My Content',
    'view_your_recordings': 'View and manage your saved recordings',
    'ai_conversation_history': 'AI conversation history',
    'ai_conversation_history_desc': 'Modify animation and exercise chats saved to your account',
    'ai_conversation_empty': 'No conversations yet',
    'ai_conversation_delete_confirm': 'Delete this conversation?',
    'take_tour': 'Take a quick tour of the app',

    // About section
    'about': 'About',
    'visit_website': 'Visit Website',

    // Sign in prompt
    'not_signed_in': 'Not Signed In',
    'sign_in_prompt':
        'Sign in to sync your progress across devices and access all features.',

    // ============================================
    // AUTH PAGE
    // ============================================
    'welcome_back': 'Welcome Back',
    'sign_in_to_continue': 'Sign in to continue your musical journey',
    'back_to_login': 'Back to Login',
    'create_your_account': 'Create Your Account',
    'email_address': 'Email Address',
    'password': 'Password',
    'confirm_password': 'Confirm Password',
    'forgot_password': 'Forgot Password?',
    'reset_password': 'Reset Password',
    'send_reset_link': 'Send Reset Link',
    'reset_link_sent':
        'If an account exists for this email, a reset link has been sent.',
    'no_account': 'Don\'t have an account?',
    'have_account': 'Have an account? Sign in',
    'need_account': 'Need an account? Register',
    'sign_up': 'Sign Up',
    'signing_in': 'Signing in...',
    'creating_account': 'Creating account...',
    'email_required': 'Email is required.',
    'password_required': 'Password is required.',
    'password_too_short': 'Password must be at least 6 characters long.',
    'password_min_length': 'Password must be at least 6 characters long.',
    'username_required': 'Username is required.',
    'username_length': 'Username must be 3–20 characters.',
    'username_invalid': 'Only letters, numbers, dot, dash, underscore.',
    'username_chars': 'Only letters, numbers, dot, dash, underscore.',
    'signed_in_success': 'Signed in successfully!',
    'account_created': 'Account created. Welcome, {username}!',
    'reset_password_subtitle': 'Reset your password via email.',
    'email_for_reset': 'Email for reset',
    'send_reset_email': 'Send Reset Email',
    'enter_email_reset': 'Enter your email then tap reset.',
    'reset_email_sent':
        'If an account exists for this email, a reset link has been sent.',

    // Email verification
    'verify_your_email': 'Verify Your Email',
    'verification_email_sent': 'We sent a verification link to {email}',
    'check_inbox_and_spam': 'Check your inbox and spam folder.',
    'resend_verification_email': 'Resend Verification Email',
    'resend_in': 'Resend in',
    'seconds': 'seconds',
    'i_verified_my_email': 'I Verified My Email',
    'email_not_verified_yet':
        'Email not verified yet. Please check your inbox.',
    'verification_email_resent': 'Verification email resent!',
    'could_not_resend_email': 'Could not resend email. Please try again.',
    'verification_required_to_continue':
        'You must verify your email address to continue using the app.',
    'sign_out_use_different_account': 'Sign out and use a different account',
    'auto_checking_verification': 'Automatically checking for verification...',
    'error_sending_email': 'Error sending email. Please try again.',
    'error_checking_verification':
        'Error checking verification. Please try again.',
    'or': 'or',
    'time_remaining': 'Time Remaining',
    'account_deleted_if_not_verified':
        'Your account will be deleted if not verified in time.',
    'verification_time_expired':
        'Verification time expired. Please register again.',
    'orphaned_account_title': 'Account Already Exists',
    'orphaned_account_message':
        'An unverified account with the email {email} already exists. If this is your email, you can claim this account by resetting the password.',
    'claim_account': 'Claim Account',
    'password_reset_sent':
        'Password reset email sent! Check your inbox to claim your account.',

    // ============================================
    // ONBOARDING
    // ============================================
    // Slide 1: Welcome
    'onboarding_welcome_title': 'Welcome to\nSTEAMflow',
    'onboarding_welcome_subtitle': 'Music Meets Innovation',
    'onboarding_welcome_desc':
        'Experience music in a whole new way with our innovative touch-sensitive instrument that makes learning fun and engaging.',

    // Slide 2: Meet Dóri
    'onboarding_dori_title': 'Meet Dóri',
    'onboarding_dori_subtitle': 'Your AI Music Companion',
    'onboarding_dori_desc':
        'Dóri is always here to help you on your musical journey. Ask questions, get tips, and learn faster with personalized guidance.',
    'onboarding_dori_feature_1': 'Chat anytime for instant help',
    'onboarding_dori_feature_2': 'Get personalized practice tips',
    'onboarding_dori_feature_3': 'Learn music theory the fun way',

    // Slide 3: Connect & Play
    'onboarding_connect_title': 'Connect & Play',
    'onboarding_connect_subtitle': 'Seamless Experience',
    'onboarding_connect_desc':
        'Your STEAMflow device connects wirelessly in seconds. Just turn it on and start making music!',
    'onboarding_connect_feature_1': 'Bluetooth auto-discovery',
    'onboarding_connect_feature_2': '14 touch-sensitive tones',
    'onboarding_connect_feature_3': 'Real-time note detection',

    // Slide 4: Learn & Progress
    'onboarding_learn_title': 'Learn & Grow',
    'onboarding_learn_subtitle': 'Track Your Journey',
    'onboarding_learn_desc':
        'From beginner exercises to playing real songs, watch your skills improve with every session.',
    'onboarding_learn_feature_1': 'Progress tracking & achievements',
    'onboarding_learn_feature_2': 'Earn stars and rewards',
    'onboarding_learn_feature_3': 'Explore the science of sound',

    // Slide 5: Get Started
    'onboarding_start_title': 'Ready to Play?',
    'onboarding_start_subtitle': 'Your Journey Starts Now',
    'onboarding_start_desc':
        'Create an account to save your progress and unlock all features, or explore as a guest.',

    'explore_as_guest': 'Explore as Guest',

    // ============================================
    // DEVICE / BLUETOOTH
    // ============================================
    'bluetooth': 'Bluetooth',
    'bluetooth_off': 'Bluetooth is off',
    'enable_bluetooth': 'Enable Bluetooth',
    'searching_devices': 'Searching for devices...',
    'no_devices_found': 'No devices found',
    'tap_to_scan': 'Tap to scan',
    'connected': 'Connected',
    'disconnected': 'Disconnected',
    'connecting_to': 'Connecting to',
    'disconnect': 'Disconnect',
    'connect': 'Connect',
    'scanning': 'Scanning...',
    'bt_off': 'BT Off',
    'device': 'Device',
    'select_device': 'Select Device',
    'bluetooth_not_supported':
        'Bluetooth is not supported on this device or browser.',

    // ============================================
    // TONE CONFIGURATION
    // ============================================
    'tone_configuration': 'Tone Configuration',
    'tone_widths': 'Tone Widths',
    'tone_width_desc': 'Adjust the distance range for each tone',
    'reset_to_defaults': 'Reset to Defaults',
    'save_configuration': 'Save Configuration',
    'configuration_saved': 'Configuration saved',
    'tone': 'Tone',
    'width': 'Width',
    'cm': 'cm',

    // ============================================
    // ERRORS / MESSAGES
    // ============================================
    'error_loading': 'Error loading data',
    'error_saving': 'Error saving data',
    'error_network': 'Network error. Please check your connection.',
    'error_unknown': 'An unknown error occurred',
    'try_again_later': 'Please try again later',
    'no_internet': 'No internet connection',
    'session_expired': 'Session expired. Please sign in again.',

    // ============================================
    // MISCELLANEOUS
    // ============================================
    'empty_state': 'Nothing here yet',
    'pull_to_refresh': 'Pull to refresh',
    'last_updated': 'Last updated',
    'see_all': 'See All',
    'show_more': 'Show More',
    'show_less': 'Show Less',

    // ============================================
    // LEARN CONTENT - LEVELS & EXERCISES
    // ============================================
    'steamflow_learn': 'STEAMflow Learn',
    'learn_page_subtitle':
        'Master the physics of sound through interactive learning',
    'choose_level': 'Choose Your Level',
    'your_level': 'Your Level',
    'all_levels': 'All Levels',
    'other_levels': 'Other Levels',
    'current': 'Current',
    'select_your_level': 'Select Your Level',
    'select_level_desc': 'Choose the level that matches your knowledge',
    'level_change_info': 'You can change your level anytime',
    'exercises_completed': 'exercises completed',
    'more': 'More',
    'practice_games': 'Practice Games',
    'skill_challenges': 'Skill challenges',
    'classic_melodies': 'Classic melodies',

    // Create & Share / Exercise Builder
    'create_and_share': 'Create & Share',
    'create_and_share_desc': 'Build your own exercises for your class',
    'exercise_builder': 'Exercise Builder',
    'exercise_builder_desc': 'Block-based lessons: explanation, sensor tasks, quiz',
    'exercise_title': 'Exercise title',
    'exercise_title_hint': 'e.g. Understanding Echoes',
    'exercise_description': 'Description',
    'exercise_description_hint': 'Short description for students',
    'exercise_language': 'Exercise Language',
    'exercise_language_user_preferred': "Use student's preferred language",
    'exercise_language_user_preferred_desc': 'Each student sees the exercise in their own language',
    'exercise_language_fixed': 'Fixed language (set by teacher)',
    'exercise_language_fixed_desc': 'All students see the exercise in this language',
    'unsaved_changes': 'Unsaved changes',
    'unsaved_changes_message': 'You have unsaved changes. Save as draft, publish, or leave without saving?',
    'leave_without_saving': 'Leave without saving',
    'save_draft_and_leave': 'Save draft and leave',
    'publish_and_leave': 'Publish and leave',
    'save_draft': 'Save draft',
    'modify_exercise_with_ai': 'Modify with AI',
    'modify_exercise_hint': 'Describe what you want to change. Examples: "make it more understandable", "simplify the first explanation", "change first explanation to: ...", "add an animation after step 2", "add a quiz at the end".',
    'modify_exercise_placeholder': 'e.g. Make the first explanation simpler, or add an animation after step 2',
    'modify_exercise_loading': 'Modifying exercise…',
    'publish': 'Publish',
    'saved_draft': 'Draft saved',
    'published': 'Published',
    'draft': 'Draft',
    'add_step': 'Add step',
    'choose_step_type': 'Choose the type of step',
    'block_explanation': 'Explanation',
    'block_explanation_desc': 'Text and images to teach a concept',
    'block_distance_task': 'Distance task',
    'block_distance_task_desc': 'Read distance with STEAMflow sensor',
    'block_sound_task': 'Sound task',
    'block_sound_task_desc': 'Play or match a frequency',
    'block_hold_task': 'Hold distance',
    'block_hold_task_desc': 'Hold hand in range for a set time',
    'block_sequence_task': 'Tone sequence',
    'block_sequence_task_desc': 'Play tones in order (e.g. C4 → E4 → G4)',
    'block_tone_target_game': 'Tone target game',
    'block_tone_target_game_desc': 'Hit target tones; one or more tries, random order',
    'tone_target_game_instructions_hint': 'e.g. Hit each target tone with the sensor. If you miss, the next target appears.',
    'tone_target_challenges': 'Challenges (targets to hit)',
    'add_challenge': 'Add challenge',
    'challenge_instruction': 'Instruction for student',
    'challenge_instruction_hint': 'e.g. Hit the deepest tone / Hit a high tone like a small mouse',
    'target_type': 'Target type',
    'target_single_tone': 'Single tone',
    'target_range': 'Tone range (e.g. F4–G4)',
    'target_plus_minus_one': 'Tone ± 1 (e.g. C4 ± 1)',
    'range_min': 'From',
    'range_max': 'To',
    'center_tone': 'Center tone',
    'tries_per_target': 'Tries per target',
    'complete': 'Complete',
    'complete_all': 'All challenges',
    'complete_count': 'Number of challenges',
    'how_many_to_complete': 'How many to complete',
    'shuffle_challenges': 'Shuffle order',
    'tone_target_no_challenges': 'No challenges defined. Add at least one in the editor.',
    'target': 'Target',
    'tries_left': 'Tries left: {n}',
    'hit_target_tone': 'Hit the target tone',
    'cat_maths_device': 'Maths with STEAMflow',
    'block_coordinate_target': 'Coordinate target',
    'block_coordinate_target_desc': 'Hit a point (x, y) on the coordinate system using both sensors',
    'block_single_axis_target': 'Single axis target',
    'block_single_axis_target_desc': 'Reach a target value on one axis (X or Y) with the sensor',
    'coordinate_target_instructions_default': 'Use the left sensor for Y and the right sensor for X. Move your hands to reach the target point on the coordinate system.',
    'coordinate_target_instructions_hint': 'e.g. Reach the point (3, 5) on the coordinate system.',
    'coordinate_axis_range': 'Axis range (min – max)',
    'x_min': 'X min',
    'x_max': 'X max',
    'y_min': 'Y min',
    'y_max': 'Y max',
    'coordinate_target_point': 'Target point',
    'coordinate_show_target_point': 'Show target on graph',
    'coordinate_show_target_point_desc': 'If off, the student sees only their position and must reach the target without it being shown.',
    'coordinate_target_point_display': 'Target point: P({x} | {y})',
    'coordinate_device_from_above': 'STEAMflow from above',
    'coordinate_hold_to_confirm_hint': 'Hold your position at the target for the required time to confirm. Only then is the point marked correct.',
    'coordinate_hold_duration': 'Hold duration (seconds)',
    'coordinate_hold_instruction': 'Hold your position at the target for {n} seconds to confirm.',
    'coordinate_hold_progress': 'Hold: {sec} / {total} s',
    'coordinate_correct': 'Correct!',
    'coordinate_incorrect': 'Not correct. Hold at the target and try again.',
    'coordinate_hold_any_position_hint': 'Hold still within the coordinate area for the required time. After the count, you will see if that position was correct. A little sensor inaccuracy is allowed.',
    'coordinate_target_n_of_m': 'Target {n} of {m}',
    'coordinate_target_mode': 'Target mode',
    'coordinate_target_mode_fixed': 'Fixed point(s)',
    'coordinate_target_mode_random': 'Random within range',
    'coordinate_number_of_targets': 'Number of targets',
    'coordinate_random_style': 'Random style',
    'coordinate_random_style_any': 'Any value',
    'coordinate_random_style_whole': 'Whole numbers only',
    'coordinate_random_style_half': 'Half steps (0.5)',
    'coordinate_target_points_list': 'Target points (in order)',
    'coordinate_add_target_point': 'Add point',
    'coordinate_tolerance_hint': 'Student succeeds when within this distance (in units) of the target.',
    'tolerance': 'Tolerance',
    'success_message_optional': 'Success message (optional)',
    'single_axis_target_instructions_default': 'Use one sensor to reach the target value on the number line.',
    'single_axis_target_instructions_hint': 'e.g. Move your hand to reach the value 5 on the X axis.',
    'axis': 'Axis',
    'axis_x_right_sensor': 'X (right sensor)',
    'axis_y_left_sensor': 'Y (left sensor)',
    'axis_min': 'Min',
    'axis_max': 'Max',
    'target_value': 'Target value',
    'current_position': 'Position',
    'sensor_side': 'Sensor side',
    'sensor_side_left': 'Left hand',
    'sensor_side_right': 'Right hand',
    'sensor_side_both': 'Both / Either',
    'hold_duration_seconds': 'Hold duration (seconds)',
    'tone_sequence': 'Tone sequence (in order)',
    'tone_sequence_hint': 'Student must play each tone in order. Add tones with the dropdown.',
    'hold_progress': 'Hold: {sec} / {total}',
    'tone_sequence_play_order': 'Play in order:',
    'sequence_next_tone': 'Next: {tone}',
    'add_tone': 'Add tone',
    'complete_step_to_continue': 'Complete this step to continue',
    'block_quiz': 'Quiz',
    'block_quiz_desc': 'Multiple choice question',
    'step': 'Step',
    'content': 'Content',
    'explanation': 'Explanation',
    'explanation_hint': 'Explain the concept in your own words…',
    'add_image_placeholder': '[+ Add image]  [+ Add diagram]',
    'instructions': 'Instructions',
    'task_instructions_hint': 'Tell the student what to do…',
    'success_condition': 'Success condition',
    'success_any_reading': 'Any reading',
    'success_within_range': 'Within range (cm)',
    'success_exact_value': 'Exact value (cm)',
    'range_min_cm': 'Min (cm)',
    'range_max_cm': 'Max (cm)',
    'target_cm': 'Target (cm)',
    'target_frequency': 'Target frequency',
    'question': 'Question',
    'quiz_question_hint': 'Ask a multiple choice question…',
    'options_correct_one': 'Options (select the correct one)',
    'option': 'Option',
    'add_option': 'Add option',
    'add_first_step': 'No steps yet',
    'add_first_step_hint': 'Tap "Add step" below to add explanation, tasks, or quiz.',
    'error_loading_exercise': 'Could not load exercise.',
    'error_saving_exercise': 'Could not save exercise. Check your connection and try again.',
    'exercise_access_denied': 'Only the creator can open this exercise.',
    'back_to_exercise_list': 'Back to my exercises',
    'preview_sensor_note': 'In the full app, the student would use the STEAMflow device here.',
    'steamflow_connect_required': 'STEAMflow device required',
    'steamflow_connect_required_desc': 'This step uses the distance sensor and tone player. Connect your STEAMflow device to try it.',
    'steamflow_connect_btn': 'Connect STEAMflow device',
    'steamflow_play_tone_hint': 'Use the sensor to play the target tone: {tone}',
    'target_tone': 'Target tone',
    'add_new_exercise': 'Add new exercise',
    'add_new_exercise_subtitle': 'Build from scratch or describe to AI',
    'build_from_scratch': 'Build from scratch',
    'build_from_scratch_desc': 'Add steps manually (explanation, tasks, quiz)',
    'describe_to_ai': 'Describe to AI',
    'describe_to_ai_desc': 'Tell the AI what you want; it generates the exercise',
    'delete_exercise': 'Delete exercise',
    'delete_exercise_confirm': 'Delete "{title}"? This cannot be undone.',
    'untitled_exercise': 'Untitled exercise',
    'edit': 'Edit',
    'duplicate': 'Duplicate',
    'no_exercises_yet': 'No exercises yet',
    'no_exercises_yet_desc': 'Create your first exercise with "Add new exercise".',
    'ai_exercise_intro_title': 'Create with AI',
    'ai_exercise_intro_desc': 'Describe the exercise you want (topic, age group, types of steps). The AI will generate it. If something is unclear, it will ask you.',
    'ai_asks_clarification': 'AI needs a bit more info',
    'ai_generated_exercise': 'Exercise generated',
    'preview_exercise': 'Preview exercise',
    'modify_exercise': 'Modify exercise',
    'modify_with_ai': 'Recreate animation with AI',
    'use_this_exercise': 'Use this',
    'describe_changes_hint': 'Describe what to change…',
    'describe_exercise_hint': 'e.g. "Echo and distance for 8th grade: explanation, then measure distance, then quiz"',
    'send': 'Send',
    'test_as_student': 'Test as student',
    'live_reading': 'Live reading',
    'block_animation': 'Animation',
    'block_animation_desc': 'Clear, beautiful animation (generate with AI)',
    'block_matching': 'Matching',
    'block_matching_desc': 'Match items to correct categories',
    'block_fill_blanks': 'Fill in the Blanks',
    'block_fill_blanks_desc': 'Text with gaps to complete',
    'block_true_false': 'True / False',
    'block_true_false_desc': 'Statement to mark as true or false',
    'block_ordering': 'Ordering',
    'block_ordering_desc': 'Put items in the correct order',
    'block_info_card': 'Info Card',
    'block_info_card_desc': 'Highlighted key takeaway or tip',
    'cat_info_content': 'Info & Content',
    'cat_visuals': 'Visuals',
    'cat_knowledge_check': 'Knowledge Check',
    'cat_maths': 'Maths',
    'cat_writing': 'Writing',
    'cat_steamflow_device': 'STEAMflow Device',
    'block_free_response': 'Free Response',
    'block_free_response_desc': 'Student writes answer, AI verifies',
    'block_calculation': 'Calculation',
    'block_calculation_desc': 'Numeric answer with tolerance',
    'block_sort_categories': 'Sort Categories',
    'block_sort_categories_desc': 'Sort items into multiple groups',
    'free_response_ai_info': 'Student answers will be verified by AI based on your grading criteria. The student will see a disclaimer that the result is AI-generated.',
    'free_response_require_correct': 'Require correct answer before continuing',
    'free_response_require_correct_desc': 'If on, the student must retry until the AI accepts their answer (rewrite based on feedback). They cannot go to the next step until accepted.',
    'free_response_retry_until_accepted_hint': 'Rewrite your answer based on the feedback and submit again. You need an accepted answer to continue.',
    'student_prompt': 'Question / Prompt for student',
    'free_response_prompt_hint': 'e.g. Explain in your own words why sound cannot travel through a vacuum.',
    'sample_answer': 'Sample correct answer',
    'sample_answer_desc': 'Not shown to students. Used as reference for AI grading.',
    'sample_answer_hint': 'Write an ideal answer that demonstrates full understanding...',
    'grading_criteria': 'AI grading criteria',
    'grading_criteria_desc': 'Tell the AI what makes an answer correct. Be specific about required concepts.',
    'grading_criteria_hint': 'e.g. Must mention that sound needs a medium (particles) to propagate. Accept any phrasing that shows understanding.',
    'min_words': 'Min. words',
    'free_response_default_prompt': 'Write your answer below.',
    'write_your_answer': 'Write your answer here...',
    'words': 'Words',
    'submit_for_review': 'Submit for AI review',
    'ai_reviewing': 'AI is reviewing your answer...',
    'answer_accepted': 'Answer accepted',
    'answer_not_accepted': 'Not quite right',
    'review_unclear': 'Review inconclusive',
    'ai_grading_disclaimer': 'This answer was reviewed by AI and may not be perfectly accurate. Your teacher will see your response.',
    'calculation_question_hint': 'e.g. If sound travels at 343 m/s, how far does it travel in 2 seconds?',
    'correct_answer': 'Correct answer',
    'unit': 'Unit',
    'hint_optional': 'Hint (optional)',
    'calculation_hint_hint': 'e.g. Use the formula: distance = speed x time',
    'show_hint': 'Show hint',
    'hide_hint': 'Hide hint',
    'sort_categories_instr_hint': 'e.g. Sort these phenomena into the correct wave type',
    'categories': 'Categories',
    'category_name_hint': 'Category name',
    'add_category': 'Add category',
    'item_hint': 'Item text',
    'items_to_sort': 'Items to sort',
    'drop_items_here': 'Drop items here',
    'matching_instructions_hint': 'e.g. Match each observation to the correct category',
    'matching_pairs': 'Item \u2192 Category pairs',
    'matching_pairs_hint': 'Enter items and their correct categories. Items with the same category will be grouped.',
    'item': 'Item',
    'category': 'Category',
    'add_pair': 'Add pair',
    'select_category': 'Select...',
    'check_answers': 'Check answers',
    'incorrect': 'Incorrect',
    'all_correct': 'All correct!',
    'correct_answers': 'Correct answers',
    'correct_order': 'Correct order',
    'text_with_blanks': 'Text with blanks',
    'fill_blanks_hint': 'Use ___ (three underscores) where you want a blank. One blank = one answer.',
    'fill_blanks_example': 'Sound travels as a ___ wave through air.',
    'answer': 'Answer',
    'statement': 'Statement',
    'true_false_statement_hint': 'e.g. Sound can travel through a vacuum.',
    'correct_answer_is': 'The correct answer is',
    'true_label': 'True',
    'false_label': 'False',
    'items_in_correct_order': 'Items (in correct order)',
    'ordering_items_hint': 'Enter items in the correct sequence. They will be shuffled for the student.',
    'ordering_instructions_hint': 'e.g. Order these from lowest to highest frequency',
    'add_item': 'Add item',
    'card_style': 'Card style',
    'card_title': 'Title',
    'style_tip': 'Tip',
    'style_warning': 'Warning',
    'style_key_concept': 'Key Concept',
    'style_fun_fact': 'Fun Fact',
    'info_card_title_hint': 'e.g. Key Concept, Did you know?, Remember',
    'info_card_content_hint': 'The key takeaway or tip for the student...',
    'explanation_optional': 'Explanation (optional)',
    'explanation_after_check': 'Shown after the student checks their answer',
    'add_animation_with_ai': 'Add animation with AI',
    'modify_animation': 'Modify animation',
    'modify_current_animation': 'Modify current',
    'regenerate_animation': 'Regenerate',
    'modify_applied_continue': 'Applied. You can ask for another change or close.',
    'modify_current_hint': 'Describe any change: small (e.g. "flute to brown") or large (e.g. "make the dog bigger", "animate the dog\'s legs", "replace the dog with a cat"). The rest stays the same.',
    'modify_current_placeholder': 'e.g. Replace the dog with a cat, or animate the legs',
    'describe_animation_hint': 'Describe what the animation should show. You can request anything: simple shapes, animals, people, instruments, machines, diagrams, or abstract scenes (e.g. "Sound wave travelling left to right", "Flute with vibrating air", "Distance meter at 85 cm").',
    'describe_animation_placeholder': 'e.g. A flute with sound waves, or a dog with moving ears',
    'generating_animation': 'Generating animation…',
    'animation_added': 'Animation added',
    'remove_animation': 'Remove animation',
    'delete_animation': 'Delete animation',
    'caption_optional': 'Caption (optional)',
    'animation_caption_hint': 'Short caption below the animation',
    'animation_preview': 'Preview',
    'pick_preset': 'Pick preset',
    'pick_animation_preset': 'Pick animation preset',
    'generate_animation_with_ai': 'Generate animation with AI',
    'generate': 'Generate',
    'create_animation_with_ai': 'Create animation with AI',
    'animation_created_apply': 'Animation created. Applying…',
    'no_animation_yet': 'No animation yet',
    'describe_or_refine': 'Describe what you want below, or refine the preview with more messages.',
    'animation_ai_tip': 'Tip: Be specific—include colors and parts (e.g. brown dog with tail, sine wave with axes) for a clearer, more recognizable animation.',
    'use_this_animation': 'Use this animation',
    'refine_animation': 'Refine (e.g. "make the shirt blue", "add a tail")',

    // School levels for exercises
    'elementary_school': 'Elementary School',
    'intermediate_school': 'Middle School',
    'advanced_school': 'High School',

    // Grundschule (Elementary)
    'grundschule': 'Elementary School',
    'grundschule_desc': 'Basics of tones and first exercises',
    'choose_exercise': 'Choose an exercise',
    'grundschule_intro':
        'Learn the basics of tone recognition with simple exercises',

    // Mittelstufe (Intermediate)
    'mittelstufe': 'Middle School',
    'mittelstufe_desc': 'Physics of sound and wave types',
    'mittelstufe_intro':
        'Discover the physics of sound and how waves travel through different media',

    // Oberstufe (Advanced)
    'oberstufe': 'High School',
    'oberstufe_desc': 'Advanced techniques and compositions',

    // Exercise: Tone Recognition
    'tone_recognition': 'Tone Recognition',
    'tone_recognition_desc': 'Listen to a tone and find it on your STEAMflow',
    'tone_sequences': 'Tone Sequences',
    'tone_sequences_desc': 'Play back short tone sequences',
    'high_low_tones': 'High and Low Tones',
    'high_low_tones_desc':
        'Recognize the difference between high and low tones',

    // High and Low Tones Exercise - Education Cards
    'high_low_intro_title': 'What are High and Low Tones?',
    'high_low_intro_desc':
        'Every sound has a pitch - it can be high or low. Think about it: a mouse squeaks high, but a whale sings deep. Let\'s discover why!',
    'big_animals_title': 'Big Animals = Deep Voices',
    'big_animals_desc':
        'Large animals like whales, lions, and bears have big bodies. Their large bodies vibrate slowly, creating deep, low tones. That\'s why they have such powerful, rumbling voices!',
    'small_animals_title': 'Small Animals = High Voices',
    'small_animals_desc':
        'Small animals like mice, birds, and crickets have tiny bodies. Their small bodies vibrate quickly, creating high, squeaky tones. That\'s why they chirp and squeak!',
    'big_instruments_title': 'Big Instruments = Deep Sounds',
    'big_instruments_desc':
        'Large instruments like the contrabass, tuba, and big drums have big bodies. When played, their large bodies vibrate slowly - just like big animals - creating deep, powerful tones.',
    'small_instruments_title': 'Small Instruments = High Sounds',
    'small_instruments_desc':
        'Small instruments like the piccolo, triangle, and glockenspiel are tiny. Their small bodies vibrate quickly - just like small animals - creating bright, high tones.',
    'size_sound_rule_title': 'The Big Rule',
    'size_sound_rule_desc':
        'Now you know the secret!\n\n🐘 BIG body = Slow vibrations = DEEP tone\n🐭 SMALL body = Fast vibrations = HIGH tone\n\nThis rule works for animals AND instruments!',
    'now_your_turn_title': 'Now It\'s Your Turn!',
    'now_your_turn_desc':
        'Time to practice! You\'ll hear a tone, and your job is to find it using your STEAMflow. Move your hand to change the pitch - the app will guide you with colors and arrows!',

    // High and Low Tones Exercise - UI Elements
    'deep_tone': 'Deep Tone',
    'high_tone': 'High Tone',
    'contrabass': 'Contrabass',
    'tuba': 'Tuba',
    'big_drum': 'Big Drum',
    'piccolo': 'Piccolo',
    'triangle': 'Triangle',
    'glockenspiel': 'Glockenspiel',
    'whistle': 'Whistle',
    'whale': 'Whale',
    'big_body_deep_tone': 'Big body → Deep tone',
    'small_body_high_tone': 'Small body → High tone',
    'deep': 'Deep',
    'high': 'High',
    'far_away': 'Far',
    'tone_close': 'Close',
    'consecutive_hits': 'Consecutive hits:',
    'go_higher': 'Go Higher! ↑',
    'go_lower': 'Go Lower! ↓',
    'perfect_hold_it': 'Perfect! Hold it!',
    'find_the_tone': 'Find the tone!',
    'current_tone': 'Your tone',
    'listen_to_target_tone': 'Listen to the target tone...',
    'find_and_play_tone': 'Now find and play this tone!',
    'slide_to_find_tone': 'Slide or tap to find the tone',
    'low_tones': 'Low Tones (Left)',
    'high_tones': 'High Tones (Right)',
    'replay_target_tone': 'Replay Target Tone',
    'high_low_completion_message':
        'Amazing! You now understand the connection between size and sound! Big things make deep sounds, small things make high sounds.',
    'what_you_learned': 'What you learned:',
    'learned_big_deep': 'Big animals and instruments make deep tones',
    'learned_small_high': 'Small animals and instruments make high tones',
    'learned_find_tones': 'How to find and match tones with your STEAMflow',

    // Dóri's dialogue for High-Low Tones lesson (multi-part)
    'dori_intro_1':
        'Hi there! 👋 I\'m Dóri! Today we\'ll discover the difference between high and low tones!',
    'dori_intro_2':
        'Have you ever noticed how a tiny mouse squeaks differently than a big whale? Let\'s find out why!',
    'dori_explain_1':
        'Every sound has a pitch - it can be high like a whistle, or low like thunder.',
    'dori_explain_2': 'Let me show you how it works with some cool examples!',
    'dori_big_animals_1':
        'Think about BIG animals like whales, lions, and bears.',
    'dori_big_animals_2':
        'They have really deep, powerful voices! Do you know why?',
    'dori_big_animals_3':
        'Tap on each animal to hear! Big bodies vibrate slowly = deep tones! 🔊',
    'dori_small_animals_1': 'Now let\'s think about TINY animals!',
    'dori_small_animals_2':
        'Mice, birds, and crickets sound completely different, right?',
    'dori_small_animals_3':
        'Tap to hear! Small bodies vibrate fast = high tones! 🎵',
    'dori_rule_1': 'Here\'s the secret rule: BIG things make DEEP sounds!',
    'dori_rule_2':
        'And SMALL things make HIGH sounds! This works for animals AND instruments!',
    'dori_instruments_1': 'The same rule works for musical instruments!',
    'dori_instruments_2':
        'A big contrabass sounds deep, while a tiny triangle sounds high!',
    'dori_instruments_3':
        'Try tapping these - can you guess which are deep before you tap?',
    'dori_xylophone_1': 'Look at this xylophone! 🎹',
    'dori_xylophone_2':
        'The BIG keys make DEEP sounds, and the SMALL keys make HIGH sounds!',
    'dori_xylophone_3': 'Try it out! Tap the keys and hear the difference!',
    'dori_exercise_intro_1':
        'Amazing! Now you understand high and low tones! 🎉',
    'dori_exercise_intro_2':
        'Let\'s practice: I\'ll play a tone, and you find it. I\'ll help with hints!',
    'dori_exercise_start':
        'Listen to this tone, then match it. Green means correct, arrows show direction!',
    'dori_tone_found': 'Great job! You found it! 🎉 Let\'s try another one!',
    'dori_try_again': 'Let\'s practice some more! You\'re getting better!',
    'dori_listen_hint': 'Listen carefully to this tone... 🎧',
    'dori_perfect_hint': 'Perfect! Hold it right there! ✨',
    'dori_higher_hint': 'Move your hand higher - you need a higher tone! ⬆️',
    'dori_lower_hint': 'Move your hand lower - you need a deeper tone! ⬇️',
    'dori_find_hint': 'Now find this tone! Move your hand to change the pitch.',
    'dori_completion_title': 'Fantastic Job! 🎉',
    'dori_completion_message':
        'You\'re a sound expert now! You learned that big things make deep sounds and small things make high sounds. Keep practicing!',
    'tap_continue': 'Tap to continue',
    'xylophone': 'Xylophone',

    // Exercise: Animal & Instrument Sounds
    'animal_instrument_sounds': 'Animal & Instrument Sounds',
    'animal_instrument_sounds_desc':
        'Match sounds to positions with animals and instruments',

    // Sound names (from lowest to highest)
    'sound_contrabass': 'Contrabass',
    'sound_whale': 'Whale',
    'sound_drum': 'Drum',
    'sound_bear': 'Bear',
    'sound_lion': 'Lion',
    'sound_owl': 'Owl',
    'sound_dog': 'Dog',
    'sound_cat': 'Cat',
    'sound_bell': 'Bell',
    'sound_mouse': 'Mouse',
    'sound_cricket': 'Cricket',
    'sound_bird': 'Bird',
    'sound_triangle': 'Triangle',
    'sound_whistle': 'Whistle',

    // Category labels
    'category_animal': 'Animal',
    'category_instrument': 'Instrument',

    // Exercise title
    'find_the_sounds': 'Find the Sounds',
    'find_sounds_desc': 'Find all 5 sounds to complete!',

    // Level titles and descriptions
    'level_find_sound': 'Find the Sound',
    'level_find_sound_desc': 'Find the matching sound - take your time!',
    'level_find_faster': 'Faster Search',
    'level_find_faster_desc': 'Find sounds quicker now!',
    'level_find_sequence': 'Sound Sequence',
    'level_find_sequence_desc': 'Find 2 sounds in a row',
    'level_find_three': 'Triple Challenge',
    'level_find_three_desc': 'Find 3 sounds quickly',
    'level_instruments_only': 'Instruments Only',
    'level_instruments_only_desc': 'Find only instrument sounds',
    'level_animals_only': 'Animals Only',
    'level_animals_only_desc': 'Find only animal sounds',
    'level_lowest_instrument': 'Lowest Instrument',
    'level_lowest_instrument_desc': 'Find the deepest instrument',
    'level_highest_instrument': 'Highest Instrument',
    'level_highest_instrument_desc': 'Find the highest instrument',
    'level_lowest_animal': 'Lowest Animal',
    'level_lowest_animal_desc': 'Find the deepest animal sound',
    'level_highest_animal': 'Highest Animal',
    'level_highest_animal_desc': 'Find the highest animal sound',

    // Feedback messages
    'ble_required_title': 'STEAMflow Required',
    'ble_required_desc':
        'This exercise requires your STEAMflow device to be connected. Please connect your device first.',
    'dori_listen_sound': 'Listen to this sound... 🎧',
    'dori_hold_it': 'Perfect! Keep holding! ✨',
    'dori_close_higher': 'Almost there! Go a bit higher! ⬆️',
    'dori_close_lower': 'Almost there! Go a bit lower! ⬇️',
    'dori_go_higher': 'Move your hand higher! ⬆️',
    'dori_go_lower': 'Move your hand lower! ⬇️',
    'dori_find_sound': 'Move your hand to find the matching sound! 🎵',
    'hold_to_select': 'Hold for 5 seconds to select!',
    'almost_there': 'Almost there!',
    'move_hand_to_find': 'Move your hand to find the sound',
    'replay_sound': 'Replay Sound',
    'sound_level_complete': 'Level Complete!',
    'great_job_next_level': 'Great job! Ready for the next challenge?',
    'next_level': 'Next Level',
    'exercise_complete_title': 'Exercise Complete! 🎉',
    'sound_exercise_complete_desc':
        'Amazing! You can now recognize all the animal and instrument sounds on your STEAMflow!',
    'learned_sound_positions': 'Where each sound is on your STEAMflow',
    'learned_animal_sounds': 'How to find animal sounds quickly',
    'learned_instrument_sounds': 'How to find instrument sounds quickly',

    // BLE Connection required for exercise
    'device_required_title': 'STEAMflow Required',
    'device_required_desc':
        'Connect your STEAMflow device to start this interactive exercise. The device lets you play tones by moving your hands!',
    'connection_step_1': 'Turn on your STEAMflow device',
    'connection_step_2': 'Go to the home page and connect',
    'connection_step_3': 'Return here to start the exercise',
    'go_to_connect': 'Go to Connect',
    'back_to_lesson': 'Back to Lesson',
    'tone_finder': 'Tone Finder',
    'holding': 'Holding...',
    'how_to_play': 'How to Play',
    'help': 'Help',
    'help_step_1': 'See the target animal or instrument',
    'help_step_2': 'Move your hand over the sensors',
    'help_step_3': 'Hold for 5 seconds to select',
    'help_step_4': 'Find the matching sound!',
    'got_it': 'Got it!',

    // New exercise UI strings
    'listen_to_sound': 'LISTEN CAREFULLY',
    'try_a_bit_higher': 'Try a bit higher! ⬆️',
    'try_a_bit_lower': 'Try a bit lower! ⬇️',
    'move_hand_right': 'Move your hand to the right',
    'move_hand_left': 'Move your hand to the left',
    'tap_tone_to_play': 'Tap a tone to hear its sound',

    // Animal & Instrument Sounds Exercise - UI strings
    'dori_animal_sounds_intro_1':
        'Hi there! Today we\'re going to play with animal and instrument sounds! 🎵🐾',
    'dori_animal_sounds_intro_2':
        'Each position on your STEAMflow plays a different sound - from the deep whale to the high bird!',
    'dori_animal_sounds_explain_1':
        'Tap on any animal or instrument to hear its sound! 🎧',
    'dori_animal_sounds_explain_2':
        'Notice how the big animals make deep sounds and small ones make high sounds? The same goes for instruments!',
    'dori_animal_sounds_exercise_1':
        'Now let\'s practice! I\'ll play a sound and you need to find it on your STEAMflow! 🎯',
    'dori_animal_sounds_exercise_2':
        'Move your hand to the right position and hold it there!',
    'find_position': 'Find Position',
    'tap_to_hear': 'Tap to hear the sounds! 🎵',
    'animal_sounds_preview_hint':
        'Listen to the sound and move your hand to find it on your STEAMflow',
    'tap_to_select_position': 'Tap a position to select:',
    'hold_position': 'Hold position...',
    'correct_position': 'Correct position!',
    'getting_close': 'Getting close! 🔥',
    'find_the_sound': 'Find the sound...',
    'dori_correct_sound': 'Yes! That\'s the right sound! 🎉',
    'play_sound': 'Play Sound',
    'correct': 'correct',
    'back_to_exercises': 'Back to Exercises',
    'no_device_connected': 'No device connected',
    'device_connected': 'Device connected',

    // Exercise: Build STEAMflow
    'build_steamflow_title': 'Build STEAMflow',
    'build_steamflow_full_desc':
        'Build your own STEAMflow instrument! Learn step by step how to create the tone modules.',
    'step_prerequisites': 'Step 1: Prerequisites',
    'step_materials': 'Step 2: Materials',
    'building_guide': 'Building Guide',
    'configure_tones_step': 'Configure Tones',

    // Build questions
    'do_you_have_microcontroller':
        'Do you have a microcontroller with sensors?',
    'microcontroller_info':
        'You need an ESP32 or similar microcontroller with two VL53L0X distance sensors.',
    'i_have_it': 'I have it!',
    'i_need_it': 'I need to get one',
    'do_you_have_3d_modules': 'Do you have 3D printed tone modules?',
    'modules_info':
        'Tone modules help you precisely hit the tones. You can print them or build them yourself!',
    'i_have_modules': 'Yes, I have them',
    'i_build_myself': 'I\'ll build them myself',

    // Building guide cards
    'guide_instrument_title': 'Your STEAMflow Instrument',
    'guide_instrument_desc':
        'STEAMflow is a unique musical instrument with 14 tones. It consists of two rows with 7 tones each, detected by sensors.\n\nNow let\'s build the tone modules where your hands will play the tones!',
    'guide_tone_layout_title': 'Tone Arrangement',
    'guide_tone_layout_desc':
        'The tones are arranged like a piano:\n\n• Left side: C3, D3, E3, F3, G3, A3, B3\n• Right side: C4, D4, E4, F4, G4, A4, B4\n\nThe tones are arranged in ascending order - from low to high, in a line next to each other.',
    'guide_size_title': 'The Right Size',
    'guide_size_desc':
        '💡 TIP: Each tone module should be big enough for a hand to fit on it!\n\nThe sensors need to be able to detect your hand. Plan about 10-15 cm width per tone module.\n\nThe entire row will be about 70-100 cm long.',
    'guide_center_title': 'The Center Area',
    'guide_center_desc':
        '⚠️ IMPORTANT: There must be space for the two sensors in the middle!\n\nThe two sensor modules face each other - one points left, one points right.\n\nLeave about 15-20 cm space in the middle for the sensor holder.',
    'guide_creativity_title': 'Creativity is Key!',
    'guide_creativity_desc':
        '🎨 Now comes the fun part!\n\nYou can build your STEAMflow from various materials:\n\n• 🧱 LEGO - simple and sturdy\n• 🪵 Wood - classic and robust\n• 📦 Cardboard - quick and cheap\n• 🎨 Painted - show your style!\n• 🧵 Fabric - soft and unique\n• 🔧 Plastic - modern and light',
    'guide_personal_title': 'Show Who You Are!',
    'guide_personal_desc':
        '✨ Your STEAMflow should reflect YOU!\n\nWhether alone or in a group - make something unique:\n\n• Choose colors you like\n• Decorate with patterns or pictures\n• Make it your own artwork\n\nThere\'s no "right" or "wrong" - only YOUR design!',
    'guide_complete_title': 'Ready to Build!',
    'guide_complete_desc':
        '🎉 You now have all the information!\n\nSummary:\n✓ 14 tones in 2 rows (7 each)\n✓ Big enough for a hand\n✓ Space in the middle for sensors\n✓ Creative design to your taste\n\nHave fun building! 🛠️',

    // Build STEAMflow Exercise - Guide Cards
    'build_guide_title_1': 'Welcome to STEAMflow!',
    'build_guide_desc_1':
        'STEAMflow is YOUR personal musical instrument! 🎵\n\nIt works like magic: sensors detect where your hands are, and plays the matching tone. No touching needed!\n\nLet\'s build the surface where you\'ll play your music.',
    'build_guide_title_2': 'How It Works',
    'build_guide_desc_2':
        'Your STEAMflow has two sides:\n\n👈 Left side: 7 lower tones (C3 to H3)\n👉 Right side: 7 higher tones (C4 to H4)\n\nMove your hand left or right over each side - the sensor detects the position and plays the right note!',
    'build_guide_title_3': 'Size Matters',
    'build_guide_desc_3':
        '📏 You decide the size!\n\n• Width per tone: We suggest 5 cm (fits a hand nicely)\n• Height/depth: We suggest 15 cm\n• You can customize this later in the app!\n\n💡 The sensor detects up to ~40 cm, so 7 tones × 5 cm = 35 cm works great!',
    'build_guide_title_4': 'The Brain in the Middle',
    'build_guide_desc_4':
        '🧠 The sensor unit sits between your two tone wings.\n\nIt contains the "brain" (ESP32) and two ToF sensors - one looking left, one looking right.\n\n📐 Leave about 15-20 cm space in the middle for this unit.',
    'build_guide_title_5': 'Pick Your Materials',
    'build_guide_desc_5':
        '🎨 Build with whatever you like!\n\n• 🧱 LEGO - easy to build and change\n• 🪵 Wood - sturdy and classic\n• 📦 Cardboard - quick and free\n• 🖨️ 3D Print - if you have access\n• 🧵 Fabric - soft and cozy\n\nAnything flat works!',
    'build_guide_title_6': 'Make It Yours!',
    'build_guide_desc_6':
        '✨ This is YOUR instrument!\n\n• Paint it your favorite colors\n• Add stickers or decorations\n• Write the note names on each zone\n• Make it as wild or simple as you want\n\nNo rules - just have fun with it!',
    'build_guide_title_7': 'Let\'s Build!',
    'build_guide_desc_7':
        '🎉 Quick recap:\n\n✓ Two sides, 7 tones each\n✓ Suggested: 5 cm wide, 15 cm deep per tone\n✓ ~15-20 cm gap in the middle for sensors\n✓ Any material that\'s flat works\n✓ Decorate however you like!\n\nReady? Let\'s go! 🚀',

    // Build STEAMflow Animation Labels
    'build_anim_left_tones': 'Left (Lower)',
    'build_anim_right_tones': 'Right (Higher)',
    'build_anim_octave_3': 'C3-H3',
    'build_anim_octave_4': 'C4-H4',
    'build_anim_ready_to_build': "Let's Build! 🚀",
    'build_anim_choose_material': 'Any flat material works!',
    'build_anim_make_it_yours': '✨ Your design, your rules! ✨',
    'build_anim_tof_detect': '← Sensors detect your hands →',
    'build_anim_gap_size': '15-20 cm',
    'build_anim_tones_per_side': '7 × 5cm = 35cm (suggested)',
    'build_anim_5cm': '5 cm',
    'build_anim_15cm_depth': '15 cm depth',

    // Build STEAMflow Exercise - Questions & UI
    'step_1_prerequisites': 'Step 1: Prerequisites',
    'step_2_material': 'Step 2: Material',
    'question_brain': 'Do you have the "brain" of the STEAMflow?',
    'brain_components':
        'The brain consists of:\n• ESP32 Microcontroller\n• Two ToF Sensors (VL53L0X)\n• Wiring and power supply',
    'yes_i_have_it': 'Yes, I have it!',
    'electronics_ready': 'The electronics module is ready',
    'no_not_yet': 'No, not yet',
    'want_to_build': 'I want to build it',
    'question_modules': 'How do you want to build the tone modules?',
    'modules_explanation':
        'The tone modules are the areas where you play with your hands.',
    '3d_printed_modules': '3D Printed Modules',
    '3d_modules_desc': 'Ready-made modules from the 3D printer',
    'build_own_modules': 'Build Own Modules',
    'build_own_desc': 'Get creative with your own materials',
    'reset_to_default_5cm': 'Reset to Default (5 cm)',
    'configure_your_tones': 'Configure Your Tones',
    'configure_tones_full_desc':
        'Adjust the width of the tone zones to fit your self-built instrument. You can drag the edges of the tones to change their size.',
    'done_celebration': 'Done! 🎉',

    // Build STEAMflow - Redesigned Pages
    'build_welcome_title': 'Build Your STEAMflow',
    'build_welcome_desc':
        'STEAMflow is a touchless musical instrument. Sensors detect where your hands are and play the matching notes.\n\nYou have the electronics — now let\'s build the playing surface!',
    'build_layout_title': 'The Layout',
    'build_layout_desc':
        'Your instrument has two sides, each with 7 notes.\n\nLeft side plays lower notes (C3 to H3).\nRight side plays higher notes (C4 to H4).\n\nThe sensor unit sits in the middle, watching both sides.',
    'build_dimensions_title': 'Recommended Size',
    'build_dimensions_desc':
        'Each tone zone should fit your hand comfortably.\n\nSuggested dimensions:\n• Width: 5 cm per tone\n• Depth: 15 cm\n\nYou can adjust these sizes later in the app to match what you build.',
    'build_materials_title': 'Choose Your Material',
    'build_materials_desc':
        'Build with anything flat and sturdy. The sensor just needs to see your hands moving above the surface.',
    'build_summary_title': 'Ready to Build!',
    'build_summary_desc':
        'You have everything you need. Build at your own pace, then come back to configure your tone widths.',
    'build_check_1': 'Two sides with 7 tones each',
    'build_check_2': '~5 cm wide, ~15 cm deep per tone',
    'build_check_3': '15-20 cm gap in the middle for sensors',
    'build_check_4': 'Any flat material works',
    'configure_tones_short': 'Configure Tones',
    'optional_step': 'Optional',
    'config_info_text':
        'Adjust the width of each tone zone to match your built instrument. Default is 5 cm.',
    'left_side_tones': 'Left Side (Lower)',
    'right_side_tones': 'Right Side (Higher)',

    // Build STEAMflow - Intro Questions
    'build_intro_hardware_title': 'Do You Have the Sensor Unit?',
    'build_intro_hardware_desc':
        'The sensor unit is the "brain" of STEAMflow – the middle part with the electronics that detects your hand movements.',
    'build_intro_hardware_yes': 'Yes, I have it',
    'build_intro_hardware_no': 'Not yet',
    'build_intro_hardware_no_desc': 'Coming soon: How to get or build the sensor unit',
    'build_intro_method_title': 'How Do You Want to Build?',
    'build_intro_method_desc':
        'Choose how you want to create the playing surface for your instrument.',
    'build_intro_method_own': 'Build My Own',
    'build_intro_method_own_desc': 'Use your own materials – LEGO, wood, cardboard, etc.',
    'build_intro_method_3d': '3D Print at Home',
    'build_intro_method_3d_desc': 'Coming soon: Download printable designs',
    'build_intro_method_prebuilt': 'Use Pre-Made Modules',
    'build_intro_method_prebuilt_desc': 'Coming soon: Order ready-made modules',
    'build_anim_hand_size': 'Hand for Scale',

    // Tone Configuration Page
    'reset_to_default_question': 'Reset to Default?',
    'all_tones_reset_to': 'All tones will be reset to {width} cm width.',
    'reset': 'Reset',
    'reset_successful': 'Reset to default',
    'drag_edges_instruction':
        'Drag the edges of the tones to adjust their width. Tap on a tone for more options.',
    'ratio_label': 'Ratio:',
    'selected_tone': 'Selected Tone',
    'coming_soon_label': 'Coming soon',
    'tones': 'Tones',
    'ear_label': 'Ear',
    'steamflow_from_above': 'STEAMflow (from above)',
    'low_to_high': 'low → high',
    'oscillation_perpendicular': 'Oscillation ↕ perpendicular to propagation →',
    'string_vibrates_transversal': 'String vibrates UP and DOWN (transversal)',
    'particle_oscillates_rest': 'Particle oscillates\naround rest position',
    'energy_travels': 'Energy travels onward →',
    'speaker_label': 'Speaker',
    'already_default': 'Already at default',
    'total_range': 'Total Range',
    'left_range': 'Left (C3-H3)',
    'right_range': 'Right (C4-H4)',
    'view_from_above': 'View from above',
    'sensor': 'Sensor',
    'apply_to_all': 'Apply to all',
    'cm_width': 'cm width',
    'show_realtime_measurements': 'Show Real-Time Measurements',
    'realtime_measurements_desc':
        'When enabled, displays live distance readings from your connected device to help with calibration.',
    'requires_ble_connection': 'Requires BLE connection',
    'left_distance': 'Left',
    'right_distance': 'Right',
    'out_of_range': 'Out of range',
    'show_live_distances': 'Show Distances',
    'show_waveform': 'Show Waves',
    'waves': 'Waves',
    'mm': 'mm',

    'schallausbreitung_title': 'How Does Sound Travel?',
    'schallausbreitung_full_desc':
        'Discover how sound waves spread through the air - longitudinal and transverse waves',

    // Wave Types Exercise Content
    'wave_card_1_title': 'Longitudinal and Transverse Waves',
    'wave_card_1_desc':
        'Sound propagates through vibrations. There are two main types of waves:\n\n• Longitudinal wave: Particles oscillate IN the direction of propagation (like sound in air)\n• Transverse wave: Particles oscillate PERPENDICULAR to the direction of propagation (like a guitar string)',
    'wave_card_2_title': 'Longitudinal Waves - The Spring',
    'wave_card_2_desc':
        'Imagine a spring: When you push one end, a compression travels through the spring.\n\nSound works the same way! The air particles are alternately compressed (compression) and expanded (rarefaction). The particles oscillate BACK and FORTH – in the same direction as the wave propagates.',
    'wave_card_3_title': 'Transverse Waves',
    'wave_card_3_desc':
        'In transverse waves, particles oscillate PERPENDICULAR to the direction of propagation.\n\nExample: A guitar string vibrates up and down, but the wave travels along the string. In air, sound propagates ONLY as a longitudinal wave!',
    'wave_card_4_title': 'From String to Air',
    'wave_card_4_desc':
        'When you pluck a string, it vibrates sideways (transverse wave). This movement compresses and expands the air particles.\n\nThis is how the transverse wave of the string becomes a longitudinal wave in the air – the sound we hear!',
    'wave_card_5_title': 'Important: Particles Don\'t Travel!',
    'wave_card_5_desc':
        'The air particles stay close to their resting position. They only oscillate back and forth, but they don\'t "fly" through the air.\n\nOnly the ENERGY travels from particle to particle – like a Mexican wave in a stadium!',
    'wave_intermediate': 'Intermediate',
    'to_exercise': 'To Exercise',
    'complete_exercise': 'Complete Exercise',
    'frequency_label': 'Frequency: ',
    'amplitude_volume': 'Amplitude (Volume)',
    'what_affect_freq_amp': 'What do frequency and amplitude affect?',
    'frequency_pitch_title': 'Frequency (Pitch)',
    'frequency_pitch_point_1':
        'Determines how FAST the particles oscillate back and forth',
    'frequency_pitch_point_2':
        'High frequency = Particles oscillate faster = shorter wavelength',
    'frequency_pitch_point_3':
        'Low frequency = Particles oscillate slower = longer wavelength',
    'frequency_pitch_point_4':
        'Particles move more often per second at high pitches',
    'amplitude_volume_title': 'Amplitude (Volume)',
    'amplitude_point_1':
        'Determines how FAR the particles move from their resting position',
    'amplitude_point_2': 'High amplitude = Particles move further = loud sound',
    'amplitude_point_3': 'Low amplitude = Particles move less = quiet sound',
    'amplitude_point_4':
        'The movement distance (not speed!) changes with volume',
    'particles_dont_travel':
        'Important: The particles themselves don\'t travel with the wave! They only oscillate in place. Only the ENERGY is passed from particle to particle – like a Mexican wave!',
    'task': 'Task',
    'task_connected':
        'Place your hand on the instrument and create tones. Observe how the sound waves propagate!',
    'task_not_connected':
        'Tap on a tone above to play it. Observe how the sound waves propagate!',
    'steamflow_connected': 'STEAMflow connected – best experience!',
    'connect_steamflow_hint':
        'Connect STEAMflow for the best experience, or select tones by tapping.',
    'exercise_uses_different_tones':
        'This exercise uses different tones than the STEAMflow device to make the sound waves more visible.',
    'what_you_see': 'What you see',
    'white_dots_particles': 'White dots = Air particles',
    'purple_dots_particles':
        'Purple dots = Marked particles (oscillate around their resting position)',
    'circular_rings_waves':
        'Circular rings = Sound waves propagate in all directions',
    'higher_tone_rings': 'The higher the tone, the tighter the wave rings',
    'super_gemacht': 'Great job! 🎉',
    'learned_longitudinal':
        'You have learned how sound propagates as a longitudinal wave through the air and how transverse waves arise in solids.',
    'longitudinal': 'Longitudinal',
    'in_propagation_direction': 'In propagation direction',
    'transversal': 'Transversal',
    'perpendicular_to_it': 'Perpendicular to it',
    'back_to_overview': 'Back to Overview',
    'compression_label': 'Compression (compressed)',
    'rarefaction_label': 'Rarefaction (expanded)',
    'longitudinal_label': 'LONGITUDINAL',
    'transversal_label': 'TRANSVERSAL',
    'wave_spreads': 'Wave spreads out',
    'pressure_wave_spring': 'Pressure wave travels through the spring',
    'air_pushed_longitudinal':
        'Air is pushed BACK and FORTH (longitudinal) → Sound!',

    // Sound Propagation Lesson Steps
    'sound_prop_intro_1':
        'Sound is invisible but everywhere around us. How does it actually travel from one place to another?',
    'sound_prop_intro_2':
        'Let\'s discover together how sound waves spread through the air!',
    'sound_prop_longitudinal_1':
        'There are two types of waves: longitudinal and transverse. In longitudinal waves, particles oscillate IN the direction of wave propagation.',
    'sound_prop_longitudinal_2':
        'Sound in air is a longitudinal wave - the air particles move back and forth in the same direction as the sound travels!',
    'sound_prop_spring_1':
        'Imagine a spring: when you push one end, a compression wave travels through it.',
    'sound_prop_spring_2':
        'Sound works just like that! Areas of compression and rarefaction travel through the air.',
    'sound_prop_transverse_1':
        'In transverse waves, particles oscillate PERPENDICULAR to the wave direction.',
    'sound_prop_transverse_2':
        'A guitar string vibrates up and down - that\'s a transverse wave! But in air, sound can only travel as a longitudinal wave.',
    'sound_prop_string_1':
        'When a string vibrates sideways, it pushes and pulls the air particles around it.',
    'sound_prop_string_2':
        'This is how the transverse motion of the string creates a longitudinal sound wave in the air!',
    'sound_prop_particles_1':
        'Important: The air particles themselves don\'t travel with the wave!',
    'sound_prop_particles_2':
        'They only oscillate in place - like a Mexican wave in a stadium. Only the ENERGY travels onward!',
    'sound_prop_exercise_start':
        'Now it\'s time to see it in action! Play some tones and watch how the sound waves propagate.',
    'tap_to_continue': 'Tap to continue',
    'transverse_oscillation_label':
        'Oscillation ↕ perpendicular to propagation →',
    'string_vibrates_label': 'String vibrates UP and DOWN (transversal)',
    'particle_oscillates_label': 'Particle oscillates\naround rest position',

    // Exercise: Frequency & Pitch
    'frequency_pitch': 'Frequency and Pitch',
    'frequency_pitch_desc':
        'Understand the relationship between oscillation frequency and pitch',

    // Exercise: Sound Speed
    'sound_speed': 'Speed of Sound',
    'sound_speed_desc': 'How fast does sound travel in different materials?',

    // Exercise common
    'exercise_simple': 'Simple',
    'exercise_easy': 'Easy',
    'exercise_medium': 'Medium',
    'exercise_entry': 'Entry',
    'exercise_locked': 'Locked',
    'minutes': 'Min',

    // Tone Matching Exercise
    'understand_tones_title': 'Understanding & Recognizing Tones',
    'understand_tones_desc':
        'A tone is created by vibrations in the air. Each tone has a specific frequency that determines how high or low it sounds. Your ear can distinguish different tones. With practice, you can learn to recognize and replay tones accurately.',
    'your_steamflow_title': 'Your STEAMflow',
    'your_steamflow_desc':
        'STEAMflow has 14 tones arranged in a row. Each tone has its own position and frequency.',
    'how_it_works_title': 'How It Works',
    'how_it_works_desc':
        'You\'ll hear a tone. Then try to play exactly that tone on your STEAMflow. If you\'re right, you continue!',
    'learn_tones': 'Learn Tones',
    'start_exercise': 'Start Exercise',
    'lets_go': 'Let\'s Go!',
    'replay_tone': 'Replay Tone',
    'wrong': 'Wrong',
    'played': 'Played',
    'listen_to_tone': 'Listen to the tone, then play it!',
    'playing_tone': 'Playing tone...',
    'play_matching_tone': 'Play the matching tone',
    'waiting_release': 'Release to continue...',
    'exercise_complete': 'Exercise Complete!',
    'you_matched_tones': 'You matched {count} tones!',
    'back_to_explanation': 'Back to Explanation',
    'not_connected_exercise': 'Not connected - use virtual buttons below',
    'steamflow_not_connected': 'STEAMflow Not Connected',
    'need_bluetooth_connection':
        'You need a Bluetooth connection to your STEAMflow to do the exercises.',
    'tone_matching_title': 'Tone Matching',
    'listening_now': 'Listen carefully...',
    'perfect_release': 'Perfect! Release to complete 🎉',
    'tap_tone_heard': 'Tap on the tone you heard',
    'playing_tone_dots': 'Playing...',
    'hear_tone_again': 'Hear tone again',
    'exercise_completed': 'Exercise Completed!',
    'great_recognized_tones': 'Great! You recognized all the tones.',
    'practice_again': 'Practice Again',
    'continue_to_sounds': 'Continue to Sound Exercise',
    'correct_release_continue': 'Correct! Release to continue',
    'play_tone_after': 'Play the tone back!',
    'total_played': 'Total Played',
    'listen_carefully_dots': 'Listen carefully...',
    'playing_dots': 'Playing...',
    'replay_tone_btn': 'Replay Tone',
    'tap_heard_tone': 'Tap on the tone you heard',
    'left_hand': 'Left Hand',
    'right_hand': 'Right Hand',
    'perfect_release_complete': 'Perfect! Release to complete 🎉',
    'exercise_completed_title': 'Exercise Completed!',

    // Registration language selection
    'select_language': 'Select Language',
    'preferred_language': 'Preferred Language',
    'language_saved_to_account': 'Language preference saved to your account',

    // ============================================
    // GAME PAGES - Additional strings
    // ============================================
    'device_not_connected': 'Device Not Connected',
    'connect_to_play_game':
        'Please connect your STEAMflow device to play this game.',
    'go_back': 'Go Back',
    'start_game': 'Start Game',
    'start_challenge': 'Start Challenge',
    'start_test': 'Start Test',
    'challenge_failed': 'Challenge Failed!',
    'times_up': 'Time\'s Up!',
    'correct_hits': 'Correct Hits',
    'wrong_hits': 'Wrong Hits',
    'hit_target_tones':
        'Hit the target tones in the correct sequence. Be quick for bonus points!',
    'hit_tones_fast':
        'Hit the target tones as fast as you can! You have 30 seconds.',
    'watch_repeat_pattern':
        'Watch the pattern, then repeat it by moving your hands to play the same tones in order.',
    'level_reached': 'Level {level} reached',
    'level_complete': 'Level Complete!',
    'hit_tones_in_order': 'Hit these tones in order:',

    // ============================================
    // SETTINGS PAGE - Additional strings
    // ============================================
    'change_password': 'Change Password',
    'change_grade': 'Change Grade',
    'grade_updated': 'Grade updated successfully',
    'failed_update_grade': 'Failed to update grade',
    'current_password': 'Current Password',
    'new_password': 'New Password',
    'confirm_new_password': 'Confirm New Password',
    'password_changed': 'Password changed successfully',
    'username_updated': 'Username updated successfully',
    'enter_new_username': 'Enter your new username',
    'username_cannot_empty': 'Username cannot be empty',
    'this_is_current_username': 'This is your current username',
    'username_at_least_3': 'Username must be at least 3 characters',
    'error_checking_username': 'Error checking username',
    'enter_current_password': 'Please enter your current password',
    'enter_new_password': 'Please enter a new password',
    'passwords_not_match': 'Passwords do not match',
    'enter_password_to_delete': 'Enter your password to confirm',
    'delete_account_warning':
        'This action cannot be undone. All your data will be permanently deleted.',
    'change': 'Change',

    // Profile settings - Role-specific
    'school_organization': 'School / Organization',
    'change_school': 'Change School',
    'school_updated': 'School updated successfully',
    'failed_update_school': 'Failed to update school',
    'school_name_required': 'School name is required',
    'school_name_too_short': 'School name must be at least 2 characters',
    'not_set': 'Not set',
    'school': 'School',
    'grade_required': 'Grade is required',
    'enter_your_grade': 'Enter your grade or class',
    'grade_class_example': 'e.g. 5A, Grade 10, Year 7',

    // My Class page
    'my_class': 'My Class',
    'class_management': 'Class Management',
    'your_classes': 'Your Classes',
    'no_classes_yet': 'No classes yet',
    'create_class': 'Create Class',
    'join_class': 'Join Class',
    'class_code': 'Class Code',
    'students': 'Students',
    'teacher': 'Teacher',
    'class_info': 'Class Information',
    'class_settings': 'Class Settings',
    'leave_class': 'Leave Class',
    'leave_class_question': 'Leave Class?',
    'leave_class_confirm': 'Are you sure you want to leave "{name}"?',
    'leave_class_warning':
        'You will lose access to class assignments and your progress will be removed.',
    'left_class_success': 'You have left the class',
    'leave': 'Leave',
    'delete_class': 'Delete Class',
    'delete_class_confirm': 'Are you sure you want to delete "{name}"?',
    'delete_class_question': 'Delete Class?',
    'delete_class_warning':
        'This will remove all students, assignments, and progress data. This action cannot be undone.',
    'class_deleted_success': 'Class deleted successfully',
    'remove_student_question': 'Remove Student?',
    'remove_student_confirm':
        'Are you sure you want to remove {name} from the class?',
    'student_removed_success': 'Student removed from class',
    'class_name': 'Class Name',
    'class_description': 'Description (optional)',
    'create_class_success': 'Class created successfully',
    'join_class_success': 'Joined class successfully',
    'joining_class': 'Joining class...',
    'invalid_class_code': 'Invalid or inactive class code',
    'already_in_class': 'You are already a member of this class',
    'join_permission_error': 'Unable to join class. Please try again.',
    'copy_class_code': 'Copy Class Code',
    'copy_code': 'Copy code',
    'code_copied': 'Code copied to clipboard',
    'share_class_code': 'Share Class Code',
    'invite_students': 'Invite Students',
    'share_code_message': 'Join my class with code: {code}',
    'share_code_or_add_students':
        'Share the class code or add students directly.',
    'no_students_yet': 'No students have joined yet',
    'student_count': '{count} student(s)',
    'view_student_progress': 'View Progress',
    'view_progress': 'View Progress',
    'remove_student': 'Remove Student',
    'remove': 'Remove',
    'create_your_first_class':
        'Create your first class to get started with students.',
    'join_class_to_start': 'Join a class with a code from your teacher.',
    'joined_classes': 'Joined Classes',
    'unknown_class': 'Unknown Class',
    'create': 'Create',
    'join': 'Join',
    'joined': 'Joined',
    'manage_your_classes': 'Manage your classes and students',
    'view_your_class': 'View your class and assignments',
    'more_options': 'More options',
    'student': 'Student',
    'assignments': 'Assignments',
    'classmates': 'Classmates',
    'my_progress': 'My Progress',
    'subject': 'Subject',
    'no_assignments_yet': 'No assignments yet',
    'create_assignments_for_students':
        'Create assignments for your students to complete.',
    'teacher_will_add_assignments': 'Your teacher will add assignments here.',
    'create_assignment': 'Create Assignment',
    'new': 'New',
    'no_progress_data': 'No progress data yet',
    'add_students_to_see_progress': 'Add students to see progress data.',
    'progress_not_available': 'Progress tracking coming soon',
    'no_classmates_yet': 'No classmates have joined yet',
    'progress_coming_soon':
        'Progress tracking is coming soon. Complete assignments to see your results here.',
    'pending': 'Pending',
    'add_student': 'Add Student',
    'add_students': 'Add Students',
    'send_invite': 'Send Invite',
    'create_account_description':
        'Create a username/password account for the student. They can add their email later.',
    'invite_description':
        'Send an invitation email. The student will use this to create their account and join your class.',
    'create_student_account': 'Create Student Account',
    'send_invitation': 'Send Invitation',
    'student_account_created': 'Student Account Created',
    'share_credentials': 'Share these credentials with the student:',
    'change_password_reminder':
        'The student should change their password after first login.',
    'credentials_copied': 'Credentials copied!',
    'invitation_sent': 'Invitation sent!',
    'username_email_in_use': 'This username or email is already in use',
    'add_student_error': 'Failed to add student. Please try again.',
    'required': 'Required',
    'username_format_error':
        'Username must be 3-20 characters (letters, numbers, underscore)',
    'email_invalid': 'Please enter a valid email',

    // Student invitation system
    'class_invitation': 'Class Invitation',
    'invited_by': 'Invited by {name}',
    'decline': 'Decline',
    'accept': 'Accept',
    'decline_invitation': 'Decline Invitation',
    'decline_invitation_confirm':
        'Are you sure you want to decline the invitation to join "{class}"?',
    'joined_class_success': 'You have joined "{class}" successfully!',
    'invitation_accept_error': 'Failed to accept invitation. Please try again.',
    'invitation_declined': 'Invitation declined',
    'invitation_decline_error':
        'Failed to decline invitation. Please try again.',
    'pending_invitations': 'Pending Invitations',
    'invite_existing': 'Invite Existing',
    'invite_existing_description':
        'Search by username to invite an existing user to your class.',
    'search_by_username': 'Search by username',
    'user_not_found': 'User not found',
    'try_creating_account': 'Try creating an account for them instead',
    'generated_username': 'Generated username',
    'username_auto_generated': 'Username will be auto-generated',
    'username_already_taken': 'This username is already taken',
    'invitation_already_pending':
        'An invitation is already pending for this user',
    'user_already_in_class': 'This user is already in the class',
    'invitation_sent_to_user': 'Invitation sent to {username}',
    'create_account_for_student': 'Create Account for Student',
    'send_invitation_btn': 'Send Invitation',
    'temporary_password': 'Temporary Password',
    'copy_credentials': 'Copy Credentials',
    'password_change_required': 'Password Change Required',
    'password_change_message':
        'You need to create a new password before continuing.',
    'password_changed_success': 'Password changed successfully!',
    'password_change_error': 'Failed to change password. Please try again.',
    'you': 'You',
    'cannot_invite_yourself': 'You cannot invite yourself to your own class',
    'creating_student_account': 'Creating student account...',
    'account_created_successfully': 'Account created successfully!',
    're_authenticating': 'Re-authenticating...',

    // Student onboarding flow
    'onboarding_welcome_setup': 'Welcome Setup',
    'onboarding_welcome': 'Welcome to STEAMflow!',
    'onboarding_teacher_created_account':
        'Your teacher has created an account for you. Let\'s set it up!',
    'onboarding_confirm_name': 'Confirm your name',
    'onboarding_display_name': 'Display Name',
    'onboarding_your_full_name': 'Your full name',
    'onboarding_name_visible': 'This name will be visible to your teacher.',
    'onboarding_name_required': 'Name is required',
    'onboarding_create_password': 'Create Your Password',
    'onboarding_replace_temp_password':
        'Replace your temporary password with a secure one.',
    'onboarding_new_password': 'New Password',
    'onboarding_confirm_password': 'Confirm Password',
    'onboarding_password_requirements': 'At least 6 characters',
    'onboarding_choose_language': 'Choose Your Language',
    'onboarding_language_change_later':
        'You can change this later in settings.',
    'onboarding_confirm_username': 'Confirm Your Username',
    'onboarding_username_for_login': 'This is what you\'ll use to log in.',
    'onboarding_username_requirements':
        'Lowercase letters, numbers, dots, and underscores only',
    'onboarding_username_too_short': 'Username must be at least 3 characters',
    'onboarding_username_taken': 'This username is already taken',
    'onboarding_almost_done': 'Almost Done!',
    'onboarding_review_complete': 'Review your info and complete setup.',
    'onboarding_name': 'Name',
    'onboarding_joining_class': 'Joining Class',
    'onboarding_teacher': 'Teacher',
    'onboarding_complete_setup': 'Complete Setup',
    'onboarding_student': 'Student',

    // Teacher-created account registration
    'enter_teacher_credentials': 'Enter Your Login Details',
    'teacher_credentials_description':
        'Enter the username and temporary password your teacher gave you.',
    'enter_credentials': 'Please enter both username and password',
    'verify_account': 'Verify Account',
    'verifying': 'Verifying...',
    'verify_and_continue': 'Verify & Continue',
    'account_verified': 'Account verified! Continue to set up your profile.',
    'account_already_activated_use_login':
        'This account has already been activated. Please use the login page instead.',
    'account_not_activated_use_register':
        'Your account needs to be activated first. Please go to Register → Student → "My teacher created my account" to complete the setup.',
    'confirm_your_profile': 'Confirm Your Profile',
    'confirm_profile_description':
        'Review and update your name and username if needed.',
    'username_can_be_changed': 'You can change this later in settings',
    'next_choose_language': 'Next you\'ll choose your preferred language.',
    'you_will_join_class': 'You will join your teacher\'s class',
    'joining_class_label': 'Joining Class',

    // Teacher-created student accounts management
    'pending_activation': 'Pending Activation',
    'created_accounts': 'Created Accounts',
    'waiting_for_activation': 'Waiting for Activation',
    'teacher_created_account': 'Teacher-created account',
    'credentials_visible_until_activated':
        'Credentials visible until activated',
    'delete_created_account_confirm':
        'This will permanently delete the account. The student won\'t be able to log in.',
    'leave_empty_auto_generate': 'Leave empty to auto-generate',
    're_invite': 'Re-invite',
    'can_invite_again': 'You can invite this user again',
    'error_dismissing_invitation': 'Failed to dismiss invitation',
    'declined_invitation': 'Declined Invitation',
    'declined_invitations': 'Declined Invitations',
    'error_canceling_invitation': 'Failed to cancel invitation',
    'cancel_invitation': 'Cancel Invitation',
    'new_password_optional': 'New Password (optional)',
    'password_reset_success': 'Password has been reset',

    // Link email for teacher-created accounts
    'link_email': 'Link Email',
    'link_email_desc': 'Add your email address for account recovery',
    'email_linked_success': 'Email linked successfully',

    // ============================================
    // RECORDINGS PAGE - Date strings
    // ============================================
    'today': 'Today',

    // ============================================
    // GAMES PAGE - Stats
    // ============================================
    'overall_stats': 'Overall Stats',
    'leaderboard': 'Leaderboard',
    'top_players': 'Top Players',
    'rank': 'Rank',
    'no_leaderboard_data': 'No scores yet. Be the first!',
    'loading_leaderboard': 'Loading leaderboard…',
    'best_label': 'Best',
    'level_label': 'Lvl',

    // ============================================
    // SONG PAGES - Play & Tutorial modes
    // ============================================
    'play_mode_label': 'PLAY MODE',
    'learn_mode_label': 'LEARN MODE',
    'change_mode': 'Change Mode',
    'how_it_works': 'How it works',
    'start_playing': 'Start Playing',
    'active_tones': 'Active Tones',
    'progress': 'Progress',
    'play_this_note': 'Play This Note',
    'play_these_notes': 'Play These Notes Together',
    'both_hands': 'Both hands!',
    'next_label': 'Next:',
    'see_note_next': 'You\'ll see which note to play next',
    'play_notes_order': 'Play the notes in order at your own pace',
    'see_performance_score': 'See your performance score at the end',
    'no_pressure_tip':
        'No pressure! Play at your own speed and try to hit the right notes.',
    'connect_device_to_start': 'Please connect your STEAMflow device to start',
    'left_row': 'Left',
    'right_row': 'Right',
    'listen_note': 'Listen to each note',
    'play_back': 'Then play it back',
    'master_song': 'Repeat until you master the song',
    'app_plays_waits':
        'The app will play each note, then wait for you to play it back',
    'slow_mode': 'Slow Mode',
    'slow_mode_desc': 'Play notes at a slower pace',
    'start_tutorial': 'Start Learning',

    // ============================================
    // 404 / NOT FOUND PAGE
    // ============================================
    'page_not_found': 'Page Not Found',
    'page_not_found_desc':
        'Oops! The page you\'re looking for doesn\'t exist or has been moved.',
    'go_to_home': 'Go to Home',

    // ============================================
    // DEVICE PICKER / BLUETOOTH WIDGETS
    // ============================================
    'scanning_for_devices': 'Scanning for nearby devices...',
    'searching_for_devices': 'Searching for devices...',
    'make_sure_bluetooth_enabled': 'Make sure Bluetooth is enabled',
    'signal_excellent': 'Excellent',
    'signal_good': 'Good',
    'signal_fair': 'Fair',
    'signal_weak': 'Weak',
    'bluetooth_not_available': 'Bluetooth Not Available',
    'bluetooth_not_available_browser':
        'Bluetooth is not available on this browser. Please use a supported browser or the native app.',
    'currently_using': 'Currently using',

    // ============================================
    // RECORDING WIDGETS
    // ============================================
    'record_session': 'Record Session',
    'tap_to_start_recording': 'Tap to start recording your performance',

    // ============================================
    // AI ASSISTANT
    // ============================================
    'logout_confirmation': 'Sign Out',
    'logout_confirmation_message': 'Are you sure you want to sign out?',
    'logout': 'Sign Out',
    'enter_username': 'Enter your username',
    'device_disconnected': 'Device disconnected',
    'sound_toggled': 'Sound settings updated',

    // AI Personalization
    'ai_suggestions': 'AI Suggestions',
    'ai_learning_tips': 'Learning Tips',
    'ai_sensor_tips': 'Sensor Tips',
    'ai_generating_tips': 'Generating personalized tips...',
    'personalized_for_you': 'Personalized for you',
    'sensor_too_close': 'Hand is very close to sensor - try moving back a bit',
    'sensor_out_of_range': 'Hand is out of sensor range',
    'sensor_move_closer': 'Try moving your hand closer to the sensor',

    // ============================================
    // HARMONICS EXERCISE
    // ============================================
    'harmonics_title': 'Harmonics',
    'harmonics_full_desc':
        'Learn how sound and timbre are created through harmonics (overtones)',

    // Dóri dialogue - Introduction
    'dori_harmonics_intro_1':
        "Welcome! 🎵 Today we'll discover something amazing: how different instruments create their unique sounds!",
    'dori_harmonics_intro_2':
        "Have you ever wondered why a piano and a flute sound different, even when playing the same note? Let's find out!",

    // Dóri dialogue - Fundamental
    'dori_harmonics_fundamental_1':
        'When you pluck a string, it vibrates. This simple vibration is called the FUNDAMENTAL FREQUENCY.',
    'dori_harmonics_fundamental_2':
        'The whole string swings back and forth - this determines the PITCH of the note you hear.',
    'dori_harmonics_fundamental_3':
        'Tap to hear the fundamental! This is just ONE frequency - a pure tone. 🎵',

    // Dóri dialogue - Overtones
    'dori_harmonics_overtones_1':
        "But here's the magic: strings don't just vibrate in one way!",
    'dori_harmonics_overtones_2':
        'They also vibrate in smaller sections, creating HARMONICS (or overtones). These are multiples of the fundamental frequency.',
    'dori_harmonics_overtones_3':
        "The 2nd harmonic vibrates twice as fast, the 3rd three times as fast, and so on! These don't change the pitch - they change the TIMBRE (tone color)!",

    // Dóri dialogue - Spectrum (improved without dB)
    'dori_harmonics_spectrum_1':
        'We can visualize sound as a graph! The horizontal axis shows FREQUENCY, the vertical axis shows INTENSITY (how loud).',
    'dori_harmonics_spectrum_2':
        'Each bar represents a harmonic. The taller and brighter the bar, the more intense that frequency. This is called a SPECTRUM!',
    'dori_harmonics_spectrum_1_new':
        'Look at the diagram! The horizontal axis shows FREQUENCY - the fundamental and its multiples (e.g., 100 Hz, 200 Hz, 300 Hz...). The vertical axis shows INTENSITY - how strong each frequency is.',
    'dori_harmonics_spectrum_2_new':
        'The bars show: Fundamental, 1st Overtone, 2nd Overtone, etc. The higher the bar, the more intense - and the colors become brighter with higher intensity!',

    // Axis explanations
    'frequency_axis_explanation':
        'Horizontal: Frequency - multiples of the fundamental (100 Hz, 200 Hz, 300 Hz...)',
    'intensity_axis_explanation':
        'Vertical: Intensity - the higher, the louder (brighter colors = more intense)',

    // Dóri dialogue - Instruments
    'dori_harmonics_instruments_1':
        "Different instruments have different harmonic profiles - that's why they sound unique!",
    'dori_harmonics_instruments_2':
        'A piano has many strong harmonics, making it rich and full. A flute has mostly the fundamental, making it pure and clear.',
    'dori_harmonics_instruments_2_new':
        'A piano has 8 harmonics with effects like beating and inharmonicity for its rich sound. A flute has 5 main harmonics with gentle breath noise!',
    'dori_harmonics_instruments_3':
        'Tap each instrument to hear AND see the difference! 🎹🎵',
    'piano_effects_hint':
        'Piano uses: Beating (+0.5 Hz), Inharmonicity, Attack sweep',
    'flute_effects_hint':
        'Flute uses: Breath noise, Bandpass filter at 2x fundamental',

    // Dóri dialogue - Effects
    'dori_harmonics_effects_1':
        'To make realistic sounds, we need more than just harmonics! Special EFFECTS shape the sound character.',
    'dori_harmonics_effects_2':
        'Effects like beating (slight frequency wobble), attack sweeps, and breath noise make instruments sound real. You\'ll learn to use these in the exercise!',

    // Dóri dialogue - Mixer
    'dori_harmonics_mixer_1': "Now it's YOUR turn to be a sound designer! 🎨",
    'dori_harmonics_mixer_2':
        "You can adjust the intensity of each harmonic and toggle effects. Try recreating piano or flute sounds!",

    // Dóri dialogue - Exercise
    'dori_harmonics_exercise_start':
        'Use the sliders to adjust each harmonic. Toggle effects on/off. Then press play to hear your creation!',

    // UI Labels
    'fundamental_frequency': 'Fundamental Frequency',
    'fundamental': 'Fundamental',
    'harmonic': 'Harmonic',
    'harmonics': 'Harmonics',
    'overtone': 'Overtone',
    'timbre': 'Timbre',
    'frequency_hz': 'Frequency',
    'frequency': 'Frequency',
    'intensity_db': 'Intensity',
    'intensity': 'Intensity',
    'spectrum': 'Spectrum',
    'piano': 'Piano',
    'flute': 'Flute',
    'play_instrument': 'Play Instrument',
    'harmonic_mixer': 'Harmonic Mixer',
    'adjust_harmonics': 'Adjust Harmonics',
    'adjust_harmonics_instruction':
        'Adjust the sliders to change the intensity of each harmonic. Then listen to your unique sound!',
    'listen_to_your_sound': 'Listen to Your Sound',
    'playing': 'Playing...',
    'listen': 'Listen',
    'harmonics_completion_message':
        "Amazing! You now understand how harmonics and effects create the unique sound of different instruments. The blend of overtones plus special effects determines the timbre!",

    // Spectrum labels
    'intensity_label': 'Intensity',
    'fundamental_short': 'Grund.',
    'overtone_short': 'Oberton',

    // Audio Effects
    'audio_effects': 'Audio Effects',
    'effect_beating': 'Beating',
    'effect_beating_desc':
        'Two oscillators with +0.5 Hz offset create a slight wobble (Schwebung)',
    'effect_inharmonicity': 'Inharmonicity',
    'effect_inharmonicity_desc':
        'Piano string stiffness shifts higher harmonics slightly up',
    'effect_attack': 'Attack Sweep',
    'effect_attack_desc': 'Low-pass filter sweep at note start (12000→3000 Hz)',
    'effect_breath': 'Breath Noise',
    'effect_breath_desc': 'Gentle air sound for wind instruments like flute',
    'effects_later_explanation':
        'You can toggle these effects individually in the exercise section!',

    // Exercise modes
    'exercise_intro': 'Intro',
    'exercise_piano_task': 'Piano Task',
    'exercise_flute_task': 'Flute Task',
    'exercise_free_play': 'Free Play',
    'exercise_creative': 'Creative',

    // Exercise content
    'exercise_intro_title': 'How It Works',
    'exercise_intro_content':
        'Adjust the harmonic sliders and toggle effects to shape your sound. Try the presets to see how real instruments are set up!',
    'piano_task_title': 'Recreate Piano Sound',
    'piano_task_description':
        'Try to recreate a piano sound without looking at the solution. Adjust the 8 harmonics and enable the right effects!',
    'piano_task_hint':
        'Hint: Piano has strong low harmonics that decay, plus beating and inharmonicity effects.',
    'flute_task_title': 'Recreate Flute Sound',
    'flute_task_description':
        'Try to recreate a flute sound. Flutes are simpler - mostly fundamental with few overtones!',
    'flute_task_hint':
        'Hint: Flute has a very strong fundamental, weak overtones, and uses breath noise.',
    'free_play_title': 'Free Experimentation',
    'free_play_content':
        'Experiment freely! Adjust any harmonic and effect to create your own unique sounds.',
    'creative_task_title': 'Create Something New',
    'creative_task_description':
        'Design a completely new sound that doesn\'t exist! Be creative and record your invention.',
    'creative_task_hint':
        'Try unusual combinations - what does boosting only odd harmonics sound like?',

    // Stage-based exercise
    'free_play': 'Free Play',
    'study_presets': 'Study Instrument Sounds',
    'free_play_description':
        'Explore how harmonics shape sound! Try the Piano and Flute presets to see how real instruments combine overtones. When you\'re ready, continue to the challenges.',
    'piano_challenge_description':
        'Create a piano sound! Adjust the harmonic sliders until they all turn green. The color shows how close you are to the target.',
    'flute_challenge_description':
        'Now create a flute sound! Match the slider positions to recreate the flute\'s harmonic profile.',
    'challenge_passed': 'Perfect! You matched the sound!',
    'well_done': 'Well done! 🎉',
    'perfect': 'Perfect',
    'accuracy_close': 'Close',
    'getting_there': 'Close',
    'adjust': 'Adjust',
    'continue_to_piano_challenge': 'Continue to Piano Challenge',
    'continue_to_flute_challenge': 'Continue to Flute Challenge',
    'match_piano_to_continue': 'Match Piano Sound to Continue',
    'match_flute_to_complete': 'Match Flute Sound to Complete',

    // Redesigned Exercise UI
    'explore_mode': 'Explore Mode',
    'load_preset': 'Load preset',
    'challenge': 'Challenge',
    'lesson': 'Lesson',
    'spectrum_view': 'Sound Spectrum',

    // STEAMflow device mode
    'try_on_steamflow': 'Try on your STEAMflow',
    'steamflow_mode_description': 'Play your custom harmonics using the device',
    'active_tone': 'ACTIVE TONE',
    'connect_to_try_steamflow': 'Connect your STEAMflow device to try it out',

    // Buttons
    'preset_piano': 'Piano Preset',
    'preset_flute': 'Flute Preset',
    'show_solution': 'Show Solution',

    // ============================================
    // SPEED OF SOUND EXERCISE
    // ============================================
    'speed_of_sound_title': 'Speed of Sound',
    'speed_of_sound_full_desc':
        'Calculate distances using lightning, thunder, and the speed of sound formula',

    // Dóri dialogue - Introduction
    'dori_speed_intro_1': 'Imagine you\'re outside watching a thunderstorm.',
    'dori_speed_intro_2': 'Suddenly you see a flash of lightning in the sky!',
    'dori_speed_lightning_1': 'At that exact moment, thunder is also created.',
    'dori_speed_lightning_2':
        'But you don\'t hear it immediately – only a few seconds later.',
    'dori_speed_lightning_3': 'Why is that?',
    'dori_speed_lightvsound_1':
        'Lightning is light – and light is extremely fast.\nSo fast that you see it almost instantly.',
    'dori_speed_lightvsound_2':
        'Thunder is sound – and sound is much slower.\nIt takes time to reach you.',
    'dori_speed_explain_1':
        'Sound travels through air at about 340 meters per second.',
    'dori_speed_explain_2': 'That\'s pretty fast – but much slower than light!',
    'dori_speed_explain_3': 'This speed is called the speed of sound.',
    'dori_speed_formula_1': 'We can calculate with the formula v = s / t.',
    'dori_speed_formula_2':
        'v stands for velocity (speed)\ns stands for space (distance)\nt stands for time',
    'dori_speed_formula_3':
        'When we know two values, we can calculate the third!',
    'dori_speed_exercise_start':
        'Now let\'s try it! The thunderstorm is {distance} km away.',

    // Exercise UI
    'speed_of_sound_label': 'Speed of Sound',
    'speed_of_sound_value': 'v = 340 m/s',
    'the_formula': 'The Formula',
    'velocity_equals': 'Velocity = Distance / Time',
    'storm_distance': 'Storm Distance',
    'distance_label': 'Distance',
    'time_label': 'Time',
    'dori_explains': 'Dóri explains:',
    'start_countdown': 'Start Countdown',
    'hand_placed_test': 'Hand placed (Test)',
    'estimation_instruction':
        'You\'ll see a lightning flash on screen.\n\nWhen you think the thunder has reached you, place your hand anywhere on the instrument.',
    'get_ready': 'Get ready...',
    'lightning_now':
        '⚡ LIGHTNING! The clock is ticking...\n\nPlace your hand on the instrument when you would hear the thunder!',
    'time_stopped':
        '🎉 Time stopped!\n\nYour estimate: {time} seconds.\n\nYou\'ll find out if you were right at the end!',
    'unit_conversion_instruction':
        'To calculate with the formula v = s/t, you need the distance in meters.\n\nConvert the distance!',
    'formula_understanding_question': 'Why do we use this formula?',
    'formula_option_a':
        'A: The formula is used because you always need to memorize speed.',
    'formula_option_b':
        'B: The formula shows how much distance is covered in a time, and helps us calculate the third value from two known values.',
    'formula_option_c': 'C: The formula is only used for thunderstorms.',
    'formula_option_d':
        'D: The formula is set up this way because time is always more important than distance.',
    'time_formula_instruction':
        'We know the distance s and the velocity v.\n\nNow we need to rearrange the formula for t (time).',
    'rearrangement_help': 'Help with rearrangement',
    'step_1_multiply': 'Step 1: Multiply both sides by t',
    'step_1_content':
        'v · t = (s/t) · t\n\nOn the right, t cancels out:\nv · t = s',
    'step_2_solve': 'Step 2: Solve for t',
    'step_2_content':
        'The t is still multiplied by v.\nTo undo this, divide by v:\n\nt = s / v',
    'time_calculation_instruction':
        'You have the rearranged formula: t = s / v\n\nNow calculate the time t.\nRound to 2 decimal places.',
    'distance_formula_instruction':
        'Now let\'s practice rearranging for the distance s.',
    'distance_calculation_situation':
        'Now a new situation:\n\nYou hear the thunder 6 seconds after the lightning.\nHow far away is the storm?',
    'comparison_instruction':
        'Now let\'s compare your estimate with the calculation!',
    'your_estimate': 'Your estimate:',
    'calculated_time': 'Calculated time:',
    'calculate_difference': 'Calculate the difference:',
    'check': 'Check',
    'starting_formula': 'Starting formula',
    'insert_values': 'Insert the values and calculate',
    'speed_exercise_complete_title': 'Exercise completed!',
    'speed_exercise_complete_message':
        'You learned how to calculate distances and times using the speed of sound.',
    'memory_tip': '💡 Remember',
    'memory_tip_content':
        'You see lightning almost instantly – thunder takes time.',
    'try_again_btn': 'Try again',
    'finished_btn': 'Finished',
    'correct_feedback': 'Correct!',
    'incorrect_feedback': 'Not quite right yet.',
    'check_calculation': 'Check your calculation.',
    'please_enter_number': 'Please enter a number.',
    'excellent_estimate':
        '🟢 Excellent!\nYour estimate was very accurate!\nDeviation: only {seconds} seconds.',
    'good_estimate':
        '🟡 Well done!\nYour estimate was realistic.\nDeviation: {seconds} seconds.',
    'off_estimate':
        '🔴 Your estimate was a bit off.\nDeviation: {seconds} seconds.\nWith the formula, you can calculate it more precisely!',
    'next_step': 'Next step →',
    'show_help': 'Show help',

    // Distance formula help steps
    'distance_help_step_1_title': 'Step 1: What\'s in the way?',
    'distance_help_step_1_content':
        'The t is in the denominator.\nSo: resolve the fraction.\n\n👉 Multiply both sides by t:\nv · t = (s/t) · t',
    'distance_help_step_2_title': 'Step 2: Cancel out',
    'distance_help_step_2_content':
        'On the right, the t cancels out:\n\nv · t = s',
    'distance_help_step_3_title': 'Step 3: Write it down',
    'distance_help_step_3_content': 's = v · t\n\n✅ Done!',

    // Feedback messages for speed of sound exercise
    'unit_correct': 'Correct! {km} km = {m} m',
    'unit_wrong':
        'Not quite right. Remember:\n1 km = 1000 m\n\nSo: {km} km × 1000 = ?',
    'formula_correct':
        'Exactly right! The formula shows the relationship between distance, time, and velocity.',
    'formula_wrong':
        'That\'s not quite right. Think: What does the formula v = s/t tell us?',
    'time_formula_correct': 'Very good! t = s/v is the correct rearrangement.',
    'time_formula_wrong':
        'That\'s not right yet. Use the help (?) if you get stuck.',
    'time_calc_correct': 'Correct! t ≈ {time} s',
    'time_calc_wrong':
        'Check your calculation.\nt = s/v = {distance} m / 340 m/s = ?',
    'distance_formula_correct': 'Correct! s = v · t',
    'distance_formula_wrong':
        'That\'s not right yet. Use the help (?) if you get stuck.',
    'distance_calc_correct':
        'Correct! s = 340 m/s × 6 s = {distance} m\nThat\'s about {km} km.',
    'distance_calc_wrong':
        'Check your calculation.\ns = v · t = 340 m/s × 6 s = ?',
    'comparison_correct_close':
        '🟢 Excellent!\nYour estimate was very accurate!\nDeviation: only {delta} seconds.',
    'comparison_off':
        '🔴 Your estimate was a bit off.\nDeviation: {delta} seconds.\nWith the formula, you can calculate it more precisely!',
    'comparison_check_wrong':
        'Check your calculation.\nΔt = |{estimate} - {actual}| = ?',

    // ============================================
    // OBERSTUFE INTRO
    // ============================================
    'oberstufe_intro':
        'Explore advanced acoustic phenomena and deepen your understanding of sound',

    // ============================================
    // BEAT (SCHWEBUNG) EXERCISE
    // ============================================
    'beat_title': 'Beat Frequency',
    'beat_description':
        'Learn how two similar frequencies combine to create pulsating beats through wave superposition',
    'beat_full_desc':
        'Learn how two similar frequencies create the fascinating beat phenomenon',

    // Dóri dialogue - Introduction
    'dori_beat_intro_1':
        "Welcome to the world of beats! 🎵 Have you ever noticed a strange pulsating sound when two instruments play almost the same note?",
    'dori_beat_intro_2':
        "That's called a BEAT - and today we'll discover the physics behind this fascinating phenomenon!",

    // Dóri dialogue - Concept
    'dori_beat_concept_1':
        'When two sound waves have slightly different frequencies, they INTERFERE with each other.',
    'dori_beat_concept_2':
        'Sometimes the waves add up (louder), sometimes they cancel out (quieter). This creates a pulsing effect!',
    'dori_beat_concept_3':
        'The beat you hear has a frequency equal to the DIFFERENCE between the two original frequencies.',

    // Dóri dialogue - Math
    'dori_beat_math_1': "Here's the simple formula: f_beat = |f₁ - f₂|",
    'dori_beat_math_2':
        'For example: 440 Hz and 442 Hz create a beat of 2 Hz - that means 2 pulses per second!',

    // Dóri dialogue - Examples
    'dori_beat_examples_1':
        'Musicians use beats to tune their instruments! When the beat disappears, the notes are perfectly in tune.',
    'dori_beat_examples_2':
        'Piano tuners listen for beats between strings to ensure each note sounds pure.',

    // Dóri dialogue - Exercise intro
    'dori_beat_exercise_intro_1': "Now it's your turn to explore beats! 🎨",
    'dori_beat_exercise_intro_2':
        "Adjust two frequencies and listen to the beat pattern that emerges.",

    // Dóri dialogue - Exercise
    'dori_beat_exercise_start':
        'Use the sliders to adjust the two frequencies. Watch the wave visualization and listen to the beat!',

    // Placeholders for animations
    'beat_waves_placeholder': 'Beat Waves Visualization',
    'beat_formula_placeholder': 'Beat Frequency Formula',
    'beat_examples_placeholder': 'Real-World Applications',
    'beat_preview_placeholder': 'Try It Yourself',

    // Example cards
    'piano_tuning': 'Piano Tuning',
    'piano_tuning_desc': 'Tuners listen for beats to match string frequencies',
    'guitar_tuning': 'Guitar Tuning',
    'guitar_tuning_desc': 'Use beats to tune strings against each other',

    // Exercise UI
    'beat_exercise_instruction':
        'Adjust the two frequency sliders and observe how the beat pattern changes. When frequencies match, the beat disappears!',

    // Completion
    'beat_completion_title': 'Excellent Work! 🎉',
    'beat_completion_message':
        'You now understand how beat frequencies work! Remember: the beat frequency equals the difference between two sound frequencies. This principle is used by musicians worldwide to tune their instruments.',

    // Beat Exercise UI - Phase titles
    'beat_phase_try': 'Try It',
    'beat_phase_experiment': 'Experiment',
    'beat_phase_quiz': 'Quiz',
    'beat_phase_explanation': 'Explanation',
    'beat_phase_analysis': 'Analysis',
    'beat_phase_physics': 'Physics',
    'beat_phase_math': 'Math',
    'beat_phase_applications': 'Applications',
    'beat_phase_summary': 'Summary',

    // Beat Exercise - Dóri instructions per phase
    'beat_dori_phase0':
        'In this exercise you will learn about beats – a fascinating acoustic phenomenon! The instrument shows slightly different frequencies arranged symmetrically on both sides. Place your hands on the marked areas. The further outward from the center you place your hands, the higher the frequencies – symmetrically on both sides!',
    'beat_dori_phase1':
        'What happens when both hands are on the same frequency? What about different frequencies?',
    'beat_dori_phase2': 'Answer the question based on your observations.',
    'beat_dori_phase3': 'The phenomenon you heard is called beating.',
    'beat_dori_phase4': 'Observe the graphs while you play!',
    'beat_dori_phase5': 'Here you will learn the physical principles of beats.',
    'beat_dori_phase6': "Now let's look at the mathematics behind it.",
    'beat_dori_phase7': 'Beats have many practical applications!',
    'beat_dori_phase8': 'Here is a short summary of what you learned.',

    // Beat Exercise - Experiment tips
    'beat_tip_same_freq': 'Same frequency: Both hands on e.g. 440 Hz',
    'beat_tip_diff_freq': 'Different: e.g. left 440 Hz, right 442 Hz',
    'beat_tip_listen': 'Listen carefully: What changes?',

    // Beat Exercise - Quiz
    'beat_quiz_intro': 'Two tones with frequencies',
    'beat_quiz_question':
        'are played simultaneously.\n\nYou hear a steady tone whose loudness periodically increases and decreases.\n\nWhich statement correctly describes this phenomenon?',
    'beat_quiz_option_a':
        'A) The pitch changes periodically because the frequency of the sound source constantly changes.',
    'beat_quiz_option_b':
        'B) The loudness changes periodically because two nearly equal frequency sine waves are superimposed.',
    'beat_quiz_option_c':
        'C) An additional third tone is created with frequency f = |f₂ − f₁| that is audible.',
    'beat_quiz_option_d':
        'D) The loudness fluctuation is caused by uneven energy output from the instrument.',

    // Beat Exercise - Explanation
    'beat_explanation_main':
        'When two tones with nearly equal frequency sound simultaneously, their oscillations superimpose.',
    'beat_pitch': 'Pitch',
    'beat_pitch_stays': 'stays the same',
    'beat_loudness': 'Loudness',
    'beat_loudness_pulses': 'pulses',
    'beat_frequency_label': 'Beat frequency',

    // Beat Exercise - Physics
    'beat_physics_title': 'Physical Principles',
    'beat_what_is': 'What is a beat?',
    'beat_what_is_desc':
        'A beat is an interference phenomenon that occurs when two sound waves with slightly different frequencies are superimposed. The result is a tone whose loudness periodically increases and decreases.',
    'beat_superposition': 'Superposition principle',
    'beat_superposition_desc':
        'When two waves meet, their displacements add up. With the same phase, they reinforce each other (constructive interference); with opposite phases, they cancel out (destructive interference).',
    'beat_interference_intro':
        'In beats, constructive and destructive interference alternate periodically:',
    'beat_constructive': 'Constructive',
    'beat_constructive_desc': 'Waves in phase\n→ Reinforcement\n→ LOUD',
    'beat_destructive': 'Destructive',
    'beat_destructive_desc': 'Waves out of phase\n→ Cancellation\n→ QUIET',
    'beat_freq_formula_desc':
        'The frequency at which the loudness pulses is called the beat frequency. It equals the absolute difference of the two source frequencies:\n\nf_beat = |f₂ − f₁|',
    'beat_example': 'Example',
    'beat_example_calc':
        'Two tones with f₁ = 440 Hz and f₂ = 442 Hz:\n\nf_beat = |442 − 440| = 2 Hz\n\n→ The loudness pulses 2 times per second.',

    // Beat Exercise - Math
    'beat_math_title': 'The Mathematics',
    'beat_math_step1': '1. Two sine waves superimpose:',
    'beat_math_quiz1_instruction': '👆 Click on the correct answer:',
    'beat_math_quiz1_question': 'What happens when we add y₁ + y₂?',
    'beat_math_quiz1_opt1': 'The waves always reinforce',
    'beat_math_quiz1_opt2': 'The loudness pulses',
    'beat_math_quiz1_opt3': 'The frequency doubles',
    'beat_math_quiz1_correct':
        'Exactly! The superposition creates a pulsating loudness.',
    'beat_math_step2': '2. The resulting beat:',
    'beat_math_step2_observe':
        'Observe how the amplitude changes periodically:',
    'beat_envelope_label': 'The white envelope shows the loudness',
    'beat_math_quiz2_instruction': '👆 Choose the correct answer:',
    'beat_math_quiz2_question': 'What does the envelope (white line) show?',
    'beat_math_quiz2_opt1': 'The pitch',
    'beat_math_quiz2_opt2': 'The loudness',
    'beat_math_quiz2_opt3': 'The wavelength',
    'beat_math_quiz2_correct':
        'Correct! The envelope shows how loud the tone is at each moment.',
    'beat_formula_title': '🎯 The Beat Formula',
    'beat_calc_instruction': '👆 Calculate and click on the result:',
    'beat_calc_question':
        'What is the beat frequency for f₁ = 436 Hz and f₂ = 444 Hz?',
    'beat_calc_correct':
        'Great! |444 − 436| = 8 Hz\n→ You hear 8 loudness pulses per second.',
    'beat_calc_your_turn': 'Now you! Calculate yourself:',
    'beat_pulses_per_second': 'loudness pulses per second',

    // Beat Exercise - Applications
    'beat_applications_title': 'Practical Applications',
    'beat_app_tuning_title': 'Tuning Musical Instruments',
    'beat_app_tuning_desc':
        'Piano tuners use beats to tune strings precisely. When two tones are nearly equal, you hear a slow beat. The closer the frequencies, the slower the beat – with perfect match, it disappears.',
    'beat_app_tuning_example':
        'Example: Tuning fork (440 Hz) + piano string → Beat indicates detuning',
    'beat_app_digital_title': 'Electronic Tuners',
    'beat_app_digital_desc':
        'Digital tuners measure the beat frequency between the played tone and the reference frequency. The display shows whether the tone is too high or too low.',
    'beat_app_digital_example': 'Goal: Beat frequency → 0 Hz',
    'beat_app_theremin_title': 'Theremin (Electronic Instrument)',
    'beat_app_theremin_desc':
        "The theremin creates tones through beating of two high-frequency oscillators. The player's hand changes the capacitance and thus one frequency – the beat is mixed down into the audible range.",
    'beat_app_theremin_example': 'Operating principle: Heterodyne method',
    'beat_app_medical_title': 'Doppler Ultrasound (Medicine)',
    'beat_app_medical_desc':
        'In medical diagnostics, the beat between transmitted and reflected ultrasound is used to measure blood flow velocities.',
    'beat_app_medical_example':
        'The frequency shift from moving blood creates a measurable beat',
    'beat_app_binaural_title': 'Binaural Beats',
    'beat_app_binaural_desc':
        'When each ear receives a slightly different tone, the brain perceives a beat even though no physical superposition occurs. This is used for relaxation and meditation applications.',
    'beat_app_binaural_example':
        'Left: 400 Hz, Right: 410 Hz → Perceived: 10 Hz "beat"',

    // Beat Exercise - Summary
    'beat_summary_title': 'Summary',
    'beat_summary_content':
        '• Beats arise from superposition of two waves with similar frequency\n\n• The beat frequency is f_beat = |f₂ − f₁|\n\n• The perceived pitch corresponds to the average (f₁ + f₂) / 2\n\n• Applications: Instrument tuning, electronics, medicine',

    // Beat Exercise - Completion
    'beat_excellent': 'Excellent!',
    'beat_you_understand':
        'You now understand the phenomenon of beats!',

    // Beat Exercise - Navigation
    'beat_back': 'Back',
    'beat_continue': 'Continue',
    'beat_finish': 'Finish',

    // Beat Exercise - BLE
    'beat_connect_instrument': 'Connect the STEAMflow instrument',
    'beat_ble_required_title': 'STEAMflow Connection Required',
    'beat_ble_required_desc': 'This exercise requires a connected STEAMflow device to play tones with your hands. Please connect your device to continue.',
    'beat_ble_connect_btn': 'Connect STEAMflow',
    'beat_ble_required_hint': 'The exercise will resume automatically once connected.',

    // Beat Exercise - Direction labels
    'beat_left': 'Left',
    'beat_right': 'Right',
  };

  static const Map<String, String> _germanTranslations = {
    // ============================================
    // GENERAL / COMMON
    // ============================================
    'app_name': 'STEAMflow',
    'back': 'Zurück',
    'cancel': 'Abbrechen',
    'save': 'Speichern',
    'delete': 'Löschen',
    'confirm': 'Bestätigen',
    'ok': 'OK',
    'yes': 'Ja',
    'no': 'Nein',
    'error': 'Fehler',
    'success': 'Erfolg',
    'loading': 'Laden...',
    'retry': 'Wiederholen',
    'close': 'Schließen',
    'done': 'Fertig',
    'next': 'Weiter',
    'skip': 'Überspringen',
    'continue': 'Fortfahren',
    'get_started': 'Los geht\'s',
    'login_create_account': 'Anmelden / Konto erstellen',
    'continue_as_guest': 'Als Gast fortfahren',
    'log_in': 'Anmelden',
    'register': 'Registrieren',
    'language': 'Sprache',
    'start_exploring': 'Erkunden starten',
    'experiment_with_sound':
        'Experimentiere mit Klang, Bewegung und echter Wissenschaft.',
    'meet_dori': 'Lerne Dóri kennen',
    'connect_your_instrument': 'Verbinde dein Instrument',
    'control_sound_with_movement': 'Steuere Klang mit Bewegung',
    'learn_with_short_missions': 'Lerne mit kurzen Missionen',

    // Onboarding slide titles
    'meet_your_ai_guide': 'Triff deinen KI-Guide',
    'connect_your_device': 'Verbinde dein Gerät',
    'control_with_movement': 'Steuere mit Bewegung',
    'learn_by_doing': 'Lerne durch Ausprobieren',

    // Dóri AI assistant messages
    'dori_intro_message':
        "Hallo, ich bin Dóri — dein persönlicher KI-Assistent! 👋 Ich bin immer hier, wenn du Hilfe brauchst, um Klang, Physik oder STEAMflow zu verstehen. Tippe einfach auf 'Frag Dóri'!",
    'dori_connect_message':
        "Lass uns dein STEAMflow-Instrument per Bluetooth verbinden. Sobald es verbunden ist, kannst du Klang mit deinen Händen steuern! Bei Problemen helfe ich dir gerne.",
    'dori_control_message':
        "Hier passiert die Magie! Bewege deine Hand näher oder weiter vom Sensor, um Tonhöhe und Lautstärke zu ändern. Es ist wie ein eigenes Orchester mit Physik zu dirigieren!",
    'dori_learn_message':
        "Im Lernbereich erledigst du spannende Missionen: sage vorher was passiert, teste es aus, beobachte die Ergebnisse und erkläre was du entdeckt hast. Wissenschaft macht Spaß!",

    // Slide subtitles
    'slide1_subtitle': 'Dein persönlicher Lernbegleiter',
    'slide2_subtitle': 'Kabellose Bluetooth-Verbindung',
    'slide3_subtitle': 'Verwandle Bewegung in Musik',
    'slide4_subtitle': 'Erkunden, experimentieren, entdecken',

    // Additional onboarding keys
    'your_ai_assistant': 'Dein KI-Assistent',
    'dori_welcome_message':
        "Hallo! 👋 Ich bin Dóri, dein persönlicher KI-Lernbegleiter. Ich bin hier, um dich durch die faszinierende Welt von Klang, Musik und Physik zu führen. Frag mich jederzeit!",
    'sound': 'Klang',
    'physics': 'Physik',
    'tech': 'Technik',

    'refresh': 'Aktualisieren',
    'replay_note': 'Note wiederholen',
    'failed_update_username':
        'Benutzername konnte nicht aktualisiert werden. Bitte versuchen Sie es erneut.',
    'failed_change_password':
        'Passwort konnte nicht geändert werden. Bitte versuchen Sie es erneut.',
    'failed_delete_account':
        'Konto konnte nicht gelöscht werden. Bitte versuchen Sie es erneut.',
    'search': 'Suchen',
    'settings': 'Einstellungen',
    'version': 'Version',

    // ============================================
    // NAVIGATION
    // ============================================
    'nav_home': 'Start',
    'nav_control': 'Spielen',
    'nav_learn': 'Lernen',
    'nav_settings': 'Einstellungen',
    'nav_class': 'Klasse',

    // ============================================
    // HOME PAGE
    // ============================================
    'hello': 'Hallo',
    'good_morning': 'Guten Morgen',
    'good_afternoon': 'Guten Tag',
    'good_evening': 'Guten Abend',
    'welcome_to_steamflow': 'Willkommen bei STEAMflow',
    'ready_to_explore': 'Bereit zum Entdecken?',
    'lets_get_started': 'Los geht\'s',
    'explore': 'Entdecken',
    'steamflow_device': 'STEAMflow Gerät',
    'connected_to_steamflow': 'Verbunden mit STEAMflow.',
    'scanning_for_steamflow': 'Suche nach STEAMflow...',
    'connecting': 'Verbinde...',
    'turn_on_bluetooth': 'Bitte Bluetooth einschalten.',
    'could_not_connect_tap_retry':
        'Verbindung fehlgeschlagen. Zum Wiederholen tippen.',
    'tap_to_connect': 'Tippen, um STEAMflow zu verbinden.',
    'your_device': 'Dein Gerät',
    'connect_to_play': 'Verbinde um zu spielen',
    'explore_description': 'Steuere & Lerne mit STEAMflow',
    'your_learning': 'Dein Lernfortschritt',

    // Explore cards
    'control_title': 'Spielen',
    'control_subtitle': 'Musik machen & Experimentieren',
    'learn_title': 'Lernen',
    'learn_subtitle': 'Übungen & Spiele',
    'games_title': 'Spiele',
    'games_subtitle': 'Fordere dich heraus',
    'songs_title': 'Lieder',
    'songs_subtitle': 'Musik spielen',

    // Sign in prompt
    'sign_in_to_save': 'Anmelden zum Speichern',
    'sign_in_benefit': 'Verfolge deinen Lernfortschritt auf allen Geräten',
    'sign_in': 'Anmelden',
    'create_account': 'Konto erstellen',
    'guest_mode': 'Als Gast fortfahren',

    // Registration flow
    'step_email': 'Schritt 1: Deine E-Mail',
    'step_password': 'Schritt 2: Passwort erstellen',
    'step_name': 'Schritt 3: Dein Name',
    'step_username': 'Schritt 4: Benutzername wählen',
    'step_language': 'Schritt 5: Sprache',
    'whats_your_email': 'Wie lautet deine E-Mail?',
    'email_explanation':
        'Wir verwenden sie, um dein Konto zu sichern und wichtige Updates zu senden.',
    'email_available': 'Diese E-Mail ist verfügbar',
    'email_already_in_use': 'Diese E-Mail ist bereits registriert',
    'email_check_failed':
        'E-Mail konnte nicht überprüft werden. Bitte versuche es erneut.',
    'create_password': 'Erstelle ein sicheres Passwort',
    'password_explanation':
        'Wähle ein starkes Passwort, um dein Konto zu schützen.',
    'passwords_dont_match': 'Passwörter stimmen nicht überein',
    'password_min_8_chars': 'Mindestens 8 Zeichen',
    'password_uppercase': 'Enthält Großbuchstaben',
    'password_number': 'Enthält eine Zahl',
    'passwords_match': 'Passwörter stimmen überein',
    'whats_your_name': 'Wie heißt du?',
    'name_explanation': 'Dies hilft uns, deine Erfahrung zu personalisieren.',
    'first_name': 'Vorname',
    'last_name': 'Nachname',
    'name': 'Name',
    'class': 'Klasse',
    'select_grade': 'In welcher Klasse bist du?',
    'grade_explanation':
        'Dies hilft uns, die richtigen Übungen zu empfehlen und Erklärungen an dein Niveau anzupassen.',
    'grades': 'Klassen',
    'grade': 'Klasse',
    'not_in_school': 'Nicht in der Schule',
    'not_in_school_desc': 'Alle Stufen ohne Filterung anzeigen',
    'choose_username': 'Wähle einen Benutzernamen',
    'username_explanation': 'So werden dich andere Benutzer sehen.',
    'username_available': 'Benutzername ist verfügbar',
    'username_taken': 'Dieser Benutzername ist vergeben',
    'username_rules': '3-20 Zeichen, Buchstaben, Zahlen, Punkte, Bindestriche',
    'choose_language': 'Wähle deine Sprache',
    'language_explanation': 'Wähle deine bevorzugte Sprache für die App.',
    'welcome_aboard': 'Willkommen an Bord! 🎉',
    'account_created_message':
        'Dein Konto wurde erstellt, {name}! Lass uns deine musikalische Reise beginnen.',
    'already_have_account': 'Bereits ein Konto? Anmelden',
    'registration_failed':
        'Registrierung fehlgeschlagen. Bitte versuche es erneut.',
    'hello_user': 'Hallo, {name}',

    // Auth errors
    'auth_could_not_create': 'Konto konnte nicht erstellt werden.',
    'auth_username_taken': 'Dieser Benutzername ist bereits vergeben.',
    'auth_registration_failed_username':
        'Registrierung fehlgeschlagen. Bitte versuche einen anderen Benutzernamen oder eine andere E-Mail.',
    'auth_registration_failed':
        'Registrierung fehlgeschlagen. Bitte versuche es erneut.',
    'auth_not_signed_in': 'Nicht angemeldet.',
    'auth_not_anonymous': 'Diese Aktion erfordert ein anonymes Konto.',
    'auth_could_not_change_username':
        'Benutzername konnte nicht geändert werden.',
    'auth_could_not_delete': 'Konto konnte nicht gelöscht werden.',
    'auth_invalid_email': 'Bitte gib eine gültige E-Mail-Adresse ein.',
    'auth_weak_password': 'Das Passwort muss mindestens 6 Zeichen lang sein.',
    'auth_email_in_use': 'Diese E-Mail-Adresse ist bereits registriert.',
    'auth_incorrect_credentials':
        'Falsche E-Mail-Adresse oder falsches Passwort.',
    'auth_requires_reauth':
        'Bitte erneut authentifizieren und nochmals versuchen.',
    'auth_too_many_requests':
        'Zu viele Versuche. Bitte später erneut versuchen.',
    'auth_error': 'Authentifizierungsfehler',

    // Role-based registration
    'personal_account': 'Persönliches Konto',
    'teacher_account': 'Lehrer-Konto',
    'student_account': 'Schüler-Konto',
    'learn_at_own_pace': 'Lerne in deinem eigenen Tempo',
    'create_classes_manage_students': 'Erstelle Klassen und verwalte Schüler',
    'join_class_track_progress':
        'Tritt einer Klasse bei und verfolge deinen Fortschritt',
    'enter_your_email': 'Gib deine E-Mail ein',
    'we_will_send_verification': 'Wir senden dir einen Bestätigungslink.',
    'use_school_email':
        'Verwende wenn möglich deine Schul-E-Mail zur Verifizierung.',
    'use_accessible_email':
        'Verwende eine E-Mail, auf die du Zugriff hast - wir senden einen Bestätigungslink.',
    'password_requirements_hint':
        'Stelle sicher, dass dein Passwort stark und sicher ist.',
    'min_8_characters': 'Mindestens 8 Zeichen',
    'one_uppercase': 'Ein Großbuchstabe',
    'one_number': 'Eine Zahl',
    'display_name': 'Anzeigename',
    'display_name_hint': 'Dieser wird anderen angezeigt.',
    'display_name_example': 'Max Mustermann',
    'username_hint': 'Wähle einen einzigartigen Benutzernamen.',
    'language_hint': 'Du kannst dies jederzeit in den Einstellungen ändern.',
    'please_wait': 'Bitte warten',
    'try_without_account': 'Ohne Konto ausprobieren',
    'have_class_code': 'Hast du einen Klassencode?',
    'class_code_hint':
        'Wenn dein Lehrer dir einen Klassencode gegeben hat, gib ihn hier ein, um der Klasse beizutreten. Das ist optional - du kannst jederzeit später einer Klasse beitreten.',
    'class_code_label': 'Klassencode',
    'class_code_optional': 'Klassencode (Optional)',
    'join_classes_later':
        'Du kannst jederzeit in den Einstellungen Klassen beitreten oder erstellen.',
    'where_do_you_teach': 'Wo unterrichtest du?',
    'enter_school_name': 'Gib den Namen deiner Schule oder Institution ein.',
    'school_name': 'Schulname',
    'school_name_hint': 'Musterschule Berlin',
    'create_classes_after':
        'Du kannst nach der Registrierung Klassen erstellen und Schüler einladen.',
    'setting_up_teacher': 'Richte dein Lehrerprofil ein...',
    'how_would_you_join': 'Wie möchtest du beitreten?',
    'choose_how_to_start': 'Wähle, wie du starten möchtest.',
    'join_with_class_code': 'Mit Klassencode beitreten',
    'teacher_gave_code':
        'Mein Lehrer hat mir einen Code gegeben, um der Klasse beizutreten.',
    'create_account_first': 'Zuerst Konto erstellen',
    'join_class_later': 'Ich trete später einer Klasse bei oder lerne alleine.',
    'name_visible_to_teacher': 'Dein Name wird deinem Lehrer angezeigt.',
    'what_grade': 'In welcher Klasse bist du?',
    'grade_helps_personalize':
        'Das hilft uns, dein Lernerlebnis zu personalisieren.',
    'enter_class_code': 'Gib deinen Klassencode ein',
    'enter_6_char_code':
        'Gib den 6-stelligen Code ein, den dir dein Lehrer gegeben hat.',
    'setting_up_student': 'Richte dein Schülerprofil ein...',
    'step_x_of_y': 'Schritt {current} von {total}',
    'account_exists_error': 'Ein Konto mit dieser E-Mail existiert bereits.',
    'invalid_email_error': 'Bitte gib eine gültige E-Mail-Adresse ein.',
    'weak_password_error': 'Bitte wähle ein stärkeres Passwort.',
    'network_error': 'Netzwerkfehler. Bitte überprüfe deine Verbindung.',
    'something_went_wrong':
        'Etwas ist schiefgelaufen. Bitte versuche es erneut.',
    'could_not_continue': 'Konnte nicht fortfahren',

    // Anonymous / Temporary account
    'guest_user': 'Gast',
    'temporary_account': 'Temporäres Konto',
    'temporary_account_desc':
        'Dein Fortschritt wird gespeichert, geht aber verloren, wenn du dich abmeldest oder App-Daten löschst.',
    'create_account_to_keep': 'Konto erstellen um Fortschritt zu behalten',
    'upgrade_account': 'Vollständiges Konto erstellen',
    'upgrade_account_desc':
        'Behalte deinen Fortschritt für immer durch Erstellen eines vollständigen Kontos',
    'upgrade_account_button': 'Zu vollem Konto upgraden',
    'account_upgraded': 'Konto erfolgreich aufgewertet!',
    'using_temporary_account': 'Temporäres Konto aktiv',
    'data_will_be_kept': 'Dein bestehender Fortschritt wird behalten',

    // Jugend Forscht event
    'jugend_forscht_title': 'Jugend Forscht Demo',
    'temporary_session': 'Temporäre Sitzung',
    'jugend_forscht_desc':
        'Probiere STEAMflow beim Jugend Forscht Event aus! Du kannst alle Funktionen erkunden und dein Fortschritt wird während dieser Sitzung gespeichert.',
    'jugend_forscht_warning':
        'Deine Daten können nach dem Event gelöscht werden. Erstelle ein vollständiges Konto, um deinen Fortschritt dauerhaft zu behalten.',
    'start_demo': 'Demo starten',

    // About section
    'about_steamflow': 'Über STEAMflow',
    'about_steamflow_description':
        'STEAMflow ist eine innovative Musik-Lernplattform, die Wissenschaft, Technologie, Ingenieurwesen, Kunst und Mathematik verbindet. Mit Abstandssensoren und Bluetooth-Verbindung wird das Lernen zu einem interaktiven Erlebnis.',
    'learn_more': 'Mehr erfahren',

    // Dóri assistant messages
    'dori_greeting':
        "Hallo! 👋 Ich bin Dóri, deine freundliche STEAMflow-Begleiterin!",
    'dori_help':
        "Ich bin hier, um dir bei der Erkundung von Klang und Wissenschaft zu helfen! ✨",
    'dori_connect':
        "Tippe auf die Gerätekarte oben, um dein STEAMflow zu verbinden! 🔗",
    'dori_instruments':
        "Probiere den Instrumentenbereich aus - mach Musik mit Sensoren! 🎵",
    'dori_questions': "Hast du Fragen? Tippe jederzeit auf mich! 💜",
    'dori_ready': "Bereit, etwas Cooles zu erstellen? Los geht's! 🚀",

    // ============================================
    // CONTROL PAGE
    // ============================================
    'left_sensor': 'Linker Sensor',
    'right_sensor': 'Rechter Sensor',
    'volume': 'Lautstärke',
    'mute': 'Stumm',
    'unmute': 'Ton an',
    'instrument': 'Instrument',
    'select_instrument': 'Instrument wählen',
    'select_instruments': 'Instrumente wählen',
    'instrument_piano': 'Klavier',
    'instrument_simple': 'Einfach',
    'instrument_flute': 'Flöte',
    // Sound presets
    'built_in_sounds': 'EINGEBAUTE KLÄNGE',
    'my_sound_modes': 'MEINE KLANGMODI',
    'create_new': 'Neu erstellen',
    'no_custom_presets_hint':
        'Erstelle eigene Klang-Presets mit deiner Harmonik-Mischung und Effekten',
    'create_preset': 'Preset erstellen',
    'edit_preset': 'Preset bearbeiten',
    'rename_preset': 'Preset umbenennen',
    'delete_preset': 'Preset löschen',
    'delete_preset_confirm':
        'Möchtest du "{name}" wirklich löschen? Dies kann nicht rückgängig gemacht werden.',
    'preset_name': 'Preset-Name',
    'enter_preset_name': 'Gib einen Namen für dein Preset ein',
    'preset_name_required': 'Bitte gib einen Namen ein',
    'preset_name_too_long': 'Der Name darf maximal 50 Zeichen haben',
    'save_changes': 'Änderungen speichern',
    'harmonic_levels': 'Oberton-Pegel',
    'sound_effects': 'Klangeffekte',
    'effect_beating_short': 'Schw',
    'effect_inharmonicity_short': 'Inh',
    'effect_attack_sweep': 'Anschlag-Sweep',
    'effect_attack_sweep_desc': 'Tiefpass-Filter-Sweep beim Tonanschlag',
    'effect_attack_short': 'Anschl',
    'effect_breath_noise': 'Atemrauschen',
    'effect_breath_noise_desc': 'Flötenartiges hauchiges Luftgeräusch',
    'effect_breath_short': 'Atem',
    'no_effects': 'Keine Effekte',
    'save_as_preset': 'Als Mein Klang speichern',
    'save_as_preset_desc':
        'Speichere die aktuelle Harmonik-Mischung als eigenes Preset für den Instrument-Wähler',
    'save_my_sound': 'Meinen Klang speichern',
    'preset_saved': '"{name}" unter Meine Klangmodi gespeichert',
    'modify': 'Bearbeiten',
    'rename': 'Umbenennen',
    'left_side': 'Linke Seite',
    'right_side': 'Rechte Seite',
    'left_short': 'L',
    'right_short': 'R',
    'left_tones_range': 'Links (C3-H3)',
    'right_tones_range': 'Rechts (C4-H4)',
    'apply': 'Anwenden',
    'undo': 'Rückgängig',
    'redo': 'Wiederholen',
    'record': 'Aufnehmen',
    'recording': 'Aufnahme',
    'start_recording': 'Aufnahme starten',
    'stop_recording': 'Aufnahme stoppen',
    'recording_saved': 'Aufnahme "{name}" gespeichert',
    'recording_failed_no_events':
        'Speichern der Aufnahme fehlgeschlagen: Keine Ereignisse aufgenommen',
    'error_saving_recording': 'Fehler beim Speichern der Aufnahme',
    'save_recording': 'Aufnahme speichern',
    'recording_name': 'Name der Aufnahme',
    'enter_recording_name': 'Gib einen Namen für deine Aufnahme ein',
    'discard': 'Verwerfen',
    'not_connected': 'Nicht verbunden',
    'connect_device_to_play': 'Verbinde dein STEAMflow-Gerät zum Spielen',
    'connect_steamflow_prompt':
        'Verbinde dein STEAMflow um Abstände zu messen und Töne zu spielen.',
    'connect_device': 'Gerät verbinden',
    'connect_now': 'Jetzt verbinden',

    // Guidance strings for Play page
    'ready_to_play': 'Bereit zum Spielen!',
    'connect_to_make_music':
        'Verbinde dein STEAMflow-Gerät und beginne, mit deinen Händen Musik zu machen.',
    'quick_setup': 'Schnelleinrichtung',
    'step_turn_on_device': 'Schalte dein STEAMflow-Gerät ein',
    'step_enable_bluetooth': 'Stelle sicher, dass Bluetooth aktiviert ist',
    'step_tap_connect': 'Tippe auf die Schaltfläche unten, um zu verbinden',
    'connect_my_device': 'Mein Gerät verbinden',
    'having_trouble': 'Probleme beim Verbinden?',
    'troubleshooting': 'Fehlerbehebung',
    'restart_device': 'Gerät neustarten',
    'restart_device_desc': 'Schalte dein STEAMflow-Gerät aus und wieder ein',
    'check_bluetooth': 'Bluetooth prüfen',
    'check_bluetooth_desc':
        'Stelle sicher, dass Bluetooth auf diesem Gerät aktiviert ist',
    'check_battery': 'Batterie prüfen',
    'check_battery_desc': 'Stelle sicher, dass dein Gerät genug Ladung hat',
    'stay_close': 'Nah bleiben',
    'stay_close_desc':
        'Halte dein Gerät innerhalb von 3 Metern für beste Verbindung',

    // Hero card action buttons
    'go_play': 'Jetzt spielen',
    'searching': 'Suche...',

    // First-time guidance tips
    'play_page_tip':
        'Bewege deine Hände über die Sensoren, um verschiedene Töne zu spielen! Näher für höhere Töne, weiter weg für tiefere.',

    // ============================================
    // LEARN PAGE
    // ============================================
    'choose_your_path': 'Wähle deinen Weg',
    'start_learning_description':
        'Beginne deine musikalische Reise mit strukturierten Lektionen',

    // Login required state
    'login_required': 'Anmeldung erforderlich',
    'login_required_desc':
        'Bitte melde dich an, um auf STEAMflow Learn zuzugreifen und deinen Fortschritt zu verfolgen.',
    'login_required_for_ai':
        'Bitte melde dich an, um mit Dóri zu chatten, deiner KI-Assistentin. Dóri kann dir helfen, mehr über Musik, Schallwellen zu lernen und dich durch die App zu führen!',
    'go_to_login': 'Zur Anmeldung',
    'create_account_info':
        'Erstelle ein Konto, um deinen Lernfortschritt zu speichern und alle Funktionen freizuschalten',
    'create_account_benefits':
        'Erstelle ein Konto, um deinen Lernfortschritt zu speichern und alle Funktionen freizuschalten',

    // Learning levels
    'beginner': 'Anfänger',
    'beginner_desc': 'Starte deine Reise',
    'intermediate': 'Fortgeschritten',
    'intermediate_desc': 'Baue deine Fähigkeiten aus',
    'advanced': 'Experte',
    'advanced_desc': 'Meistere die Kunst',
    'coming_soon': 'Demnächst',

    // Exercise categories
    'exercises': 'Übungen',
    'exercises_desc': 'Übe bestimmte Fähigkeiten',
    'games': 'Spiele',
    'games_desc': 'Lerne beim Spielen',
    'songs': 'Lieder',
    'songs_desc': 'Spiele deine Favoriten',

    // Individual exercises
    'tone_matching': 'Töne zuordnen',
    'tone_matching_desc': 'Lerne verschiedene Töne zu erkennen und zuzuordnen',
    'schallausbreitung': 'Schallausbreitung',
    'schallausbreitung_desc':
        'Lerne wie sich Schallwellen in der Luft ausbreiten',
    'build_steamflow': 'STEAMflow bauen',
    'build_steamflow_desc': 'Lerne über die Komponenten und den Aufbau',

    // AI Assistant (Dóri)
    'ai_assistant_subtitle': 'Dein STEAMflow-Assistent',
    'ask_dori': 'Frag Dóri etwas...',
    'clear_chat': 'Chat löschen',
    'try_asking': 'FRAG MICH',
    'suggestion_what_is_steamflow': 'Was ist STEAMflow?',
    'suggestion_how_sensors_work': 'Wie funktionieren die Sensoren?',
    'suggestion_high_low_tones': 'Was sind hohe und tiefe Töne?',
    'suggestion_connect_device': 'Wie verbinde ich mein Gerät?',
    'ai_disclaimer':
        'Dóri kann Fehler machen. Bitte überprüfe wichtige Informationen.',

    // Learning progress
    'your_progress': 'Dein Fortschritt',
    'continue_your_journey': 'Setze deine Lernreise fort',
    'start_learning_physics': 'Starte deine Physik-Lernreise',
    'learning_levels': 'Lernstufen',
    'choose_your_level': 'Wähle deine Lernstufe',
    'practice_and_play': 'Übung & Spiel',
    'practice_description': 'Lieder und Spiele zum Üben',
    'track_your_learning': 'Verfolge deinen Lernfortschritt',
    'continue_where_you_left': 'Mach weiter, wo du aufgehört hast',
    'recommended_for_you': 'Empfohlen für dich',
    'day_streak': 'Tage in Folge',
    'completed': 'Abgeschlossen',
    'remaining': 'Verbleibend',
    'in_progress': 'In Bearbeitung',
    'streak': 'Serie',
    'just_now': 'Gerade eben',
    'minutes_ago': 'vor {n} Min.',
    'hours_ago': 'vor {n} Std.',
    'yesterday': 'Gestern',
    'days_ago': 'vor {n} Tagen',
    'last_week': 'Letzte Woche',
    'level_completed': 'Level abgeschlossen!',
    'mark_as_incomplete': 'Als unvollständig markieren',
    'mark_as_incomplete_confirm':
        'Bist du sicher, dass du diese Übung als unvollständig markieren möchtest? Dies setzt deinen Abschlussstatus zurück.',
    'continue_learning': 'Lernen fortsetzen',
    'resume_progress': 'Fortschritt fortsetzen',
    'all_exercises': 'Alle Übungen',
    'min': 'Min',
    'start_learning': 'Lernen beginnen',
    'recommended_next': 'Empfohlen als nächstes',
    'recommended': 'Empfohlen',
    'continue_exercise_reason': 'Setze fort, wo du aufgehört hast',
    'next_exercise_reason': 'Nächste Übung in deinem Lernpfad',
    'start_level_reason': 'Beginne die Übungen dieses Levels',
    'attempts': 'Versuche',
    'best_result': 'Bestes Ergebnis',

    // Locked state
    'sign_in_required': 'Anmeldung erforderlich',
    'sign_in_to_access_learn':
        'Melde dich an, um auf Lerninhalte zuzugreifen, deinen Fortschritt zu speichern und deine Erfolge zu verfolgen.',

    // ============================================
    // GAMES PAGE
    // ============================================
    'choose_a_game': 'Wähle ein Spiel',
    'practice_distance_skills': 'Übe deine Abstandsmessfähigkeiten',

    'follow_pattern': 'Folge dem Muster',
    'follow_pattern_desc': 'Simon sagt - wiederhole die Sequenz',
    'distance_challenge': 'Abstands-Challenge',
    'distance_challenge_desc':
        'Treffe bestimmte Töne in der richtigen Reihenfolge',
    'speed_test': 'Geschwindigkeitstest',
    'speed_test_desc': 'Reagiere so schnell wie möglich',

    // Game stats
    'high_score': 'Highscore',
    'games_played': 'Gespielte Spiele',
    'best_accuracy': 'Beste Genauigkeit',
    'total_score': 'Gesamtpunktzahl',
    'average_accuracy': 'Durchschnittliche Genauigkeit',
    'level': 'Level',
    'score': 'Punkte',
    'accuracy': 'Genauigkeit',
    'time': 'Zeit',
    'round': 'Runde',
    'game_over': 'Spiel beendet',
    'new_high_score': 'Neuer Highscore!',
    'play_again': 'Nochmal spielen',
    'final_score': 'Endpunktzahl',

    // ============================================
    // SONGS PAGE
    // ============================================
    'choose_a_song': 'Wähle ein Lied',
    'learn_and_play': 'Lerne und spiele bekannte Melodien',
    'learn_songs': 'Lieder lernen',
    'learn_songs_desc': 'Meistere klassische Melodien Schritt für Schritt',
    'choose_practice_mode': 'Wähle wie du üben möchtest',
    'learn_mode': 'Lernmodus',
    'learn_mode_desc': 'Höre jeden Ton bevor du spielst',
    'play_mode': 'Spielmodus',
    'play_mode_desc': 'Spiele selbständig und sieh deine Punktzahl',
    'preview': 'Vorschau',
    'difficulty': 'Schwierigkeit',
    'easy': 'Einfach',
    'medium': 'Mittel',
    'hard': 'Schwer',
    'notes': 'Noten',

    // Song tutorial
    'listen_carefully': 'Hör genau zu',
    'now_your_turn': 'Jetzt bist du dran',
    'great_job': 'Toll gemacht!',
    'release_to_continue': 'Loslassen zum Fortfahren',
    'try_again': 'Nochmal versuchen',
    'song_complete': 'Lied abgeschlossen!',
    'your_score': 'Deine Punktzahl',

    // ============================================
    // RECORDINGS PAGE
    // ============================================
    'my_recordings': 'Meine Aufnahmen',
    'no_recordings': 'Noch keine Aufnahmen',
    'no_recordings_yet': 'Noch keine Aufnahmen',
    'no_recordings_desc':
        'Starte eine Aufnahme im Control-Modus, um deine Performances hier zu speichern.',
    'start_recording_prompt': 'Starte eine Aufnahme auf der Control-Seite',
    'go_to_control': 'Zu Control',
    'delete_recording': 'Aufnahme löschen',
    'delete_recording_confirm': 'Möchtest du diese Aufnahme wirklich löschen?',
    'confirm_delete_recording': 'Möchtest du "{name}" wirklich löschen?',
    'recording_deleted': 'Aufnahme gelöscht',
    'error_deleting_recording': 'Fehler beim Löschen der Aufnahme',
    'failed_load_cloud': 'Laden der Cloud-Aufnahmen fehlgeschlagen',
    'play': 'Abspielen',
    'stop': 'Stopp',
    'pause': 'Pause',
    'duration': 'Dauer',
    'created': 'Erstellt',
    'cloud_sync_failed':
        'Cloud-Sync fehlgeschlagen. Zeige nur lokale Aufnahmen.',
    'not_signed_in_local_only': 'Nicht angemeldet. Zeige nur lokale Aufnahmen.',

    // ============================================
    // SETTINGS PAGE
    // ============================================
    'account': 'Konto',
    'profile': 'Profil',
    'email': 'E-Mail',
    'username': 'Benutzername',
    'change_username': 'Benutzername ändern',
    'change_name': 'Namen ändern',
    'name_updated': 'Name erfolgreich aktualisiert',
    'failed_update_name':
        'Name konnte nicht aktualisiert werden. Bitte versuche es erneut.',
    'enter_your_name': 'Gib deinen Vor- und Nachnamen ein',
    'sign_out': 'Abmelden',
    'sign_out_confirm': 'Möchtest du dich wirklich abmelden?',
    'delete_account': 'Konto löschen',
    'delete_account_confirm':
        'Möchtest du dein Konto wirklich löschen? Diese Aktion kann nicht rückgängig gemacht werden.',

    // Settings sections
    'app_settings': 'App-Einstellungen',
    'configure_tones': 'Töne konfigurieren',
    'configure_tones_desc': 'Passe die Tonbreiten für dein Instrument an',
    'discover_features': 'Funktionen entdecken',
    'language_desc': 'Wähle deine bevorzugte Sprache',
    'manage_your_account': 'Verwalte dein Konto und Einstellungen',
    'preferences': 'Einstellungen',
    'my_content': 'Meine Inhalte',
    'view_your_recordings': 'Gespeicherte Aufnahmen anzeigen und verwalten',
    'ai_conversation_history': 'KI-Unterhaltungsverlauf',
    'ai_conversation_history_desc': 'Animations- und Übungs-Chats an dein Konto gespeichert',
    'ai_conversation_empty': 'Noch keine Unterhaltungen',
    'ai_conversation_delete_confirm': 'Diese Unterhaltung löschen?',
    'take_tour': 'Mache eine kurze App-Tour',

    // About section
    'about': 'Über',
    'visit_website': 'Website besuchen',

    // Sign in prompt
    'not_signed_in': 'Nicht angemeldet',
    'sign_in_prompt':
        'Melde dich an, um deinen Fortschritt auf allen Geräten zu synchronisieren und alle Funktionen zu nutzen.',

    // ============================================
    // AUTH PAGE
    // ============================================
    'welcome_back': 'Willkommen zurück',
    'sign_in_to_continue':
        'Melde dich an, um deine musikalische Reise fortzusetzen',
    'back_to_login': 'Zurück zur Anmeldung',
    'create_your_account': 'Erstelle dein Konto',
    'email_address': 'E-Mail-Adresse',
    'password': 'Passwort',
    'confirm_password': 'Passwort bestätigen',
    'forgot_password': 'Passwort vergessen?',
    'reset_password': 'Passwort zurücksetzen',
    'send_reset_link': 'Link senden',
    'reset_link_sent':
        'Falls ein Konto für diese E-Mail existiert, wurde ein Link gesendet.',
    'no_account': 'Noch kein Konto?',
    'have_account': 'Hast du ein Konto? Anmelden',
    'need_account': 'Kein Konto? Registrieren',
    'sign_up': 'Registrieren',
    'signing_in': 'Anmeldung...',
    'creating_account': 'Konto wird erstellt...',
    'email_required': 'E-Mail ist erforderlich.',
    'password_required': 'Passwort ist erforderlich.',
    'password_too_short': 'Passwort muss mindestens 6 Zeichen haben.',
    'password_min_length': 'Passwort muss mindestens 6 Zeichen haben.',
    'username_required': 'Benutzername ist erforderlich.',
    'username_length': 'Benutzername muss 3–20 Zeichen haben.',
    'username_invalid': 'Nur Buchstaben, Zahlen, Punkt, Strich, Unterstrich.',
    'username_chars': 'Nur Buchstaben, Zahlen, Punkt, Strich, Unterstrich.',
    'signed_in_success': 'Erfolgreich angemeldet!',
    'account_created': 'Konto erstellt. Willkommen, {username}!',
    'reset_password_subtitle': 'Setze dein Passwort per E-Mail zurück.',
    'email_for_reset': 'E-Mail für Zurücksetzen',
    'send_reset_email': 'Reset-E-Mail senden',
    'enter_email_reset': 'Gib deine E-Mail ein und tippe auf Zurücksetzen.',
    'reset_email_sent':
        'Falls ein Konto für diese E-Mail existiert, wurde ein Link gesendet.',

    // Email verification
    'verify_your_email': 'E-Mail bestätigen',
    'verification_email_sent':
        'Wir haben einen Bestätigungslink an {email} gesendet',
    'check_inbox_and_spam': 'Überprüfe deinen Posteingang und Spam-Ordner.',
    'resend_verification_email': 'Bestätigungs-E-Mail erneut senden',
    'resend_in': 'Erneut senden in',
    'seconds': 'Sekunden',
    'i_verified_my_email': 'Ich habe meine E-Mail bestätigt',
    'email_not_verified_yet':
        'E-Mail noch nicht bestätigt. Bitte überprüfe deinen Posteingang.',
    'verification_email_resent': 'Bestätigungs-E-Mail erneut gesendet!',
    'could_not_resend_email':
        'E-Mail konnte nicht erneut gesendet werden. Bitte versuche es erneut.',
    'verification_required_to_continue':
        'Du musst deine E-Mail-Adresse bestätigen, um die App weiter nutzen zu können.',
    'sign_out_use_different_account':
        'Abmelden und ein anderes Konto verwenden',
    'auto_checking_verification': 'Prüfe automatisch auf Bestätigung...',
    'error_sending_email':
        'Fehler beim Senden der E-Mail. Bitte versuche es erneut.',
    'error_checking_verification':
        'Fehler beim Überprüfen der Verifizierung. Bitte versuche es erneut.',
    'or': 'oder',
    'time_remaining': 'Verbleibende Zeit',
    'account_deleted_if_not_verified':
        'Dein Konto wird gelöscht, wenn es nicht rechtzeitig bestätigt wird.',
    'verification_time_expired':
        'Bestätigungszeit abgelaufen. Bitte registriere dich erneut.',
    'orphaned_account_title': 'Konto existiert bereits',
    'orphaned_account_message':
        'Ein unbestätigtes Konto mit der E-Mail {email} existiert bereits. Wenn dies deine E-Mail ist, kannst du dieses Konto durch Zurücksetzen des Passworts übernehmen.',
    'claim_account': 'Konto übernehmen',
    'password_reset_sent':
        'Passwort-Zurücksetzungs-E-Mail gesendet! Überprüfe deinen Posteingang, um dein Konto zu übernehmen.',

    // ============================================
    // ONBOARDING
    // ============================================
    // Slide 1: Welcome
    'onboarding_welcome_title': 'Willkommen bei\nSTEAMflow',
    'onboarding_welcome_subtitle': 'Musik trifft Innovation',
    'onboarding_welcome_desc':
        'Erlebe Musik auf eine völlig neue Art mit unserem innovativen berührungsempfindlichen Instrument, das Lernen unterhaltsam macht.',

    // Slide 2: Meet Dóri
    'onboarding_dori_title': 'Triff Dóri',
    'onboarding_dori_subtitle': 'Dein KI-Musikbegleiter',
    'onboarding_dori_desc':
        'Dóri ist immer da, um dir auf deiner musikalischen Reise zu helfen. Stelle Fragen, erhalte Tipps und lerne schneller mit persönlicher Anleitung.',
    'onboarding_dori_feature_1': 'Chatte jederzeit für sofortige Hilfe',
    'onboarding_dori_feature_2': 'Erhalte personalisierte Übungstipps',
    'onboarding_dori_feature_3': 'Lerne Musiktheorie auf lustige Weise',

    // Slide 3: Connect & Play
    'onboarding_connect_title': 'Verbinden & Spielen',
    'onboarding_connect_subtitle': 'Nahtlose Erfahrung',
    'onboarding_connect_desc':
        'Dein STEAMflow-Gerät verbindet sich kabellos in Sekunden. Einfach einschalten und Musik machen!',
    'onboarding_connect_feature_1': 'Bluetooth-Autoerkennung',
    'onboarding_connect_feature_2': '14 berührungsempfindliche Töne',
    'onboarding_connect_feature_3': 'Echtzeit-Notenkennung',

    // Slide 4: Learn & Progress
    'onboarding_learn_title': 'Lernen & Wachsen',
    'onboarding_learn_subtitle': 'Verfolge deine Reise',
    'onboarding_learn_desc':
        'Von Anfängerübungen bis zum Spielen echter Songs – beobachte wie deine Fähigkeiten mit jeder Sitzung wachsen.',
    'onboarding_learn_feature_1': 'Fortschrittsverfolgung & Erfolge',
    'onboarding_learn_feature_2': 'Verdiene Sterne und Belohnungen',
    'onboarding_learn_feature_3': 'Erforsche die Wissenschaft des Klangs',

    // Slide 5: Get Started
    'onboarding_start_title': 'Bereit zu spielen?',
    'onboarding_start_subtitle': 'Deine Reise beginnt jetzt',
    'onboarding_start_desc':
        'Erstelle ein Konto um deinen Fortschritt zu speichern und alle Funktionen freizuschalten, oder erkunde als Gast.',

    'explore_as_guest': 'Als Gast erkunden',

    // ============================================
    // DEVICE / BLUETOOTH
    // ============================================
    'bluetooth': 'Bluetooth',
    'bluetooth_off': 'Bluetooth ist aus',
    'enable_bluetooth': 'Bluetooth aktivieren',
    'searching_devices': 'Suche nach Geräten...',
    'no_devices_found': 'Keine Geräte gefunden',
    'tap_to_scan': 'Zum Scannen tippen',
    'connected': 'Verbunden',
    'disconnected': 'Getrennt',
    'connecting_to': 'Verbinde mit',
    'disconnect': 'Trennen',
    'connect': 'Verbinden',
    'scanning': 'Suche...',
    'bt_off': 'BT Aus',
    'device': 'Gerät',
    'select_device': 'Gerät wählen',
    'bluetooth_not_supported':
        'Bluetooth wird auf diesem Gerät oder Browser nicht unterstützt.',

    // ============================================
    // TONE CONFIGURATION
    // ============================================
    'tone_configuration': 'Tonkonfiguration',
    'tone_widths': 'Tonbreiten',
    'tone_width_desc': 'Passe den Abstandsbereich für jeden Ton an',
    'reset_to_defaults': 'Auf Standard zurücksetzen',
    'save_configuration': 'Konfiguration speichern',
    'configuration_saved': 'Konfiguration gespeichert',
    'tone': 'Ton',
    'width': 'Breite',
    'cm': 'cm',

    // ============================================
    // ERRORS / MESSAGES
    // ============================================
    'error_loading': 'Fehler beim Laden',
    'error_saving': 'Fehler beim Speichern',
    'error_network': 'Netzwerkfehler. Bitte Verbindung prüfen.',
    'error_unknown': 'Ein unbekannter Fehler ist aufgetreten',
    'try_again_later': 'Bitte später erneut versuchen',
    'no_internet': 'Keine Internetverbindung',
    'session_expired': 'Sitzung abgelaufen. Bitte erneut anmelden.',

    // ============================================
    // MISCELLANEOUS
    // ============================================
    'empty_state': 'Noch nichts hier',
    'pull_to_refresh': 'Zum Aktualisieren ziehen',
    'last_updated': 'Zuletzt aktualisiert',
    'see_all': 'Alle anzeigen',
    'show_more': 'Mehr anzeigen',
    'show_less': 'Weniger anzeigen',

    // ============================================
    // LEARN CONTENT - LEVELS & EXERCISES
    // ============================================
    'steamflow_learn': 'STEAMflow Learn',
    'learn_page_subtitle':
        'Meistere die Physik des Klangs durch interaktives Lernen',
    'choose_level': 'Wähle dein Level',
    'your_level': 'Dein Level',
    'all_levels': 'Alle Stufen',
    'other_levels': 'Andere Level',
    'current': 'Aktuell',
    'select_your_level': 'Wähle dein Level',
    'select_level_desc': 'Wähle das Level, das zu deinem Wissen passt',
    'level_change_info': 'Du kannst dein Level jederzeit ändern',
    'exercises_completed': 'Übungen abgeschlossen',
    'more': 'Mehr',
    'practice_games': 'Übungsspiele',
    'skill_challenges': 'Geschicklichkeitsprüfungen',
    'classic_melodies': 'Klassische Melodien',

    // Create & Share / Exercise Builder
    'create_and_share': 'Erstellen & Teilen',
    'create_and_share_desc': 'Eigene Übungen für deine Klasse erstellen',
    'exercise_builder': 'Übungs-Builder',
    'exercise_builder_desc': 'Block-basierte Lektionen: Erklärung, Sensor-Aufgaben, Quiz',
    'exercise_title': 'Titel der Übung',
    'exercise_title_hint': 'z. B. Echo verstehen',
    'exercise_description': 'Beschreibung',
    'exercise_description_hint': 'Kurzbeschreibung für Schüler',
    'exercise_language': 'Übungssprache',
    'exercise_language_user_preferred': 'Bevorzugte Sprache des Schülers verwenden',
    'exercise_language_user_preferred_desc': 'Jeder Schüler sieht die Übung in seiner eigenen Sprache',
    'exercise_language_fixed': 'Feste Sprache (vom Lehrer festgelegt)',
    'exercise_language_fixed_desc': 'Alle Schüler sehen die Übung in dieser Sprache',
    'unsaved_changes': 'Ungespeicherte Änderungen',
    'unsaved_changes_message': 'Du hast ungespeicherte Änderungen. Als Entwurf speichern, veröffentlichen oder ohne Speichern verlassen?',
    'leave_without_saving': 'Ohne Speichern verlassen',
    'save_draft_and_leave': 'Entwurf speichern und verlassen',
    'publish_and_leave': 'Veröffentlichen und verlassen',
    'save_draft': 'Entwurf speichern',
    'modify_exercise_with_ai': 'Mit KI anpassen',
    'modify_exercise_hint': 'Beschreibe, was du ändern willst. Z. B.: „verständlicher machen“, „erste Erklärung kürzen“, „Animation nach Schritt 2 einfügen“.',
    'modify_exercise_placeholder': 'z. B. Erste Erklärung vereinfachen oder Animation nach Schritt 2',
    'modify_exercise_loading': 'Übung wird angepasst…',
    'publish': 'Veröffentlichen',
    'saved_draft': 'Entwurf gespeichert',
    'published': 'Veröffentlicht',
    'draft': 'Entwurf',
    'add_step': 'Schritt hinzufügen',
    'choose_step_type': 'Schritttyp wählen',
    'block_explanation': 'Erklärung',
    'block_explanation_desc': 'Text und Bilder für ein Konzept',
    'block_distance_task': 'Distanz-Aufgabe',
    'block_distance_task_desc': 'Distanz mit STEAMflow-Sensor messen',
    'block_sound_task': 'Ton-Aufgabe',
    'block_sound_task_desc': 'Frequenz abspielen oder nachspielen',
    'block_hold_task': 'Distanz halten',
    'block_hold_task_desc': 'Hand für eine bestimmte Zeit im Bereich halten',
    'block_sequence_task': 'Tonfolge',
    'block_sequence_task_desc': 'Töne in Reihenfolge spielen (z. B. C4 → E4 → G4)',
    'block_tone_target_game': 'Zielton-Spiel',
    'block_tone_target_game_desc': 'Zieltöne treffen; ein oder mehrere Versuche, zufällige Reihenfolge',
    'tone_target_game_instructions_hint': 'z. B. Triff jeden Zielton mit dem Sensor. Bei Fehlversuch erscheint das nächste Ziel.',
    'tone_target_challenges': 'Aufgaben (Zieltöne)',
    'add_challenge': 'Aufgabe hinzufügen',
    'challenge_instruction': 'Anweisung für den Schüler',
    'challenge_instruction_hint': 'z. B. Triff den tiefsten Ton / Triff einen hohen Ton wie eine Maus',
    'target_type': 'Zieltyp',
    'target_single_tone': 'Einzelton',
    'target_range': 'Tonbereich (z. B. F4–G4)',
    'target_plus_minus_one': 'Ton ± 1 (z. B. C4 ± 1)',
    'range_min': 'Von',
    'range_max': 'Bis',
    'center_tone': 'Zentraler Ton',
    'tries_per_target': 'Versuche pro Ziel',
    'complete': 'Abschluss',
    'complete_all': 'Alle Aufgaben',
    'complete_count': 'Anzahl Aufgaben',
    'how_many_to_complete': 'Wie viele abschließen',
    'shuffle_challenges': 'Reihenfolge mischen',
    'tone_target_no_challenges': 'Keine Aufgaben definiert. Im Editor mindestens eine hinzufügen.',
    'target': 'Ziel',
    'tries_left': 'Versuche übrig: {n}',
    'hit_target_tone': 'Triff den Zielton',
    'cat_maths_device': 'Mathe mit STEAMflow',
    'block_coordinate_target': 'Koordinatenziel',
    'block_coordinate_target_desc': 'Punkt (x, y) im Koordinatensystem mit beiden Sensoren treffen',
    'block_single_axis_target': 'Einzelachsen-Ziel',
    'block_single_axis_target_desc': 'Zielwert auf einer Achse (X oder Y) mit dem Sensor erreichen',
    'coordinate_target_instructions_default': 'Linker Sensor = Y, rechter Sensor = X. Bewege deine Hände, um den Zielpunkt zu erreichen.',
    'coordinate_target_instructions_hint': 'z. B. Erreiche den Punkt (3, 5) im Koordinatensystem.',
    'coordinate_axis_range': 'Achsenbereich (min – max)',
    'x_min': 'X min',
    'x_max': 'X max',
    'y_min': 'Y min',
    'y_max': 'Y max',
    'coordinate_target_point': 'Zielpunkt',
    'coordinate_show_target_point': 'Ziel auf Graph anzeigen',
    'coordinate_show_target_point_desc': 'Wenn aus, sieht der Lernende nur seine Position und muss das Ziel ohne Anzeige treffen.',
    'coordinate_target_point_display': 'Zielpunkt: P({x} | {y})',
    'coordinate_device_from_above': 'STEAMflow von oben',
    'coordinate_hold_to_confirm_hint': 'Halte die Position am Ziel für die angegebene Zeit, um zu bestätigen. Nur dann wird der Punkt als richtig gewertet.',
    'coordinate_hold_duration': 'Haltezeit (Sekunden)',
    'coordinate_hold_instruction': 'Halte die Position am Ziel {n} Sekunden, um zu bestätigen.',
    'coordinate_hold_progress': 'Halten: {sec} / {total} s',
    'coordinate_correct': 'Richtig!',
    'coordinate_incorrect': 'Nicht richtig. Halte am Ziel und versuche es erneut.',
    'coordinate_hold_any_position_hint': 'Halte innerhalb des Koordinatenbereichs still. Danach siehst du, ob die Position richtig war. Leichte Sensorungenauigkeit wird toleriert.',
    'coordinate_target_n_of_m': 'Ziel {n} von {m}',
    'coordinate_target_mode': 'Zielmodus',
    'coordinate_target_mode_fixed': 'Feste Punkt(e)',
    'coordinate_target_mode_random': 'Zufällig im Bereich',
    'coordinate_number_of_targets': 'Anzahl der Ziele',
    'coordinate_random_style': 'Zufallsstil',
    'coordinate_random_style_any': 'Beliebiger Wert',
    'coordinate_random_style_whole': 'Nur ganze Zahlen',
    'coordinate_random_style_half': 'Halbe Schritte (0,5)',
    'coordinate_target_points_list': 'Zielpunkte (in Reihenfolge)',
    'coordinate_add_target_point': 'Punkt hinzufügen',
    'coordinate_tolerance_hint': 'Erfolg, wenn der Abstand zum Ziel innerhalb dieser Toleranz (in Einheiten) liegt.',
    'tolerance': 'Toleranz',
    'success_message_optional': 'Erfolgsmeldung (optional)',
    'single_axis_target_instructions_default': 'Erreiche mit einem Sensor den Zielwert auf dem Zahlenstrahl.',
    'single_axis_target_instructions_hint': 'z. B. Bewege deine Hand, um den Wert 5 auf der X-Achse zu erreichen.',
    'axis': 'Achse',
    'axis_x_right_sensor': 'X (rechter Sensor)',
    'axis_y_left_sensor': 'Y (linker Sensor)',
    'axis_min': 'Min',
    'axis_max': 'Max',
    'target_value': 'Zielwert',
    'current_position': 'Position',
    'sensor_side': 'Sensorenseite',
    'sensor_side_left': 'Linke Hand',
    'sensor_side_right': 'Rechte Hand',
    'sensor_side_both': 'Beide / Beliebig',
    'hold_duration_seconds': 'Haltezeit (Sekunden)',
    'tone_sequence': 'Tonfolge (Reihenfolge)',
    'tone_sequence_hint': 'Der Lernende muss jeden Ton in der Reihenfolge spielen. Töne über das Menü hinzufügen.',
    'hold_progress': 'Halten: {sec} / {total}',
    'tone_sequence_play_order': 'In Reihenfolge spielen:',
    'sequence_next_tone': 'Nächster: {tone}',
    'add_tone': 'Ton hinzufügen',
    'complete_step_to_continue': 'Schließe diesen Schritt ab, um fortzufahren',
    'block_quiz': 'Quiz',
    'block_quiz_desc': 'Multiple-Choice-Frage',
    'step': 'Schritt',
    'content': 'Inhalt',
    'explanation': 'Erklärung',
    'explanation_hint': 'Erkläre das Konzept in deinen Worten…',
    'add_image_placeholder': '[+ Bild hinzufügen]  [+ Diagramm]',
    'instructions': 'Anweisungen',
    'task_instructions_hint': 'Was soll der Schüler tun?…',
    'success_condition': 'Erfolgsbedingung',
    'success_any_reading': 'Beliebiger Wert',
    'success_within_range': 'Im Bereich (cm)',
    'success_exact_value': 'Exakter Wert (cm)',
    'range_min_cm': 'Min (cm)',
    'range_max_cm': 'Max (cm)',
    'target_cm': 'Ziel (cm)',
    'target_frequency': 'Ziel-Frequenz',
    'question': 'Frage',
    'quiz_question_hint': 'Stelle eine Multiple-Choice-Frage…',
    'options_correct_one': 'Antworten (richtige auswählen)',
    'option': 'Option',
    'add_option': 'Option hinzufügen',
    'add_first_step': 'Noch keine Schritte',
    'add_first_step_hint': 'Tippe unten auf „Schritt hinzufügen“.',
    'error_loading_exercise': 'Übung konnte nicht geladen werden.',
    'error_saving_exercise': 'Übung konnte nicht gespeichert werden. Verbindung prüfen und erneut versuchen.',
    'exercise_access_denied': 'Nur der Ersteller kann diese Übung öffnen.',
    'back_to_exercise_list': 'Zurück zu meinen Übungen',
    'preview_sensor_note': 'In der App würde der Schüler hier das STEAMflow-Gerät nutzen.',
    'steamflow_connect_required': 'STEAMflow-Gerät erforderlich',
    'steamflow_connect_required_desc': 'Dieser Schritt nutzt den Abstandssensor und den Ton-Player. Verbinde dein STEAMflow-Gerät.',
    'steamflow_connect_btn': 'STEAMflow-Gerät verbinden',
    'steamflow_play_tone_hint': 'Nutze den Sensor, um den Zielton zu spielen: {tone}',
    'target_tone': 'Zielton',
    'add_new_exercise': 'Neue Übung',
    'add_new_exercise_subtitle': 'Selbst bauen oder per KI beschreiben',
    'build_from_scratch': 'Selbst bauen',
    'build_from_scratch_desc': 'Schritte manuell hinzufügen',
    'describe_to_ai': 'Mit KI beschreiben',
    'describe_to_ai_desc': 'Beschreibe, was du willst – die KI erstellt die Übung',
    'delete_exercise': 'Übung löschen',
    'delete_exercise_confirm': '„{title}" löschen? Das kann nicht rückgängig gemacht werden.',
    'untitled_exercise': 'Unbenannte Übung',
    'edit': 'Bearbeiten',
    'duplicate': 'Duplizieren',
    'no_exercises_yet': 'Noch keine Übungen',
    'no_exercises_yet_desc': 'Erstelle deine erste Übung mit „Neue Übung“.',
    'ai_exercise_intro_title': 'Mit KI erstellen',
    'ai_exercise_intro_desc': 'Beschreibe die gewünschte Übung (Thema, Altersstufe, Schritte). Die KI erstellt sie. Bei Unklarheiten fragt sie nach.',
    'ai_asks_clarification': 'Die KI braucht noch Infos',
    'ai_generated_exercise': 'Übung erstellt',
    'preview_exercise': 'Übung in Vorschau',
    'modify_exercise': 'Übung anpassen',
    'modify_with_ai': 'Animation mit KI neu erstellen',
    'use_this_exercise': 'Übernehmen',
    'describe_changes_hint': 'Beschreibe die Änderungen…',
    'describe_exercise_hint': 'z. B. „Echo und Distanz für 8. Klasse: Erklärung, dann messen, dann Quiz“',
    'send': 'Senden',
    'test_as_student': 'Als Schüler testen',
    'live_reading': 'Live-Wert',
    'block_animation': 'Animation',
    'block_animation_desc': 'Klare Animation (mit KI erstellen)',
    'block_matching': 'Zuordnung',
    'block_matching_desc': 'Begriffe den richtigen Kategorien zuordnen',
    'block_fill_blanks': 'Lückentext',
    'block_fill_blanks_desc': 'Text mit Lücken zum Ausfüllen',
    'block_true_false': 'Richtig / Falsch',
    'block_true_false_desc': 'Aussage als richtig oder falsch bewerten',
    'block_ordering': 'Reihenfolge',
    'block_ordering_desc': 'Elemente in die richtige Reihenfolge bringen',
    'block_info_card': 'Infokarte',
    'block_info_card_desc': 'Hervorgehobener Merksatz oder Tipp',
    'cat_info_content': 'Info & Inhalt',
    'cat_visuals': 'Visuelle Elemente',
    'cat_knowledge_check': 'Wissenstest',
    'cat_maths': 'Mathe',
    'cat_writing': 'Schreiben',
    'cat_steamflow_device': 'STEAMflow Ger\u00e4t',
    'block_free_response': 'Freie Antwort',
    'block_free_response_desc': 'Sch\u00fcler schreibt Antwort, KI pr\u00fcft',
    'block_calculation': 'Berechnung',
    'block_calculation_desc': 'Numerische Antwort mit Toleranz',
    'block_sort_categories': 'Kategorien sortieren',
    'block_sort_categories_desc': 'Elemente in mehrere Gruppen einordnen',
    'free_response_ai_info': 'Sch\u00fclerantworten werden von der KI anhand Ihrer Bewertungskriterien gepr\u00fcft. Den Sch\u00fclern wird ein Hinweis angezeigt, dass das Ergebnis KI-generiert ist.',
    'free_response_require_correct': 'Richtige Antwort erforderlich zum Weitergehen',
    'free_response_require_correct_desc': 'Wenn an, muss der Sch\u00fcler so lange nachbessern, bis die KI die Antwort akzeptiert (anhand des Feedbacks umformulieren). Erst dann kann er zum n\u00e4chsten Schritt.',
    'free_response_retry_until_accepted_hint': 'Formuliere deine Antwort anhand des Feedbacks um und sende erneut. Du brauchst eine akzeptierte Antwort, um fortzufahren.',
    'student_prompt': 'Frage / Aufgabenstellung',
    'free_response_prompt_hint': 'z. B. Erkl\u00e4re mit eigenen Worten, warum Schall sich nicht im Vakuum ausbreiten kann.',
    'sample_answer': 'Musterantwort',
    'sample_answer_desc': 'Wird Sch\u00fclern nicht angezeigt. Dient als Referenz f\u00fcr die KI-Bewertung.',
    'sample_answer_hint': 'Schreibe eine ideale Antwort, die volles Verst\u00e4ndnis zeigt...',
    'grading_criteria': 'KI-Bewertungskriterien',
    'grading_criteria_desc': 'Beschreibe der KI, was eine korrekte Antwort ausmacht. Sei spezifisch bei den erforderlichen Konzepten.',
    'grading_criteria_hint': 'z. B. Muss erw\u00e4hnen, dass Schall ein Medium (Teilchen) zur Ausbreitung braucht. Jede Formulierung akzeptieren, die Verst\u00e4ndnis zeigt.',
    'min_words': 'Min. W\u00f6rter',
    'free_response_default_prompt': 'Schreibe deine Antwort unten.',
    'write_your_answer': 'Schreibe hier deine Antwort...',
    'words': 'W\u00f6rter',
    'submit_for_review': 'Zur KI-Pr\u00fcfung abgeben',
    'ai_reviewing': 'Die KI pr\u00fcft deine Antwort...',
    'answer_accepted': 'Antwort akzeptiert',
    'answer_not_accepted': 'Nicht ganz richtig',
    'review_unclear': 'Pr\u00fcfung nicht eindeutig',
    'ai_grading_disclaimer': 'Diese Antwort wurde von KI gepr\u00fcft und ist m\u00f6glicherweise nicht perfekt genau. Dein Lehrer sieht deine Antwort.',
    'calculation_question_hint': 'z. B. Wenn Schall sich mit 343 m/s ausbreitet, wie weit kommt er in 2 Sekunden?',
    'correct_answer': 'Richtige Antwort',
    'unit': 'Einheit',
    'hint_optional': 'Hinweis (optional)',
    'calculation_hint_hint': 'z. B. Verwende die Formel: Strecke = Geschwindigkeit x Zeit',
    'show_hint': 'Hinweis anzeigen',
    'hide_hint': 'Hinweis verbergen',
    'sort_categories_instr_hint': 'z. B. Sortiere diese Ph\u00e4nomene in den richtigen Wellentyp',
    'categories': 'Kategorien',
    'category_name_hint': 'Kategoriename',
    'add_category': 'Kategorie hinzuf\u00fcgen',
    'item_hint': 'Elementtext',
    'items_to_sort': 'Zu sortierende Elemente',
    'drop_items_here': 'Elemente hierhin ziehen',
    'matching_instructions_hint': 'z. B. Ordne jede Beobachtung der richtigen Kategorie zu',
    'matching_pairs': 'Element \u2192 Kategorie Paare',
    'matching_pairs_hint': 'Gib Elemente und ihre Kategorien ein. Elemente gleicher Kategorie werden gruppiert.',
    'item': 'Element',
    'category': 'Kategorie',
    'add_pair': 'Paar hinzufügen',
    'select_category': 'Auswählen…',
    'check_answers': 'Antworten prüfen',
    'incorrect': 'Falsch',
    'all_correct': 'Alles richtig!',
    'correct_answers': 'Richtige Antworten',
    'correct_order': 'Richtige Reihenfolge',
    'text_with_blanks': 'Text mit Lücken',
    'fill_blanks_hint': 'Verwende ___ (drei Unterstriche) für eine Lücke. Eine Lücke = eine Antwort.',
    'fill_blanks_example': 'Schall breitet sich als ___ Welle in der Luft aus.',
    'answer': 'Antwort',
    'statement': 'Aussage',
    'true_false_statement_hint': 'z. B. Schall kann sich im Vakuum ausbreiten.',
    'correct_answer_is': 'Die richtige Antwort ist',
    'true_label': 'Richtig',
    'false_label': 'Falsch',
    'items_in_correct_order': 'Elemente (in richtiger Reihenfolge)',
    'ordering_items_hint': 'Gib die Elemente in der richtigen Reihenfolge ein. Sie werden für den Schüler gemischt.',
    'ordering_instructions_hint': 'z. B. Ordne diese von der niedrigsten zur höchsten Frequenz',
    'add_item': 'Element hinzufügen',
    'card_style': 'Kartenstil',
    'card_title': 'Titel',
    'style_tip': 'Tipp',
    'style_warning': 'Warnung',
    'style_key_concept': 'Merksatz',
    'style_fun_fact': 'Wusstest du?',
    'info_card_title_hint': 'z. B. Merksatz, Wusstest du?, Merke dir',
    'info_card_content_hint': 'Der wichtigste Punkt oder Tipp für den Schüler…',
    'explanation_optional': 'Erklärung (optional)',
    'explanation_after_check': 'Wird nach der Überprüfung der Antwort angezeigt',
    'add_animation_with_ai': 'Animation mit KI hinzufügen',
    'modify_animation': 'Animation anpassen',
    'modify_current_animation': 'Aktuelles anpassen',
    'regenerate_animation': 'Erneut erstellen',
    'modify_applied_continue': 'Übernommen. Du kannst weitere Änderungen anfragen oder schließen.',
    'modify_current_hint': 'Beliebige Änderung: klein (z. B. „Flöte braun“) oder groß (z. B. „Hund größer“, „Hundbeine animieren“, „Hund durch Katze ersetzen“). Der Rest bleibt.',
    'modify_current_placeholder': 'z. B. Hund durch Katze ersetzen oder Beine animieren',
    'describe_animation_hint': 'Beschreibe, was die Animation zeigen soll: einfache Formen, Tiere, Personen, Instrumente, Maschinen oder Szenen (z. B. Schallwelle, Flöte mit Schwingung, Distanzmesser).',
    'describe_animation_placeholder': 'z. B. Eine Flöte mit Schallwellen oder ein Hund mit bewegten Ohren',
    'generating_animation': 'Animation wird erstellt…',
    'animation_added': 'Animation hinzugefügt',
    'remove_animation': 'Animation entfernen',
    'delete_animation': 'Animation löschen',
    'caption_optional': 'Beschriftung (optional)',
    'animation_caption_hint': 'Kurze Beschriftung unter der Animation',
    'animation_preview': 'Vorschau',
    'pick_preset': 'Vorlage wählen',
    'pick_animation_preset': 'Animations-Vorlage wählen',
    'generate_animation_with_ai': 'Animation mit KI erstellen',
    'generate': 'Erstellen',
    'create_animation_with_ai': 'Animation mit KI erstellen',
    'animation_created_apply': 'Animation erstellt. Wird übernommen…',
    'no_animation_yet': 'Noch keine Animation',
    'describe_or_refine': 'Beschreibe unten, was du möchtest, oder verfeinere die Vorschau mit weiteren Nachrichten.',
    'animation_ai_tip': 'Tipp: Sei konkret—Farben und Teile angeben (z. B. brauner Hund mit Schwanz, Sinuswelle mit Achsen) für eine klarere, erkennbare Animation.',
    'use_this_animation': 'Diese Animation übernehmen',
    'refine_animation': 'Verfeinern (z. B. „Hemd blau“, „Schwanz hinzufügen")',

    // School levels for exercises
    'elementary_school': 'Grundschule',
    'intermediate_school': 'Mittelstufe',
    'advanced_school': 'Oberstufe',

    // Grundschule (Elementary)
    'grundschule': 'Grundschule',
    'grundschule_desc': 'Grundlagen der Töne und erste Übungen',
    'choose_exercise': 'Wähle eine Übung',
    'grundschule_intro':
        'Lerne die Grundlagen des Tonverständnisses mit einfachen Übungen',

    // Mittelstufe (Intermediate)
    'mittelstufe': 'Mittelstufe',
    'mittelstufe_desc': 'Physik des Schalls und Wellenarten',
    'mittelstufe_intro':
        'Entdecke die Physik des Schalls und wie sich Wellen in verschiedenen Medien ausbreiten',

    // Oberstufe (Advanced)
    'oberstufe': 'Oberstufe',
    'oberstufe_desc': 'Fortgeschrittene Techniken und Kompositionen',

    // Exercise: Tone Recognition
    'tone_recognition': 'Töne Erkennen',
    'tone_recognition_desc':
        'Höre einen Ton und finde ihn auf deinem STEAMflow',
    'tone_sequences': 'Tonfolgen Nachspielen',
    'tone_sequences_desc': 'Spiele kurze Tonfolgen nach',
    'high_low_tones': 'Hohe und Tiefe Töne',
    'high_low_tones_desc':
        'Erkenne den Unterschied zwischen hohen und tiefen Tönen',

    // High and Low Tones Exercise - Education Cards
    'high_low_intro_title': 'Was sind hohe und tiefe Töne?',
    'high_low_intro_desc':
        'Jeder Ton hat eine Tonhöhe - er kann hoch oder tief sein. Denk mal nach: Eine Maus piepst hoch, aber ein Elefant brummt tief. Lass uns herausfinden warum!',
    'big_animals_title': 'Große Tiere = Tiefe Stimmen',
    'big_animals_desc':
        'Große Tiere wie Elefanten, Löwen und Bären haben große Körper. Ihre großen Körper schwingen langsam und erzeugen tiefe Töne. Deshalb haben sie so kraftvolle, brummende Stimmen!',
    'small_animals_title': 'Kleine Tiere = Hohe Stimmen',
    'small_animals_desc':
        'Kleine Tiere wie Mäuse, Vögel und Grillen haben winzige Körper. Ihre kleinen Körper schwingen schnell und erzeugen hohe, piepsige Töne. Deshalb zwitschern und piepsen sie!',
    'big_instruments_title': 'Große Instrumente = Tiefe Klänge',
    'big_instruments_desc':
        'Große Instrumente wie der Kontrabass, die Tuba und die große Trommel haben große Körper. Wenn sie gespielt werden, schwingen ihre großen Körper langsam - genau wie bei großen Tieren - und erzeugen tiefe, kraftvolle Töne.',
    'small_instruments_title': 'Kleine Instrumente = Hohe Klänge',
    'small_instruments_desc':
        'Kleine Instrumente wie die Piccoloflöte, das Triangel und das Glockenspiel sind winzig. Ihre kleinen Körper schwingen schnell - genau wie bei kleinen Tieren - und erzeugen helle, hohe Töne.',
    'size_sound_rule_title': 'Die große Regel',
    'size_sound_rule_desc':
        'Jetzt kennst du das Geheimnis!\n\n🐘 GROSSER Körper = Langsame Schwingungen = TIEFER Ton\n🐭 KLEINER Körper = Schnelle Schwingungen = HOHER Ton\n\nDiese Regel gilt für Tiere UND Instrumente!',
    'now_your_turn_title': 'Jetzt bist du dran!',
    'now_your_turn_desc':
        'Zeit zum Üben! Du hörst einen Ton, und deine Aufgabe ist es, ihn mit deinem STEAMflow zu finden. Bewege deine Hand, um die Tonhöhe zu ändern - die App zeigt dir mit Farben und Pfeilen den Weg!',

    // High and Low Tones Exercise - UI Elements
    'deep_tone': 'Tiefer Ton',
    'high_tone': 'Hoher Ton',
    'contrabass': 'Kontrabass',
    'tuba': 'Tuba',
    'big_drum': 'Große Trommel',
    'piccolo': 'Piccoloflöte',
    'triangle': 'Triangel',
    'glockenspiel': 'Glockenspiel',
    'whistle': 'Pfeife',
    'whale': 'Wal',
    'big_body_deep_tone': 'Großer Körper → Tiefer Ton',
    'small_body_high_tone': 'Kleiner Körper → Hoher Ton',
    'deep': 'Tief',
    'high': 'Hoch',
    'far_away': 'Weit weg',
    'tone_close': 'Nah',
    'consecutive_hits': 'Treffer hintereinander:',
    'go_higher': 'Höher! ↑',
    'go_lower': 'Tiefer! ↓',
    'perfect_hold_it': 'Perfekt! Halte ihn!',
    'find_the_tone': 'Finde den Ton!',
    'current_tone': 'Dein Ton',
    'listen_to_target_tone': 'Höre den Zielton...',
    'find_and_play_tone': 'Finde und spiele diesen Ton!',
    'slide_to_find_tone': 'Schiebe oder tippe, um den Ton zu finden',
    'low_tones': 'Tiefe Töne (Links)',
    'high_tones': 'Hohe Töne (Rechts)',
    'replay_target_tone': 'Zielton wiederholen',
    'high_low_completion_message':
        'Fantastisch! Du verstehst jetzt den Zusammenhang zwischen Größe und Klang! Große Dinge machen tiefe Töne, kleine Dinge machen hohe Töne.',
    'what_you_learned': 'Was du gelernt hast:',
    'learned_big_deep': 'Große Tiere und Instrumente machen tiefe Töne',
    'learned_small_high': 'Kleine Tiere und Instrumente machen hohe Töne',
    'learned_find_tones':
        'Wie du Töne mit deinem STEAMflow findest und triffst',

    // Dóri's dialogue for High-Low Tones lesson (German - multi-part)
    'dori_intro_1':
        'Hallo! 👋 Ich bin Dóri! Heute entdecken wir den Unterschied zwischen hohen und tiefen Tönen!',
    'dori_intro_2':
        'Hast du schon mal bemerkt, wie unterschiedlich eine kleine Maus piepst im Vergleich zu einem großen Elefanten? Finden wir es heraus!',
    'dori_explain_1':
        'Jeder Ton hat eine Tonhöhe - er kann hoch sein wie eine Pfeife, oder tief wie Donner.',
    'dori_explain_2':
        'Lass mich dir mit ein paar coolen Beispielen zeigen, wie das funktioniert!',
    'dori_big_animals_1':
        'Denk mal an GROSSE Tiere wie Elefanten, Löwen und Bären.',
    'dori_big_animals_2':
        'Die haben richtig tiefe, kräftige Stimmen! Weißt du warum?',
    'dori_big_animals_3':
        'Tippe auf jedes Tier! Große Körper schwingen langsam = tiefe Töne! 🔊',
    'dori_small_animals_1': 'Jetzt denken wir an WINZIGE Tiere!',
    'dori_small_animals_2':
        'Mäuse, Vögel und Grillen klingen ganz anders, oder?',
    'dori_small_animals_3':
        'Tippe um zu hören! Kleine Körper schwingen schnell = hohe Töne! 🎵',
    'dori_rule_1':
        'Hier ist die geheime Regel: GROSSE Dinge machen TIEFE Töne!',
    'dori_rule_2':
        'Und KLEINE Dinge machen HOHE Töne! Das gilt für Tiere UND Instrumente!',
    'dori_instruments_1': 'Die gleiche Regel gilt für Musikinstrumente!',
    'dori_instruments_2':
        'Ein großer Kontrabass klingt tief, während ein kleines Triangel hoch klingt!',
    'dori_instruments_3':
        'Tippe auf diese - kannst du erraten, welche tief sind, bevor du tippst?',
    'dori_xylophone_1': 'Schau dir dieses Xylophon an! 🎹',
    'dori_xylophone_2':
        'Die GROSSEN Tasten machen TIEFE Töne, und die KLEINEN Tasten machen HOHE Töne!',
    'dori_xylophone_3':
        'Probiere es aus! Tippe auf die Tasten und höre den Unterschied!',
    'dori_exercise_intro_1':
        'Super! Jetzt verstehst du hohe und tiefe Töne! 🎉',
    'dori_exercise_intro_2':
        'Lass uns üben: Ich spiele einen Ton und du findest ihn. Ich helfe mit Hinweisen!',
    'dori_exercise_start':
        'Höre diesen Ton, dann finde ihn. Grün bedeutet richtig, Pfeile zeigen die Richtung!',
    'dori_tone_found':
        'Super gemacht! Du hast ihn gefunden! 🎉 Versuchen wir noch einen!',
    'dori_try_again': 'Lass uns noch mehr üben! Du wirst immer besser!',
    'dori_listen_hint': 'Hör genau auf diesen Ton... 🎧',
    'dori_perfect_hint': 'Perfekt! Halte genau da! ✨',
    'dori_higher_hint':
        'Bewege deine Hand höher - du brauchst einen höheren Ton! ⬆️',
    'dori_lower_hint':
        'Bewege deine Hand tiefer - du brauchst einen tieferen Ton! ⬇️',
    'dori_find_hint':
        'Finde jetzt diesen Ton! Bewege deine Hand, um die Tonhöhe zu ändern.',
    'dori_completion_title': 'Fantastisch gemacht! 🎉',
    'dori_completion_message':
        'Du bist jetzt ein Klang-Experte! Du hast gelernt, dass große Dinge tiefe und kleine Dinge hohe Töne machen. Übe weiter!',
    'tap_continue': 'Tippen um fortzufahren',
    'xylophone': 'Xylophon',

    // Exercise: Animal & Instrument Sounds (German)
    'animal_instrument_sounds': 'Tier- und Instrumentenklänge',
    'animal_instrument_sounds_desc':
        'Ordne Klänge mit Tieren und Instrumenten den richtigen Positionen zu',

    // Sound names (German - from lowest to highest)
    'sound_contrabass': 'Kontrabass',
    'sound_whale': 'Wal',
    'sound_drum': 'Trommel',
    'sound_bear': 'Bär',
    'sound_lion': 'Löwe',
    'sound_owl': 'Eule',
    'sound_dog': 'Hund',
    'sound_cat': 'Katze',
    'sound_bell': 'Glocke',
    'sound_mouse': 'Maus',
    'sound_cricket': 'Grille',
    'sound_bird': 'Vogel',
    'sound_triangle': 'Triangel',
    'sound_whistle': 'Pfeife',

    // Category labels (German)
    'category_animal': 'Tier',
    'category_instrument': 'Instrument',

    // Exercise title (German)
    'find_the_sounds': 'Finde die Klänge',
    'find_sounds_desc': 'Finde alle 5 Klänge um abzuschließen!',

    // Level titles and descriptions (German)
    'level_find_sound': 'Finde den Klang',
    'level_find_sound_desc': 'Finde den passenden Klang - nimm dir Zeit!',
    'level_find_faster': 'Schneller suchen',
    'level_find_faster_desc': 'Finde Klänge jetzt schneller!',
    'level_find_sequence': 'Klangfolge',
    'level_find_sequence_desc': 'Finde 2 Klänge nacheinander',
    'level_find_three': 'Dreifach-Herausforderung',
    'level_find_three_desc': 'Finde 3 Klänge schnell',
    'level_instruments_only': 'Nur Instrumente',
    'level_instruments_only_desc': 'Finde nur Instrumentenklänge',
    'level_animals_only': 'Nur Tiere',
    'level_animals_only_desc': 'Finde nur Tierlaute',
    'level_lowest_instrument': 'Tiefstes Instrument',
    'level_lowest_instrument_desc': 'Finde das tiefste Instrument',
    'level_highest_instrument': 'Höchstes Instrument',
    'level_highest_instrument_desc': 'Finde das höchste Instrument',
    'level_lowest_animal': 'Tiefstes Tier',
    'level_lowest_animal_desc': 'Finde den tiefsten Tierlaut',
    'level_highest_animal': 'Höchstes Tier',
    'level_highest_animal_desc': 'Finde den höchsten Tierlaut',

    // Feedback messages (German)
    'ble_required_title': 'STEAMflow erforderlich',
    'ble_required_desc':
        'Für diese Übung muss dein STEAMflow verbunden sein. Bitte verbinde zuerst dein Gerät.',
    'dori_listen_sound': 'Hör dir diesen Klang an... 🎧',
    'dori_hold_it': 'Perfekt! Weiter so halten! ✨',
    'dori_close_higher': 'Fast geschafft! Geh ein bisschen höher! ⬆️',
    'dori_close_lower': 'Fast geschafft! Geh ein bisschen tiefer! ⬇️',
    'dori_go_higher': 'Bewege deine Hand höher! ⬆️',
    'dori_go_lower': 'Bewege deine Hand tiefer! ⬇️',
    'dori_find_sound':
        'Bewege deine Hand, um den passenden Klang zu finden! 🎵',
    'hold_to_select': 'Halte 5 Sekunden zum Auswählen!',
    'almost_there': 'Fast geschafft!',
    'move_hand_to_find': 'Bewege deine Hand, um den Klang zu finden',
    'replay_sound': 'Klang wiederholen',
    'sound_level_complete': 'Level geschafft!',
    'great_job_next_level':
        'Super gemacht! Bereit für die nächste Herausforderung?',
    'next_level': 'Nächstes Level',
    'exercise_complete_title': 'Übung abgeschlossen! 🎉',
    'sound_exercise_complete_desc':
        'Fantastisch! Du kannst jetzt alle Tier- und Instrumentenklänge auf deinem STEAMflow erkennen!',
    'learned_sound_positions': 'Wo jeder Klang auf deinem STEAMflow ist',
    'learned_animal_sounds': 'Wie du Tierlaute schnell findest',
    'learned_instrument_sounds': 'Wie du Instrumentenklänge schnell findest',

    // BLE Connection required for exercise (German)
    'device_required_title': 'STEAMflow erforderlich',
    'device_required_desc':
        'Verbinde dein STEAMflow-Gerät, um diese interaktive Übung zu starten. Mit dem Gerät spielst du Töne, indem du deine Hände bewegst!',
    'connection_step_1': 'Schalte dein STEAMflow-Gerät ein',
    'connection_step_2': 'Gehe zur Startseite und verbinde',
    'connection_step_3': 'Komm hierher zurück, um die Übung zu starten',
    'go_to_connect': 'Zur Verbindung',
    'back_to_lesson': 'Zurück zur Lektion',
    'tone_finder': 'Ton-Finder',
    'holding': 'Halte...',
    'how_to_play': 'So wird gespielt',
    'help': 'Hilfe',
    'help_step_1': 'Sieh dir das Ziel-Tier oder -Instrument an',
    'help_step_2': 'Bewege deine Hand über die Sensoren',
    'help_step_3': 'Halte 5 Sekunden zum Auswählen',
    'help_step_4': 'Finde den passenden Klang!',
    'got_it': 'Verstanden!',

    // New exercise UI strings (German)
    'listen_to_sound': 'HÖR GENAU ZU',
    'try_a_bit_higher': 'Probier ein bisschen höher! ⬆️',
    'try_a_bit_lower': 'Probier ein bisschen tiefer! ⬇️',
    'move_hand_right': 'Bewege deine Hand nach rechts',
    'move_hand_left': 'Bewege deine Hand nach links',
    'tap_tone_to_play': 'Tippe auf einen Ton, um seinen Klang zu hören',

    // Animal & Instrument Sounds Exercise - UI strings (German)
    'dori_animal_sounds_intro_1':
        'Hallo! Heute spielen wir mit Tier- und Instrumentenklängen! 🎵🐾',
    'dori_animal_sounds_intro_2':
        'Jede Position auf deinem STEAMflow spielt einen anderen Klang - vom tiefen Wal bis zum hohen Vogel!',
    'dori_animal_sounds_explain_1':
        'Tippe auf ein Tier oder Instrument, um seinen Klang zu hören! 🎧',
    'dori_animal_sounds_explain_2':
        'Merkst du, wie große Tiere tiefe Klänge machen und kleine hohe? Das gilt auch für Instrumente!',
    'dori_animal_sounds_exercise_1':
        'Jetzt üben wir! Ich spiele einen Klang und du musst ihn auf deinem STEAMflow finden! 🎯',
    'dori_animal_sounds_exercise_2':
        'Bewege deine Hand zur richtigen Position und halte sie dort!',
    'find_position': 'Position finden',
    'tap_to_hear': 'Tippen zum Anhören! 🎵',
    'animal_sounds_preview_hint':
        'Höre den Klang und bewege deine Hand, um ihn auf deinem STEAMflow zu finden',
    'tap_to_select_position': 'Tippe auf eine Position zum Auswählen:',
    'hold_position': 'Position halten...',
    'correct_position': 'Richtige Position!',
    'getting_close': 'Fast da! 🔥',
    'find_the_sound': 'Klang suchen...',
    'dori_correct_sound': 'Ja! Das ist der richtige Klang! 🎉',
    'play_sound': 'Klang abspielen',
    'correct': 'richtig',
    'back_to_exercises': 'Zurück zu den Übungen',
    'no_device_connected': 'Kein Gerät verbunden',
    'device_connected': 'Gerät verbunden',

    // Exercise: Build STEAMflow
    'build_steamflow_title': 'STEAMflow Bauen',
    'build_steamflow_full_desc':
        'Baue dein eigenes STEAMflow-Instrument! Lerne Schritt für Schritt, wie du die Ton-Module gestaltest.',
    'step_prerequisites': 'Schritt 1: Voraussetzungen',
    'step_materials': 'Schritt 2: Material',
    'building_guide': 'Bauanleitung',
    'configure_tones_step': 'Töne konfigurieren',

    // Build questions
    'do_you_have_microcontroller':
        'Hast du einen Mikrocontroller mit Sensoren?',
    'microcontroller_info':
        'Du brauchst einen ESP32 oder ähnlichen Mikrocontroller mit zwei VL53L0X Abstandssensoren.',
    'i_have_it': 'Ich habe ihn!',
    'i_need_it': 'Ich muss mir einen besorgen',
    'do_you_have_3d_modules': 'Hast du 3D-gedruckte Ton-Module?',
    'modules_info':
        'Ton-Module helfen dir, die Töne präzise zu treffen. Du kannst sie drucken oder selbst bauen!',
    'i_have_modules': 'Ja, ich habe sie',
    'i_build_myself': 'Ich baue sie selbst',

    // Building guide cards
    'guide_instrument_title': 'Dein STEAMflow Instrument',
    'guide_instrument_desc':
        'Das STEAMflow ist ein einzigartiges Musikinstrument mit 14 Tönen. Es besteht aus zwei Reihen mit je 7 Tönen, die von Sensoren erkannt werden.\n\nJetzt bauen wir die Ton-Module, auf denen deine Hände die Töne spielen werden!',
    'guide_tone_layout_title': 'Die Ton-Anordnung',
    'guide_tone_layout_desc':
        'Die Töne sind wie auf einem Klavier angeordnet:\n\n• Linke Seite: C3, D3, E3, F3, G3, A3, H3\n• Rechte Seite: C4, D4, E4, F4, G4, A4, H4\n\nDie Töne werden in aufsteigender Reihenfolge angeordnet - von tief nach hoch, in einer Linie nebeneinander.',
    'guide_size_title': 'Die richtige Größe',
    'guide_size_desc':
        '💡 TIPP: Jedes Ton-Modul sollte groß genug sein, dass eine Hand darauf passt!\n\nDie Sensoren müssen deine Hand erkennen können. Plane ca. 10-15 cm Breite pro Ton-Modul ein.\n\nDie gesamte Reihe wird also etwa 70-100 cm lang.',
    'guide_center_title': 'Der Mittelbereich',
    'guide_center_desc':
        '⚠️ WICHTIG: In der Mitte muss Platz für die zwei Sensoren sein!\n\nDie beiden Sensor-Module stehen sich gegenüber - einer zeigt nach links, einer nach rechts.\n\nLass in der Mitte ca. 15-20 cm Abstand für die Sensor-Halterung.',
    'guide_creativity_title': 'Kreativität ist gefragt!',
    'guide_creativity_desc':
        '🎨 Jetzt kommt der spaßige Teil!\n\nDu kannst dein STEAMflow aus verschiedenen Materialien bauen:\n\n• 🧱 LEGO - einfach und stabil\n• 🪵 Holz - klassisch und robust\n• 📦 Karton - schnell und günstig\n• 🎨 Bemalt - zeig deinen Stil!\n• 🧵 Textil - weich und einzigartig\n• 🔧 Kunststoff - modern und leicht',
    'guide_personal_title': 'Zeig wer du bist!',
    'guide_personal_desc':
        '✨ Dein STEAMflow soll DICH widerspiegeln!\n\nOb alleine oder in der Gruppe - macht etwas Einzigartiges:\n\n• Wählt Farben, die euch gefallen\n• Dekoriert mit Mustern oder Bildern\n• Macht es zu eurem eigenen Kunstwerk\n\nEs gibt kein "richtig" oder "falsch" - nur EUER Design!',
    'guide_complete_title': 'Fertig zum Bauen!',
    'guide_complete_desc':
        '🎉 Du hast jetzt alle Informationen!\n\nZusammenfassung:\n✓ 14 Töne in 2 Reihen (je 7)\n✓ Groß genug für eine Hand\n✓ Platz in der Mitte für Sensoren\n✓ Kreatives Design nach deinem Geschmack\n\nViel Spaß beim Bauen! 🛠️',

    // Build STEAMflow Exercise - Guide Cards
    'build_guide_title_1': 'Willkommen bei STEAMflow!',
    'build_guide_desc_1':
        'STEAMflow ist DEIN persönliches Musikinstrument! 🎵\n\nEs funktioniert wie Magie: Sensoren erkennen, wo deine Hände sind, und spielen den passenden Ton. Kein Berühren nötig!\n\nLass uns die Oberfläche bauen, auf der du spielen wirst.',
    'build_guide_title_2': 'So funktioniert es',
    'build_guide_desc_2':
        'Dein STEAMflow hat zwei Seiten:\n\n👈 Linke Seite: 7 tiefere Töne (C3 bis H3)\n👉 Rechte Seite: 7 höhere Töne (C4 bis H4)\n\nBeweg deine Hand links oder rechts über jede Seite - der Sensor erkennt die Position und spielt die richtige Note!',
    'build_guide_title_3': 'Die Größe zählt',
    'build_guide_desc_3':
        '📏 Du bestimmst die Größe!\n\n• Breite pro Ton: Wir empfehlen 5 cm (passt gut für eine Hand)\n• Höhe/Tiefe: Wir empfehlen 15 cm\n• Du kannst das später in der App anpassen!\n\n💡 Der Sensor erfasst bis ~40 cm, also passen 7 Töne × 5 cm = 35 cm perfekt!',
    'build_guide_title_4': 'Das Gehirn in der Mitte',
    'build_guide_desc_4':
        '🧠 Die Sensor-Einheit sitzt zwischen deinen zwei Ton-Flügeln.\n\nSie enthält das "Gehirn" (ESP32) und zwei ToF-Sensoren - einer schaut nach links, einer nach rechts.\n\n📐 Lass etwa 15-20 cm Platz in der Mitte für diese Einheit.',
    'build_guide_title_5': 'Wähle dein Material',
    'build_guide_desc_5':
        '🎨 Bau mit was dir gefällt!\n\n• 🧱 LEGO - einfach zu bauen und ändern\n• 🪵 Holz - stabil und klassisch\n• 📦 Karton - schnell und kostenlos\n• 🖨️ 3D-Druck - wenn du Zugang hast\n• 🧵 Stoff - weich und gemütlich\n\nAlles Flache funktioniert!',
    'build_guide_title_6': 'Mach es zu deinem!',
    'build_guide_desc_6':
        '✨ Das ist DEIN Instrument!\n\n• Male es in deinen Lieblingsfarben\n• Füge Sticker oder Deko hinzu\n• Schreib die Notennamen auf jede Zone\n• Mach es so wild oder einfach wie du willst\n\nKeine Regeln - hab einfach Spaß damit!',
    'build_guide_title_7': 'Los geht\'s!',
    'build_guide_desc_7':
        '🎉 Kurze Zusammenfassung:\n\n✓ Zwei Seiten, je 7 Töne\n✓ Empfohlen: 5 cm breit, 15 cm tief pro Ton\n✓ ~15-20 cm Lücke in der Mitte für Sensoren\n✓ Jedes flache Material funktioniert\n✓ Dekoriere wie du willst!\n\nBereit? Los geht\'s! 🚀',

    // Build STEAMflow Animation Labels
    'build_anim_left_tones': 'Links (Tiefer)',
    'build_anim_right_tones': 'Rechts (Höher)',
    'build_anim_octave_3': 'C3-H3',
    'build_anim_octave_4': 'C4-H4',
    'build_anim_ready_to_build': 'Los geht\'s! 🚀',
    'build_anim_choose_material': 'Jedes flache Material geht!',
    'build_anim_make_it_yours': '✨ Dein Design, deine Regeln! ✨',
    'build_anim_tof_detect': '← Sensoren erkennen deine Hände →',
    'build_anim_gap_size': '15-20 cm',
    'build_anim_tones_per_side': '7 × 5cm = 35cm (empfohlen)',
    'build_anim_5cm': '5 cm',
    'build_anim_15cm_depth': '15 cm Tiefe',

    // Build STEAMflow Exercise - Questions & UI
    'step_1_prerequisites': 'Schritt 1: Voraussetzungen',
    'step_2_material': 'Schritt 2: Material',
    'question_brain': 'Hast du das "Gehirn" des STEAMflow?',
    'brain_components':
        'Das Gehirn besteht aus:\n• ESP32 Mikrocontroller\n• Zwei ToF-Sensoren (VL53L0X)\n• Verkabelung und Stromversorgung',
    'yes_i_have_it': 'Ja, ich habe es!',
    'electronics_ready': 'Das Elektronik-Modul ist fertig',
    'no_not_yet': 'Nein, noch nicht',
    'want_to_build': 'Ich möchte es noch bauen',
    'question_modules': 'Wie möchtest du die Ton-Module bauen?',
    'modules_explanation':
        'Die Ton-Module sind die Bereiche, auf denen du mit deinen Händen spielst.',
    '3d_printed_modules': '3D-gedruckte Module',
    '3d_modules_desc': 'Fertige Module aus dem 3D-Drucker',
    'build_own_modules': 'Eigene Module bauen',
    'build_own_desc': 'Kreativ werden mit eigenen Materialien',
    'reset_to_default_5cm': 'Auf Standard zurücksetzen (5 cm)',
    'configure_your_tones': 'Konfiguriere deine Töne',
    'configure_tones_full_desc':
        'Passe die Breite der Ton-Bereiche an dein selbstgebautes Instrument an. Du kannst die Kanten der Töne ziehen um ihre Größe zu ändern.',
    'done_celebration': 'Fertig! 🎉',

    // Build STEAMflow - Redesigned Pages
    'build_welcome_title': 'Baue dein STEAMflow',
    'build_welcome_desc':
        'STEAMflow ist ein berührungsloses Musikinstrument. Sensoren erkennen, wo deine Hände sind und spielen die passenden Noten.\n\nDu hast die Elektronik — jetzt bauen wir die Spielfläche!',
    'build_layout_title': 'Das Layout',
    'build_layout_desc':
        'Dein Instrument hat zwei Seiten, jede mit 7 Noten.\n\nLinke Seite spielt tiefere Töne (C3 bis H3).\nRechte Seite spielt höhere Töne (C4 bis H4).\n\nDie Sensor-Einheit sitzt in der Mitte und überwacht beide Seiten.',
    'build_dimensions_title': 'Empfohlene Größe',
    'build_dimensions_desc':
        'Jede Tonzone sollte bequem für deine Hand sein.\n\nEmpfohlene Maße:\n• Breite: 5 cm pro Ton\n• Tiefe: 15 cm\n\nDu kannst diese Größen später in der App anpassen.',
    'build_materials_title': 'Wähle dein Material',
    'build_materials_desc':
        'Baue mit allem was flach und stabil ist. Der Sensor muss nur deine Hände sehen können.',
    'build_summary_title': 'Bereit zum Bauen!',
    'build_summary_desc':
        'Du hast alles was du brauchst. Baue in deinem Tempo, dann komm zurück um die Tonbreiten einzustellen.',
    'build_check_1': 'Zwei Seiten mit je 7 Tönen',
    'build_check_2': '~5 cm breit, ~15 cm tief pro Ton',
    'build_check_3': '15-20 cm Lücke in der Mitte für Sensoren',
    'build_check_4': 'Jedes flache Material funktioniert',
    'configure_tones_short': 'Töne konfigurieren',
    'optional_step': 'Optional',
    'config_info_text':
        'Passe die Breite jeder Tonzone an dein gebautes Instrument an. Standard ist 5 cm.',
    'left_side_tones': 'Linke Seite (Tiefer)',
    'right_side_tones': 'Rechte Seite (Höher)',

    // Build STEAMflow - Intro Fragen
    'build_intro_hardware_title': 'Hast du die Sensoreinheit?',
    'build_intro_hardware_desc':
        'Die Sensoreinheit ist das „Gehirn" von STEAMflow – das Mittelteil mit der Elektronik, das deine Handbewegungen erkennt.',
    'build_intro_hardware_yes': 'Ja, ich habe sie',
    'build_intro_hardware_no': 'Noch nicht',
    'build_intro_hardware_no_desc': 'Bald verfügbar: Wie man die Sensoreinheit bekommt oder baut',
    'build_intro_method_title': 'Wie möchtest du bauen?',
    'build_intro_method_desc':
        'Wähle, wie du die Spielfläche für dein Instrument erstellen möchtest.',
    'build_intro_method_own': 'Selber bauen',
    'build_intro_method_own_desc': 'Verwende deine eigenen Materialien – LEGO, Holz, Karton, usw.',
    'build_intro_method_3d': 'Zu Hause 3D-drucken',
    'build_intro_method_3d_desc': 'Bald verfügbar: Druckbare Designs herunterladen',
    'build_intro_method_prebuilt': 'Fertige Module verwenden',
    'build_intro_method_prebuilt_desc': 'Bald verfügbar: Fertige Module bestellen',
    'build_anim_hand_size': 'Hand zur Skala',

    // Tone Configuration Page
    'reset_to_default_question': 'Auf Standard zurücksetzen?',
    'all_tones_reset_to':
        'Alle Töne werden auf {width} cm Breite zurückgesetzt.',
    'reset': 'Zurücksetzen',
    'reset_successful': 'Auf Standard zurückgesetzt',
    'drag_edges_instruction':
        'Ziehe die Kanten der Töne, um ihre Breite anzupassen. Tippe auf einen Ton für mehr Optionen.',
    'ratio_label': 'Verhältnis:',
    'selected_tone': 'Ausgewählter Ton',
    'coming_soon_label': 'Bald verfügbar',
    'tones': 'Töne',
    'ear_label': 'Ohr',
    'steamflow_from_above': 'STEAMflow (von oben)',
    'low_to_high': 'tief → hoch',
    'oscillation_perpendicular': 'Schwingung ↕ senkrecht zur Ausbreitung →',
    'string_vibrates_transversal': 'Saite schwingt AUF und AB (transversal)',
    'particle_oscillates_rest': 'Teilchen oszilliert\num Ruhelage',
    'energy_travels': 'Energie wandert weiter →',
    'speaker_label': 'Lautsprecher',
    'already_default': 'Bereits auf Standard',
    'total_range': 'Gesamtreichweite',
    'left_range': 'Links (C3-H3)',
    'right_range': 'Rechts (C4-H4)',
    'view_from_above': 'Ansicht von oben',
    'sensor': 'Sensor',
    'apply_to_all': 'Auf alle',
    'cm_width': 'cm Breite',
    'show_realtime_measurements': 'Echtzeit-Messungen anzeigen',
    'realtime_measurements_desc':
        'Wenn aktiviert, werden Live-Entfernungsmessungen deines verbundenen Geräts zur Kalibrierung angezeigt.',
    'requires_ble_connection': 'Erfordert BLE-Verbindung',
    'left_distance': 'Links',
    'right_distance': 'Rechts',
    'out_of_range': 'Außerhalb des Bereichs',
    'show_live_distances': 'Abstände anzeigen',
    'show_waveform': 'Wellen anzeigen',
    'waves': 'Wellen',
    'mm': 'mm',

    // Exercise: Schallausbreitung (How Does Sound Travel?)
    'schallausbreitung_title': 'Wie verbreitet sich Ton in der Luft?',
    'schallausbreitung_full_desc':
        'Entdecke wie sich Schallwellen in der Luft ausbreiten - Longitudinal- und Transversalwellen',

    // Wave Types Exercise Content
    'wave_card_1_title': 'Longitudinal- und Transversalwellen',
    'wave_card_1_desc':
        'Schall breitet sich durch Schwingungen aus. Es gibt zwei Hauptarten von Wellen:\n\n• Longitudinalwelle: Teilchen schwingen IN Ausbreitungsrichtung (wie Schall in Luft)\n• Transversalwelle: Teilchen schwingen SENKRECHT zur Ausbreitungsrichtung (wie eine Gitarrensaite)',
    'wave_card_2_title': 'Longitudinalwellen - Die Feder',
    'wave_card_2_desc':
        'Stell dir eine Feder vor: Wenn du ein Ende anstößt, läuft eine Verdichtung durch die Feder.\n\nGenauso funktioniert Schall! Die Luftteilchen werden abwechselnd zusammengedrückt (Kompression) und auseinandergezogen (Verdünnung). Die Teilchen schwingen dabei VOR und ZURÜCK – in der gleichen Richtung, in der sich die Welle ausbreitet.',
    'wave_card_3_title': 'Transversalwellen',
    'wave_card_3_desc':
        'Bei Transversalwellen schwingen die Teilchen SENKRECHT zur Ausbreitungsrichtung.\n\nBeispiel: Eine Gitarrensaite schwingt auf und ab, aber die Welle läuft entlang der Saite. In Luft breitet sich Schall NUR als Longitudinalwelle aus!',
    'wave_card_4_title': 'Von der Saite zur Luft',
    'wave_card_4_desc':
        'Wenn du eine Saite zupfst, schwingt sie quer (Transversalwelle). Diese Bewegung drückt die Luftteilchen zusammen und auseinander.\n\nSo entsteht aus der Transversalwelle der Saite eine Longitudinalwelle in der Luft – der Schall, den wir hören!',
    'wave_card_5_title': 'Wichtig: Teilchen wandern nicht!',
    'wave_card_5_desc':
        'Die Luftteilchen bleiben nahe ihrer Ruhelage. Sie schwingen nur hin und her, aber sie "fliegen" nicht durch die Luft.\n\nNur die ENERGIE wandert von Teilchen zu Teilchen weiter – wie eine La-Ola-Welle im Stadion!',
    'wave_intermediate': 'Mittelstufe',
    'to_exercise': 'Zur Übung',
    'complete_exercise': 'Übung abschließen',
    'frequency_label': 'Frequenz: ',
    'amplitude_volume': 'Amplitude (Lautstärke)',
    'what_affect_freq_amp': 'Was beeinflussen Frequenz und Amplitude?',
    'frequency_pitch_title': 'Frequenz (Tonhöhe)',
    'frequency_pitch_point_1':
        'Bestimmt wie SCHNELL die Teilchen hin und her schwingen',
    'frequency_pitch_point_2':
        'Hohe Frequenz = Teilchen schwingen schneller = kürzere Wellenlänge',
    'frequency_pitch_point_3':
        'Niedrige Frequenz = Teilchen schwingen langsamer = längere Wellenlänge',
    'frequency_pitch_point_4':
        'Die Teilchen bewegen sich bei hohen Tönen öfter pro Sekunde',
    'amplitude_volume_title': 'Amplitude (Lautstärke)',
    'amplitude_point_1':
        'Bestimmt wie WEIT die Teilchen sich von ihrer Ruhelage entfernen',
    'amplitude_point_2':
        'Hohe Amplitude = Teilchen bewegen sich weiter = lauter Ton',
    'amplitude_point_3':
        'Niedrige Amplitude = Teilchen bewegen sich weniger = leiser Ton',
    'amplitude_point_4':
        'Die Bewegungsweite (nicht Geschwindigkeit!) ändert sich mit der Lautstärke',
    'particles_dont_travel':
        'Wichtig: Die Teilchen selbst wandern nicht mit der Welle! Sie schwingen nur an ihrem Platz. Nur die ENERGIE wird von Teilchen zu Teilchen weitergegeben – wie bei einer La-Ola-Welle!',
    'task': 'Aufgabe',
    'task_connected':
        'Lege deine Hand auf das Instrument und erzeuge Töne. Beobachte, wie sich die Schallwellen ausbreiten!',
    'task_not_connected':
        'Tippe auf einen Ton oben, um ihn abzuspielen. Beobachte, wie sich die Schallwellen ausbreiten!',
    'steamflow_connected': 'STEAMflow verbunden – beste Erfahrung!',
    'connect_steamflow_hint':
        'Verbinde STEAMflow für das beste Erlebnis, oder wähle Töne durch Tippen.',
    'exercise_uses_different_tones':
        'Diese Übung verwendet andere Töne als das STEAMflow-Gerät, um die Schallwellen besser sichtbar zu machen.',
    'what_you_see': 'Was du siehst',
    'white_dots_particles': 'Weiße Punkte = Luftteilchen',
    'purple_dots_particles':
        'Violette Punkte = Markierte Teilchen (schwingen um ihre Ruhelage)',
    'circular_rings_waves':
        'Kreisförmige Ringe = Schallwellen breiten sich in alle Richtungen aus',
    'higher_tone_rings': 'Je höher der Ton, desto enger die Wellenringe',
    'super_gemacht': 'Super gemacht! 🎉',
    'learned_longitudinal':
        'Du hast gelernt, wie sich Schall als Longitudinalwelle durch die Luft ausbreitet und wie Transversalwellen in Festkörpern entstehen.',
    'longitudinal': 'Longitudinal',
    'in_propagation_direction': 'In Ausbreitungsrichtung',
    'transversal': 'Transversal',
    'perpendicular_to_it': 'Senkrecht dazu',
    'back_to_overview': 'Zurück zur Übersicht',
    'compression_label': 'Kompression (zusammengedrückt)',
    'rarefaction_label': 'Verdünnung (auseinander)',
    'longitudinal_label': 'LONGITUDINAL',
    'transversal_label': 'TRANSVERSAL',
    'wave_spreads': 'Welle breitet sich aus',
    'pressure_wave_spring': 'Druckwelle wandert durch die Feder',
    'air_pushed_longitudinal':
        'Luft wird VOR und ZURÜCK gedrückt (longitudinal) → Schall!',

    // Sound Propagation Lesson Steps
    'sound_prop_intro_1':
        'Schall ist unsichtbar, aber überall um uns herum. Wie gelangt er eigentlich von einem Ort zum anderen?',
    'sound_prop_intro_2':
        'Lass uns gemeinsam entdecken, wie sich Schallwellen durch die Luft ausbreiten!',
    'sound_prop_longitudinal_1':
        'Es gibt zwei Arten von Wellen: longitudinal und transversal. Bei Longitudinalwellen schwingen die Teilchen IN Ausbreitungsrichtung.',
    'sound_prop_longitudinal_2':
        'Schall in der Luft ist eine Longitudinalwelle - die Luftteilchen bewegen sich vor und zurück in dieselbe Richtung wie der Schall!',
    'sound_prop_spring_1':
        'Stell dir eine Feder vor: Wenn du ein Ende anstößt, wandert eine Druckwelle hindurch.',
    'sound_prop_spring_2':
        'Schall funktioniert genauso! Bereiche von Kompression und Verdünnung wandern durch die Luft.',
    'sound_prop_transverse_1':
        'Bei Transversalwellen schwingen die Teilchen SENKRECHT zur Wellenrichtung.',
    'sound_prop_transverse_2':
        'Eine Gitarrensaite schwingt auf und ab - das ist eine Transversalwelle! Aber in der Luft kann sich Schall nur als Longitudinalwelle ausbreiten.',
    'sound_prop_string_1':
        'Wenn eine Saite seitlich schwingt, drückt und zieht sie die Luftteilchen um sich herum.',
    'sound_prop_string_2':
        'So wird die transversale Bewegung der Saite zu einer longitudinalen Schallwelle in der Luft!',
    'sound_prop_particles_1':
        'Wichtig: Die Luftteilchen selbst wandern NICHT mit der Welle!',
    'sound_prop_particles_2':
        'Sie schwingen nur an Ort und Stelle - wie eine La-Ola-Welle im Stadion. Nur die ENERGIE wandert weiter!',
    'sound_prop_exercise_start':
        'Jetzt ist es Zeit, es in Aktion zu sehen! Spiele einige Töne und beobachte, wie sich die Schallwellen ausbreiten.',
    'tap_to_continue': 'Tippen zum Fortfahren',
    'transverse_oscillation_label': 'Schwingung ↕ senkrecht zur Ausbreitung →',
    'string_vibrates_label': 'Saite schwingt AUF und AB (transversal)',
    'particle_oscillates_label': 'Teilchen schwingt\num Ruheposition',

    // Exercise: Frequency & Pitch
    'frequency_pitch': 'Frequenz und Tonhöhe',
    'frequency_pitch_desc':
        'Verstehe den Zusammenhang zwischen Schwingungsfrequenz und Tonhöhe',

    // Exercise: Sound Speed
    'sound_speed': 'Schallgeschwindigkeit',
    'sound_speed_desc':
        'Wie schnell bewegt sich Schall in verschiedenen Materialien?',

    // Exercise common
    'exercise_simple': 'Einfach',
    'exercise_easy': 'Einfach',
    'exercise_medium': 'Mittel',
    'exercise_entry': 'Einstieg',
    'exercise_locked': 'Gesperrt',
    'minutes': 'Min',

    // Tone Matching Exercise
    'understand_tones_title': 'Töne verstehen & erkennen',
    'understand_tones_desc':
        'Ein Ton entsteht durch Schwingungen in der Luft. Jeder Ton hat eine bestimmte Frequenz, die bestimmt, wie hoch oder tief er klingt. Dein Ohr kann verschiedene Töne unterscheiden. Mit etwas Übung kannst du lernen, Töne genau zu erkennen und nachzuspielen.',
    'your_steamflow_title': 'Dein STEAMflow',
    'your_steamflow_desc':
        'Das STEAMflow hat 14 Töne, die in einer Reihe angeordnet sind. Jeder Ton hat seine eigene Position und Frequenz.',
    'how_it_works_title': 'So funktioniert\'s',
    'how_it_works_desc':
        'Du hörst einen Ton. Versuche dann, genau diesen Ton mit deinem STEAMflow nachzuspielen. Wenn du richtig liegst, geht\'s weiter!',
    'learn_tones': 'Töne Lernen',
    'start_exercise': 'Übung starten',
    'lets_go': 'Los geht\'s!',
    'replay_tone': 'Ton wiederholen',
    'wrong': 'Falsch',
    'played': 'Gespielt',
    'listen_to_tone': 'Hör dir den Ton an und spiele ihn!',
    'playing_tone': 'Spiele Ton...',
    'play_matching_tone': 'Spiele den passenden Ton',
    'waiting_release': 'Loslassen zum Fortfahren...',
    'exercise_complete': 'Übung abgeschlossen!',
    'you_matched_tones': 'Du hast {count} Töne richtig erkannt!',
    'back_to_explanation': 'Zurück zur Erklärung',
    'not_connected_exercise':
        'Nicht verbunden - verwende die virtuellen Tasten unten',
    'steamflow_not_connected': 'STEAMflow nicht verbunden',
    'need_bluetooth_connection':
        'Du benötigst eine Bluetooth-Verbindung zu deinem STEAMflow, um die Übungen zu machen.',
    'tone_matching_title': 'Töne Erkennen',
    'listening_now': 'Höre genau zu...',
    'perfect_release': 'Perfekt! Loslassen um abzuschließen 🎉',
    'tap_tone_heard': 'Tippe auf den Ton, den du gehört hast',
    'playing_tone_dots': 'Spielt ab...',
    'hear_tone_again': 'Ton nochmal hören',
    'exercise_completed': 'Übung abgeschlossen!',
    'great_recognized_tones': 'Großartig! Du hast alle Töne richtig erkannt.',
    'practice_again': 'Nochmal üben',
    'continue_to_sounds': 'Weiter zur Klangübung',
    'correct_release_continue': 'Richtig! Loslassen um fortzufahren',
    'play_tone_after': 'Spiele den Ton nach!',
    'total_played': 'Gesamt gespielt',
    'listen_carefully_dots': 'Höre genau zu...',
    'playing_dots': 'Spielt ab...',
    'replay_tone_btn': 'Ton wiederholen',
    'tap_heard_tone': 'Tippe auf den Ton, den du gehört hast',
    'left_hand': 'Linke Hand',
    'right_hand': 'Rechte Hand',
    'perfect_release_complete': 'Perfekt! Loslassen um abzuschließen 🎉',
    'exercise_completed_title': 'Übung abgeschlossen!',

    // Registration language selection
    'select_language': 'Sprache wählen',
    'preferred_language': 'Bevorzugte Sprache',
    'language_saved_to_account':
        'Spracheinstellung in deinem Konto gespeichert',

    // ============================================
    // GAME PAGES - Additional strings
    // ============================================
    'device_not_connected': 'Gerät nicht verbunden',
    'connect_to_play_game':
        'Bitte verbinde dein STEAMflow-Gerät, um dieses Spiel zu spielen.',
    'go_back': 'Zurück',
    'start_game': 'Spiel starten',
    'start_challenge': 'Challenge starten',
    'start_test': 'Test starten',
    'challenge_failed': 'Challenge gescheitert!',
    'times_up': 'Zeit abgelaufen!',
    'correct_hits': 'Richtige Treffer',
    'wrong_hits': 'Falsche Treffer',
    'hit_target_tones':
        'Treffe die Zieltöne in der richtigen Reihenfolge. Sei schnell für Bonuspunkte!',
    'hit_tones_fast':
        'Treffe die Zieltöne so schnell wie möglich! Du hast 30 Sekunden.',
    'watch_repeat_pattern':
        'Beobachte das Muster, dann wiederhole es, indem du deine Hände bewegst, um die gleichen Töne in der richtigen Reihenfolge zu spielen.',
    'level_reached': 'Level {level} erreicht',
    'level_complete': 'Level abgeschlossen!',
    'hit_tones_in_order': 'Treffe diese Töne in der Reihenfolge:',

    // ============================================
    // SETTINGS PAGE - Additional strings
    // ============================================
    'change_password': 'Passwort ändern',
    'change_grade': 'Klasse ändern',
    'grade_updated': 'Klasse erfolgreich aktualisiert',
    'failed_update_grade': 'Klasse konnte nicht aktualisiert werden',
    'current_password': 'Aktuelles Passwort',
    'new_password': 'Neues Passwort',
    'confirm_new_password': 'Neues Passwort bestätigen',
    'password_changed': 'Passwort erfolgreich geändert',
    'username_updated': 'Benutzername erfolgreich aktualisiert',
    'enter_new_username': 'Gib deinen neuen Benutzernamen ein',
    'username_cannot_empty': 'Benutzername darf nicht leer sein',
    'this_is_current_username': 'Das ist dein aktueller Benutzername',
    'username_at_least_3': 'Benutzername muss mindestens 3 Zeichen haben',
    'error_checking_username': 'Fehler beim Prüfen des Benutzernamens',
    'enter_current_password': 'Bitte gib dein aktuelles Passwort ein',
    'enter_new_password': 'Bitte gib ein neues Passwort ein',
    'passwords_not_match': 'Passwörter stimmen nicht überein',
    'enter_password_to_delete': 'Gib dein Passwort zur Bestätigung ein',
    'delete_account_warning':
        'Diese Aktion kann nicht rückgängig gemacht werden. Alle deine Daten werden dauerhaft gelöscht.',
    'change': 'Ändern',

    // Profile settings - Role-specific
    'school_organization': 'Schule / Organisation',
    'change_school': 'Schule ändern',
    'school_updated': 'Schule erfolgreich aktualisiert',
    'failed_update_school': 'Schule konnte nicht aktualisiert werden',
    'school_name_required': 'Schulname ist erforderlich',
    'school_name_too_short': 'Schulname muss mindestens 2 Zeichen haben',
    'not_set': 'Nicht festgelegt',
    'school': 'Schule',
    'grade_required': 'Klasse ist erforderlich',
    'enter_your_grade': 'Gib deine Klasse ein',
    'grade_class_example': 'z.B. 5A, Klasse 10, 7. Jahrgangsstufe',

    // My Class page
    'my_class': 'Meine Klasse',
    'class_management': 'Klassenverwaltung',
    'your_classes': 'Deine Klassen',
    'no_classes_yet': 'Noch keine Klassen',
    'create_class': 'Klasse erstellen',
    'join_class': 'Klasse beitreten',
    'class_code': 'Klassencode',
    'students': 'Schüler',
    'teacher': 'Lehrer',
    'class_info': 'Klasseninformationen',
    'class_settings': 'Klasseneinstellungen',
    'leave_class': 'Klasse verlassen',
    'leave_class_question': 'Klasse verlassen?',
    'leave_class_confirm': 'Möchtest du "{name}" wirklich verlassen?',
    'leave_class_warning':
        'Du verlierst den Zugang zu Klassenaufgaben und dein Fortschritt wird entfernt.',
    'left_class_success': 'Du hast die Klasse verlassen',
    'leave': 'Verlassen',
    'delete_class': 'Klasse löschen',
    'delete_class_confirm': 'Möchtest du "{name}" wirklich löschen?',
    'delete_class_question': 'Klasse löschen?',
    'delete_class_warning':
        'Dies entfernt alle Schüler, Aufgaben und Fortschrittsdaten. Diese Aktion kann nicht rückgängig gemacht werden.',
    'class_deleted_success': 'Klasse erfolgreich gelöscht',
    'remove_student_question': 'Schüler entfernen?',
    'remove_student_confirm':
        'Möchtest du {name} wirklich aus der Klasse entfernen?',
    'student_removed_success': 'Schüler aus der Klasse entfernt',
    'class_name': 'Klassenname',
    'class_description': 'Beschreibung (optional)',
    'create_class_success': 'Klasse erfolgreich erstellt',
    'join_class_success': 'Erfolgreich der Klasse beigetreten',
    'joining_class': 'Trete Klasse bei...',
    'invalid_class_code': 'Ungültiger oder inaktiver Klassencode',
    'already_in_class': 'Du bist bereits Mitglied dieser Klasse',
    'join_permission_error':
        'Beitritt zur Klasse nicht möglich. Bitte versuche es erneut.',
    'copy_class_code': 'Klassencode kopieren',
    'copy_code': 'Code kopieren',
    'code_copied': 'Code in Zwischenablage kopiert',
    'share_class_code': 'Klassencode teilen',
    'invite_students': 'Schüler einladen',
    'share_code_message': 'Tritt meiner Klasse bei mit dem Code: {code}',
    'share_code_or_add_students':
        'Teile den Klassencode oder füge Schüler direkt hinzu.',
    'no_students_yet': 'Noch keine Schüler beigetreten',
    'student_count': '{count} Schüler',
    'view_student_progress': 'Fortschritt anzeigen',
    'view_progress': 'Fortschritt anzeigen',
    'remove_student': 'Schüler entfernen',
    'remove': 'Entfernen',
    'create_your_first_class':
        'Erstelle deine erste Klasse, um mit Schülern zu starten.',
    'join_class_to_start':
        'Tritt einer Klasse mit einem Code von deinem Lehrer bei.',
    'joined_classes': 'Beigetretene Klassen',
    'unknown_class': 'Unbekannte Klasse',
    'create': 'Erstellen',
    'join': 'Beitreten',
    'joined': 'Beigetreten',
    'manage_your_classes': 'Verwalte deine Klassen und Schüler',
    'view_your_class': 'Schau dir deine Klasse und Aufgaben an',
    'more_options': 'Mehr Optionen',
    'student': 'Schüler',
    'assignments': 'Aufgaben',
    'classmates': 'Klassenkameraden',
    'my_progress': 'Mein Fortschritt',
    'subject': 'Fach',
    'no_assignments_yet': 'Noch keine Aufgaben',
    'create_assignments_for_students': 'Erstelle Aufgaben für deine Schüler.',
    'teacher_will_add_assignments':
        'Dein Lehrer wird hier Aufgaben hinzufügen.',
    'create_assignment': 'Aufgabe erstellen',
    'new': 'Neu',
    'no_progress_data': 'Noch keine Fortschrittsdaten',
    'add_students_to_see_progress':
        'Füge Schüler hinzu, um Fortschrittsdaten zu sehen.',
    'progress_not_available': 'Fortschrittsverfolgung kommt bald',
    'no_classmates_yet': 'Noch keine Klassenkameraden beigetreten',
    'progress_coming_soon':
        'Fortschrittsverfolgung kommt bald. Erledige Aufgaben, um deine Ergebnisse hier zu sehen.',
    'pending': 'Ausstehend',
    'add_student': 'Schüler hinzufügen',
    'add_students': 'Schüler hinzufügen',
    'send_invite': 'Einladung senden',
    'create_account_description':
        'Erstelle ein Benutzername/Passwort-Konto für den Schüler. Er kann später seine E-Mail hinzufügen.',
    'invite_description':
        'Sende eine Einladungs-E-Mail. Der Schüler nutzt diese, um sein Konto zu erstellen und deiner Klasse beizutreten.',
    'create_student_account': 'Schülerkonto erstellen',
    'send_invitation': 'Einladung senden',
    'student_account_created': 'Schülerkonto erstellt',
    'share_credentials': 'Teile diese Zugangsdaten mit dem Schüler:',
    'change_password_reminder':
        'Der Schüler sollte sein Passwort nach dem ersten Login ändern.',
    'credentials_copied': 'Zugangsdaten kopiert!',
    'invitation_sent': 'Einladung gesendet!',
    'username_email_in_use':
        'Dieser Benutzername oder diese E-Mail wird bereits verwendet',
    'add_student_error':
        'Schüler konnte nicht hinzugefügt werden. Bitte versuche es erneut.',
    'required': 'Erforderlich',
    'username_format_error':
        'Benutzername muss 3-20 Zeichen haben (Buchstaben, Zahlen, Unterstrich)',
    'email_invalid': 'Bitte gib eine gültige E-Mail ein',

    // Student invitation system
    'class_invitation': 'Klasseneinladung',
    'invited_by': 'Eingeladen von {name}',
    'decline': 'Ablehnen',
    'accept': 'Annehmen',
    'decline_invitation': 'Einladung ablehnen',
    'decline_invitation_confirm':
        'Bist du sicher, dass du die Einladung zur Klasse "{class}" ablehnen möchtest?',
    'joined_class_success':
        'Du bist der Klasse "{class}" erfolgreich beigetreten!',
    'invitation_accept_error':
        'Einladung konnte nicht angenommen werden. Bitte versuche es erneut.',
    'invitation_declined': 'Einladung abgelehnt',
    'invitation_decline_error':
        'Einladung konnte nicht abgelehnt werden. Bitte versuche es erneut.',
    'pending_invitations': 'Ausstehende Einladungen',
    'invite_existing': 'Bestehenden einladen',
    'invite_existing_description':
        'Suche nach Benutzername, um einen bestehenden Benutzer in deine Klasse einzuladen.',
    'search_by_username': 'Nach Benutzername suchen',
    'user_not_found': 'Benutzer nicht gefunden',
    'try_creating_account':
        'Versuche stattdessen ein Konto für ihn zu erstellen',
    'generated_username': 'Generierter Benutzername',
    'username_auto_generated': 'Benutzername wird automatisch generiert',
    'username_already_taken': 'Dieser Benutzername ist bereits vergeben',
    'invitation_already_pending':
        'Eine Einladung für diesen Benutzer ist bereits ausstehend',
    'user_already_in_class': 'Dieser Benutzer ist bereits in der Klasse',
    'invitation_sent_to_user': 'Einladung an {username} gesendet',
    'create_account_for_student': 'Konto für Schüler erstellen',
    'send_invitation_btn': 'Einladung senden',
    'temporary_password': 'Temporäres Passwort',
    'copy_credentials': 'Zugangsdaten kopieren',
    'password_change_required': 'Passwortänderung erforderlich',
    'password_change_message':
        'Du musst ein neues Passwort erstellen, bevor du fortfahren kannst.',
    'password_changed_success': 'Passwort erfolgreich geändert!',
    'password_change_error':
        'Passwort konnte nicht geändert werden. Bitte versuche es erneut.',
    'you': 'Du',
    'cannot_invite_yourself':
        'Du kannst dich nicht selbst in deine eigene Klasse einladen',
    'creating_student_account': 'Schülerkonto wird erstellt...',
    'account_created_successfully': 'Konto erfolgreich erstellt!',
    're_authenticating': 'Erneute Authentifizierung...',

    // Student onboarding flow
    'onboarding_welcome_setup': 'Willkommens-Einrichtung',
    'onboarding_welcome': 'Willkommen bei STEAMflow!',
    'onboarding_teacher_created_account':
        'Dein Lehrer hat ein Konto für dich erstellt. Lass uns es einrichten!',
    'onboarding_confirm_name': 'Bestätige deinen Namen',
    'onboarding_display_name': 'Anzeigename',
    'onboarding_your_full_name': 'Dein vollständiger Name',
    'onboarding_name_visible': 'Dieser Name ist für deinen Lehrer sichtbar.',
    'onboarding_name_required': 'Name ist erforderlich',
    'onboarding_create_password': 'Erstelle dein Passwort',
    'onboarding_replace_temp_password':
        'Ersetze dein temporäres Passwort durch ein sicheres.',
    'onboarding_new_password': 'Neues Passwort',
    'onboarding_confirm_password': 'Passwort bestätigen',
    'onboarding_password_requirements': 'Mindestens 6 Zeichen',
    'onboarding_choose_language': 'Wähle deine Sprache',
    'onboarding_language_change_later':
        'Du kannst dies später in den Einstellungen ändern.',
    'onboarding_confirm_username': 'Bestätige deinen Benutzernamen',
    'onboarding_username_for_login': 'Damit meldest du dich an.',
    'onboarding_username_requirements':
        'Nur Kleinbuchstaben, Zahlen, Punkte und Unterstriche',
    'onboarding_username_too_short':
        'Benutzername muss mindestens 3 Zeichen haben',
    'onboarding_username_taken': 'Dieser Benutzername ist bereits vergeben',
    'onboarding_almost_done': 'Fast fertig!',
    'onboarding_review_complete':
        'Überprüfe deine Daten und schließe die Einrichtung ab.',
    'onboarding_name': 'Name',
    'onboarding_joining_class': 'Tritt Klasse bei',
    'onboarding_teacher': 'Lehrer',
    'onboarding_complete_setup': 'Einrichtung abschließen',
    'onboarding_student': 'Schüler',

    // Teacher-created account registration
    'enter_teacher_credentials': 'Gib deine Anmeldedaten ein',
    'teacher_credentials_description':
        'Gib den Benutzernamen und das temporäre Passwort ein, das dein Lehrer dir gegeben hat.',
    'enter_credentials': 'Bitte gib Benutzername und Passwort ein',
    'verify_account': 'Konto verifizieren',
    'verifying': 'Überprüfung...',
    'verify_and_continue': 'Überprüfen & Weiter',
    'account_verified':
        'Konto verifiziert! Fahre fort, um dein Profil einzurichten.',
    'account_already_activated_use_login':
        'Dieses Konto wurde bereits aktiviert. Bitte benutze die Anmeldeseite.',
    'account_not_activated_use_register':
        'Dein Konto muss zuerst aktiviert werden. Bitte gehe zu Registrieren → Schüler → „Mein Lehrer hat mein Konto erstellt", um die Einrichtung abzuschließen.',
    'confirm_your_profile': 'Bestätige dein Profil',
    'confirm_profile_description':
        'Überprüfe und aktualisiere deinen Namen und Benutzernamen bei Bedarf.',
    'username_can_be_changed':
        'Du kannst dies später in den Einstellungen ändern',
    'next_choose_language': 'Als Nächstes wählst du deine bevorzugte Sprache.',
    'you_will_join_class': 'Du wirst der Klasse deines Lehrers beitreten',
    'joining_class_label': 'Tritt Klasse bei',

    // Teacher-created student accounts management
    'pending_activation': 'Ausstehende Aktivierung',
    'created_accounts': 'Erstellte Konten',
    'waiting_for_activation': 'Wartet auf Aktivierung',
    'teacher_created_account': 'Vom Lehrer erstelltes Konto',
    'credentials_visible_until_activated':
        'Zugangsdaten sichtbar bis zur Aktivierung',
    'delete_created_account_confirm':
        'Dieses Konto wird dauerhaft gelöscht. Der Schüler kann sich nicht mehr anmelden.',
    'leave_empty_auto_generate': 'Leer lassen zur automatischen Generierung',
    're_invite': 'Erneut einladen',
    'can_invite_again': 'Du kannst diesen Benutzer erneut einladen',
    'error_dismissing_invitation': 'Einladung konnte nicht verworfen werden',
    'declined_invitation': 'Abgelehnte Einladung',
    'declined_invitations': 'Abgelehnte Einladungen',
    'error_canceling_invitation': 'Einladung konnte nicht abgebrochen werden',
    'cancel_invitation': 'Einladung abbrechen',
    'new_password_optional': 'Neues Passwort (optional)',
    'password_reset_success': 'Passwort wurde zurückgesetzt',

    // Link email for teacher-created accounts
    'link_email': 'E-Mail verknüpfen',
    'link_email_desc':
        'Füge deine E-Mail-Adresse für die Kontowiederherstellung hinzu',
    'email_linked_success': 'E-Mail erfolgreich verknüpft',

    // ============================================
    // RECORDINGS PAGE - Date strings
    // ============================================
    'today': 'Heute',

    // ============================================
    // GAMES PAGE - Stats
    // ============================================
    'overall_stats': 'Gesamtstatistik',
    'leaderboard': 'Bestenliste',
    'top_players': 'Top-Spieler',
    'rank': 'Rang',
    'no_leaderboard_data': 'Noch keine Punkte. Sei der Erste!',
    'loading_leaderboard': 'Bestenliste wird geladen…',
    'best_label': 'Beste',
    'level_label': 'Lvl',

    // ============================================
    // SONG PAGES - Play & Tutorial modes
    // ============================================
    'play_mode_label': 'SPIELMODUS',
    'learn_mode_label': 'LERNMODUS',
    'change_mode': 'Modus wechseln',
    'how_it_works': 'So funktioniert\'s',
    'start_playing': 'Spielen starten',
    'active_tones': 'Aktive Töne',
    'progress': 'Fortschritt',
    'play_this_note': 'Spiele diese Note',
    'play_these_notes': 'Spiele diese Noten zusammen',
    'both_hands': 'Beide Hände!',
    'next_label': 'Nächste:',
    'see_note_next': 'Du siehst, welche Note als nächstes kommt',
    'play_notes_order': 'Spiele die Noten der Reihe nach in deinem Tempo',
    'see_performance_score': 'Sieh dein Ergebnis am Ende',
    'no_pressure_tip':
        'Kein Stress! Spiele in deinem eigenen Tempo und versuche, die richtigen Noten zu treffen.',
    'connect_device_to_start':
        'Bitte verbinde dein STEAMflow-Gerät zum Starten',
    'left_row': 'Links',
    'right_row': 'Rechts',
    'listen_note': 'Höre jede Note',
    'play_back': 'Dann spiele sie nach',
    'master_song': 'Wiederhole, bis du das Lied beherrschst',
    'app_plays_waits':
        'Die App spielt jede Note, dann wartet sie darauf, dass du sie nachspielst',
    'slow_mode': 'Langsamer Modus',
    'slow_mode_desc': 'Noten langsamer abspielen',
    'start_tutorial': 'Lernen starten',

    // ============================================
    // 404 / NOT FOUND PAGE
    // ============================================
    'page_not_found': 'Seite nicht gefunden',
    'page_not_found_desc':
        'Hoppla! Die Seite, die du suchst, existiert nicht oder wurde verschoben.',
    'go_to_home': 'Zur Startseite',

    // ============================================
    // DEVICE PICKER / BLUETOOTH WIDGETS
    // ============================================
    'scanning_for_devices': 'Suche nach Geräten in der Nähe...',
    'searching_for_devices': 'Suche nach Geräten...',
    'make_sure_bluetooth_enabled':
        'Stelle sicher, dass Bluetooth aktiviert ist',
    'signal_excellent': 'Ausgezeichnet',
    'signal_good': 'Gut',
    'signal_fair': 'Ausreichend',
    'signal_weak': 'Schwach',
    'bluetooth_not_available': 'Bluetooth nicht verfügbar',
    'bluetooth_not_available_browser':
        'Bluetooth ist in diesem Browser nicht verfügbar. Bitte verwende einen unterstützten Browser oder die native App.',
    'currently_using': 'Aktuell verwendet',

    // ============================================
    // RECORDING WIDGETS
    // ============================================
    'record_session': 'Sitzung aufnehmen',
    'tap_to_start_recording': 'Tippe, um deine Leistung aufzuzeichnen',

    // ============================================
    // AI ASSISTANT
    // ============================================
    'logout_confirmation': 'Abmelden',
    'logout_confirmation_message':
        'Bist du sicher, dass du dich abmelden möchtest?',
    'logout': 'Abmelden',
    'enter_username': 'Gib deinen Benutzernamen ein',
    'device_disconnected': 'Gerät getrennt',
    'sound_toggled': 'Toneinstellungen aktualisiert',

    // AI Personalization
    'ai_suggestions': 'KI-Vorschläge',
    'ai_learning_tips': 'Lerntipps',
    'ai_sensor_tips': 'Sensor-Tipps',
    'ai_generating_tips': 'Personalisierte Tipps werden erstellt...',
    'personalized_for_you': 'Personalisiert für dich',
    'sensor_too_close':
        'Hand ist sehr nah am Sensor - versuch etwas zurück zu gehen',
    'sensor_out_of_range': 'Hand ist außerhalb der Sensorreichweite',
    'sensor_move_closer': 'Versuch deine Hand näher an den Sensor zu bewegen',

    // ============================================
    // HARMONICS EXERCISE
    // ============================================
    'harmonics_title': 'Oberschwingungen',
    'harmonics_full_desc':
        'Lerne, wie Klang und Klangfarbe durch Oberschwingungen entstehen',

    // Dóri dialogue - Introduction
    'dori_harmonics_intro_1':
        'Willkommen! 🎵 Heute entdecken wir etwas Faszinierendes: wie verschiedene Instrumente ihren einzigartigen Klang erzeugen!',
    'dori_harmonics_intro_2':
        'Hast du dich schon mal gefragt, warum ein Klavier und eine Flöte unterschiedlich klingen, obwohl sie denselben Ton spielen? Lass es uns herausfinden!',

    // Dóri dialogue - Fundamental
    'dori_harmonics_fundamental_1':
        'Wenn du eine Saite zupfst, schwingt sie. Diese einfache Schwingung nennt man GRUNDSCHWINGUNG.',
    'dori_harmonics_fundamental_2':
        'Die ganze Saite schwingt hin und her - das bestimmt die TONHÖHE des Tons, den du hörst.',
    'dori_harmonics_fundamental_3':
        'Tippe, um die Grundschwingung zu hören! Das ist nur EINE Frequenz - ein reiner Ton. 🎵',

    // Dóri dialogue - Overtones
    'dori_harmonics_overtones_1':
        'Aber hier kommt die Magie: Saiten schwingen nicht nur auf eine Weise!',
    'dori_harmonics_overtones_2':
        'Sie schwingen auch in kleineren Abschnitten und erzeugen OBERSCHWINGUNGEN (oder Obertöne). Diese sind Vielfache der Grundfrequenz.',
    'dori_harmonics_overtones_3':
        'Die 2. Oberschwingung schwingt doppelt so schnell, die 3. dreimal so schnell, und so weiter! Diese ändern nicht die Tonhöhe - sie ändern die KLANGFARBE!',

    // Dóri dialogue - Spectrum (verbessert ohne dB)
    'dori_harmonics_spectrum_1':
        'Wir können Klang als Grafik darstellen! Die waagerechte Achse zeigt die FREQUENZ, die senkrechte Achse zeigt die INTENSITÄT (wie laut).',
    'dori_harmonics_spectrum_2':
        'Jeder Balken repräsentiert eine Oberschwingung. Je höher und heller der Balken, desto intensiver diese Frequenz. Das nennt man SPEKTRUM!',
    'dori_harmonics_spectrum_1_new':
        'Schau dir das Diagramm an! Die waagerechte Achse zeigt die FREQUENZ - die Grundfrequenz und ihre Vielfachen (z.B. 100 Hz, 200 Hz, 300 Hz...). Die senkrechte Achse zeigt die INTENSITÄT - wie stark jede Frequenz ist.',
    'dori_harmonics_spectrum_2_new':
        'Die Balken zeigen: Grundfrequenz, 1. Oberschwingung, 2. Oberschwingung, usw. Je höher der Balken, desto intensiver - und die Farben werden heller bei höherer Intensität!',

    // Achsenerklärungen
    'frequency_axis_explanation':
        'Waagerecht: Frequenz - Vielfache der Grundfrequenz (100 Hz, 200 Hz, 300 Hz...)',
    'intensity_axis_explanation':
        'Senkrecht: Intensität - je höher, desto lauter (hellere Farben = intensiver)',

    // Dóri dialogue - Instruments
    'dori_harmonics_instruments_1':
        'Verschiedene Instrumente haben verschiedene Oberschwingungsprofile - deshalb klingen sie einzigartig!',
    'dori_harmonics_instruments_2':
        'Ein Klavier hat viele starke Oberschwingungen, was es reich und voll klingen lässt. Eine Flöte hat hauptsächlich die Grundschwingung, was sie rein und klar klingen lässt.',
    'dori_harmonics_instruments_2_new':
        'Ein Klavier hat 8 Oberschwingungen mit Effekten wie Schwebung und Inharmonizität für seinen reichen Klang. Eine Flöte hat 5 Hauptoberschwingungen mit sanftem Atemgeräusch!',
    'dori_harmonics_instruments_3':
        'Tippe auf jedes Instrument, um den Unterschied zu HÖREN und zu SEHEN! 🎹🎵',
    'piano_effects_hint':
        'Klavier verwendet: Schwebung (+0,5 Hz), Inharmonizität, Attack-Sweep',
    'flute_effects_hint':
        'Flöte verwendet: Atemgeräusch, Bandpassfilter bei 2x Grundfrequenz',

    // Dóri dialogue - Effects
    'dori_harmonics_effects_1':
        'Um realistische Klänge zu erzeugen, brauchen wir mehr als nur Oberschwingungen! Spezielle EFFEKTE formen den Klangcharakter.',
    'dori_harmonics_effects_2':
        'Effekte wie Schwebung (leichtes Frequenzwackeln), Attack-Sweeps und Atemgeräusche lassen Instrumente echt klingen. Du lernst diese in der Übung zu benutzen!',

    // Dóri dialogue - Mixer
    'dori_harmonics_mixer_1':
        'Jetzt bist DU an der Reihe als Klangdesigner! 🎨',
    'dori_harmonics_mixer_2':
        "Du kannst die Intensität jeder Oberschwingung anpassen und Effekte ein-/ausschalten. Versuche, Klavier- oder Flötenklänge nachzubauen!",

    // Dóri dialogue - Exercise
    'dori_harmonics_exercise_start':
        'Benutze die Regler, um jede Oberschwingung anzupassen. Schalte Effekte ein/aus. Dann drücke auf Abspielen!',

    // UI Labels
    'fundamental_frequency': 'Grundfrequenz',
    'fundamental': 'Grundton',
    'harmonic': 'Oberschwingung',
    'harmonics': 'Oberschwingungen',
    'overtone': 'Oberschwingung',
    'timbre': 'Klangfarbe',
    'frequency_hz': 'Frequenz',
    'frequency': 'Frequenz',
    'intensity_db': 'Intensität',
    'intensity': 'Intensität',
    'spectrum': 'Spektrum',
    'piano': 'Klavier',
    'flute': 'Flöte',
    'play_instrument': 'Instrument abspielen',
    'harmonic_mixer': 'Oberschwingungsmixer',
    'adjust_harmonics': 'Oberschwingungen anpassen',
    'adjust_harmonics_instruction':
        'Passe die Regler an, um die Intensität jeder Oberschwingung zu ändern. Dann höre dir deinen einzigartigen Klang an!',
    'listen_to_your_sound': 'Höre deinen Klang',
    'playing': 'Wird abgespielt...',
    'listen': 'Anhören',
    'harmonics_completion_message':
        'Super! Du verstehst jetzt, wie Oberschwingungen und Effekte den einzigartigen Klang verschiedener Instrumente erzeugen. Die Mischung der Obertöne plus spezielle Effekte bestimmt die Klangfarbe!',

    // Spektrum-Beschriftungen
    'intensity_label': 'Intensität',
    'fundamental_short': 'Grund.',
    'overtone_short': 'Oberton',

    // Audio-Effekte
    'audio_effects': 'Audio-Effekte',
    'effect_beating': 'Schwebung',
    'effect_beating_desc':
        'Zwei Oszillatoren mit +0,5 Hz Versatz erzeugen ein leichtes Wackeln',
    'effect_inharmonicity': 'Inharmonizität',
    'effect_inharmonicity_desc':
        'Klaviersaiten-Steifigkeit verschiebt höhere Obertöne leicht nach oben',
    'effect_attack': 'Attack-Sweep',
    'effect_attack_desc':
        'Tiefpass-Filter-Sweep beim Notenstart (12000→3000 Hz)',
    'effect_breath': 'Atemgeräusch',
    'effect_breath_desc': 'Sanftes Luftgeräusch für Blasinstrumente wie Flöte',
    'effects_later_explanation':
        'Du kannst diese Effekte einzeln im Übungsteil ein- und ausschalten!',

    // Übungsmodi
    'exercise_intro': 'Einführung',
    'exercise_piano_task': 'Klavier-Aufgabe',
    'exercise_flute_task': 'Flöten-Aufgabe',
    'exercise_free_play': 'Freies Spiel',
    'exercise_creative': 'Kreativ',

    // Übungsinhalt
    'exercise_intro_title': 'So funktioniert es',
    'exercise_intro_content':
        'Passe die Oberschwingungsregler an und schalte Effekte ein/aus, um deinen Klang zu formen. Probiere die Voreinstellungen, um zu sehen, wie echte Instrumente eingestellt sind!',
    'piano_task_title': 'Klavierklang nachbauen',
    'piano_task_description':
        'Versuche, einen Klavierklang nachzubauen, ohne die Lösung anzuschauen. Passe die 8 Oberschwingungen an und aktiviere die richtigen Effekte!',
    'piano_task_hint':
        'Tipp: Klavier hat starke tiefe Oberschwingungen, die abklingen, plus Schwebung und Inharmonizität.',
    'flute_task_title': 'Flötenklang nachbauen',
    'flute_task_description':
        'Versuche, einen Flötenklang nachzubauen. Flöten sind einfacher - hauptsächlich Grundton mit wenigen Obertönen!',
    'flute_task_hint':
        'Tipp: Flöte hat einen sehr starken Grundton, schwache Obertöne und nutzt Atemgeräusch.',
    'free_play_title': 'Freies Experimentieren',
    'free_play_content':
        'Experimentiere frei! Passe beliebige Oberschwingungen und Effekte an, um deine eigenen einzigartigen Klänge zu erstellen.',
    'creative_task_title': 'Etwas Neues erschaffen',
    'creative_task_description':
        'Entwerfe einen komplett neuen Klang, der so nicht existiert! Sei kreativ und nimm deine Erfindung auf.',
    'creative_task_hint':
        'Probiere ungewöhnliche Kombinationen - wie klingt es, wenn nur ungerade Obertöne verstärkt werden?',

    // Stage-based exercise
    'free_play': 'Freies Spiel',
    'study_presets': 'Instrumentenklänge erkunden',
    'free_play_description':
        'Entdecke, wie Oberschwingungen Klänge formen! Probiere die Klavier- und Flöten-Voreinstellungen, um zu sehen, wie echte Instrumente Obertöne kombinieren. Wenn du bereit bist, gehe zu den Herausforderungen.',
    'piano_challenge_description':
        'Erstelle einen Klavierklang! Verschiebe die Regler, bis alle grün werden. Die Farbe zeigt, wie nah du am Ziel bist.',
    'flute_challenge_description':
        'Jetzt erstelle einen Flötenklang! Passe die Reglerpositionen an, um das harmonische Profil der Flöte nachzubilden.',
    'challenge_passed': 'Perfekt! Du hast den Klang getroffen!',
    'well_done': 'Gut gemacht! 🎉',
    'perfect': 'Perfekt',
    'accuracy_close': 'Nah dran',
    'getting_there': 'Fast',
    'adjust': 'Anpassen',
    'continue_to_piano_challenge': 'Weiter zur Klavier-Herausforderung',
    'continue_to_flute_challenge': 'Weiter zur Flöten-Herausforderung',
    'match_piano_to_continue': 'Klavier-Klang treffen zum Fortfahren',
    'match_flute_to_complete': 'Flöten-Klang treffen zum Abschließen',

    // Redesigned Exercise UI
    'explore_mode': 'Erkundungsmodus',
    'load_preset': 'Voreinstellung laden',
    'challenge': 'Herausforderung',
    'lesson': 'Lektion',
    'spectrum_view': 'Klangspektrum',

    // STEAMflow device mode
    'try_on_steamflow': 'Auf deinem STEAMflow ausprobieren',
    'steamflow_mode_description':
        'Spiele deine eigenen Oberschwingungen mit dem Gerät',
    'active_tone': 'AKTIVER TON',
    'connect_to_try_steamflow':
        'Verbinde dein STEAMflow-Gerät, um es auszuprobieren',

    // Buttons
    'preset_piano': 'Klavier-Voreinstellung',
    'preset_flute': 'Flöten-Voreinstellung',
    'show_solution': 'Lösung zeigen',

    // ============================================
    // SPEED OF SOUND EXERCISE
    // ============================================
    'speed_of_sound_title': 'Schallgeschwindigkeit',
    'speed_of_sound_full_desc':
        'Berechne Entfernungen mit Blitz, Donner und der Schallgeschwindigkeitsformel',

    // Dóri dialogue - Introduction
    'dori_speed_intro_1':
        'Stell dir vor, du stehst draußen und beobachtest ein Gewitter.',
    'dori_speed_intro_2': 'Plötzlich siehst du einen Blitz am Himmel!',
    'dori_speed_lightning_1':
        'In genau diesem Moment entsteht auch der Donner.',
    'dori_speed_lightning_2':
        'Aber du hörst ihn nicht sofort – sondern erst ein paar Sekunden später.',
    'dori_speed_lightning_3': 'Woran liegt das?',
    'dori_speed_lightvsound_1':
        'Der Blitz ist Licht – und Licht ist extrem schnell.\nSo schnell, dass du ihn praktisch sofort siehst.',
    'dori_speed_lightvsound_2':
        'Der Donner ist Schall – und Schall ist viel langsamer.\nEr braucht Zeit, um dich zu erreichen.',
    'dori_speed_explain_1':
        'Schall bewegt sich mit etwa 340 Metern pro Sekunde durch die Luft.',
    'dori_speed_explain_2':
        'Das ist ziemlich schnell – aber viel langsamer als Licht!',
    'dori_speed_explain_3':
        'Diese Geschwindigkeit nennen wir die Schallgeschwindigkeit.',
    'dori_speed_formula_1': 'Mit der Formel v = s / t können wir rechnen.',
    'dori_speed_formula_2':
        'v steht für Geschwindigkeit (velocity)\ns steht für Strecke (space)\nt steht für Zeit (time)',
    'dori_speed_formula_3':
        'Wenn wir zwei Werte kennen, können wir den dritten berechnen!',
    'dori_speed_exercise_start':
        'Jetzt probieren wir es aus! Das Gewitter ist {distance} km entfernt.',

    // Exercise UI
    'speed_of_sound_label': 'Schallgeschwindigkeit',
    'speed_of_sound_value': 'v = 340 m/s',
    'the_formula': 'Die Formel',
    'velocity_equals': 'Geschwindigkeit = Strecke / Zeit',
    'storm_distance': 'Gewitter-Entfernung',
    'distance_label': 'Strecke',
    'time_label': 'Zeit',
    'dori_explains': 'Dóri erklärt:',
    'start_countdown': 'Countdown starten',
    'hand_placed_test': 'Hand platziert (Test)',
    'estimation_instruction':
        'Gleich siehst du einen Blitz auf dem Bildschirm.\n\nWenn du glaubst, dass der Donner bei dir angekommen ist, lege deine Hand irgendwo auf das Instrument.',
    'get_ready': 'Mach dich bereit...',
    'lightning_now':
        '⚡ BLITZ! Jetzt zählt die Zeit...\n\nLege deine Hand auf das Instrument, wenn du den Donner hören würdest!',
    'time_stopped':
        '🎉 Zeit gestoppt!\n\nDeine Schätzung: {time} Sekunden.\n\nOb das richtig war, erfährst du am Ende!',
    'unit_conversion_instruction':
        'Um mit der Formel v = s/t zu rechnen, brauchst du die Strecke in Metern.\n\nWandle die Entfernung um!',
    'formula_understanding_question': 'Warum benutzen wir diese Formel?',
    'formula_option_a':
        'A: Die Formel wird benutzt, weil man Geschwindigkeit immer auswendig wissen muss.',
    'formula_option_b':
        'B: Die Formel zeigt, wie viel Strecke in einer Zeit zurückgelegt wird, und hilft uns, aus zwei bekannten Größen die dritte zu berechnen.',
    'formula_option_c': 'C: Die Formel wird nur bei Gewittern benutzt.',
    'formula_option_d':
        'D: Die Formel ist so aufgebaut, weil Zeit immer wichtiger ist als Strecke.',
    'time_formula_instruction':
        'Wir kennen die Strecke s und die Geschwindigkeit v.\n\nJetzt müssen wir die Formel nach t (Zeit) umstellen.',
    'rearrangement_help': 'Hilfe zur Umstellung',
    'step_1_multiply': 'Schritt 1: Beide Seiten mit t multiplizieren',
    'step_1_content':
        'v · t = (s/t) · t\n\nRechts kürzt sich das t:\nv · t = s',
    'step_2_solve': 'Schritt 2: Nach t auflösen',
    'step_2_content':
        'Das t wird noch mit v multipliziert.\nUm das rückgängig zu machen, teile durch v:\n\nt = s / v',
    'time_calculation_instruction':
        'Du hast die umgestellte Formel: t = s / v\n\nBerechne jetzt die Zeit t.\nRunde auf 2 Nachkommastellen.',
    'distance_formula_instruction':
        'Jetzt üben wir die Umstellung nach der Strecke s.',
    'distance_calculation_situation':
        'Jetzt eine neue Situation:\n\nDu hörst den Donner 6 Sekunden nach dem Blitz.\nWie weit ist das Gewitter entfernt?',
    'comparison_instruction':
        'Jetzt vergleichen wir deine Schätzung mit der Berechnung!',
    'your_estimate': 'Deine Schätzung:',
    'calculated_time': 'Berechnete Zeit:',
    'calculate_difference': 'Berechne den Unterschied:',
    'check': 'Prüfen',
    'starting_formula': 'Ausgangsformel',
    'insert_values': 'Setze die Werte ein und rechne',
    'speed_exercise_complete_title': 'Übung abgeschlossen!',
    'speed_exercise_complete_message':
        'Du hast gelernt, wie man mit der Schallgeschwindigkeit Entfernungen und Zeiten berechnet.',
    'memory_tip': '💡 Merksatz',
    'memory_tip_content': 'Blitz sieht man fast sofort – Donner braucht Zeit.',
    'try_again_btn': 'Nochmal',
    'finished_btn': 'Fertig',
    'correct_feedback': 'Richtig!',
    'incorrect_feedback': 'Das stimmt noch nicht ganz.',
    'check_calculation': 'Überprüfe deine Rechnung.',
    'please_enter_number': 'Bitte gib eine Zahl ein.',
    'excellent_estimate':
        '🟢 Ausgezeichnet!\nDeine Schätzung war sehr genau!\nAbweichung: nur {seconds} Sekunden.',
    'good_estimate':
        '🟡 Gut gemacht!\nDeine Schätzung war realistisch.\nAbweichung: {seconds} Sekunden.',
    'off_estimate':
        '🔴 Deine Schätzung lag etwas daneben.\nAbweichung: {seconds} Sekunden.\nMit der Formel kannst du es genauer berechnen!',
    'next_step': 'Nächster Schritt →',
    'show_help': 'Hilfe anzeigen',

    // Distance formula help steps
    'distance_help_step_1_title': 'Schritt 1: Was stört?',
    'distance_help_step_1_content':
        'Das t steht im Nenner.\nAlso: Bruch auflösen.\n\n👉 Beide Seiten mit t multiplizieren:\nv · t = (s/t) · t',
    'distance_help_step_2_title': 'Schritt 2: Kürzen',
    'distance_help_step_2_content': 'Rechts kürzt sich das t:\n\nv · t = s',
    'distance_help_step_3_title': 'Schritt 3: Aufschreiben',
    'distance_help_step_3_content': 's = v · t\n\n✅ Fertig!',

    // Feedback messages for speed of sound exercise
    'unit_correct': 'Richtig! {km} km = {m} m',
    'unit_wrong':
        'Noch nicht ganz. Denke daran:\n1 km = 1000 m\n\nAlso: {km} km × 1000 = ?',
    'formula_correct':
        'Genau richtig! Die Formel zeigt den Zusammenhang zwischen Strecke, Zeit und Geschwindigkeit.',
    'formula_wrong':
        'Das stimmt nicht ganz. Überlege: Was sagt uns die Formel v = s/t?',
    'time_formula_correct': 'Sehr gut! t = s/v ist die richtige Umstellung.',
    'time_formula_wrong':
        'Das ist noch nicht richtig. Nutze die Hilfe (?) wenn du nicht weiterkommst.',
    'time_calc_correct': 'Richtig! t ≈ {time} s',
    'time_calc_wrong':
        'Überprüfe deine Rechnung.\nt = s/v = {distance} m / 340 m/s = ?',
    'distance_formula_correct': 'Richtig! s = v · t',
    'distance_formula_wrong':
        'Das ist noch nicht richtig. Nutze die Hilfe (?) wenn du nicht weiterkommst.',
    'distance_calc_correct':
        'Richtig! s = 340 m/s × 6 s = {distance} m\nDas sind etwa {km} km.',
    'distance_calc_wrong':
        'Überprüfe deine Rechnung.\ns = v · t = 340 m/s × 6 s = ?',
    'comparison_correct_close':
        '🟢 Ausgezeichnet!\nDeine Schätzung war sehr genau!\nAbweichung: nur {delta} Sekunden.',
    'comparison_off':
        '🔴 Deine Schätzung lag etwas daneben.\nAbweichung: {delta} Sekunden.\nMit der Formel kannst du es genauer berechnen!',
    'comparison_check_wrong':
        'Überprüfe deine Rechnung.\nΔt = |{estimate} - {actual}| = ?',

    // ============================================
    // OBERSTUFE INTRO
    // ============================================
    'oberstufe_intro':
        'Erkunde fortgeschrittene akustische Phänomene und vertiefe dein Verständnis von Schall',

    // ============================================
    // SCHWEBUNG (BEAT) EXERCISE
    // ============================================
    'beat_title': 'Schwebung',
    'beat_description':
        'Lerne, wie zwei ähnliche Frequenzen durch Wellenüberlagerung pulsierende Beats erzeugen',
    'beat_full_desc':
        'Lerne, wie zwei ähnliche Frequenzen das faszinierende Schwebungsphänomen erzeugen',

    // Dóri dialogue - Introduction
    'dori_beat_intro_1':
        'Willkommen in der Welt der Schwebungen! 🎵 Hast du schon einmal einen seltsamen pulsierenden Klang gehört, wenn zwei Instrumente fast den gleichen Ton spielen?',
    'dori_beat_intro_2':
        'Das nennt man SCHWEBUNG - und heute entdecken wir die Physik hinter diesem faszinierenden Phänomen!',

    // Dóri dialogue - Concept
    'dori_beat_concept_1':
        'Wenn zwei Schallwellen leicht unterschiedliche Frequenzen haben, INTERFERIEREN sie miteinander.',
    'dori_beat_concept_2':
        'Manchmal addieren sich die Wellen (lauter), manchmal löschen sie sich aus (leiser). Das erzeugt einen pulsierenden Effekt!',
    'dori_beat_concept_3':
        'Die Schwebung, die du hörst, hat eine Frequenz gleich der DIFFERENZ zwischen den beiden ursprünglichen Frequenzen.',

    // Dóri dialogue - Math
    'dori_beat_math_1': 'Hier ist die einfache Formel: f_Schwebung = |f₁ - f₂|',
    'dori_beat_math_2':
        'Zum Beispiel: 440 Hz und 442 Hz erzeugen eine Schwebung von 2 Hz - das bedeutet 2 Pulse pro Sekunde!',

    // Dóri dialogue - Examples
    'dori_beat_examples_1':
        'Musiker nutzen Schwebungen zum Stimmen ihrer Instrumente! Wenn die Schwebung verschwindet, sind die Töne perfekt gestimmt.',
    'dori_beat_examples_2':
        'Klavierstimmer hören auf Schwebungen zwischen Saiten, um sicherzustellen, dass jeder Ton rein klingt.',

    // Dóri dialogue - Exercise intro
    'dori_beat_exercise_intro_1':
        'Jetzt bist du dran, Schwebungen zu erkunden! 🎨',
    'dori_beat_exercise_intro_2':
        'Stelle zwei Frequenzen ein und höre das entstehende Schwebungsmuster.',

    // Dóri dialogue - Exercise
    'dori_beat_exercise_start':
        'Benutze die Regler, um die zwei Frequenzen einzustellen. Beobachte die Wellenvisualisierung und höre die Schwebung!',

    // Placeholders for animations
    'beat_waves_placeholder': 'Schwebungswellen-Visualisierung',
    'beat_formula_placeholder': 'Schwebungsfrequenz-Formel',
    'beat_examples_placeholder': 'Anwendungen in der Praxis',
    'beat_preview_placeholder': 'Probiere es selbst',

    // Example cards
    'piano_tuning': 'Klavierstimmung',
    'piano_tuning_desc':
        'Stimmer hören auf Schwebungen, um Saitenfrequenzen abzugleichen',
    'guitar_tuning': 'Gitarrenstimmung',
    'guitar_tuning_desc':
        'Nutze Schwebungen, um Saiten gegeneinander zu stimmen',

    // Exercise UI
    'beat_exercise_instruction':
        'Stelle die zwei Frequenzregler ein und beobachte, wie sich das Schwebungsmuster ändert. Wenn die Frequenzen übereinstimmen, verschwindet die Schwebung!',

    // Completion
    'beat_completion_title': 'Ausgezeichnete Arbeit! 🎉',
    'beat_completion_message':
        'Du verstehst jetzt, wie Schwebungsfrequenzen funktionieren! Merke dir: Die Schwebungsfrequenz entspricht der Differenz zwischen zwei Tonfrequenzen. Dieses Prinzip wird von Musikern weltweit zum Stimmen ihrer Instrumente verwendet.',

    // Beat Exercise UI - Phase titles
    'beat_phase_try': 'Ausprobieren',
    'beat_phase_experiment': 'Experimentieren',
    'beat_phase_quiz': 'Quiz',
    'beat_phase_explanation': 'Erklärung',
    'beat_phase_analysis': 'Analyse',
    'beat_phase_physics': 'Physik',
    'beat_phase_math': 'Mathematik',
    'beat_phase_applications': 'Anwendungen',
    'beat_phase_summary': 'Zusammenfassung',

    // Beat Exercise - Dóri instructions per phase
    'beat_dori_phase0':
        'In dieser Aufgabe lernst du über die Schwebung – ein faszinierendes akustisches Phänomen! Auf dem Instrument sind leicht unterschiedliche Frequenzen dargestellt, die auf beiden Seiten gleich angeordnet sind. Platziere deine Hände auf den markierten Bereichen. Je weiter nach außen von der Mitte des Instruments du deine Hände platzierst, desto höher werden die Frequenzen – und das symmetrisch auf beiden Seiten!',
    'beat_dori_phase1':
        'Was passiert, wenn beide Hände auf der gleichen Frequenz liegen? Was wenn auf verschiedenen?',
    'beat_dori_phase2': 'Beantworte die Frage basierend auf deinen Beobachtungen.',
    'beat_dori_phase3': 'Das Phänomen, das du gehört hast, nennt sich Schwebung.',
    'beat_dori_phase4': 'Beobachte die Graphen während du spielst!',
    'beat_dori_phase5':
        'Hier erfährst du die physikalischen Grundlagen der Schwebung.',
    'beat_dori_phase6': 'Jetzt schauen wir uns die Mathematik dahinter an.',
    'beat_dori_phase7': 'Die Schwebung hat viele praktische Anwendungen!',
    'beat_dori_phase8': 'Hier ist eine kurze Zusammenfassung dessen, was du gelernt hast.',

    // Beat Exercise - Experiment tips
    'beat_tip_same_freq': 'Gleiche Frequenz: Beide Hände auf z.B. 440 Hz',
    'beat_tip_diff_freq': 'Verschiedene: z.B. links 440 Hz, rechts 442 Hz',
    'beat_tip_listen': 'Höre genau hin: Was ändert sich?',

    // Beat Exercise - Quiz
    'beat_quiz_intro': 'Zwei Töne mit den Frequenzen',
    'beat_quiz_question':
        'werden gleichzeitig gespielt.\n\nMan hört einen gleichbleibenden Ton, dessen Lautstärke periodisch lauter und leiser wird.\n\nWelche Aussage beschreibt dieses Phänomen korrekt?',
    'beat_quiz_option_a':
        'A) Die Tonhöhe ändert sich periodisch, weil sich die Frequenz der Schallquelle ständig verändert.',
    'beat_quiz_option_b':
        'B) Die Lautstärke ändert sich periodisch, weil sich zwei nahezu gleichfrequente Sinusschwingungen überlagern.',
    'beat_quiz_option_c':
        'C) Es entsteht ein zusätzlicher dritter Ton mit der Frequenz f = |f₂ − f₁|, der hörbar ist.',
    'beat_quiz_option_d':
        'D) Die Lautstärkeschwankung entsteht durch eine ungleichmäßige Energieabgabe des Instruments.',

    // Beat Exercise - Explanation
    'beat_explanation_main':
        'Wenn zwei Töne mit fast gleicher Frequenz gleichzeitig erklingen, überlagern sich ihre Schwingungen.',
    'beat_pitch': 'Tonhöhe',
    'beat_pitch_stays': 'bleibt gleich',
    'beat_loudness': 'Lautstärke',
    'beat_loudness_pulses': 'pulsiert',
    'beat_frequency_label': 'Schwebungsfrequenz',

    // Beat Exercise - Physics
    'beat_physics_title': 'Physikalische Grundlagen',
    'beat_what_is': 'Was ist Schwebung?',
    'beat_what_is_desc':
        'Schwebung ist ein Interferenzphänomen, das auftritt, wenn zwei Schallwellen mit leicht unterschiedlichen Frequenzen überlagert werden. Das Ergebnis ist ein Ton, dessen Lautstärke periodisch zu- und abnimmt.',
    'beat_superposition': 'Superpositionsprinzip',
    'beat_superposition_desc':
        'Wenn zwei Wellen aufeinandertreffen, addieren sich ihre Auslenkungen. Bei gleicher Phasenlage verstärken sie sich (konstruktive Interferenz), bei entgegengesetzter Phasenlage löschen sie sich aus (destruktive Interferenz).',
    'beat_interference_intro':
        'Bei der Schwebung wechseln sich konstruktive und destruktive Interferenz periodisch ab:',
    'beat_constructive': 'Konstruktiv',
    'beat_constructive_desc': 'Wellen in Phase\n→ Verstärkung\n→ LAUT',
    'beat_destructive': 'Destruktiv',
    'beat_destructive_desc': 'Wellen gegenphasig\n→ Auslöschung\n→ LEISE',
    'beat_freq_formula_desc':
        'Die Frequenz, mit der die Lautstärke pulsiert, nennt man Schwebungsfrequenz. Sie entspricht dem Betrag der Differenz der beiden Ausgangsfrequenzen:\n\nf_Schwebung = |f₂ − f₁|',
    'beat_example': 'Beispiel',
    'beat_example_calc':
        'Zwei Töne mit f₁ = 440 Hz und f₂ = 442 Hz:\n\nf_Schwebung = |442 − 440| = 2 Hz\n\n→ Die Lautstärke pulsiert 2 mal pro Sekunde.',

    // Beat Exercise - Math
    'beat_math_title': 'Die Mathematik',
    'beat_math_step1': '1. Zwei Sinuswellen überlagern sich:',
    'beat_math_quiz1_instruction': '👆 Klicke auf die richtige Antwort:',
    'beat_math_quiz1_question': 'Was passiert, wenn wir y₁ + y₂ addieren?',
    'beat_math_quiz1_opt1': 'Die Wellen verstärken sich immer',
    'beat_math_quiz1_opt2': 'Die Lautstärke pulsiert',
    'beat_math_quiz1_opt3': 'Die Frequenz verdoppelt sich',
    'beat_math_quiz1_correct':
        'Genau! Durch die Überlagerung entsteht eine pulsierende Lautstärke.',
    'beat_math_step2': '2. Die resultierende Schwebung:',
    'beat_math_step2_observe':
        'Beobachte, wie sich die Amplitude periodisch ändert:',
    'beat_envelope_label': 'Die weiße Hüllkurve zeigt die Lautstärke',
    'beat_math_quiz2_instruction': '👆 Wähle die richtige Antwort:',
    'beat_math_quiz2_question': 'Was zeigt die Hüllkurve (weiße Linie)?',
    'beat_math_quiz2_opt1': 'Die Tonhöhe',
    'beat_math_quiz2_opt2': 'Die Lautstärke',
    'beat_math_quiz2_opt3': 'Die Wellenlänge',
    'beat_math_quiz2_correct':
        'Richtig! Die Hüllkurve zeigt, wie laut der Ton zu jedem Zeitpunkt ist.',
    'beat_formula_title': '🎯 Die Schwebungsformel',
    'beat_calc_instruction': '👆 Berechne und klicke auf das Ergebnis:',
    'beat_calc_question':
        'Wie groß ist die Schwebungsfrequenz bei f₁ = 436 Hz und f₂ = 444 Hz?',
    'beat_calc_correct':
        'Super! |444 − 436| = 8 Hz\n→ Du hörst 8 Lautstärke-Pulse pro Sekunde.',
    'beat_calc_your_turn': 'Jetzt du! Rechne selbst:',
    'beat_pulses_per_second': 'Lautstärke-Pulse pro Sekunde',

    // Beat Exercise - Applications
    'beat_applications_title': 'Praktische Anwendungen',
    'beat_app_tuning_title': 'Stimmen von Musikinstrumenten',
    'beat_app_tuning_desc':
        'Klavierstimmer nutzen die Schwebung, um Saiten präzise zu stimmen. Wenn zwei Töne fast gleich sind, hört man eine langsame Schwebung. Je näher die Frequenzen, desto langsamer die Schwebung – bei perfekter Übereinstimmung verschwindet sie.',
    'beat_app_tuning_example':
        'Beispiel: Stimmgabel (440 Hz) + Klaviersaite → Schwebung zeigt die Verstimmung an',
    'beat_app_digital_title': 'Elektronische Stimmgeräte',
    'beat_app_digital_desc':
        'Digitale Stimmgeräte messen die Schwebungsfrequenz zwischen dem gespielten Ton und der Referenzfrequenz. Die Anzeige zeigt, ob der Ton zu hoch oder zu tief ist.',
    'beat_app_digital_example': 'Ziel: Schwebungsfrequenz → 0 Hz',
    'beat_app_theremin_title': 'Theremin (Elektronisches Instrument)',
    'beat_app_theremin_desc':
        'Das Theremin erzeugt Töne durch Schwebung zweier Hochfrequenz-Oszillatoren. Die Hand des Spielers verändert die Kapazität und damit eine Frequenz – die Schwebung wird in den hörbaren Bereich heruntergemischt.',
    'beat_app_theremin_example': 'Funktionsprinzip: Heterodynverfahren',
    'beat_app_medical_title': 'Doppler-Ultraschall (Medizin)',
    'beat_app_medical_desc':
        'In der medizinischen Diagnostik wird die Schwebung zwischen gesendetem und reflektiertem Ultraschall genutzt, um Blutflussgeschwindigkeiten zu messen.',
    'beat_app_medical_example':
        'Die Frequenzverschiebung durch bewegtes Blut erzeugt eine messbare Schwebung',
    'beat_app_binaural_title': 'Binaurale Beats',
    'beat_app_binaural_desc':
        'Wenn jedem Ohr ein leicht unterschiedlicher Ton präsentiert wird, nimmt das Gehirn eine Schwebung wahr, obwohl physikalisch keine Überlagerung stattfindet. Dies wird für Entspannungs- und Meditationsanwendungen genutzt.',
    'beat_app_binaural_example':
        'Links: 400 Hz, Rechts: 410 Hz → Wahrgenommen: 10 Hz "Beat"',

    // Beat Exercise - Summary
    'beat_summary_title': 'Zusammenfassung',
    'beat_summary_content':
        '• Schwebung entsteht durch Überlagerung zweier Wellen mit ähnlicher Frequenz\n\n• Die Schwebungsfrequenz ist f_Schw = |f₂ − f₁|\n\n• Die gehörte Tonhöhe entspricht dem Mittelwert (f₁ + f₂) / 2\n\n• Anwendungen: Instrumentenstimmung, Elektronik, Medizin',

    // Beat Exercise - Completion
    'beat_excellent': 'Hervorragend!',
    'beat_you_understand':
        'Du verstehst jetzt das Phänomen der Schwebung!',

    // Beat Exercise - Navigation
    'beat_back': 'Zurück',
    'beat_continue': 'Weiter',
    'beat_finish': 'Abschließen',

    // Beat Exercise - BLE
    'beat_connect_instrument': 'Verbinde das STEAMflow Instrument',
    'beat_ble_required_title': 'STEAMflow-Verbindung erforderlich',
    'beat_ble_required_desc': 'Diese Übung benötigt ein verbundenes STEAMflow-Gerät, um Töne mit deinen Händen zu spielen. Bitte verbinde dein Gerät, um fortzufahren.',
    'beat_ble_connect_btn': 'STEAMflow verbinden',
    'beat_ble_required_hint': 'Die Übung wird automatisch fortgesetzt, sobald die Verbindung hergestellt ist.',

    // Beat Exercise - Direction labels
    'beat_left': 'Links',
    'beat_right': 'Rechts',
  };

  static const Map<String, String> _hungarianTranslations = {
    // ============================================
    // GENERAL / COMMON
    // ============================================
    'app_name': 'STEAMflow',
    'back': 'Vissza',
    'cancel': 'Mégse',
    'save': 'Mentés',
    'delete': 'Törlés',
    'confirm': 'Megerősítés',
    'ok': 'OK',
    'yes': 'Igen',
    'no': 'Nem',
    'error': 'Hiba',
    'success': 'Sikeres',
    'loading': 'Betöltés...',
    'retry': 'Újra',
    'close': 'Bezárás',
    'done': 'Kész',
    'next': 'Következő',
    'skip': 'Kihagyás',
    'continue': 'Folytatás',
    'get_started': 'Kezdés',
    'login_create_account': 'Bejelentkezés / Fiók létrehozása',
    'continue_as_guest': 'Folytatás vendégként',
    'log_in': 'Bejelentkezés',
    'register': 'Regisztráció',
    'language': 'Nyelv',
    'start_exploring': 'Felfedezés indítása',
    'experiment_with_sound':
        'Kísérletezz hanggal, mozgással és valódi tudománnyal.',
    'meet_dori': 'Ismerd meg Dórit',
    'connect_your_instrument': 'Csatlakoztasd a hangszered',
    'control_sound_with_movement': 'Irányítsd a hangot mozgással',
    'learn_with_short_missions': 'Tanulj rövid küldetésekkel',

    // Onboarding slide titles
    'meet_your_ai_guide': 'Ismerd meg az AI segítőd',
    'connect_your_device': 'Csatlakoztasd az eszközöd',
    'control_with_movement': 'Irányíts mozgással',
    'learn_by_doing': 'Tanulj cselekvéssel',

    // Dóri AI assistant messages
    'dori_intro_message':
        "Szia, Dóri vagyok — a személyes AI asszisztensed! 👋 Mindig itt vagyok, ha segítségre van szükséged a hang, a fizika vagy a STEAMflow használatának megértésében. Csak koppints a 'Kérdezd Dórit' gombra!",
    'dori_connect_message':
        "Csatlakoztassuk a STEAMflow hangszeredet Bluetooth-on keresztül. Amint csatlakoztatva van, a kezeiddel irányíthatod a hangot! Ha bármilyen problémába ütközöl, itt vagyok, hogy segítsek.",
    'dori_control_message':
        "Itt történik a varázslat! Mozgasd a kezed közelebb vagy távolabb az érzékelőtől a hangmagasság és hangerő változtatásához. Olyan, mintha a saját zenekarodat vezényelnéd fizikával!",
    'dori_learn_message':
        "A Tanulás részben izgalmas küldetéseket teljesíthetsz: jósold meg mi fog történni, teszteld le, figyeld meg az eredményeket és magyarázd el mit fedeztél fel. A tudomány szórakoztatóvá válik!",

    // Slide subtitles
    'slide1_subtitle': 'A személyes tanulótársad',
    'slide2_subtitle': 'Vezeték nélküli Bluetooth kapcsolat',
    'slide3_subtitle': 'Változtasd a mozgást zenévé',
    'slide4_subtitle': 'Fedezz fel, kísérletezz, tanulj',

    // Additional onboarding keys
    'your_ai_assistant': 'Az AI Asszisztensed',
    'dori_welcome_message':
        "Szia! 👋 Dóri vagyok, a személyes AI tanulótársad. Azért vagyok itt, hogy végigvezesselek a hang, a zene és a fizika lenyűgöző világán. Kérdezz bármit, bármikor!",
    'sound': 'Hang',
    'physics': 'Fizika',
    'tech': 'Tech',

    'refresh': 'Frissítés',
    'replay_note': 'Hang újrajátszása',
    'failed_update_username':
        'Nem sikerült frissíteni a felhasználónevet. Kérjük, próbálja újra.',
    'failed_change_password':
        'Nem sikerült megváltoztatni a jelszót. Kérjük, próbálja újra.',
    'failed_delete_account':
        'Nem sikerült törölni a fiókot. Kérjük, próbálja újra.',
    'search': 'Keresés',
    'settings': 'Beállítások',
    'version': 'Verzió',

    // ============================================
    // NAVIGATION
    // ============================================
    'nav_home': 'Főoldal',
    'nav_control': 'Játék',
    'nav_learn': 'Tanulás',
    'nav_settings': 'Beállítások',
    'nav_class': 'Osztály',

    // ============================================
    // HOME PAGE
    // ============================================
    'hello': 'Szia',
    'good_morning': 'Jó reggelt',
    'good_afternoon': 'Jó napot',
    'good_evening': 'Jó estét',
    'welcome_to_steamflow': 'Üdvözöl a STEAMflow',
    'ready_to_explore': 'Készen állsz a felfedezésre?',
    'lets_get_started': 'Kezdjük el',
    'explore': 'Felfedezés',
    'steamflow_device': 'STEAMflow Eszköz',
    'connected_to_steamflow': 'Csatlakozva a STEAMflow-hoz.',
    'scanning_for_steamflow': 'STEAMflow keresése...',
    'connecting': 'Csatlakozás...',
    'turn_on_bluetooth': 'Kérjük, kapcsold be a Bluetooth-t.',
    'could_not_connect_tap_retry':
        'Nem sikerült csatlakozni. Koppints az újrapróbáláshoz.',
    'tap_to_connect': 'Koppints a STEAMflow csatlakoztatásához.',
    'your_device': 'Az Eszközöd',
    'connect_to_play': 'Csatlakozz a játékhoz',
    'explore_description': 'Irányítás és Tanulás a STEAMflow-val',
    'your_learning': 'A Tanulásod',

    // Explore cards
    'control_title': 'Játék',
    'control_subtitle': 'Zenélj és kísérletezz',
    'learn_title': 'Tanulás',
    'learn_subtitle': 'Gyakorlatok és játékok',
    'games_title': 'Játékok',
    'games_subtitle': 'Kihívás magadnak',
    'songs_title': 'Dalok',
    'songs_subtitle': 'Zenélj',

    // Sign in prompt
    'sign_in_to_save': 'Jelentkezz be a mentéshez',
    'sign_in_benefit': 'Kövesd nyomon a tanulási utadat minden eszközön',
    'sign_in': 'Bejelentkezés',
    'create_account': 'Fiók létrehozása',
    'guest_mode': 'Folytatás vendégként',

    // Registration flow
    'step_email': '1. lépés: E-mail cím',
    'step_password': '2. lépés: Jelszó létrehozása',
    'step_name': '3. lépés: Neved',
    'step_username': '4. lépés: Felhasználónév',
    'step_language': '5. lépés: Nyelv',
    'whats_your_email': 'Mi az e-mail címed?',
    'email_explanation':
        'Ezt használjuk a fiókod biztonságához és fontos értesítésekhez.',
    'email_available': 'Ez az e-mail cím elérhető',
    'email_already_in_use': 'Ez az e-mail cím már regisztrálva van',
    'email_check_failed':
        'Az e-mail cím ellenőrzése sikertelen. Kérlek próbáld újra.',
    'create_password': 'Hozz létre egy biztonságos jelszót',
    'password_explanation': 'Válassz egy erős jelszót a fiókod védelméhez.',
    'passwords_dont_match': 'A jelszavak nem egyeznek',
    'password_min_8_chars': 'Legalább 8 karakter',
    'password_uppercase': 'Tartalmaz nagybetűt',
    'password_number': 'Tartalmaz számot',
    'passwords_match': 'A jelszavak egyeznek',
    'whats_your_name': 'Hogy hívnak?',
    'name_explanation': 'Ez segít személyre szabni az élményed.',
    'first_name': 'Keresztnév',
    'last_name': 'Vezetéknév',
    'name': 'Név',
    'class': 'Osztály',
    'select_grade': 'Hányadik osztályba jársz?',
    'grade_explanation':
        'Ez segít a megfelelő gyakorlatok ajánlásában és a magyarázatok szintjének beállításában.',
    'grades': 'Osztályok',
    'grade': 'Osztály',
    'not_in_school': 'Nem járok iskolába',
    'not_in_school_desc': 'Összes szint megjelenítése szűrés nélkül',
    'choose_username': 'Válassz felhasználónevet',
    'username_explanation': 'Így fognak látni mások.',
    'username_available': 'A felhasználónév elérhető',
    'username_taken': 'Ez a felhasználónév foglalt',
    'username_rules': '3-20 karakter, betűk, számok, pontok, kötőjelek',
    'choose_language': 'Válaszd ki a nyelved',
    'language_explanation': 'Válaszd ki a preferált nyelved az alkalmazáshoz.',
    'welcome_aboard': 'Üdvözölünk a fedélzeten! 🎉',
    'account_created_message':
        'A fiókod létrejött, {name}! Kezdjük el a zenei utazásod.',
    'already_have_account': 'Már van fiókod? Jelentkezz be',
    'registration_failed': 'Regisztráció sikertelen. Kérjük, próbáld újra.',
    'hello_user': 'Szia, {name}',

    // Auth errors
    'auth_could_not_create': 'Nem sikerült létrehozni a fiókot.',
    'auth_username_taken': 'Ez a felhasználónév már foglalt.',
    'auth_registration_failed_username':
        'Regisztráció sikertelen. Kérjük, próbálj másik felhasználónevet vagy e-mail címet.',
    'auth_registration_failed':
        'Regisztráció sikertelen. Kérjük, próbáld újra.',
    'auth_not_signed_in': 'Nincs bejelentkezve.',
    'auth_not_anonymous': 'Ez a művelet névtelen fiókot igényel.',
    'auth_could_not_change_username':
        'Nem sikerült megváltoztatni a felhasználónevet.',
    'auth_could_not_delete': 'Nem sikerült törölni a fiókot.',
    'auth_invalid_email': 'Kérjük, adj meg egy érvényes e-mail címet.',
    'auth_weak_password':
        'A jelszónak legalább 6 karakter hosszúnak kell lennie.',
    'auth_email_in_use': 'Ez az e-mail cím már regisztrálva van.',
    'auth_incorrect_credentials': 'Helytelen e-mail cím vagy jelszó.',
    'auth_requires_reauth': 'Kérjük, hitelesítsd újra magad és próbáld újra.',
    'auth_too_many_requests': 'Túl sok próbálkozás. Kérjük, próbáld később.',
    'auth_error': 'Hitelesítési hiba',

    // Role-based registration
    'personal_account': 'Személyes fiók',
    'teacher_account': 'Tanári fiók',
    'student_account': 'Diák fiók',
    'learn_at_own_pace': 'Tanulj a saját tempódban',
    'create_classes_manage_students':
        'Hozz létre osztályokat és kezeld a diákokat',
    'join_class_track_progress':
        'Csatlakozz egy osztályhoz és kövesd a fejlődésed',
    'enter_your_email': 'Add meg az e-mail címed',
    'we_will_send_verification': 'Küldünk egy megerősítő linket.',
    'use_school_email':
        'Ha lehetséges, használd az iskolai e-mail címed a megerősítéshez.',
    'use_accessible_email':
        'Olyan e-mail címet használj, amelyhez hozzáférsz - megerősítő linket küldünk.',
    'password_requirements_hint':
        'Győződj meg róla, hogy a jelszavad erős és biztonságos.',
    'min_8_characters': 'Legalább 8 karakter',
    'one_uppercase': 'Egy nagybetű',
    'one_number': 'Egy szám',
    'display_name': 'Megjelenítendő név',
    'display_name_hint': 'Ez fog megjelenni másoknak.',
    'display_name_example': 'Kovács János',
    'username_hint': 'Válassz egy egyedi felhasználónevet.',
    'language_hint': 'Ezt bármikor megváltoztathatod a beállításokban.',
    'please_wait': 'Kérlek várj',
    'try_without_account': 'Próbáld ki fiók nélkül',
    'have_class_code': 'Van osztálykódod?',
    'class_code_hint':
        'Ha a tanárod adott osztálykódot, itt add meg, hogy csatlakozz az osztályhoz. Ez nem kötelező - később is csatlakozhatsz.',
    'class_code_label': 'Osztálykód',
    'class_code_optional': 'Osztálykód (opcionális)',
    'join_classes_later':
        'Bármikor csatlakozhatsz vagy létrehozhatsz osztályokat a beállításokban.',
    'where_do_you_teach': 'Hol tanítasz?',
    'enter_school_name': 'Add meg az iskolád vagy intézményed nevét.',
    'school_name': 'Iskola neve',
    'school_name_hint': 'Példa Általános Iskola',
    'create_classes_after':
        'Regisztráció után létrehozhatsz osztályokat és meghívhatsz diákokat.',
    'setting_up_teacher': 'Tanári profilod beállítása...',
    'how_would_you_join': 'Hogyan szeretnél csatlakozni?',
    'choose_how_to_start': 'Válaszd ki, hogyan szeretnél kezdeni.',
    'join_with_class_code': 'Csatlakozás osztálykóddal',
    'teacher_gave_code':
        'A tanárom adott egy kódot az osztályhoz csatlakozáshoz.',
    'create_account_first': 'Először fiók létrehozása',
    'join_class_later':
        'Később csatlakozom egy osztályhoz vagy egyedül tanulok.',
    'name_visible_to_teacher': 'A neved látható lesz a tanárodnak.',
    'what_grade': 'Hányadikos vagy?',
    'grade_helps_personalize': 'Ez segít személyre szabni a tanulási élményed.',
    'enter_class_code': 'Add meg az osztálykódod',
    'enter_6_char_code':
        'Add meg a 6 karakteres kódot, amit a tanárodtól kaptál.',
    'setting_up_student': 'Diák profilod beállítása...',
    'step_x_of_y': '{current}. lépés a {total}-ból',
    'account_exists_error': 'Ezzel az e-mail címmel már létezik fiók.',
    'invalid_email_error': 'Kérlek adj meg egy érvényes e-mail címet.',
    'weak_password_error': 'Kérlek válassz erősebb jelszót.',
    'network_error': 'Hálózati hiba. Kérlek ellenőrizd a kapcsolatod.',
    'something_went_wrong': 'Valami hiba történt. Kérlek próbáld újra.',
    'could_not_continue': 'Nem sikerült folytatni',

    // Anonymous / Temporary account
    'guest_user': 'Vendég',
    'temporary_account': 'Ideiglenes fiók',
    'temporary_account_desc':
        'A haladásod mentésre kerül, de elveszik, ha kijelentkezel vagy törlöd az alkalmazásadatokat.',
    'create_account_to_keep': 'Hozz létre fiókot a haladás megtartásához',
    'upgrade_account': 'Teljes fiók létrehozása',
    'upgrade_account_desc':
        'Tartsd meg a haladásod örökre egy teljes fiók létrehozásával',
    'upgrade_account_button': 'Váltás teljes fiókra',
    'account_upgraded': 'Fiók sikeresen frissítve!',
    'using_temporary_account': 'Ideiglenes fiók aktív',
    'data_will_be_kept': 'A meglévő haladásod megmarad',

    // Jugend Forscht event
    'jugend_forscht_title': 'Jugend Forscht Demo',
    'temporary_session': 'Ideiglenes munkamenet',
    'jugend_forscht_desc':
        'Próbáld ki a STEAMflow-t a Jugend Forscht eseményen! Minden funkciót felfedezhetsz és a haladásod mentésre kerül a munkamenet alatt.',
    'jugend_forscht_warning':
        'Az adataid az esemény után törölhetők. Hozz létre teljes fiókot a haladásod végleges megtartásához.',
    'start_demo': 'Demo indítása',

    // About section
    'about_steamflow': 'A STEAMflow-ról',
    'about_steamflow_description':
        'A STEAMflow egy innovatív zenetanuló platform, amely ötvözi a tudományt, technológiát, mérnökséget, művészetet és matematikát. Távolságérzékelők és Bluetooth kapcsolat segítségével a tanulást interaktív élménnyé alakítja.',
    'learn_more': 'Tudj meg többet',

    // Dóri assistant messages
    'dori_greeting': "Szia! 👋 Dóri vagyok, a barátságos STEAMflow kísérőd!",
    'dori_help':
        "Azért vagyok itt, hogy segítsek felfedezni a hangot és a tudományt! ✨",
    'dori_connect':
        "Koppints a fenti eszközkártyára a STEAMflow csatlakoztatásához! 🔗",
    'dori_instruments':
        "Próbáld ki a hangszerek részt - zenélj érzékelőkkel! 🎵",
    'dori_questions': "Kérdésed van? Koppints rám bármikor! 💜",
    'dori_ready': "Készen állsz valami menőt alkotni? Gyerünk! 🚀",

    // ============================================
    // CONTROL PAGE
    // ============================================
    'left_sensor': 'Bal szenzor',
    'right_sensor': 'Jobb szenzor',
    'volume': 'Hangerő',
    'mute': 'Némítás',
    'unmute': 'Hang be',
    'instrument': 'Hangszer',
    'select_instrument': 'Hangszer választása',
    'select_instruments': 'Hangszerek választása',
    'instrument_piano': 'Zongora',
    'instrument_simple': 'Egyszerű',
    'instrument_flute': 'Furulya',
    // Sound presets
    'built_in_sounds': 'BEÉPÍTETT HANGOK',
    'my_sound_modes': 'SAJÁT HANGMÓDOK',
    'create_new': 'Új létrehozása',
    'no_custom_presets_hint':
        'Hozz létre egyedi hang preseteket a saját harmonika-keveréseddel és effektjeiddel',
    'create_preset': 'Preset létrehozása',
    'edit_preset': 'Preset szerkesztése',
    'rename_preset': 'Preset átnevezése',
    'delete_preset': 'Preset törlése',
    'delete_preset_confirm':
        'Biztosan törölni szeretnéd a "{name}" presetet? Ez nem vonható vissza.',
    'preset_name': 'Preset neve',
    'enter_preset_name': 'Add meg a preset nevét',
    'preset_name_required': 'Kérjük, adj meg egy nevet',
    'preset_name_too_long': 'A név legfeljebb 50 karakter lehet',
    'save_changes': 'Változtatások mentése',
    'harmonic_levels': 'Felharmonikus szintek',
    'sound_effects': 'Hangeffektek',
    'fundamental_short': 'Alap',
    'effect_beating': 'Lebegés',
    'effect_beating_desc': 'Két oszcillátor enyhe frekvenciakülönbséggel',
    'effect_beating_short': 'Lebeg',
    'effect_inharmonicity': 'Inharmonikusság',
    'effect_inharmonicity_desc':
        'A zongorahúr merevsége széthúzza a felharmonikusokat',
    'effect_inharmonicity_short': 'Inh',
    'effect_attack_sweep': 'Indítási söprés',
    'effect_attack_sweep_desc': 'Aluláteresztő szűrő söprés a hang indításakor',
    'effect_attack_short': 'Ind',
    'effect_breath_noise': 'Légzési zaj',
    'effect_breath_noise_desc': 'Furulyaszerű levegős hang',
    'effect_breath_short': 'Légz',
    'no_effects': 'Nincs effekt',
    'save_as_preset': 'Mentés saját hangként',
    'save_as_preset_desc':
        'Mentsd el az aktuális harmonikakeveréket egyedi presetként a hangszerválasztóhoz',
    'save_my_sound': 'Hangom mentése',
    'preset_saved': '"{name}" mentve a Saját hangmódokhoz',
    'modify': 'Módosítás',
    'rename': 'Átnevezés',
    'left_side': 'Bal oldal',
    'right_side': 'Jobb oldal',
    'left_short': 'B',
    'right_short': 'J',
    'left_tones_range': 'Bal (C3-H3)',
    'right_tones_range': 'Jobb (C4-H4)',
    'apply': 'Alkalmazás',
    'undo': 'Visszavonás',
    'redo': 'Újra',
    'record': 'Felvétel',
    'recording': 'Felvétel',
    'start_recording': 'Felvétel indítása',
    'stop_recording': 'Felvétel leállítása',
    'recording_saved': 'Felvétel "{name}" mentve',
    'recording_failed_no_events':
        'A felvétel mentése sikertelen: Nincs rögzített esemény',
    'error_saving_recording': 'Hiba a felvétel mentése közben',
    'save_recording': 'Felvétel mentése',
    'recording_name': 'Felvétel neve',
    'enter_recording_name': 'Add meg a felvétel nevét',
    'discard': 'Elvetés',
    'not_connected': 'Nincs csatlakoztatva',
    'connect_device_to_play': 'Csatlakoztasd a STEAMflow eszközödet a játékhoz',
    'connect_steamflow_prompt':
        'Csatlakoztasd a STEAMflow-t a távolságok méréséhez és hangok lejátszásához.',
    'connect_device': 'Eszköz csatlakoztatása',
    'connect_now': 'Csatlakozás most',

    // Guidance strings for Play page
    'ready_to_play': 'Készen állsz játszani!',
    'connect_to_make_music':
        'Csatlakoztasd a STEAMflow eszközödet és kezdj el zenét készíteni a kezeiddel.',
    'quick_setup': 'Gyors beállítás',
    'step_turn_on_device': 'Kapcsold be a STEAMflow eszközödet',
    'step_enable_bluetooth':
        'Győződj meg róla, hogy a Bluetooth be van kapcsolva',
    'step_tap_connect': 'Koppints az alábbi gombra a csatlakozáshoz',
    'connect_my_device': 'Eszközöm csatlakoztatása',
    'having_trouble': 'Problémád van a csatlakozással?',
    'troubleshooting': 'Hibaelhárítás',
    'restart_device': 'Eszköz újraindítása',
    'restart_device_desc': 'Kapcsold ki és be újra a STEAMflow eszközödet',
    'check_bluetooth': 'Bluetooth ellenőrzése',
    'check_bluetooth_desc':
        'Győződj meg róla, hogy a Bluetooth be van kapcsolva ezen az eszközön',
    'check_battery': 'Akkumulátor ellenőrzése',
    'check_battery_desc':
        'Győződj meg róla, hogy az eszközödnek van elég töltése',
    'stay_close': 'Maradj közel',
    'stay_close_desc':
        'Tartsd az eszközödet 3 méteren belül a legjobb kapcsolatért',

    // Hero card action buttons
    'go_play': 'Játsszunk',
    'searching': 'Keresés...',

    // First-time guidance tips
    'play_page_tip':
        'Mozgasd a kezeidet a szenzorok felett különböző hangok játszásához! Közelebb magasabb hangok, távolabb mélyebb hangok.',

    // ============================================
    // LEARN PAGE
    // ============================================
    'choose_your_path': 'Válaszd ki az utadat',
    'start_learning_description':
        'Kezdd el a zenei utazásodat strukturált leckékkel',

    // Login required state
    'login_required': 'Bejelentkezés szükséges',
    'login_required_desc':
        'Kérjük, jelentkezz be a STEAMflow Learn eléréséhez és haladásod követéséhez.',
    'login_required_for_ai':
        'Kérjük, jelentkezz be, hogy beszélgethess Dórival, az AI asszisztenseddel. Dóri segíthet neked a zenéről, a hanghullámokról tanulni és végigvezetni az alkalmazáson!',
    'go_to_login': 'Bejelentkezéshez',
    'create_account_info':
        'Hozz létre fiókot a tanulási haladásod mentéséhez és az összes funkció feloldásához',
    'create_account_benefits':
        'Hozz létre fiókot a tanulási haladásod mentéséhez és az összes funkció feloldásához',

    // Learning levels
    'beginner': 'Kezdő',
    'beginner_desc': 'Kezdd el az utazást',
    'intermediate': 'Középhaladó',
    'intermediate_desc': 'Fejleszd a képességeidet',
    'advanced': 'Haladó',
    'advanced_desc': 'Válj mesterré',
    'coming_soon': 'Hamarosan',

    // Exercise categories
    'exercises': 'Gyakorlatok',
    'exercises_desc': 'Gyakorolj konkrét készségeket',
    'games': 'Játékok',
    'games_desc': 'Tanulj játék közben',
    'songs': 'Dalok',
    'songs_desc': 'Játszd el a kedvenceidet',

    // Individual exercises
    'tone_matching': 'Hang egyeztetés',
    'tone_matching_desc':
        'Tanuld meg felismerni és egyeztetni a különböző hangokat',
    'schallausbreitung': 'Hangterjedés',
    'schallausbreitung_desc':
        'Tanuld meg hogyan terjednek a hanghullámok a levegőben',
    'build_steamflow': 'STEAMflow építése',
    'build_steamflow_desc': 'Ismerd meg az alkatrészeket és az összeszerelést',

    // AI Assistant (Dóri)
    'ai_assistant_subtitle': 'A STEAMflow asszisztensed',
    'ask_dori': 'Kérdezz Dóritól...',
    'clear_chat': 'Chat törlése',
    'try_asking': 'KÉRDEZD MEG',
    'suggestion_what_is_steamflow': 'Mi az a STEAMflow?',
    'suggestion_how_sensors_work': 'Hogyan működnek a szenzorok?',
    'suggestion_high_low_tones': 'Mik azok a magas és mély hangok?',
    'suggestion_connect_device': 'Hogyan csatlakoztatom a készülékemet?',
    'ai_disclaimer':
        'Dóri hibázhat. Kérjük, ellenőrizd a fontos információkat.',

    // Learning progress
    'your_progress': 'Haladásod',
    'continue_your_journey': 'Folytasd a tanulási utadat',
    'start_learning_physics': 'Kezdd el a fizika tanulását',
    'learning_levels': 'Tanulási szintek',
    'choose_your_level': 'Válaszd ki a tanulási szintedet',
    'practice_and_play': 'Gyakorlás és játék',
    'practice_description': 'Dalok és játékok a gyakorláshoz',
    'track_your_learning': 'Kövesd nyomon a tanulásod',
    'continue_where_you_left': 'Folytasd, ahol abbahagytad',
    'recommended_for_you': 'Neked ajánljuk',
    'day_streak': 'Nap egymás után',
    'completed': 'Befejezve',
    'remaining': 'Hátralévő',
    'in_progress': 'Folyamatban',
    'streak': 'Sorozat',
    'just_now': 'Most',
    'minutes_ago': '{n} perce',
    'hours_ago': '{n} órája',
    'yesterday': 'Tegnap',
    'days_ago': '{n} napja',
    'last_week': 'Múlt héten',
    'level_completed': 'Szint befejezve!',
    'mark_as_incomplete': 'Megjelölés befejezetlenként',
    'mark_as_incomplete_confirm':
        'Biztosan befejezetlenként szeretnéd megjelölni ezt a gyakorlatot? Ez visszaállítja a befejezési állapotodat.',
    'continue_learning': 'Tanulás folytatása',
    'resume_progress': 'Haladás folytatása',
    'all_exercises': 'Összes gyakorlat',
    'min': 'perc',
    'start_learning': 'Tanulás kezdése',
    'recommended_next': 'Ajánlott következő',
    'recommended': 'Ajánlott',
    'continue_exercise_reason': 'Folytasd, ahol abbahagytad',
    'next_exercise_reason': 'Következő gyakorlat a tanulási utadon',
    'start_level_reason': 'Kezdd el ennek a szintnek a gyakorlatait',
    'attempts': 'Próbálkozások',
    'best_result': 'Legjobb eredmény',

    // Locked state
    'sign_in_required': 'Bejelentkezés szükséges',
    'sign_in_to_access_learn':
        'Jelentkezz be a tananyagok eléréséhez, haladásod mentéséhez és eredményeid követéséhez.',

    // ============================================
    // GAMES PAGE
    // ============================================
    'choose_a_game': 'Válassz játékot',
    'practice_distance_skills': 'Gyakorold a távolságmérési készségeidet',

    'follow_pattern': 'Kövesd a mintát',
    'follow_pattern_desc': 'Simon mondja stílusú - ismételd meg a sorozatot',
    'distance_challenge': 'Távolság kihívás',
    'distance_challenge_desc':
        'Találd el a megfelelő hangokat a helyes sorrendben',
    'speed_test': 'Gyorsasági teszt',
    'speed_test_desc': 'Reagálj olyan gyorsan, amilyen gyorsan tudsz',

    // Game stats
    'high_score': 'Rekord',
    'games_played': 'Játszott játékok',
    'best_accuracy': 'Legjobb pontosság',
    'total_score': 'Összes pont',
    'average_accuracy': 'Átlagos pontosság',
    'level': 'Szint',
    'score': 'Pontszám',
    'accuracy': 'Pontosság',
    'time': 'Idő',
    'round': 'Kör',
    'game_over': 'Játék vége',
    'new_high_score': 'Új rekord!',
    'play_again': 'Újra játszás',
    'final_score': 'Végső pontszám',

    // ============================================
    // SONGS PAGE
    // ============================================
    'choose_a_song': 'Válassz dalt',
    'learn_and_play': 'Tanulj és játszd el a népszerű dallamokat',
    'learn_songs': 'Dalok tanulása',
    'learn_songs_desc': 'Klasszikus dallamok elsajátítása lépésről lépésre',
    'choose_practice_mode': 'Válaszd ki, hogyan szeretnél gyakorolni',
    'learn_mode': 'Tanulás mód',
    'learn_mode_desc': 'Hallgasd meg a hangokat mielőtt játszol',
    'play_mode': 'Játék mód',
    'play_mode_desc': 'Játssz egyedül és nézd meg a pontszámodat',
    'preview': 'Előnézet',
    'difficulty': 'Nehézség',
    'easy': 'Könnyű',
    'medium': 'Közepes',
    'hard': 'Nehéz',
    'notes': 'hangok',

    // Song tutorial
    'listen_carefully': 'Figyelj jól',
    'now_your_turn': 'Most te jössz',
    'great_job': 'Remek munka!',
    'release_to_continue': 'Engedd el a folytatáshoz',
    'try_again': 'Próbáld újra',
    'song_complete': 'Dal befejezve!',
    'your_score': 'Pontszámod',

    // ============================================
    // RECORDINGS PAGE
    // ============================================
    'my_recordings': 'Felvételeim',
    'no_recordings': 'Még nincsenek felvételek',
    'no_recordings_yet': 'Még nincsenek felvételek',
    'no_recordings_desc':
        'Indíts felvételt a Control módban, hogy ide mentsd a produkciójaidat.',
    'start_recording_prompt': 'Kezdj el felvételt készíteni a Control oldalon',
    'go_to_control': 'Ugrás a Control-hoz',
    'delete_recording': 'Felvétel törlése',
    'delete_recording_confirm': 'Biztosan törölni szeretnéd ezt a felvételt?',
    'confirm_delete_recording': 'Biztosan törölni szeretnéd: "{name}"?',
    'recording_deleted': 'Felvétel törölve',
    'error_deleting_recording': 'Hiba a felvétel törlése közben',
    'failed_load_cloud': 'A felhőből való betöltés sikertelen',
    'play': 'Lejátszás',
    'stop': 'Leállítás',
    'pause': 'Szünet',
    'duration': 'Időtartam',
    'created': 'Létrehozva',
    'cloud_sync_failed':
        'Felhő szinkronizálás sikertelen. Csak helyi felvételek láthatók.',
    'not_signed_in_local_only':
        'Nincs bejelentkezve. Csak helyi felvételek láthatók.',

    // ============================================
    // SETTINGS PAGE
    // ============================================
    'account': 'Fiók',
    'profile': 'Profil',
    'email': 'E-mail',
    'username': 'Felhasználónév',
    'change_username': 'Felhasználónév módosítása',
    'change_name': 'Név módosítása',
    'name_updated': 'Név sikeresen frissítve',
    'failed_update_name':
        'Nem sikerült frissíteni a nevet. Kérlek próbáld újra.',
    'enter_your_name': 'Add meg a vezeték- és keresztneved',
    'sign_out': 'Kijelentkezés',
    'sign_out_confirm': 'Biztosan ki szeretnél jelentkezni?',
    'delete_account': 'Fiók törlése',
    'delete_account_confirm':
        'Biztosan törölni szeretnéd a fiókodat? Ez a művelet nem visszavonható.',

    // Settings sections
    'app_settings': 'Alkalmazás beállítások',
    'configure_tones': 'Hangok beállítása',
    'configure_tones_desc': 'Szabd testre a hangszélességeket a hangszeredhez',
    'discover_features': 'Funkciók felfedezése',
    'language_desc': 'Válaszd ki a preferált nyelvedet',
    'manage_your_account': 'Fiók és beállítások kezelése',
    'preferences': 'Beállítások',
    'my_content': 'Tartalmak',
    'view_your_recordings': 'Mentett felvételek megtekintése és kezelése',
    'ai_conversation_history': 'AI beszélgetések',
    'ai_conversation_history_desc': 'Animációs és gyakorlat módosító csevegések a fiókodban',
    'ai_conversation_empty': 'Még nincsenek beszélgetések',
    'ai_conversation_delete_confirm': 'Törölni szeretnéd ezt a beszélgetést?',
    'take_tour': 'Gyors alkalmazás bemutató',

    // About section
    'about': 'Névjegy',
    'visit_website': 'Weboldal megtekintése',

    // Sign in prompt
    'not_signed_in': 'Nincs bejelentkezve',
    'sign_in_prompt':
        'Jelentkezz be, hogy szinkronizáld a haladásodat minden eszközön és hozzáférj az összes funkcióhoz.',

    // ============================================
    // AUTH PAGE
    // ============================================
    'welcome_back': 'Üdv újra',
    'sign_in_to_continue': 'Jelentkezz be a zenei utazásod folytatásához',
    'back_to_login': 'Vissza a bejelentkezéshez',
    'create_your_account': 'Hozd létre a fiókodat',
    'email_address': 'E-mail cím',
    'password': 'Jelszó',
    'confirm_password': 'Jelszó megerősítése',
    'forgot_password': 'Elfelejtetted a jelszavad?',
    'reset_password': 'Jelszó visszaállítása',
    'send_reset_link': 'Link küldése',
    'reset_link_sent':
        'Ha létezik fiók ehhez az e-mail címhez, a visszaállító link elküldve.',
    'no_account': 'Nincs még fiókod?',
    'have_account': 'Van már fiókod? Bejelentkezés',
    'need_account': 'Nincs fiókod? Regisztráció',
    'sign_up': 'Regisztráció',
    'signing_in': 'Bejelentkezés...',
    'creating_account': 'Fiók létrehozása...',
    'email_required': 'E-mail cím szükséges.',
    'password_required': 'Jelszó szükséges.',
    'password_too_short':
        'A jelszónak legalább 6 karakter hosszúnak kell lennie.',
    'password_min_length':
        'A jelszónak legalább 6 karakter hosszúnak kell lennie.',
    'username_required': 'Felhasználónév szükséges.',
    'username_length': 'A felhasználónév 3–20 karakter hosszú legyen.',
    'username_invalid': 'Csak betűk, számok, pont, kötőjel és aláhúzás.',
    'username_chars': 'Csak betűk, számok, pont, kötőjel és aláhúzás.',
    'signed_in_success': 'Sikeres bejelentkezés!',
    'account_created': 'Fiók létrehozva. Üdvözlünk, {username}!',
    'reset_password_subtitle': 'Állítsd vissza a jelszavad e-mailben.',
    'email_for_reset': 'E-mail a visszaállításhoz',
    'send_reset_email': 'Visszaállító e-mail küldése',
    'enter_email_reset':
        'Add meg az e-mail címed, majd koppints a visszaállításra.',
    'reset_email_sent':
        'Ha létezik fiók ehhez az e-mail címhez, a visszaállító link elküldve.',

    // Email verification
    'verify_your_email': 'E-mail megerősítése',
    'verification_email_sent':
        'Megerősítő linket küldtünk a következő címre: {email}',
    'check_inbox_and_spam':
        'Ellenőrizd a beérkező üzeneteket és a spam mappát.',
    'resend_verification_email': 'Megerősítő e-mail újraküldése',
    'resend_in': 'Újraküldés:',
    'seconds': 'másodperc',
    'i_verified_my_email': 'Megerősítettem az e-mailem',
    'email_not_verified_yet':
        'E-mail még nincs megerősítve. Kérlek ellenőrizd a beérkező üzeneteket.',
    'verification_email_resent': 'Megerősítő e-mail újraküldve!',
    'could_not_resend_email':
        'Nem sikerült újraküldeni az e-mailt. Kérlek próbáld újra.',
    'verification_required_to_continue':
        'Az e-mail címed megerősítése szükséges az alkalmazás használatához.',
    'sign_out_use_different_account': 'Kijelentkezés és másik fiók használata',
    'auto_checking_verification': 'Automatikus megerősítés ellenőrzése...',
    'error_sending_email': 'Hiba az e-mail küldésekor. Kérlek próbáld újra.',
    'error_checking_verification':
        'Hiba a megerősítés ellenőrzésekor. Kérlek próbáld újra.',
    'or': 'vagy',
    'time_remaining': 'Hátralévő idő',
    'account_deleted_if_not_verified':
        'A fiókod törlésre kerül, ha nem erősíted meg időben.',
    'verification_time_expired':
        'A megerősítési idő lejárt. Kérlek regisztrálj újra.',
    'orphaned_account_title': 'Fiók már létezik',
    'orphaned_account_message':
        'Egy megerősítetlen fiók már létezik a(z) {email} e-mail címmel. Ha ez a te e-mailed, átveheted ezt a fiókot a jelszó visszaállításával.',
    'claim_account': 'Fiók átvétele',
    'password_reset_sent':
        'Jelszó-visszaállító e-mail elküldve! Ellenőrizd a beérkező üzeneteket a fiókod átvételéhez.',

    // ============================================
    // ONBOARDING
    // ============================================
    // Slide 1: Welcome
    'onboarding_welcome_title': 'Üdvözlünk a\nSTEAMflow-ban',
    'onboarding_welcome_subtitle': 'Zene és Innováció',
    'onboarding_welcome_desc':
        'Tapasztald meg a zenét teljesen új módon innovatív, érintésérzékeny hangszerünkkel, ami a tanulást szórakoztatóvá teszi.',

    // Slide 2: Meet Dóri
    'onboarding_dori_title': 'Ismerkedj meg Dórival',
    'onboarding_dori_subtitle': 'A MI Zenei Társad',
    'onboarding_dori_desc':
        'Dóri mindig itt van, hogy segítsen a zenei utadon. Kérdezz, kapj tippeket és tanulj gyorsabban személyre szabott útmutatással.',
    'onboarding_dori_feature_1': 'Csevegj bármikor azonnali segítségért',
    'onboarding_dori_feature_2': 'Kapj személyre szabott gyakorlási tippeket',
    'onboarding_dori_feature_3': 'Tanulj zeneelméletet szórakoztató módon',

    // Slide 3: Connect & Play
    'onboarding_connect_title': 'Csatlakozz és Játssz',
    'onboarding_connect_subtitle': 'Zökkenőmentes Élmény',
    'onboarding_connect_desc':
        'STEAMflow eszközöd vezeték nélkül csatlakozik másodpercek alatt. Csak kapcsold be és kezdj el zenélni!',
    'onboarding_connect_feature_1': 'Bluetooth automatikus felismerés',
    'onboarding_connect_feature_2': '14 érintésérzékeny hang',
    'onboarding_connect_feature_3': 'Valós idejű hangfelismerés',

    // Slide 4: Learn & Progress
    'onboarding_learn_title': 'Tanulj és Fejlődj',
    'onboarding_learn_subtitle': 'Kövesd az Utadat',
    'onboarding_learn_desc':
        'A kezdő gyakorlatoktól a valódi dalok játszásáig figyeld, ahogy a képességeid minden alkalommal fejlődnek.',
    'onboarding_learn_feature_1': 'Haladáskövetés és eredmények',
    'onboarding_learn_feature_2': 'Szerezz csillagokat és jutalmakat',
    'onboarding_learn_feature_3': 'Fedezd fel a hang tudományát',

    // Slide 5: Get Started
    'onboarding_start_title': 'Készen állsz?',
    'onboarding_start_subtitle': 'Az Utazásod Most Kezdődik',
    'onboarding_start_desc':
        'Hozz létre fiókot a haladásod mentéséhez és az összes funkció feloldásához, vagy fedezd fel vendégként.',

    'explore_as_guest': 'Felfedezés vendégként',

    // ============================================
    // DEVICE / BLUETOOTH
    // ============================================
    'bluetooth': 'Bluetooth',
    'bluetooth_off': 'A Bluetooth ki van kapcsolva',
    'enable_bluetooth': 'Bluetooth bekapcsolása',
    'searching_devices': 'Eszközök keresése...',
    'no_devices_found': 'Nem találhatók eszközök',
    'tap_to_scan': 'Koppints a kereséshez',
    'connected': 'Csatlakoztatva',
    'disconnected': 'Leválasztva',
    'connecting_to': 'Csatlakozás ehhez:',
    'disconnect': 'Leválasztás',
    'connect': 'Csatlakozás',
    'scanning': 'Keresés...',
    'bt_off': 'BT Ki',
    'device': 'Eszköz',
    'select_device': 'Eszköz kiválasztása',
    'bluetooth_not_supported':
        'A Bluetooth nem támogatott ezen az eszközön vagy böngészőben.',

    // ============================================
    // TONE CONFIGURATION
    // ============================================
    'tone_configuration': 'Hang konfiguráció',
    'tone_widths': 'Hangszélességek',
    'tone_width_desc': 'Állítsd be a távolságtartományt minden hanghoz',
    'reset_to_defaults': 'Alapértékek visszaállítása',
    'save_configuration': 'Konfiguráció mentése',
    'configuration_saved': 'Konfiguráció mentve',
    'tone': 'Hang',
    'width': 'Szélesség',
    'cm': 'cm',

    // ============================================
    // ERRORS / MESSAGES
    // ============================================
    'error_loading': 'Hiba az adatok betöltésekor',
    'error_saving': 'Hiba a mentés során',
    'error_network': 'Hálózati hiba. Kérjük, ellenőrizd a kapcsolatot.',
    'error_unknown': 'Ismeretlen hiba történt',
    'try_again_later': 'Kérjük, próbáld újra később',
    'no_internet': 'Nincs internetkapcsolat',
    'session_expired': 'A munkamenet lejárt. Kérjük, jelentkezz be újra.',

    // ============================================
    // MISCELLANEOUS
    // ============================================
    'empty_state': 'Itt még nincs semmi',
    'pull_to_refresh': 'Húzd le a frissítéshez',
    'last_updated': 'Utoljára frissítve',
    'see_all': 'Összes',
    'show_more': 'Több mutatása',
    'show_less': 'Kevesebb mutatása',

    // ============================================
    // LEARN CONTENT - LEVELS & EXERCISES
    // ============================================
    'steamflow_learn': 'STEAMflow Learn',
    'learn_page_subtitle':
        'Sajátítsd el a hang fizikáját interaktív tanulással',
    'choose_level': 'Válassz szintet',
    'your_level': 'A szinted',
    'all_levels': 'Összes szint',
    'other_levels': 'Más szintek',
    'current': 'Jelenlegi',
    'select_your_level': 'Válaszd ki a szinted',
    'select_level_desc': 'Válaszd ki a tudásodnak megfelelő szintet',
    'level_change_info': 'A szintet bármikor megváltoztathatod',
    'exercises_completed': 'gyakorlat befejezve',
    'more': 'Több',
    'practice_games': 'Gyakorló játékok',
    'skill_challenges': 'Készségfejlesztő kihívások',
    'classic_melodies': 'Klasszikus dallamok',

    // Create & Share / Exercise Builder
    'create_and_share': 'Készítés és megosztás',
    'create_and_share_desc': 'Saját feladatokat készíthetsz az osztályodnak',
    'exercise_builder': 'Feladatkészítő',
    'exercise_builder_desc': 'Blokkos leckék: magyarázat, szenzor feladatok, kvíz',
    'exercise_title': 'Feladat címe',
    'exercise_title_hint': 'pl. A visszhang megértése',
    'exercise_description': 'Leírás',
    'exercise_description_hint': 'Rövid leírás a tanulóknak',
    'exercise_language': 'Feladat nyelve',
    'exercise_language_user_preferred': 'A tanuló preferált nyelvének használata',
    'exercise_language_user_preferred_desc': 'Minden tanuló a saját nyelvén látja a feladatot',
    'exercise_language_fixed': 'Rögzített nyelv (tanár által beállított)',
    'exercise_language_fixed_desc': 'Minden tanuló ezen a nyelven látja a feladatot',
    'unsaved_changes': 'Mentetlen módosítások',
    'unsaved_changes_message': 'Mentetlen módosításaid vannak. Mentsd piszkozatként, tedd közzé, vagy lépj ki mentés nélkül?',
    'leave_without_saving': 'Kilépés mentés nélkül',
    'save_draft_and_leave': 'Piszkozat mentése és kilépés',
    'publish_and_leave': 'Közzététel és kilépés',
    'save_draft': 'Piszkozat mentése',
    'modify_exercise_with_ai': 'Módosítás AI-val',
    'modify_exercise_hint': 'Írd le, mit szeretnél módosítani. Pl.: „érthetőbb legyen“, „egyszerűsítsd az első magyarázatot“, „adj hozzá animációt a 2. lépés után“.',
    'modify_exercise_placeholder': 'pl. Az első magyarázat egyszerűbb, vagy animáció a 2. lépés után',
    'modify_exercise_loading': 'Feladat módosítása…',
    'publish': 'Közzététel',
    'saved_draft': 'Piszkozat mentve',
    'published': 'Közzétéve',
    'draft': 'Piszkozat',
    'add_step': 'Lépés hozzáadása',
    'choose_step_type': 'Válaszd ki a lépés típusát',
    'block_explanation': 'Magyarázat',
    'block_explanation_desc': 'Szöveg és képek a tananyaghoz',
    'block_distance_task': 'Távolság feladat',
    'block_distance_task_desc': 'Távolság mérése STEAMflow szenzorral',
    'block_sound_task': 'Hang feladat',
    'block_sound_task_desc': 'Frekvencia lejátszása vagy utánozása',
    'block_hold_task': 'Távolság tartása',
    'block_hold_task_desc': 'Tartsd a kezed a tartományban a megadott ideig',
    'block_sequence_task': 'Hangsor',
    'block_sequence_task_desc': 'Játszd a hangokat sorrendben (pl. C4 → E4 → G4)',
    'block_tone_target_game': 'Célhang játék',
    'block_tone_target_game_desc': 'Érdekeld el a célhangokat; egy vagy több próbálkozás, véletlenszerű sorrend',
    'tone_target_game_instructions_hint': 'pl. Érdekeld el minden célhangot az érzékelővel. Ha eltéveszted, a következő jön.',
    'tone_target_challenges': 'Feladatok (célhangok)',
    'add_challenge': 'Feladat hozzáadása',
    'challenge_instruction': 'Utasítás a tanulónak',
    'challenge_instruction_hint': 'pl. Érdekeld el a legmélyebb hangot / Érdekeld el egy magas hangot, mint egy egér',
    'target_type': 'Cél típusa',
    'target_single_tone': 'Egyetlen hang',
    'target_range': 'Hangtartomány (pl. F4–G4)',
    'target_plus_minus_one': 'Hang ± 1 (pl. C4 ± 1)',
    'range_min': 'Tól',
    'range_max': 'Ig',
    'center_tone': 'Középső hang',
    'tries_per_target': 'Próbálkozás célonként',
    'complete': 'Befejezés',
    'complete_all': 'Minden feladat',
    'complete_count': 'Feladatok száma',
    'how_many_to_complete': 'Hányat kell teljesíteni',
    'shuffle_challenges': 'Sorrend keverése',
    'tone_target_no_challenges': 'Nincs feladat. Adj hozzá legalább egyet a szerkesztőben.',
    'target': 'Cél',
    'tries_left': 'Próbálkozás: {n}',
    'hit_target_tone': 'Érdekeld el a célhangot',
    'cat_maths_device': 'Matematika STEAMflow-fal',
    'block_coordinate_target': 'Koordináta cél',
    'block_coordinate_target_desc': 'Érdekesd el a (x, y) pontot a koordinátarendszerben mindkét szenzorral',
    'block_single_axis_target': 'Egy tengely cél',
    'block_single_axis_target_desc': 'Érd el a célértéket egy tengelyen (X vagy Y) a szenzorral',
    'coordinate_target_instructions_default': 'Bal szenzor = Y, jobb szenzor = X. Mozgasd a kezed, hogy elérd a célpontot.',
    'coordinate_target_instructions_hint': 'pl. Érd el a (3, 5) pontot a koordinátarendszerben.',
    'coordinate_axis_range': 'Tengely tartomány (min – max)',
    'x_min': 'X min',
    'x_max': 'X max',
    'y_min': 'Y min',
    'y_max': 'Y max',
    'coordinate_target_point': 'Célpont',
    'coordinate_show_target_point': 'Cél megjelenítése a grafikonon',
    'coordinate_show_target_point_desc': 'Ha ki van kapcsolva, a tanuló csak a saját pozícióját látja, a célt anélkül kell elérnie.',
    'coordinate_target_point_display': 'Célpont: P({x} | {y})',
    'coordinate_device_from_above': 'STEAMflow felülnézet',
    'coordinate_hold_to_confirm_hint': 'Tartsd a célponton a pozíciót a megadott ideig a megerősítéshez. Csak ezután számít helyesnek.',
    'coordinate_hold_duration': 'Tartási idő (másodperc)',
    'coordinate_hold_instruction': 'Tartsd a célponton a pozíciót {n} másodpercig a megerősítéshez.',
    'coordinate_hold_progress': 'Tartás: {sec} / {total} mp',
    'coordinate_correct': 'Helyes!',
    'coordinate_incorrect': 'Nem helyes. Tartsd a célponton és próbáld újra.',
    'coordinate_hold_any_position_hint': 'Tartsd a koordináta területen belül a pozíciót a megadott ideig. Ezután kiderül, helyes volt-e. Enyhe szenzor pontatlanság megengedett.',
    'coordinate_target_n_of_m': 'Cél {n} / {m}',
    'coordinate_target_mode': 'Cél mód',
    'coordinate_target_mode_fixed': 'Rögzített pont(ok)',
    'coordinate_target_mode_random': 'Véletlen a tartományban',
    'coordinate_number_of_targets': 'Célpontok száma',
    'coordinate_random_style': 'Véletlen stílus',
    'coordinate_random_style_any': 'Tetszőleges érték',
    'coordinate_random_style_whole': 'Csak egész számok',
    'coordinate_random_style_half': 'Fél lépések (0,5)',
    'coordinate_target_points_list': 'Célpontok (sorrendben)',
    'coordinate_add_target_point': 'Pont hozzáadása',
    'coordinate_tolerance_hint': 'Siker, ha a távolság a céltól ezen belül van (egységben).',
    'tolerance': 'Tolerancia',
    'success_message_optional': 'Siker üzenet (opcionális)',
    'single_axis_target_instructions_default': 'Érd el a célértéket a számegyenesen egy szenzorral.',
    'single_axis_target_instructions_hint': 'pl. Mozgasd a kezed, hogy elérd az 5 értéket az X tengelyen.',
    'axis': 'Tengely',
    'axis_x_right_sensor': 'X (jobb szenzor)',
    'axis_y_left_sensor': 'Y (bal szenzor)',
    'axis_min': 'Min',
    'axis_max': 'Max',
    'target_value': 'Célérték',
    'current_position': 'Pozíció',
    'sensor_side': 'Szenzor oldal',
    'sensor_side_left': 'Bal kéz',
    'sensor_side_right': 'Jobb kéz',
    'sensor_side_both': 'Mindkettő / Akármelyik',
    'hold_duration_seconds': 'Tartási idő (másodperc)',
    'tone_sequence': 'Hangsor (sorrend)',
    'tone_sequence_hint': 'A tanulónak sorrendben kell lejátszania a hangokat. Több hang a legördülőből.',
    'hold_progress': 'Tartás: {sec} / {total}',
    'tone_sequence_play_order': 'Játszd sorrendben:',
    'sequence_next_tone': 'Következő: {tone}',
    'add_tone': 'Hang hozzáadása',
    'complete_step_to_continue': 'Fejezd be ezt a lépést a folytatáshoz',
    'block_quiz': 'Kvíz',
    'block_quiz_desc': 'Többválasztós kérdés',
    'step': 'Lépés',
    'content': 'Tartalom',
    'explanation': 'Magyarázat',
    'explanation_hint': 'Magyarázd el a fogalmat a saját szavaiddal…',
    'add_image_placeholder': '[+ Kép]  [+ Diagram]',
    'instructions': 'Utasítások',
    'task_instructions_hint': 'Mit csináljon a tanuló?…',
    'success_condition': 'Siker feltétele',
    'success_any_reading': 'Bármilyen érték',
    'success_within_range': 'Tartományon belül (cm)',
    'success_exact_value': 'Pontos érték (cm)',
    'range_min_cm': 'Min (cm)',
    'range_max_cm': 'Max (cm)',
    'target_cm': 'Cél (cm)',
    'target_frequency': 'Cél frekvencia',
    'question': 'Kérdés',
    'quiz_question_hint': 'Többválasztós kérdés…',
    'options_correct_one': 'Válaszok (jelöld a helyeset)',
    'option': 'Opció',
    'add_option': 'Opció hozzáadása',
    'add_first_step': 'Még nincs lépés',
    'add_first_step_hint': 'Az „Lépés hozzáadása” gombbal adj hozzá magyarázatot, feladatot vagy kvízt.',
    'error_loading_exercise': 'A feladat nem tölthető be.',
    'error_saving_exercise': 'A feladat nem menthető. Ellenőrizd a kapcsolatot és próbáld újra.',
    'exercise_access_denied': 'Csak a létrehozó nyithatja meg ezt a feladatot.',
    'back_to_exercise_list': 'Vissza a feladataimhoz',
    'preview_sensor_note': 'A teljes alkalmazásban a tanuló itt a STEAMflow eszközt használná.',
    'steamflow_connect_required': 'STEAMflow eszköz szükséges',
    'steamflow_connect_required_desc': 'Ez a lépés a távolságérzékelőt és a hanglejátszót használja. Csatlakoztasd a STEAMflow eszközt.',
    'steamflow_connect_btn': 'STEAMflow eszköz csatlakoztatása',
    'steamflow_play_tone_hint': 'Érdekeld el a célhangot az érzékelővel: {tone}',
    'target_tone': 'Célhang',
    'add_new_exercise': 'Új feladat',
    'add_new_exercise_subtitle': 'Készítsd kézzel vagy írd le az AI-nak',
    'build_from_scratch': 'Kézzel készítés',
    'build_from_scratch_desc': 'Lépések manuális hozzáadása',
    'describe_to_ai': 'Leírás az AI-nak',
    'describe_to_ai_desc': 'Mondd el, mit szeretnél – az AI legenerálja a feladatot',
    'delete_exercise': 'Feladat törlése',
    'delete_exercise_confirm': '„{title}" törlése? Ez nem vonható vissza.',
    'untitled_exercise': 'Névtelen feladat',
    'edit': 'Szerkesztés',
    'duplicate': 'Duplikálás',
    'no_exercises_yet': 'Még nincs feladat',
    'no_exercises_yet_desc': 'Hozd létre az első feladatot az „Új feladat” gombbal.',
    'ai_exercise_intro_title': 'Készítés AI-val',
    'ai_exercise_intro_desc': 'Írd le a kívánt feladatot (téma, korosztály, lépések). Az AI legenerálja. Ha valami nem egyértelmű, kérdez.',
    'ai_asks_clarification': 'Az AI még egy kis infót kér',
    'ai_generated_exercise': 'Feladat legenerálva',
    'preview_exercise': 'Feladat előnézete',
    'modify_exercise': 'Feladat módosítása',
    'modify_with_ai': 'Animáció újrakészítése AI-val',
    'use_this_exercise': 'Használat',
    'describe_changes_hint': 'Írd le a módosításokat…',
    'describe_exercise_hint': 'pl. „Visszhang és távolság 8. osztály: magyarázat, mérés, kvíz”',
    'send': 'Küldés',
    'test_as_student': 'Teszt tanulóként',
    'live_reading': 'Élő érték',
    'block_animation': 'Animáció',
    'block_animation_desc': 'Tiszta animáció (KI-val generálható)',
    'block_matching': 'Párosítás',
    'block_matching_desc': 'Elemek megfelelő kategóriákba sorolása',
    'block_fill_blanks': 'Szövegkiegészítés',
    'block_fill_blanks_desc': 'Szöveg hiányzó szavakkal',
    'block_true_false': 'Igaz / Hamis',
    'block_true_false_desc': 'Állítás igaznak vagy hamisnak jelölése',
    'block_ordering': 'Sorrendezés',
    'block_ordering_desc': 'Elemek helyes sorrendbe rendezése',
    'block_info_card': 'Infókártya',
    'block_info_card_desc': 'Kiemelt kulcsfogalom vagy tipp',
    'cat_info_content': 'Inform\u00e1ci\u00f3 & Tartalom',
    'cat_visuals': 'Vizu\u00e1lis elemek',
    'cat_knowledge_check': 'Tud\u00e1sellen\u0151rz\u00e9s',
    'cat_maths': 'Matematika',
    'cat_writing': '\u00cdr\u00e1s',
    'cat_steamflow_device': 'STEAMflow eszk\u00f6z',
    'block_free_response': 'Szabad v\u00e1lasz',
    'block_free_response_desc': 'Di\u00e1k \u00edrja a v\u00e1laszt, MI ellen\u0151rzi',
    'block_calculation': 'Sz\u00e1m\u00edt\u00e1s',
    'block_calculation_desc': 'Numerikus v\u00e1lasz toleranci\u00e1val',
    'block_sort_categories': 'Kateg\u00f3ri\u00e1k rendez\u00e9se',
    'block_sort_categories_desc': 'Elemek t\u00f6bb csoportba rendez\u00e9se',
    'free_response_ai_info': 'A di\u00e1kok v\u00e1laszait az MI ellen\u0151rzi az \u00d6n \u00e9rt\u00e9kel\u00e9si krit\u00e9riumai alapj\u00e1n. A di\u00e1kok l\u00e1tni fogj\u00e1k, hogy az eredm\u00e9ny MI \u00e1ltal gener\u00e1lt.',
    'free_response_require_correct': 'Helyes v\u00e1lasz kell a folytat\u00e1shoz',
    'free_response_require_correct_desc': 'Ha be van kapcsolva, a di\u00e1knak addig kell \u00fajrapr\u00f3b\u00e1lnia, am\u00edg az MI nem fogadja el a v\u00e1lasz\u00e1t (a visszajelz\u00e9s alapj\u00e1n \u00e1t\u00edrni). Addig nem l\u00e9phet tov\u00e1bb.',
    'free_response_retry_until_accepted_hint': '\u00cdrd \u00e1t a v\u00e1laszodat a visszajelz\u00e9s alapj\u00e1n \u00e9s k\u00fcld be \u00fajra. Az el fogadott v\u00e1lasz kell a folytat\u00e1shoz.',
    'student_prompt': 'K\u00e9rd\u00e9s / Feladat',
    'free_response_prompt_hint': 'pl. Magyar\u00e1zd el saj\u00e1t szavaiddal, mi\u00e9rt nem terjed a hang v\u00e1kuumban.',
    'sample_answer': 'Mintav\u00e1lasz',
    'sample_answer_desc': 'Nem l\u00e1that\u00f3 a di\u00e1koknak. Referencia az MI \u00e9rt\u00e9kel\u00e9s\u00e9hez.',
    'sample_answer_hint': '\u00cdrj egy ide\u00e1lis v\u00e1laszt, ami teljes meg\u00e9rt\u00e9st mutat...',
    'grading_criteria': 'MI \u00e9rt\u00e9kel\u00e9si krit\u00e9riumok',
    'grading_criteria_desc': 'Mondd el az MI-nek, mi tesz egy v\u00e1laszt helyess\u00e9. L\u00e9gy konkr\u00e9t a sz\u00fcks\u00e9ges fogalmakkal kapcsolatban.',
    'grading_criteria_hint': 'pl. Eml\u00edtenie kell, hogy a hangnak k\u00f6zegre (r\u00e9szecsk\u00e9kre) van sz\u00fcks\u00e9ge a terjed\u00e9shez. Fogadj el b\u00e1rmilyen megfogalmaz\u00e1st, ami meg\u00e9rt\u00e9st mutat.',
    'min_words': 'Min. sz\u00f3',
    'free_response_default_prompt': '\u00cdrd le a v\u00e1laszodat al\u00e1bb.',
    'write_your_answer': '\u00cdrd ide a v\u00e1laszodat...',
    'words': 'Szavak',
    'submit_for_review': 'Bek\u00fcld\u00e9s MI \u00e9rt\u00e9kel\u00e9sre',
    'ai_reviewing': 'Az MI \u00e9rt\u00e9keli a v\u00e1laszodat...',
    'answer_accepted': 'V\u00e1lasz elfogadva',
    'answer_not_accepted': 'Nem eg\u00e9szen j\u00f3',
    'review_unclear': '\u00c9rt\u00e9kel\u00e9s nem egy\u00e9rtelm\u0171',
    'ai_grading_disclaimer': 'Ezt a v\u00e1laszt MI \u00e9rt\u00e9kelte, \u00e9s nem felt\u00e9tlen\u00fcl t\u00f6k\u00e9letesen pontos. A tan\u00e1rod l\u00e1tni fogja a v\u00e1laszodat.',
    'calculation_question_hint': 'pl. Ha a hang 343 m/s sebess\u00e9ggel halad, milyen messzire jut 2 m\u00e1sodperc alatt?',
    'correct_answer': 'Helyes v\u00e1lasz',
    'unit': 'Egys\u00e9g',
    'hint_optional': 'Tipp (opcion\u00e1lis)',
    'calculation_hint_hint': 'pl. Haszn\u00e1ld a k\u00e9pletet: t\u00e1vols\u00e1g = sebess\u00e9g x id\u0151',
    'show_hint': 'Tipp megjelen\u00edt\u00e9se',
    'hide_hint': 'Tipp elrejt\u00e9se',
    'sort_categories_instr_hint': 'pl. Sorold ezeket a jelens\u00e9geket a megfelel\u0151 hull\u00e1mt\u00edpusba',
    'categories': 'Kateg\u00f3ri\u00e1k',
    'category_name_hint': 'Kateg\u00f3ria neve',
    'add_category': 'Kateg\u00f3ria hozz\u00e1ad\u00e1sa',
    'item_hint': 'Elem sz\u00f6vege',
    'items_to_sort': 'Rendezend\u0151 elemek',
    'drop_items_here': 'H\u00fazd ide az elemeket',
    'matching_instructions_hint': 'pl. Sorold be az egyes megfigyeléseket a helyes kategóriába',
    'matching_pairs': 'Elem \u2192 Kategória párok',
    'matching_pairs_hint': 'Add meg az elemeket és kategóriáikat. Az azonos kategóriájú elemek csoportba kerülnek.',
    'item': 'Elem',
    'category': 'Kategória',
    'add_pair': 'Pár hozzáadása',
    'select_category': 'Válassz…',
    'check_answers': 'Ellenőrzés',
    'incorrect': 'Helytelen',
    'all_correct': 'Mind helyes!',
    'correct_answers': 'Helyes válaszok',
    'correct_order': 'Helyes sorrend',
    'text_with_blanks': 'Szöveg hiányzó szavakkal',
    'fill_blanks_hint': 'Használj ___ (három aláhúzás) jelet az üres helyekhez. Egy hely = egy válasz.',
    'fill_blanks_example': 'A hang ___ hullámként terjed a levegőben.',
    'answer': 'Válasz',
    'statement': 'Állítás',
    'true_false_statement_hint': 'pl. A hang vákuumban is terjed.',
    'correct_answer_is': 'A helyes válasz',
    'true_label': 'Igaz',
    'false_label': 'Hamis',
    'items_in_correct_order': 'Elemek (helyes sorrendben)',
    'ordering_items_hint': 'Add meg az elemeket helyes sorrendben. A tanuló számára összekeverve jelennek meg.',
    'ordering_instructions_hint': 'pl. Rendezd ezeket a legalacsonyabb frekvenciától a legmagasabbig',
    'add_item': 'Elem hozzáadása',
    'card_style': 'Kártya stílus',
    'card_title': 'Cím',
    'style_tip': 'Tipp',
    'style_warning': 'Figyelmeztetés',
    'style_key_concept': 'Kulcsfogalom',
    'style_fun_fact': 'Érdekesség',
    'info_card_title_hint': 'pl. Kulcsfogalom, Tudtad?, Jegyezd meg',
    'info_card_content_hint': 'A legfontosabb pont vagy tipp a tanuló számára…',
    'explanation_optional': 'Magyarázat (opcionális)',
    'explanation_after_check': 'Az ellenőrzés után jelenik meg',
    'add_animation_with_ai': 'Animáció hozzáadása KI-val',
    'modify_animation': 'Animáció módosítása',
    'modify_current_animation': 'Jelenlegi módosítása',
    'regenerate_animation': 'Újragenerálás',
    'modify_applied_continue': 'Alkalmazva. Kérhetsz másik módosítást, vagy bezárhatod.',
    'modify_current_hint': 'Bármilyen változtatás: kicsi (pl. fuvola barna) vagy nagy (pl. kutya nagyobb, kutyalábak animálása, kutya cseréje macskára). A többi marad.',
    'modify_current_placeholder': 'pl. Kutya cseréje macskára, vagy lábak animálása',
    'describe_animation_hint': 'Írd le, mit mutasson az animáció: alakok, állatok, hangszerek, gépek stb. (pl. hullám, fuvola rezgő levegővel, 85 cm távolság).',
    'describe_animation_placeholder': 'pl. Fuvola hanghullámokkal vagy kutya mozgó fülekkel',
    'generating_animation': 'Animáció készül…',
    'animation_added': 'Animáció hozzáadva',
    'remove_animation': 'Animáció eltávolítása',
    'delete_animation': 'Animáció törlése',
    'caption_optional': 'Felirat (opcionális)',
    'animation_caption_hint': 'Rövid felirat az animáció alatt',
    'animation_preview': 'Előnézet',
    'pick_preset': 'Sablon választása',
    'pick_animation_preset': 'Animációs sablon választása',
    'generate_animation_with_ai': 'Animáció generálása KI-val',
    'generate': 'Generálás',
    'create_animation_with_ai': 'Animáció létrehozása KI-val',
    'animation_created_apply': 'Animáció elkészült. Alkalmazás…',
    'no_animation_yet': 'Még nincs animáció',
    'describe_or_refine': 'Írd le alább, mit szeretnél, vagy finomítsd az előnézetet további üzenetekkel.',
    'animation_ai_tip': 'Tipp: Légy pontos—színek és részek (pl. barna kutya farkkal, szinuszhullám tengelyekkel) tisztább, felismerhető animációért.',
    'use_this_animation': 'Animáció használata',
    'refine_animation': 'Finomítás (pl. „póló kék", „farok hozzáadása")',

    // School levels for exercises
    'elementary_school': 'Általános iskola',
    'intermediate_school': 'Középiskola',
    'advanced_school': 'Gimnázium',

    // Grundschule (Elementary)
    'grundschule': 'Általános iskola',
    'grundschule_desc': 'A hangok alapjai és első gyakorlatok',
    'choose_exercise': 'Válassz gyakorlatot',
    'grundschule_intro':
        'Tanuld meg a hangfelismerés alapjait egyszerű gyakorlatokkal',

    // Mittelstufe (Intermediate)
    'mittelstufe': 'Középiskola',
    'mittelstufe_desc': 'A hang fizikája és hullámtípusok',
    'mittelstufe_intro':
        'Fedezd fel a hang fizikáját és hogyan terjednek a hullámok különböző közegekben',

    // Oberstufe (Advanced)
    'oberstufe': 'Gimnázium',
    'oberstufe_desc': 'Haladó technikák és kompozíciók',

    // Exercise: Tone Recognition
    'tone_recognition': 'Hangfelismerés',
    'tone_recognition_desc':
        'Hallgass meg egy hangot és találd meg a STEAMflow-odon',
    'tone_sequences': 'Hangsorozatok',
    'tone_sequences_desc': 'Játszd vissza a rövid hangsorozatokat',
    'high_low_tones': 'Magas és mély hangok',
    'high_low_tones_desc':
        'Ismerd fel a különbséget a magas és mély hangok között',

    // High and Low Tones Exercise - Education Cards
    'high_low_intro_title': 'Mik azok a magas és mély hangok?',
    'high_low_intro_desc':
        'Minden hangnak van magassága - lehet magas vagy mély. Gondolj bele: az egér magasan cincog, de az elefánt mélyen dübörög. Fedezzük fel, miért!',
    'big_animals_title': 'Nagy állatok = Mély hangok',
    'big_animals_desc':
        'A nagy állatok, mint az elefántok, oroszlánok és medvék, nagy testűek. Nagy testük lassan rezeg, mély hangokat hozva létre. Ezért van ilyen erőteljes, dörmögő hangjuk!',
    'small_animals_title': 'Kis állatok = Magas hangok',
    'small_animals_desc':
        'A kis állatok, mint az egerek, madarak és tücskök, apró testűek. Kis testük gyorsan rezeg, magas, csipogó hangokat hozva létre. Ezért csiripelnek és cincognak!',
    'big_instruments_title': 'Nagy hangszerek = Mély hangok',
    'big_instruments_desc':
        'A nagy hangszerek, mint a nagybőgő, a tuba és a nagy dob, nagy testűek. Játék közben nagy testük lassan rezeg - pont mint a nagy állatoknál - mély, erőteljes hangokat hozva létre.',
    'small_instruments_title': 'Kis hangszerek = Magas hangok',
    'small_instruments_desc':
        'A kis hangszerek, mint a piccolo, a triangulum és a harangjáték, aprók. Kis testük gyorsan rezeg - pont mint a kis állatoknál - világos, magas hangokat hozva létre.',
    'size_sound_rule_title': 'A nagy szabály',
    'size_sound_rule_desc':
        'Most már ismered a titkot!\n\n🐘 NAGY test = Lassú rezgések = MÉLY hang\n🐭 KIS test = Gyors rezgések = MAGAS hang\n\nEz a szabály működik állatokra ÉS hangszerekre!',
    'now_your_turn_title': 'Most te jössz!',
    'now_your_turn_desc':
        'Ideje gyakorolni! Hallasz egy hangot, és a te feladatod megtalálni a STEAMflow-oddal. Mozgasd a kezedet a hangmagasság változtatásához - az app színekkel és nyilakkal segít!',

    // High and Low Tones Exercise - UI Elements
    'deep_tone': 'Mély hang',
    'high_tone': 'Magas hang',
    'contrabass': 'Nagybőgő',
    'tuba': 'Tuba',
    'big_drum': 'Nagy dob',
    'piccolo': 'Piccolo',
    'triangle': 'Triangulum',
    'glockenspiel': 'Harangjáték',
    'whistle': 'Síp',
    'whale': 'Bálna',
    'big_body_deep_tone': 'Nagy test → Mély hang',
    'small_body_high_tone': 'Kis test → Magas hang',
    'deep': 'Mély',
    'high': 'Magas',
    'far_away': 'Messze',
    'tone_close': 'Közel',
    'consecutive_hits': 'Egymás utáni találatok:',
    'go_higher': 'Magasabbra! ↑',
    'go_lower': 'Mélyebbre! ↓',
    'perfect_hold_it': 'Tökéletes! Tartsd!',
    'find_the_tone': 'Találd meg a hangot!',
    'current_tone': 'A te hangod',
    'listen_to_target_tone': 'Hallgasd a célhangot...',
    'find_and_play_tone': 'Most találd meg és játszd le ezt a hangot!',
    'slide_to_find_tone': 'Húzd vagy koppints a hang megtalálásához',
    'low_tones': 'Mély hangok (Bal)',
    'high_tones': 'Magas hangok (Jobb)',
    'replay_target_tone': 'Célhang újrajátszása',
    'high_low_completion_message':
        'Fantasztikus! Most már érted a méret és a hang közötti kapcsolatot! Nagy dolgok mély hangokat adnak, kis dolgok magas hangokat.',
    'what_you_learned': 'Amit megtanultál:',
    'learned_big_deep': 'Nagy állatok és hangszerek mély hangokat adnak',
    'learned_small_high': 'Kis állatok és hangszerek magas hangokat adnak',
    'learned_find_tones':
        'Hogyan találd meg és egyeztesd a hangokat a STEAMflow-oddal',

    // Dóri's dialogue for High-Low Tones lesson (Hungarian - multi-part)
    'dori_intro_1':
        'Szia! 👋 Dóri vagyok! Ma felfedezzük a különbséget a magas és mély hangok között!',
    'dori_intro_2':
        'Észrevetted már, mennyire másképp cincog egy kis egér, mint ahogy egy nagy elefánt trombitál? Derítsük ki, miért!',
    'dori_explain_1':
        'Minden hangnak van magassága - lehet magas, mint egy síp, vagy mély, mint a mennydörgés.',
    'dori_explain_2':
        'Hadd mutassam meg néhány szuper példával, hogyan működik!',
    'dori_big_animals_1':
        'Gondolj NAGY állatokra, mint az elefántok, oroszlánok és medvék.',
    'dori_big_animals_2': 'Nagyon mély, erőteljes hangjuk van! Tudod, miért?',
    'dori_big_animals_3':
        'Koppints mindegyik állatra! A nagy testek lassan rezegnek = mély hangok! 🔊',
    'dori_small_animals_1': 'Most gondoljunk APRÓ állatokra!',
    'dori_small_animals_2':
        'Az egerek, madarak és tücskök teljesen másképp szólnak, igaz?',
    'dori_small_animals_3':
        'Koppints, hogy halld! A kis testek gyorsan rezegnek = magas hangok! 🎵',
    'dori_rule_1': 'Itt a titkos szabály: NAGY dolgok MÉLY hangokat adnak!',
    'dori_rule_2':
        'És KICSI dolgok MAGAS hangokat adnak! Ez igaz az állatokra ÉS a hangszerekre!',
    'dori_instruments_1': 'Ugyanez a szabály érvényes a hangszerekre is!',
    'dori_instruments_2':
        'Egy nagy nagybőgő mélyen szól, míg egy kis triangulum magasan!',
    'dori_instruments_3':
        'Koppints rájuk - ki tudod találni, melyik mély, mielőtt megérinted?',
    'dori_xylophone_1': 'Nézd meg ezt a xilofont! 🎹',
    'dori_xylophone_2':
        'A NAGY billentyűk MÉLY hangokat adnak, a KICSI billentyűk MAGAS hangokat!',
    'dori_xylophone_3':
        'Próbáld ki! Koppints a billentyűkre és hallgasd meg a különbséget!',
    'dori_exercise_intro_1':
        'Fantasztikus! Most már érted a magas és mély hangokat! 🎉',
    'dori_exercise_intro_2':
        'Gyakoroljunk: Lejátszok egy hangot, és te megkeresed. Segítek útmutatással!',
    'dori_exercise_start':
        'Hallgasd meg ezt a hangot, majd találd meg. A zöld azt jelenti, helyes, a nyilak mutatják az irányt!',
    'dori_tone_found': 'Szuper! Megtaláltad! 🎉 Próbáljunk egy másikat!',
    'dori_try_again': 'Gyakoroljunk még! Egyre jobb vagy!',
    'dori_listen_hint': 'Figyelj jól erre a hangra... 🎧',
    'dori_perfect_hint': 'Tökéletes! Tartsd ott! ✨',
    'dori_higher_hint': 'Vidd a kezed feljebb - magasabb hang kell! ⬆️',
    'dori_lower_hint': 'Vidd a kezed lejjebb - mélyebb hang kell! ⬇️',
    'dori_find_hint':
        'Most találd meg ezt a hangot! Mozgasd a kezed a hangmagasság változtatásához.',
    'dori_completion_title': 'Fantasztikus munka! 🎉',
    'dori_completion_message':
        'Most már hangszakértő vagy! Megtanultad, hogy a nagy dolgok mély, a kicsi dolgok magas hangokat adnak. Gyakorolj tovább!',
    'tap_continue': 'Koppints a folytatáshoz',
    'xylophone': 'Xilofon',

    // Exercise: Animal & Instrument Sounds (Hungarian)
    'animal_instrument_sounds': 'Állat- és hangszerhangok',
    'animal_instrument_sounds_desc':
        'Párosítsd a hangokat a megfelelő pozíciókhoz állatokkal és hangszerekkel',

    // Sound names (Hungarian - from lowest to highest)
    'sound_contrabass': 'Nagybőgő',
    'sound_whale': 'Bálna',
    'sound_drum': 'Dob',
    'sound_bear': 'Medve',
    'sound_lion': 'Oroszlán',
    'sound_owl': 'Bagoly',
    'sound_dog': 'Kutya',
    'sound_cat': 'Macska',
    'sound_bell': 'Csengő',
    'sound_mouse': 'Egér',
    'sound_cricket': 'Tücsök',
    'sound_bird': 'Madár',
    'sound_triangle': 'Triangulum',
    'sound_whistle': 'Síp',

    // Category labels (Hungarian)
    'category_animal': 'Állat',
    'category_instrument': 'Hangszer',

    // Exercise title (Hungarian)
    'find_the_sounds': 'Találd meg a hangokat',
    'find_sounds_desc': 'Találd meg mind az 5 hangot a befejezéshez!',

    // Level titles and descriptions (Hungarian)
    'level_find_sound': 'Találd meg a hangot',
    'level_find_sound_desc': 'Találd meg a megfelelő hangot - ne siess!',
    'level_find_faster': 'Gyorsabb keresés',
    'level_find_faster_desc': 'Most gyorsabban keresd a hangokat!',
    'level_find_sequence': 'Hangsorozat',
    'level_find_sequence_desc': 'Találj meg 2 hangot egymás után',
    'level_find_three': 'Hármas kihívás',
    'level_find_three_desc': 'Találj meg 3 hangot gyorsan',
    'level_instruments_only': 'Csak hangszerek',
    'level_instruments_only_desc': 'Találd meg csak a hangszerhangokat',
    'level_animals_only': 'Csak állatok',
    'level_animals_only_desc': 'Találd meg csak az állathangokat',
    'level_lowest_instrument': 'Legmélyebb hangszer',
    'level_lowest_instrument_desc': 'Találd meg a legmélyebb hangszert',
    'level_highest_instrument': 'Legmagasabb hangszer',
    'level_highest_instrument_desc': 'Találd meg a legmagasabb hangszert',
    'level_lowest_animal': 'Legmélyebb állat',
    'level_lowest_animal_desc': 'Találd meg a legmélyebb állathangot',
    'level_highest_animal': 'Legmagasabb állat',
    'level_highest_animal_desc': 'Találd meg a legmagasabb állathangot',

    // Feedback messages (Hungarian)
    'ble_required_title': 'STEAMflow szükséges',
    'ble_required_desc':
        'Ehhez a gyakorlathoz csatlakoztatni kell a STEAMflow eszközödet. Kérlek, először csatlakoztasd.',
    'dori_listen_sound': 'Hallgasd meg ezt a hangot... 🎧',
    'dori_hold_it': 'Tökéletes! Tartsd így! ✨',
    'dori_close_higher': 'Majdnem sikerült! Menj egy kicsit feljebb! ⬆️',
    'dori_close_lower': 'Majdnem sikerült! Menj egy kicsit lejjebb! ⬇️',
    'dori_go_higher': 'Mozgasd a kezed feljebb! ⬆️',
    'dori_go_lower': 'Mozgasd a kezed lejjebb! ⬇️',
    'dori_find_sound': 'Mozgasd a kezed, hogy megtaláld a megfelelő hangot! 🎵',
    'hold_to_select': 'Tartsd 5 másodpercig a kiválasztáshoz!',
    'almost_there': 'Majdnem megvan!',
    'move_hand_to_find': 'Mozgasd a kezed a hang megtalálásához',
    'replay_sound': 'Hang újrajátszása',
    'sound_level_complete': 'Szint teljesítve!',
    'great_job_next_level': 'Szuper munka! Készen állsz a következő kihívásra?',
    'next_level': 'Következő szint',
    'exercise_complete_title': 'Gyakorlat befejezve! 🎉',
    'sound_exercise_complete_desc':
        'Fantasztikus! Most már felismered az összes állat- és hangszerhangot a STEAMflow-odon!',
    'learned_sound_positions': 'Hol van minden hang a STEAMflow-odon',
    'learned_animal_sounds': 'Hogyan találd meg gyorsan az állathangokat',
    'learned_instrument_sounds': 'Hogyan találd meg gyorsan a hangszerhangokat',

    // BLE Connection required for exercise (Hungarian)
    'device_required_title': 'STEAMflow szükséges',
    'device_required_desc':
        'Csatlakoztasd a STEAMflow eszközödet az interaktív gyakorlat indításához. Az eszközzel hangokat játszhatsz a kezed mozgatásával!',
    'connection_step_1': 'Kapcsold be a STEAMflow eszközödet',
    'connection_step_2': 'Menj a főoldalra és csatlakozz',
    'connection_step_3': 'Gyere vissza ide a gyakorlat indításához',
    'go_to_connect': 'Csatlakozás',
    'back_to_lesson': 'Vissza a leckéhez',
    'tone_finder': 'Hang kereső',
    'holding': 'Tartsd...',
    'how_to_play': 'Hogyan játssz',
    'help': 'Segítség',
    'help_step_1': 'Nézd meg a keresett állatot vagy hangszert',
    'help_step_2': 'Mozgasd a kezed a szenzorok felett',
    'help_step_3': 'Tartsd 5 másodpercig a kiválasztáshoz',
    'help_step_4': 'Találd meg a megfelelő hangot!',
    'got_it': 'Értem!',

    // New exercise UI strings (Hungarian)
    'listen_to_sound': 'FIGYELJ',
    'try_a_bit_higher': 'Próbáld egy kicsit feljebb! ⬆️',
    'try_a_bit_lower': 'Próbáld egy kicsit lejjebb! ⬇️',
    'move_hand_right': 'Mozgasd a kezed jobbra',
    'move_hand_left': 'Mozgasd a kezed balra',
    'tap_tone_to_play': 'Koppints egy hangra a meghallgatásához',

    // Animal & Instrument Sounds Exercise - UI strings (Hungarian)
    'dori_animal_sounds_intro_1':
        'Szia! Ma állat- és hangszerhangokkal fogunk játszani! 🎵🐾',
    'dori_animal_sounds_intro_2':
        'A STEAMflow minden pozíciója más hangot játszik - a mély bálnától a magas madárig!',
    'dori_animal_sounds_explain_1':
        'Koppints bármely állatra vagy hangszerre, hogy halld a hangját! 🎧',
    'dori_animal_sounds_explain_2':
        'Észreveszed, hogy a nagy állatok mély, a kicsik magas hangot adnak? Ugyanez igaz a hangszerekre is!',
    'dori_animal_sounds_exercise_1':
        'Most gyakoroljunk! Lejátszok egy hangot és neked meg kell találnod a STEAMflow-odon! 🎯',
    'dori_animal_sounds_exercise_2':
        'Mozgasd a kezed a megfelelő pozícióba és tartsd ott!',
    'find_position': 'Pozíció keresése',
    'tap_to_hear': 'Koppints a hangok meghallgatásához! 🎵',
    'animal_sounds_preview_hint':
        'Hallgasd meg a hangot és mozgasd a kezed, hogy megtaláld a STEAMflow-odon',
    'tap_to_select_position': 'Koppints egy pozícióra a kiválasztáshoz:',
    'hold_position': 'Tartsd a pozíciót...',
    'correct_position': 'Helyes pozíció!',
    'getting_close': 'Közel vagy! 🔥',
    'find_the_sound': 'Keresd a hangot...',
    'dori_correct_sound': 'Igen! Ez a helyes hang! 🎉',
    'play_sound': 'Hang lejátszása',
    'correct': 'helyes',
    'back_to_exercises': 'Vissza a gyakorlatokhoz',
    'no_device_connected': 'Nincs csatlakoztatott eszköz',
    'device_connected': 'Eszköz csatlakoztatva',

    // Exercise: Build STEAMflow
    'build_steamflow_title': 'STEAMflow építése',
    'build_steamflow_full_desc':
        'Építsd meg a saját STEAMflow hangszeredet! Lépésről lépésre megtanulod, hogyan készítsd el a hang modulokat.',
    'step_prerequisites': '1. lépés: Előfeltételek',
    'step_materials': '2. lépés: Anyagok',
    'building_guide': 'Építési útmutató',
    'configure_tones_step': 'Hangok beállítása',

    // Build questions
    'do_you_have_microcontroller': 'Van mikrokontrollered szenzorral?',
    'microcontroller_info':
        'Szükséged van egy ESP32-re vagy hasonló mikrokontrollerre két VL53L0X távolságérzékelővel.',
    'i_have_it': 'Van!',
    'i_need_it': 'Be kell szereznem',
    'do_you_have_3d_modules': 'Vannak 3D nyomtatott hang moduljaid?',
    'modules_info':
        'A hang modulok segítenek pontosan eltalálni a hangokat. Nyomtathatod vagy magad is megépítheted őket!',
    'i_have_modules': 'Igen, vannak',
    'i_build_myself': 'Magam építem',

    // Building guide cards
    'guide_instrument_title': 'A STEAMflow hangszered',
    'guide_instrument_desc':
        'A STEAMflow egy egyedi hangszer 14 hanggal. Két sorból áll, soronként 7 hanggal, amelyeket szenzorok érzékelnek.\n\nMost megépítjük a hang modulokat, ahol a kezeid a hangokat fogják játszani!',
    'guide_tone_layout_title': 'Hang elrendezés',
    'guide_tone_layout_desc':
        'A hangok zongoraszerűen vannak elrendezve:\n\n• Bal oldal: C3, D3, E3, F3, G3, A3, H3\n• Jobb oldal: C4, D4, E4, F4, G4, A4, H4\n\nA hangok növekvő sorrendben vannak - mélytől a magasig, egymás mellett egy sorban.',
    'guide_size_title': 'A megfelelő méret',
    'guide_size_desc':
        '💡 TIPP: Minden hang modulnak elég nagynak kell lennie, hogy ráférjen egy kéz!\n\nA szenzoroknak észlelniük kell a kezedet. Tervezz kb. 10-15 cm szélességet minden hang modulhoz.\n\nA teljes sor körülbelül 70-100 cm hosszú lesz.',
    'guide_center_title': 'A középső rész',
    'guide_center_desc':
        '⚠️ FONTOS: Középen helyet kell hagyni a két szenzornak!\n\nA két szenzor modul egymással szemben áll - az egyik balra, a másik jobbra néz.\n\nHagyj kb. 15-20 cm helyet középen a szenzor tartónak.',
    'guide_creativity_title': 'Kreativitás a lényeg!',
    'guide_creativity_desc':
        '🎨 Most jön a szórakoztató rész!\n\nA STEAMflow-odat különböző anyagokból építheted:\n\n• 🧱 LEGO - egyszerű és stabil\n• 🪵 Fa - klasszikus és tartós\n• 📦 Karton - gyors és olcsó\n• 🎨 Festett - mutasd meg a stílusodat!\n• 🧵 Textil - puha és egyedi\n• 🔧 Műanyag - modern és könnyű',
    'guide_personal_title': 'Mutasd meg ki vagy!',
    'guide_personal_desc':
        '✨ A STEAMflow-odnak TÉGED kell tükröznie!\n\nAkár egyedül, akár csoportban - készítsetek valami egyedit:\n\n• Válasszatok nektek tetsző színeket\n• Díszítsétek mintákkal vagy képekkel\n• Tegyétek saját műalkotásotokká\n\nNincs "helyes" vagy "helytelen" - csak a TI designotok!',
    'guide_complete_title': 'Készen állsz az építésre!',
    'guide_complete_desc':
        '🎉 Most már minden információd megvan!\n\nÖsszefoglaló:\n✓ 14 hang 2 sorban (7-7)\n✓ Elég nagy egy kéznek\n✓ Hely középen a szenzoroknak\n✓ Kreatív design ízlésed szerint\n\nJó szórakozást az építéshez! 🛠️',

    // Build STEAMflow Exercise - Guide Cards
    'build_guide_title_1': 'Üdv a STEAMflow-nál!',
    'build_guide_desc_1':
        'A STEAMflow a TE személyes hangszered! 🎵\n\nÚgy működik mint a varázslat: szenzorok érzékelik hol vannak a kezeid, és lejátsszák a megfelelő hangot. Nem kell hozzáérni!\n\nÉpítsük meg a felületet, ahol majd zenélni fogsz.',
    'build_guide_title_2': 'Hogyan működik',
    'build_guide_desc_2':
        'A STEAMflow-odnak két oldala van:\n\n👈 Bal oldal: 7 mélyebb hang (C3-tól H3-ig)\n👉 Jobb oldal: 7 magasabb hang (C4-től H4-ig)\n\nMozgasd a kezedet balra vagy jobbra az egyes oldalak felett - a szenzor érzékeli a pozíciót és lejátssza a megfelelő hangot!',
    'build_guide_title_3': 'A méret számít',
    'build_guide_desc_3':
        '📏 Te döntöd el a méretet!\n\n• Szélesség hangnként: 5 cm-t javasolunk (jól befér egy kéz)\n• Magasság/mélység: 15 cm-t javasolunk\n• Ezt később az appban is beállíthatod!\n\n💡 A szenzor ~40 cm-ig érzékel, így 7 hang × 5 cm = 35 cm tökéletesen működik!',
    'build_guide_title_4': 'Az agy középen',
    'build_guide_desc_4':
        '🧠 A szenzor egység a két hangszárny között helyezkedik el.\n\nTartalmazza az "agyat" (ESP32) és két ToF szenzort - egyik balra, másik jobbra néz.\n\n📐 Hagyj kb. 15-20 cm helyet középen ennek az egységnek.',
    'build_guide_title_5': 'Válaszd ki az anyagot',
    'build_guide_desc_5':
        '🎨 Építs amivel szeretnél!\n\n• 🧱 LEGO - könnyű építeni és változtatni\n• 🪵 Fa - stabil és klasszikus\n• 📦 Karton - gyors és ingyenes\n• 🖨️ 3D nyomtatás - ha van rá lehetőséged\n• 🧵 Szövet - puha és kényelmes\n\nBármi lapos működik!',
    'build_guide_title_6': 'Tedd a sajátoddá!',
    'build_guide_desc_6':
        '✨ Ez a TE hangszered!\n\n• Fesd ki kedvenc színeidre\n• Ragassz rá matricákat vagy díszeket\n• Írd rá a hangok neveit minden zónára\n• Legyen olyan vad vagy egyszerű amilyen akarod\n\nNincsenek szabályok - csak szórakozz vele!',
    'build_guide_title_7': 'Kezdjük el!',
    'build_guide_desc_7':
        '🎉 Gyors összefoglaló:\n\n✓ Két oldal, 7-7 hang\n✓ Javasolt: 5 cm széles, 15 cm mély hangnként\n✓ ~15-20 cm rés középen a szenzoroknak\n✓ Bármilyen lapos anyag működik\n✓ Díszítsd ahogy akarod!\n\nKész? Rajt! 🚀',

    // Build STEAMflow Animation Labels
    'build_anim_left_tones': 'Bal (Mélyebb)',
    'build_anim_right_tones': 'Jobb (Magasabb)',
    'build_anim_octave_3': 'C3-H3',
    'build_anim_octave_4': 'C4-H4',
    'build_anim_ready_to_build': 'Kezdjük el! 🚀',
    'build_anim_choose_material': 'Bármi lapos működik!',
    'build_anim_make_it_yours': '✨ A te designod, a te szabályaid! ✨',
    'build_anim_tof_detect': '← Szenzorok érzékelik a kezeidet →',
    'build_anim_gap_size': '15-20 cm',
    'build_anim_tones_per_side': '7 × 5cm = 35cm (javasolt)',
    'build_anim_5cm': '5 cm',
    'build_anim_15cm_depth': '15 cm mélység',

    // Build STEAMflow Exercise - Questions & UI
    'step_1_prerequisites': '1. lépés: Előfeltételek',
    'step_2_material': '2. lépés: Anyagok',
    'question_brain': 'Megvan a STEAMflow "agya"?',
    'brain_components':
        'Az agy a következőkből áll:\n• ESP32 mikrokontroller\n• Két ToF szenzor (VL53L0X)\n• Kábelezés és tápegység',
    'yes_i_have_it': 'Igen, megvan!',
    'electronics_ready': 'Az elektronikai modul kész',
    'no_not_yet': 'Nem, még nincs',
    'want_to_build': 'Szeretném megépíteni',
    'question_modules': 'Hogyan szeretnéd megépíteni a hang modulokat?',
    'modules_explanation':
        'A hang modulok azok a területek, ahol a kezeiddel játszol.',
    '3d_printed_modules': '3D nyomtatott modulok',
    '3d_modules_desc': 'Készen kapható modulok 3D nyomtatóból',
    'build_own_modules': 'Saját modulok építése',
    'build_own_desc': 'Légy kreatív saját anyagokkal',
    'reset_to_default_5cm': 'Alapértékre állítás (5 cm)',
    'configure_your_tones': 'Hangok beállítása',
    'configure_tones_full_desc':
        'Állítsd be a hangzónák szélességét az önépített hangszeredhez. A hangok széleit húzva módosíthatod a méretüket.',
    'done_celebration': 'Kész! 🎉',

    // Build STEAMflow - Redesigned Pages
    'build_welcome_title': 'Építsd meg a STEAMflow-od',
    'build_welcome_desc':
        'A STEAMflow egy érintésmentes hangszer. A szenzorok érzékelik hol vannak a kezeid és lejátsszák a megfelelő hangokat.\n\nMegvan az elektronika — most építsük meg a játékfelületet!',
    'build_layout_title': 'Az elrendezés',
    'build_layout_desc':
        'A hangszerednek két oldala van, mindkettőn 7 hang.\n\nA bal oldal mélyebb hangokat játszik (C3-tól H3-ig).\nA jobb oldal magasabb hangokat játszik (C4-től H4-ig).\n\nA szenzor egység középen ül, mindkét oldalt figyeli.',
    'build_dimensions_title': 'Ajánlott méret',
    'build_dimensions_desc':
        'Minden hangzónának kényelmesen be kell férnie a kezednek.\n\nAjánlott méretek:\n• Szélesség: 5 cm hangnként\n• Mélység: 15 cm\n\nEzeket a méreteket később az appban is módosíthatod.',
    'build_materials_title': 'Válaszd ki az anyagot',
    'build_materials_desc':
        'Építs bármilyen lapos és stabil anyagból. A szenzornak csak látnia kell a kezeidet mozogni a felület felett.',
    'build_summary_title': 'Készen állsz az építésre!',
    'build_summary_desc':
        'Minden megvan amire szükséged van. Építs a saját tempódban, aztán gyere vissza a hangszélességek beállításához.',
    'build_check_1': 'Két oldal 7-7 hanggal',
    'build_check_2': '~5 cm széles, ~15 cm mély hangnként',
    'build_check_3': '15-20 cm rés középen a szenzoroknak',
    'build_check_4': 'Bármilyen lapos anyag működik',
    'configure_tones_short': 'Hangok beállítása',
    'optional_step': 'Opcionális',
    'config_info_text':
        'Állítsd be minden hangzóna szélességét az épített hangszeredhez. Alapértelmezett: 5 cm.',
    'left_side_tones': 'Bal oldal (Mélyebb)',
    'right_side_tones': 'Jobb oldal (Magasabb)',

    // Build STEAMflow - Bevezető kérdések
    'build_intro_hardware_title': 'Megvan a szenzor egységed?',
    'build_intro_hardware_desc':
        'A szenzor egység a STEAMflow "agya" – a középső rész az elektronikával, ami érzékeli a kézmozdulataidat.',
    'build_intro_hardware_yes': 'Igen, megvan',
    'build_intro_hardware_no': 'Még nincs',
    'build_intro_hardware_no_desc': 'Hamarosan: Hogyan szerezd be vagy építsd meg a szenzor egységet',
    'build_intro_method_title': 'Hogyan szeretnél építeni?',
    'build_intro_method_desc':
        'Válaszd ki, hogyan szeretnéd elkészíteni a hangszer játékfelületét.',
    'build_intro_method_own': 'Saját építés',
    'build_intro_method_own_desc': 'Használd a saját anyagaidat – LEGO, fa, karton, stb.',
    'build_intro_method_3d': 'Otthoni 3D nyomtatás',
    'build_intro_method_3d_desc': 'Hamarosan: Nyomtatható tervek letöltése',
    'build_intro_method_prebuilt': 'Előre gyártott modulok',
    'build_intro_method_prebuilt_desc': 'Hamarosan: Kész modulok rendelése',
    'build_anim_hand_size': 'Kéz a mérethez',

    // Tone Configuration Page
    'reset_to_default_question': 'Alapértékre állítás?',
    'all_tones_reset_to':
        'Minden hang {width} cm szélességre lesz visszaállítva.',
    'reset': 'Visszaállítás',
    'reset_successful': 'Alapértékre visszaállítva',
    'drag_edges_instruction':
        'Húzd a hangok széleit a szélesség módosításához. Érintsd meg a hangot további lehetőségekért.',
    'ratio_label': 'Arány:',
    'selected_tone': 'Kiválasztott hang',
    'coming_soon_label': 'Hamarosan',
    'tones': 'Hangok',
    'ear_label': 'Fül',
    'steamflow_from_above': 'STEAMflow (felülről)',
    'low_to_high': 'mély → magas',
    'oscillation_perpendicular': 'Rezgés ↕ merőleges a terjedésre →',
    'string_vibrates_transversal': 'A húr FEL és LE rezeg (transzverzális)',
    'particle_oscillates_rest': 'Részecske oszcillál\na nyugalmi helyzet körül',
    'energy_travels': 'Energia továbbhalad →',
    'speaker_label': 'Hangszóró',
    'already_default': 'Már alapértéken van',
    'total_range': 'Teljes tartomány',
    'left_range': 'Bal (C3-H3)',
    'right_range': 'Jobb (C4-H4)',
    'view_from_above': 'Nézet felülről',
    'sensor': 'Szenzor',
    'apply_to_all': 'Alkalmazás mindegyikre',
    'cm_width': 'cm szélesség',
    'show_realtime_measurements': 'Valós idejű mérések megjelenítése',
    'realtime_measurements_desc':
        'Ha be van kapcsolva, a csatlakoztatott eszköz élő távolságméréseit jeleníti meg a kalibráláshoz.',
    'requires_ble_connection': 'BLE kapcsolat szükséges',
    'left_distance': 'Bal',
    'right_distance': 'Jobb',
    'out_of_range': 'Tartományon kívül',
    'show_live_distances': 'Távolságok mutatása',
    'show_waveform': 'Hullámok mutatása',
    'waves': 'Hullámok',
    'mm': 'mm',

    // Exercise: Schallausbreitung (How Does Sound Travel?)
    'schallausbreitung_title': 'Hogyan terjed a hang a levegőben?',
    'schallausbreitung_full_desc':
        'Fedezd fel hogyan terjednek a hanghullámok a levegőben - longitudinális és transzverzális hullámok',

    // Wave Types Exercise Content
    'wave_card_1_title': 'Longitudinális és transzverzális hullámok',
    'wave_card_1_desc':
        'A hang rezgéseken keresztül terjed. Két fő hullámtípus létezik:\n\n• Longitudinális hullám: A részecskék a terjedési irányban oszcillálnak (mint a hang a levegőben)\n• Transzverzális hullám: A részecskék MERŐLEGESEN oszcillálnak a terjedési irányra (mint egy gitárhúr)',
    'wave_card_2_title': 'Longitudinális hullámok - A rugó',
    'wave_card_2_desc':
        'Képzelj el egy rugót: Ha megnyomod az egyik végét, egy összenyomódás fut végig a rugón.\n\nA hang ugyanígy működik! A levegő részecskéi felváltva összenyomódnak (kompresszió) és szétterjednek (ritkulás). A részecskék IDE-ODA oszcillálnak – ugyanabba az irányba, amerre a hullám terjed.',
    'wave_card_3_title': 'Transzverzális hullámok',
    'wave_card_3_desc':
        'A transzverzális hullámoknál a részecskék MERŐLEGESEN oszcillálnak a terjedési irányra.\n\nPélda: Egy gitárhúr fel-le rezeg, de a hullám a húr mentén halad. A levegőben a hang CSAK longitudinális hullámként terjed!',
    'wave_card_4_title': 'A húrtól a levegőig',
    'wave_card_4_desc':
        'Amikor megpendítesz egy húrt, az oldalirányban rezeg (transzverzális hullám). Ez a mozgás összenyomja és szétnyomja a levegő részecskéit.\n\nÍgy lesz a húr transzverzális hullámából longitudinális hullám a levegőben – a hang, amit hallunk!',
    'wave_card_5_title': 'Fontos: A részecskék nem utaznak!',
    'wave_card_5_desc':
        'A levegő részecskéi közel maradnak a nyugalmi helyzetükhöz. Csak ide-oda oszcillálnak, de nem "repülnek" át a levegőn.\n\nCsak az ENERGIA halad részecskéről részecskére – mint egy mexikói hullám a stadionban!',
    'wave_intermediate': 'Középhaladó',
    'to_exercise': 'Feladathoz',
    'complete_exercise': 'Feladat befejezése',
    'frequency_label': 'Frekvencia: ',
    'amplitude_volume': 'Amplitúdó (Hangerő)',
    'what_affect_freq_amp': 'Mit befolyásol a frekvencia és az amplitúdó?',
    'frequency_pitch_title': 'Frekvencia (Hangmagasság)',
    'frequency_pitch_point_1':
        'Meghatározza, milyen GYORSAN oszcillálnak a részecskék ide-oda',
    'frequency_pitch_point_2':
        'Magas frekvencia = Gyorsabb oszcilláció = rövidebb hullámhossz',
    'frequency_pitch_point_3':
        'Alacsony frekvencia = Lassabb oszcilláció = hosszabb hullámhossz',
    'frequency_pitch_point_4':
        'A részecskék magas hangoknál többször mozognak másodpercenként',
    'amplitude_volume_title': 'Amplitúdó (Hangerő)',
    'amplitude_point_1':
        'Meghatározza, milyen MESSZIRE mozdulnak el a részecskék a nyugalmi helyzetüktől',
    'amplitude_point_2':
        'Magas amplitúdó = Messzebb mozduló részecskék = hangos hang',
    'amplitude_point_3':
        'Alacsony amplitúdó = Kevésbé mozduló részecskék = halk hang',
    'amplitude_point_4':
        'A mozgási távolság (nem a sebesség!) változik a hangerővel',
    'particles_dont_travel':
        'Fontos: A részecskék maguk nem utaznak a hullámmal! Csak a helyükön oszcillálnak. Csak az ENERGIA adódik át részecskéről részecskére – mint egy mexikói hullám!',
    'task': 'Feladat',
    'task_connected':
        'Helyezd a kezedet a hangszerre és hozz létre hangokat. Figyeld meg, hogyan terjednek a hanghullámok!',
    'task_not_connected':
        'Érintsd meg fent egy hangot a lejátszáshoz. Figyeld meg, hogyan terjednek a hanghullámok!',
    'steamflow_connected': 'STEAMflow csatlakoztatva – legjobb élmény!',
    'connect_steamflow_hint':
        'Csatlakoztasd a STEAMflow-t a legjobb élményért, vagy válassz hangokat érintéssel.',
    'exercise_uses_different_tones':
        'Ez a feladat más hangokat használ, mint a STEAMflow eszköz, hogy a hanghullámok jobban láthatóak legyenek.',
    'what_you_see': 'Amit látsz',
    'white_dots_particles': 'Fehér pontok = Légrészecskék',
    'purple_dots_particles':
        'Lila pontok = Jelölt részecskék (a nyugalmi helyzetük körül oszcillálnak)',
    'circular_rings_waves':
        'Kör alakú gyűrűk = A hanghullámok minden irányban terjednek',
    'higher_tone_rings':
        'Minél magasabb a hang, annál szorosabbak a hullámgyűrűk',
    'super_gemacht': 'Szuper munka! 🎉',
    'learned_longitudinal':
        'Megtanultad, hogyan terjed a hang longitudinális hullámként a levegőben és hogyan keletkeznek transzverzális hullámok szilárd testekben.',
    'longitudinal': 'Longitudinális',
    'in_propagation_direction': 'A terjedési irányban',
    'transversal': 'Transzverzális',
    'perpendicular_to_it': 'Merőlegesen rá',
    'back_to_overview': 'Vissza az áttekintéshez',
    'compression_label': 'Kompresszió (összenyomott)',
    'rarefaction_label': 'Ritkulás (szétterült)',
    'longitudinal_label': 'LONGITUDINÁLIS',
    'transversal_label': 'TRANSZVERZÁLIS',
    'wave_spreads': 'A hullám terjed',
    'pressure_wave_spring': 'A nyomáshullám végighalad a rugón',
    'air_pushed_longitudinal':
        'A levegő IDE-ODA tolódik (longitudinális) → Hang!',

    // Sound Propagation Lesson Steps
    'sound_prop_intro_1':
        'A hang láthatatlan, de mindenhol körülöttünk van. Hogyan jut el egyik helyről a másikra?',
    'sound_prop_intro_2':
        'Fedezzük fel együtt, hogyan terjednek a hanghullámok a levegőben!',
    'sound_prop_longitudinal_1':
        'Kétféle hullám létezik: longitudinális és transzverzális. A longitudinális hullámoknál a részecskék a hullám terjedési irányában rezegnek.',
    'sound_prop_longitudinal_2':
        'A hang a levegőben longitudinális hullám - a légrészecskék oda-vissza mozognak, ugyanabba az irányba, amerre a hang halad!',
    'sound_prop_spring_1':
        'Képzelj el egy rugót: ha megnyomod az egyik végét, egy nyomáshullám halad végig rajta.',
    'sound_prop_spring_2':
        'A hang pontosan így működik! A kompresszió és ritkulás területei haladnak át a levegőn.',
    'sound_prop_transverse_1':
        'A transzverzális hullámoknál a részecskék MERŐLEGESEN rezegnek a hullám irányára.',
    'sound_prop_transverse_2':
        'Egy gitárhúr fel-le rezeg - ez transzverzális hullám! De a levegőben a hang csak longitudinális hullámként terjedhet.',
    'sound_prop_string_1':
        'Amikor egy húr oldalirányban rezeg, nyomja és húzza a körülötte lévő légrészecskéket.',
    'sound_prop_string_2':
        'Így válik a húr transzverzális mozgása longitudinális hanghullámmá a levegőben!',
    'sound_prop_particles_1':
        'Fontos: A légrészecskék maguk NEM utaznak a hullámmal!',
    'sound_prop_particles_2':
        'Csak a helyükön rezegnek - mint egy mexikói hullám a stadionban. Csak az ENERGIA halad tovább!',
    'sound_prop_exercise_start':
        'Most itt az idő, hogy lássuk működés közben! Játssz le néhány hangot és figyeld meg, hogyan terjednek a hanghullámok.',
    'tap_to_continue': 'Érintsd meg a folytatáshoz',
    'transverse_oscillation_label': 'Rezgés ↕ merőleges a terjedésre →',
    'string_vibrates_label': 'A húr FEL és LE rezeg (transzverzális)',
    'particle_oscillates_label': 'A részecske rezeg\na nyugalmi helyzet körül',

    // Exercise: Frequency & Pitch
    'frequency_pitch': 'Frekvencia és hangmagasság',
    'frequency_pitch_desc':
        'Értsd meg a rezgési frekvencia és a hangmagasság közötti kapcsolatot',

    // Exercise: Sound Speed
    'sound_speed': 'Hangsebesség',
    'sound_speed_desc': 'Milyen gyorsan terjed a hang különböző anyagokban?',

    // Exercise common
    'exercise_simple': 'Egyszerű',
    'exercise_easy': 'Könnyű',
    'exercise_medium': 'Közepes',
    'exercise_entry': 'Kezdő',
    'exercise_locked': 'Zárolt',
    'minutes': 'perc',

    // Tone Matching Exercise
    'understand_tones_title': 'Hangok megértése és felismerése',
    'understand_tones_desc':
        'A hang a levegőben terjedő rezgések által keletkezik. Minden hangnak van egy adott frekvenciája, ami meghatározza, milyen magas vagy mély. A füled képes megkülönböztetni a különböző hangokat. Gyakorlással megtanulhatod pontosan felismerni és visszajátszani a hangokat.',
    'your_steamflow_title': 'A STEAMflow-od',
    'your_steamflow_desc':
        'A STEAMflow-nak 14 hangja van egy sorban elrendezve. Minden hangnak saját pozíciója és frekvenciája van.',
    'how_it_works_title': 'Így működik',
    'how_it_works_desc':
        'Hallasz egy hangot. Próbáld meg pontosan azt a hangot lejátszani a STEAMflow-odon. Ha eltalálod, folytathatod!',
    'learn_tones': 'Hangok tanulása',
    'start_exercise': 'Gyakorlat indítása',
    'lets_go': 'Kezdjük!',
    'replay_tone': 'Hang újrajátszása',
    'wrong': 'Hibás',
    'played': 'Lejátszott',
    'listen_to_tone': 'Hallgasd meg a hangot, majd játszd le!',
    'playing_tone': 'Hang lejátszása...',
    'play_matching_tone': 'Játszd le a megfelelő hangot',
    'waiting_release': 'Engedd el a folytatáshoz...',
    'exercise_complete': 'Gyakorlat befejezve!',
    'you_matched_tones': '{count} hangot helyesen egyeztettél!',
    'back_to_explanation': 'Vissza a magyarázathoz',
    'not_connected_exercise':
        'Nincs csatlakoztatva - használd az alábbi virtuális gombokat',
    'steamflow_not_connected': 'STEAMflow nincs csatlakoztatva',
    'need_bluetooth_connection':
        'Bluetooth kapcsolat szükséges a STEAMflow-oddal a gyakorlatokhoz.',
    'tone_matching_title': 'Hangok felismerése',
    'listening_now': 'Figyelj jól...',
    'perfect_release': 'Tökéletes! Engedd el a befejezéshez 🎉',
    'tap_tone_heard': 'Érintsd meg a hallott hangot',
    'playing_tone_dots': 'Lejátszás...',
    'hear_tone_again': 'Hang újra',
    'exercise_completed': 'Gyakorlat befejezve!',
    'great_recognized_tones':
        'Nagyszerű! Az összes hangot helyesen felismerted.',
    'practice_again': 'Újra gyakorlás',
    'continue_to_sounds': 'Tovább a hanggyakorlathoz',
    'correct_release_continue': 'Helyes! Engedd el a folytatáshoz',
    'play_tone_after': 'Játszd le a hangot!',
    'total_played': 'Összes lejátszott',
    'listen_carefully_dots': 'Figyelj jól...',
    'playing_dots': 'Lejátszás...',
    'replay_tone_btn': 'Hang újrajátszása',
    'tap_heard_tone': 'Érintsd meg a hallott hangot',
    'left_hand': 'Bal kéz',
    'right_hand': 'Jobb kéz',
    'perfect_release_complete': 'Tökéletes! Engedd el a befejezéshez 🎉',
    'exercise_completed_title': 'Gyakorlat befejezve!',

    // Registration language selection
    'select_language': 'Nyelv választása',
    'preferred_language': 'Preferált nyelv',
    'language_saved_to_account': 'Nyelvi beállítás mentve a fiókodba',

    // ============================================
    // GAME PAGES - Additional strings
    // ============================================
    'device_not_connected': 'Eszköz nincs csatlakoztatva',
    'connect_to_play_game':
        'Kérjük, csatlakoztasd a STEAMflow eszközödet a játékhoz.',
    'go_back': 'Vissza',
    'start_game': 'Játék indítása',
    'start_challenge': 'Kihívás indítása',
    'start_test': 'Teszt indítása',
    'challenge_failed': 'Kihívás sikertelen!',
    'times_up': 'Lejárt az idő!',
    'correct_hits': 'Helyes találatok',
    'wrong_hits': 'Hibás találatok',
    'hit_target_tones':
        'Találd el a célhangokat a megfelelő sorrendben. Légy gyors a bónuszpontokért!',
    'hit_tones_fast':
        'Találd el a célhangokat olyan gyorsan, amilyen gyorsan tudsz! 30 másodperced van.',
    'watch_repeat_pattern':
        'Figyeld meg a mintát, majd ismételd meg úgy, hogy a kezeidet mozgatva ugyanazokat a hangokat játszod el a megfelelő sorrendben.',
    'level_reached': '{level}. szint elérve',
    'level_complete': 'Szint teljesítve!',
    'hit_tones_in_order': 'Találd el ezeket a hangokat sorrendben:',

    // ============================================
    // SETTINGS PAGE - Additional strings
    // ============================================
    'change_password': 'Jelszó módosítása',
    'change_grade': 'Osztály módosítása',
    'grade_updated': 'Osztály sikeresen frissítve',
    'failed_update_grade': 'Nem sikerült frissíteni az osztályt',
    'current_password': 'Jelenlegi jelszó',
    'new_password': 'Új jelszó',
    'confirm_new_password': 'Új jelszó megerősítése',
    'password_changed': 'Jelszó sikeresen módosítva',
    'username_updated': 'Felhasználónév sikeresen frissítve',
    'enter_new_username': 'Add meg az új felhasználóneved',
    'username_cannot_empty': 'A felhasználónév nem lehet üres',
    'this_is_current_username': 'Ez a jelenlegi felhasználóneved',
    'username_at_least_3':
        'A felhasználónévnek legalább 3 karakterből kell állnia',
    'error_checking_username': 'Hiba a felhasználónév ellenőrzésekor',
    'enter_current_password': 'Kérjük, add meg a jelenlegi jelszavadat',
    'enter_new_password': 'Kérjük, adj meg egy új jelszót',
    'passwords_not_match': 'A jelszavak nem egyeznek',
    'enter_password_to_delete': 'Add meg a jelszavadat a megerősítéshez',
    'delete_account_warning':
        'Ez a művelet nem visszavonható. Minden adatod véglegesen törlődik.',
    'change': 'Módosítás',

    // Profile settings - Role-specific
    'school_organization': 'Iskola / Szervezet',
    'change_school': 'Iskola módosítása',
    'school_updated': 'Iskola sikeresen frissítve',
    'failed_update_school': 'Nem sikerült frissíteni az iskolát',
    'school_name_required': 'Iskola neve kötelező',
    'school_name_too_short':
        'Az iskola nevének legalább 2 karakterből kell állnia',
    'not_set': 'Nincs megadva',
    'school': 'Iskola',
    'grade_required': 'Osztály kötelező',
    'enter_your_grade': 'Add meg az osztályodat',
    'grade_class_example': 'pl. 5.A, 10. osztály, 7. évfolyam',

    // My Class page
    'my_class': 'Osztályom',
    'class_management': 'Osztály kezelése',
    'your_classes': 'Osztályaid',
    'no_classes_yet': 'Még nincsenek osztályok',
    'create_class': 'Osztály létrehozása',
    'join_class': 'Csatlakozás osztályhoz',
    'class_code': 'Osztálykód',
    'students': 'Diákok',
    'teacher': 'Tanár',
    'class_info': 'Osztály információk',
    'class_settings': 'Osztály beállítások',
    'leave_class': 'Osztály elhagyása',
    'leave_class_question': 'Elhagyod az osztályt?',
    'leave_class_confirm': 'Biztosan el akarod hagyni "{name}" osztályt?',
    'leave_class_warning':
        'Elveszted a hozzáférést az osztály feladataihoz és a haladásod törlésre kerül.',
    'left_class_success': 'Elhagytad az osztályt',
    'leave': 'Elhagyás',
    'delete_class': 'Osztály törlése',
    'delete_class_confirm': 'Biztosan törölni akarod "{name}" osztályt?',
    'delete_class_question': 'Osztály törlése?',
    'delete_class_warning':
        'Ez eltávolít minden diákot, feladatot és haladási adatot. Ez a művelet nem visszavonható.',
    'class_deleted_success': 'Osztály sikeresen törölve',
    'remove_student_question': 'Diák eltávolítása?',
    'remove_student_confirm':
        'Biztosan el akarod távolítani {name} diákot az osztályból?',
    'student_removed_success': 'Diák eltávolítva az osztályból',
    'class_name': 'Osztály neve',
    'class_description': 'Leírás (opcionális)',
    'create_class_success': 'Osztály sikeresen létrehozva',
    'join_class_success': 'Sikeresen csatlakoztál az osztályhoz',
    'joining_class': 'Csatlakozás folyamatban...',
    'invalid_class_code': 'Érvénytelen vagy inaktív osztálykód',
    'already_in_class': 'Már tagja vagy ennek az osztálynak',
    'join_permission_error': 'Nem sikerült csatlakozni. Kérlek próbáld újra.',
    'copy_class_code': 'Osztálykód másolása',
    'copy_code': 'Kód másolása',
    'code_copied': 'Kód vágólapra másolva',
    'share_class_code': 'Osztálykód megosztása',
    'invite_students': 'Diákok meghívása',
    'share_code_message': 'Csatlakozz az osztályomhoz ezzel a kóddal: {code}',
    'share_code_or_add_students':
        'Oszd meg az osztálykódot vagy adj hozzá diákokat közvetlenül.',
    'no_students_yet': 'Még nem csatlakozott diák',
    'student_count': '{count} diák',
    'view_student_progress': 'Haladás megtekintése',
    'view_progress': 'Haladás megtekintése',
    'remove_student': 'Diák eltávolítása',
    'remove': 'Eltávolítás',
    'create_your_first_class':
        'Hozd létre az első osztályodat a diákokkal való kezdéshez.',
    'join_class_to_start':
        'Csatlakozz egy osztályhoz a tanárodtól kapott kóddal.',
    'joined_classes': 'Csatlakozott osztályok',
    'unknown_class': 'Ismeretlen osztály',
    'create': 'Létrehozás',
    'join': 'Csatlakozás',
    'joined': 'Csatlakozott',
    'manage_your_classes': 'Kezeld az osztályaidat és diákjaidat',
    'view_your_class': 'Tekintsd meg az osztályodat és feladataidat',
    'more_options': 'További lehetőségek',
    'student': 'Diák',
    'assignments': 'Feladatok',
    'classmates': 'Osztálytársak',
    'my_progress': 'Haladásom',
    'subject': 'Tantárgy',
    'no_assignments_yet': 'Még nincsenek feladatok',
    'create_assignments_for_students': 'Hozz létre feladatokat a diákjaidnak.',
    'teacher_will_add_assignments': 'A tanárod fog ide feladatokat hozzáadni.',
    'create_assignment': 'Feladat létrehozása',
    'new': 'Új',
    'no_progress_data': 'Még nincsenek haladási adatok',
    'add_students_to_see_progress':
        'Adj hozzá diákokat a haladási adatok megtekintéséhez.',
    'progress_not_available': 'Haladás követése hamarosan',
    'no_classmates_yet': 'Még nem csatlakoztak osztálytársak',
    'progress_coming_soon':
        'A haladás követése hamarosan elérhető. Teljesítsd a feladatokat, hogy itt lásd az eredményeidet.',
    'pending': 'Folyamatban',
    'add_student': 'Diák hozzáadása',
    'add_students': 'Diákok hozzáadása',
    'send_invite': 'Meghívó küldése',
    'create_account_description':
        'Hozz létre felhasználónév/jelszó fiókot a diáknak. Később hozzáadhatja az email címét.',
    'invite_description':
        'Küldj meghívó emailt. A diák ezzel tudja létrehozni a fiókját és csatlakozni az osztályodhoz.',
    'create_student_account': 'Diák fiók létrehozása',
    'send_invitation': 'Meghívó küldése',
    'student_account_created': 'Diák fiók létrehozva',
    'share_credentials': 'Oszd meg ezeket a belépési adatokat a diákkal:',
    'change_password_reminder':
        'A diáknak az első bejelentkezés után meg kell változtatnia a jelszavát.',
    'credentials_copied': 'Belépési adatok másolva!',
    'invitation_sent': 'Meghívó elküldve!',
    'username_email_in_use':
        'Ez a felhasználónév vagy email már használatban van',
    'add_student_error':
        'Nem sikerült hozzáadni a diákot. Kérlek próbáld újra.',
    'required': 'Kötelező',
    'username_format_error':
        'A felhasználónév 3-20 karakter lehet (betűk, számok, aláhúzás)',
    'email_invalid': 'Kérlek adj meg érvényes email címet',

    // Student invitation system
    'class_invitation': 'Osztály meghívó',
    'invited_by': 'Meghívó: {name}',
    'decline': 'Elutasítás',
    'accept': 'Elfogadás',
    'decline_invitation': 'Meghívó elutasítása',
    'decline_invitation_confirm':
        'Biztosan elutasítod a meghívót a(z) "{class}" osztályba?',
    'joined_class_success': 'Sikeresen csatlakoztál a(z) "{class}" osztályhoz!',
    'invitation_accept_error':
        'Nem sikerült elfogadni a meghívót. Kérlek próbáld újra.',
    'invitation_declined': 'Meghívó elutasítva',
    'invitation_decline_error':
        'Nem sikerült elutasítani a meghívót. Kérlek próbáld újra.',
    'pending_invitations': 'Függőben lévő meghívók',
    'invite_existing': 'Meglévő meghívása',
    'invite_existing_description':
        'Keress felhasználónév alapján, hogy meghívj egy létező felhasználót az osztályodba.',
    'search_by_username': 'Keresés felhasználónév alapján',
    'user_not_found': 'Felhasználó nem található',
    'try_creating_account': 'Próbálj inkább fiókot létrehozni számára',
    'generated_username': 'Generált felhasználónév',
    'username_auto_generated': 'A felhasználónév automatikusan generálódik',
    'username_already_taken': 'Ez a felhasználónév már foglalt',
    'invitation_already_pending':
        'Ennek a felhasználónak már van függőben lévő meghívója',
    'user_already_in_class': 'Ez a felhasználó már tagja az osztálynak',
    'invitation_sent_to_user': 'Meghívó elküldve: {username}',
    'create_account_for_student': 'Fiók létrehozása diáknak',
    'send_invitation_btn': 'Meghívó küldése',
    'temporary_password': 'Ideiglenes jelszó',
    'copy_credentials': 'Belépési adatok másolása',
    'password_change_required': 'Jelszó módosítás szükséges',
    'password_change_message':
        'Létre kell hoznod egy új jelszót a folytatás előtt.',
    'password_changed_success': 'Jelszó sikeresen módosítva!',
    'password_change_error':
        'Nem sikerült módosítani a jelszót. Kérlek próbáld újra.',
    'you': 'Te',
    'cannot_invite_yourself': 'Nem hívhatod meg magadat a saját osztályodba',
    'creating_student_account': 'Diákfiók létrehozása...',
    'account_created_successfully': 'Fiók sikeresen létrehozva!',
    're_authenticating': 'Újra hitelesítés...',

    // Student onboarding flow
    'onboarding_welcome_setup': 'Üdvözlő beállítás',
    'onboarding_welcome': 'Üdvözöl a STEAMflow!',
    'onboarding_teacher_created_account':
        'A tanárod létrehozott neked egy fiókot. Állítsuk be!',
    'onboarding_confirm_name': 'Erősítsd meg a neved',
    'onboarding_display_name': 'Megjelenített név',
    'onboarding_your_full_name': 'A teljes neved',
    'onboarding_name_visible': 'Ez a név látható lesz a tanárod számára.',
    'onboarding_name_required': 'A név megadása kötelező',
    'onboarding_create_password': 'Hozd létre a jelszavad',
    'onboarding_replace_temp_password':
        'Cseréld le az ideiglenes jelszavadat egy biztonságosra.',
    'onboarding_new_password': 'Új jelszó',
    'onboarding_confirm_password': 'Jelszó megerősítése',
    'onboarding_password_requirements': 'Legalább 6 karakter',
    'onboarding_choose_language': 'Válaszd ki a nyelved',
    'onboarding_language_change_later':
        'Ezt később módosíthatod a beállításokban.',
    'onboarding_confirm_username': 'Erősítsd meg a felhasználóneved',
    'onboarding_username_for_login': 'Ezzel fogsz bejelentkezni.',
    'onboarding_username_requirements':
        'Csak kisbetűk, számok, pontok és aláhúzások',
    'onboarding_username_too_short':
        'A felhasználónév legalább 3 karakter legyen',
    'onboarding_username_taken': 'Ez a felhasználónév már foglalt',
    'onboarding_almost_done': 'Majdnem kész!',
    'onboarding_review_complete':
        'Ellenőrizd az adataidat és fejezd be a beállítást.',
    'onboarding_name': 'Név',
    'onboarding_joining_class': 'Csatlakozás osztályhoz',
    'onboarding_teacher': 'Tanár',
    'onboarding_complete_setup': 'Beállítás befejezése',
    'onboarding_student': 'Diák',

    // Teacher-created account registration
    'enter_teacher_credentials': 'Add meg a belépési adataidat',
    'teacher_credentials_description':
        'Add meg a felhasználónevet és az ideiglenes jelszót, amit a tanárod adott.',
    'enter_credentials': 'Kérlek add meg a felhasználónevet és jelszót',
    'verify_account': 'Fiók ellenőrzése',
    'verifying': 'Ellenőrzés...',
    'verify_and_continue': 'Ellenőrzés & Tovább',
    'account_verified': 'Fiók ellenőrizve! Folytasd a profilod beállítását.',
    'account_already_activated_use_login':
        'Ez a fiók már aktiválva van. Kérlek használd a bejelentkezési oldalt.',
    'account_not_activated_use_register':
        'A fiókodat először aktiválni kell. Kérlek menj a Regisztráció → Diák → „A tanárom hozta létre a fiókomat" opcióhoz a beállítás befejezéséhez.',
    'confirm_your_profile': 'Erősítsd meg a profilodat',
    'confirm_profile_description':
        'Ellenőrizd és módosítsd a neved és felhasználóneved, ha szükséges.',
    'username_can_be_changed': 'Ezt később módosíthatod a beállításokban',
    'next_choose_language': 'Ezután kiválaszthatod a nyelvet.',
    'you_will_join_class': 'Csatlakozni fogsz a tanárod osztályához',
    'joining_class_label': 'Csatlakozás osztályhoz',

    // Teacher-created student accounts management
    'pending_activation': 'Aktiválás függőben',
    'created_accounts': 'Létrehozott fiókok',
    'waiting_for_activation': 'Várakozik aktiválásra',
    'teacher_created_account': 'Tanár által létrehozott fiók',
    'credentials_visible_until_activated':
        'Belépési adatok láthatók aktiválásig',
    'delete_created_account_confirm':
        'Ez véglegesen törli a fiókot. A diák nem fog tudni bejelentkezni.',
    'leave_empty_auto_generate': 'Hagyd üresen az automatikus generáláshoz',
    're_invite': 'Újra meghívás',
    'can_invite_again': 'Újra meghívhatod ezt a felhasználót',
    'error_dismissing_invitation': 'Nem sikerült elvetni a meghívót',
    'declined_invitation': 'Elutasított meghívó',
    'declined_invitations': 'Elutasított meghívók',
    'error_canceling_invitation': 'Nem sikerült visszavonni a meghívót',
    'cancel_invitation': 'Meghívó visszavonása',
    'new_password_optional': 'Új jelszó (opcionális)',
    'password_reset_success': 'A jelszó vissza lett állítva',

    // Link email for teacher-created accounts
    'link_email': 'E-mail összekapcsolása',
    'link_email_desc': 'Add hozzá az e-mail címed a fiók visszaállításához',
    'email_linked_success': 'E-mail sikeresen összekapcsolva',

    // ============================================
    // RECORDINGS PAGE - Date strings
    // ============================================
    'today': 'Ma',

    // ============================================
    // GAMES PAGE - Stats
    // ============================================
    'overall_stats': 'Összesített statisztika',
    'leaderboard': 'Ranglista',
    'top_players': 'Top játékosok',
    'rank': 'Helyezés',
    'no_leaderboard_data': 'Még nincs eredmény. Legyél te az első!',
    'loading_leaderboard': 'Ranglista betöltése…',
    'best_label': 'Legjobb',
    'level_label': 'Szint',

    // ============================================
    // SONG PAGES - Play & Tutorial modes
    // ============================================
    'play_mode_label': 'JÁTÉK MÓD',
    'learn_mode_label': 'TANULÁS MÓD',
    'change_mode': 'Mód váltása',
    'how_it_works': 'Hogyan működik',
    'start_playing': 'Játék indítása',
    'active_tones': 'Aktív hangok',
    'progress': 'Haladás',
    'play_this_note': 'Játszd le ezt a hangot',
    'play_these_notes': 'Játszd le ezeket a hangokat egyszerre',
    'both_hands': 'Mindkét kéz!',
    'next_label': 'Következő:',
    'see_note_next': 'Látni fogod, melyik hangot kell lejátszanod következőnek',
    'play_notes_order': 'Játszd le a hangokat sorrendben, a saját tempódban',
    'see_performance_score': 'Nézd meg a teljesítményedet a végén',
    'no_pressure_tip':
        'Nincs nyomás! Játssz a saját tempódban és próbáld eltalálni a megfelelő hangokat.',
    'connect_device_to_start':
        'Kérjük, csatlakoztasd a STEAMflow eszközt az indításhoz',
    'left_row': 'Bal',
    'right_row': 'Jobb',
    'listen_note': 'Hallgasd meg minden hangot',
    'play_back': 'Majd játszd vissza',
    'master_song': 'Ismételd, amíg elsajátítod a dalt',
    'app_plays_waits':
        'Az app lejátssza a hangot, majd megvárja, hogy visszajátszd',
    'slow_mode': 'Lassú mód',
    'slow_mode_desc': 'Hangok lassabb ütemben',
    'start_tutorial': 'Tanulás indítása',

    // ============================================
    // 404 / NOT FOUND PAGE
    // ============================================
    'page_not_found': 'Az oldal nem található',
    'page_not_found_desc':
        'Hoppá! A keresett oldal nem létezik vagy át lett helyezve.',
    'go_to_home': 'Főoldalra',

    // ============================================
    // DEVICE PICKER / BLUETOOTH WIDGETS
    // ============================================
    'scanning_for_devices': 'Közeli eszközök keresése...',
    'searching_for_devices': 'Eszközök keresése...',
    'make_sure_bluetooth_enabled':
        'Győződj meg róla, hogy a Bluetooth be van kapcsolva',
    'signal_excellent': 'Kiváló',
    'signal_good': 'Jó',
    'signal_fair': 'Megfelelő',
    'signal_weak': 'Gyenge',
    'bluetooth_not_available': 'Bluetooth nem elérhető',
    'bluetooth_not_available_browser':
        'A Bluetooth nem érhető el ebben a böngészőben. Kérjük, használj támogatott böngészőt vagy a natív alkalmazást.',
    'currently_using': 'Jelenleg használt',

    // ============================================
    // RECORDING WIDGETS
    // ============================================
    'record_session': 'Felvétel indítása',
    'tap_to_start_recording': 'Érintsd meg a teljesítményed rögzítéséhez',

    // ============================================
    // AI ASSISTANT
    // ============================================
    'logout_confirmation': 'Kijelentkezés',
    'logout_confirmation_message': 'Biztosan ki szeretnél jelentkezni?',
    'logout': 'Kijelentkezés',
    'enter_username': 'Add meg a felhasználóneved',
    'device_disconnected': 'Eszköz leválasztva',
    'sound_toggled': 'Hangbeállítások frissítve',

    // AI Personalization
    'ai_suggestions': 'AI Javaslatok',
    'ai_learning_tips': 'Tanulási tippek',
    'ai_sensor_tips': 'Szenzor tippek',
    'ai_generating_tips': 'Személyre szabott tippek generálása...',
    'personalized_for_you': 'Személyre szabva neked',
    'sensor_too_close':
        'A kezed nagyon közel van a szenzorhoz - próbálj kicsit hátrébb menni',
    'sensor_out_of_range': 'A kezed kívül esik a szenzor hatótávolságán',
    'sensor_move_closer': 'Próbáld közelebb vinni a kezed a szenzorhoz',

    // ============================================
    // HARMONICS EXERCISE
    // ============================================
    'harmonics_title': 'Felharmonikusok',
    'harmonics_full_desc':
        'Tanuld meg, hogyan jön létre a hang és a hangszín a felharmonikusok által',

    // Dóri dialogue - Introduction
    'dori_harmonics_intro_1':
        'Üdvözöllek! 🎵 Ma valami csodálatosat fedezünk fel: hogyan hozzák létre a különböző hangszerek egyedi hangjukat!',
    'dori_harmonics_intro_2':
        'Elgondolkodtál már azon, hogy miért szól másképp egy zongora és egy fuvola, még ha ugyanazt a hangot játsszák is? Derítsük ki!',

    // Dóri dialogue - Fundamental
    'dori_harmonics_fundamental_1':
        'Amikor megpendítesz egy húrt, az rezegni kezd. Ezt az egyszerű rezgést ALAPFREKVENCIÁNAK nevezzük.',
    'dori_harmonics_fundamental_2':
        'Az egész húr ide-oda leng - ez határozza meg a hallott hang MAGASSÁGÁT.',
    'dori_harmonics_fundamental_3':
        'Koppints, hogy halld az alapfrekvenciát! Ez csak EGY frekvencia - tiszta hang. 🎵',

    // Dóri dialogue - Overtones
    'dori_harmonics_overtones_1':
        'De itt jön a varázslat: a húrok nem csak egyféleképpen rezegnek!',
    'dori_harmonics_overtones_2':
        'Kisebb szakaszokban is rezegnek, FELHARMONIKUSOKAT (vagy felhangokat) hozva létre. Ezek az alapfrekvencia többszörösei.',
    'dori_harmonics_overtones_3':
        'A 2. felharmonikus kétszer olyan gyorsan rezeg, a 3. háromszor olyan gyorsan, és így tovább! Ezek nem változtatják meg a hangmagasságot - a HANGSZÍNT változtatják!',

    // Dóri dialogue - Spectrum
    'dori_harmonics_spectrum_1':
        'A hangot grafikonként is ábrázolhatjuk! Az X-tengely a FREKVENCIÁT mutatja (Hertzben - Hz), az Y-tengely az INTENZITÁST (decibelben - dB).',
    'dori_harmonics_spectrum_2':
        'Minden oszlop egy felharmonikust képvisel. Minél magasabb az oszlop, annál hangosabb az a frekvencia. Ezt SPEKTRUMNAK hívjuk!',

    // Dóri dialogue - Instruments
    'dori_harmonics_instruments_1':
        'A különböző hangszereknek különböző felharmonikus profiljuk van - ezért szólnak egyedien!',
    'dori_harmonics_instruments_2':
        'A zongorának sok erős felharmonikusa van, ami gazdaggá és telívé teszi. A fuvolának főleg az alapfrekvenciája van, ami tisztává és áttetszővé teszi.',
    'dori_harmonics_instruments_3':
        'Koppints minden hangszerre, hogy HALLD és LÁSD a különbséget! 🎹🎵',

    // Dóri dialogue - Mixer
    'dori_harmonics_mixer_1': 'Most RAJTAD a sor, hogy hangdesigner legyél! 🎨',
    'dori_harmonics_mixer_2':
        'Beállíthatod minden felharmonikus intenzitását, és létrehozhatod saját egyedi hangodat. Gyerünk!',

    // Dóri dialogue - Exercise
    'dori_harmonics_exercise_start':
        'Használd a csúszkákat a felharmonikusok beállításához. Majd nyomd meg a lejátszást, hogy halld az alkotásodat!',

    // UI Labels
    'fundamental_frequency': 'Alapfrekvencia',
    'fundamental': 'Alaphang',
    'harmonic': 'Felharmonikus',
    'harmonics': 'Felharmonikusok',
    'overtone': 'Felhang',
    'timbre': 'Hangszín',
    'frequency_hz': 'Frekvencia',
    'intensity_db': 'Intenzitás',
    'spectrum': 'Spektrum',
    'piano': 'Zongora',
    'flute': 'Fuvola',
    'play_instrument': 'Hangszer lejátszása',
    'harmonic_mixer': 'Felharmonikus keverő',
    'adjust_harmonics': 'Felharmonikusok beállítása',
    'adjust_harmonics_instruction':
        'Állítsd be a csúszkákat a felharmonikusok intenzitásának módosításához. Aztán hallgasd meg egyedi hangodat!',
    'listen_to_your_sound': 'Hallgasd meg a hangodat',
    'playing': 'Lejátszás...',
    'listen': 'Meghallgatás',
    'harmonics_completion_message':
        'Fantasztikus! Most már érted, hogyan hozzák létre a felharmonikusok a különböző hangszerek egyedi hangját. A felhangok keveréke határozza meg a hangszínt - ez az, ami miatt a zongora zongorának, a fuvola pedig fuvolának szól!',

    // Stage-based exercise
    'free_play': 'Szabad játék',
    'study_presets': 'Hangszerhangok felfedezése',
    'free_play_description':
        'Fedezd fel, hogyan formálják a felharmonikusok a hangokat! Próbáld ki a Zongora és Fuvola előbeállításokat, hogy lásd, hogyan kombinálják a valódi hangszerek a felhangokat. Ha kész vagy, folytasd a kihívásokkal.',
    'piano_challenge_description':
        'Hozz létre zongorahangot! Állítsd be a csúszkákat, amíg minden zöld nem lesz. A szín mutatja, mennyire vagy közel a célhoz.',
    'flute_challenge_description':
        'Most hozz létre fuvolahangot! Illeszd a csúszka pozíciókat a fuvola harmonikus profiljához.',
    'challenge_passed': 'Tökéletes! Eltaláltad a hangot!',
    'well_done': 'Szép munka! 🎉',
    'perfect': 'Tökéletes',
    'accuracy_close': 'Közel',
    'getting_there': 'Majdnem',
    'adjust': 'Állítsd',
    'continue_to_piano_challenge': 'Tovább a Zongora kihívásra',
    'continue_to_flute_challenge': 'Tovább a Fuvola kihívásra',
    'match_piano_to_continue': 'Találd el a Zongora hangot a folytatáshoz',
    'match_flute_to_complete': 'Találd el a Fuvola hangot a befejezéshez',

    // Redesigned Exercise UI
    'explore_mode': 'Felfedező mód',
    'load_preset': 'Előbeállítás betöltése',
    'challenge': 'Kihívás',
    'lesson': 'Lecke',
    'spectrum_view': 'Hangspektrum',

    // STEAMflow device mode
    'try_on_steamflow': 'Próbáld ki a STEAMflow-odon',
    'steamflow_mode_description':
        'Játszd le az egyéni felharmonikusaidat az eszközön',
    'active_tone': 'AKTÍV HANG',
    'connect_to_try_steamflow':
        'Csatlakoztasd a STEAMflow eszközöd a kipróbáláshoz',

    'preset_piano': 'Zongora előbeállítás',
    'preset_flute': 'Fuvola előbeállítás',

    // ============================================
    // SPEED OF SOUND EXERCISE
    // ============================================
    'speed_of_sound_title': 'Hangsebesség',
    'speed_of_sound_full_desc':
        'Számold ki a távolságokat villám, mennydörgés és a hangsebesség képletével',

    // Dóri dialogue - Introduction
    'dori_speed_intro_1': 'Képzeld el, hogy kint állsz és egy vihart figyelsz.',
    'dori_speed_intro_2': 'Hirtelen villámot látsz az égen!',
    'dori_speed_lightning_1':
        'Pontosan ebben a pillanatban keletkezik a mennydörgés is.',
    'dori_speed_lightning_2':
        'De nem hallod azonnal – csak néhány másodperccel később.',
    'dori_speed_lightning_3': 'Miért van ez?',
    'dori_speed_lightvsound_1':
        'A villám fény – és a fény rendkívül gyors.\nOlyan gyors, hogy szinte azonnal látod.',
    'dori_speed_lightvsound_2':
        'A mennydörgés hang – és a hang sokkal lassabb.\nIdőbe telik, amíg eléri őt.',
    'dori_speed_explain_1':
        'A hang körülbelül 340 méter per másodperccel halad a levegőben.',
    'dori_speed_explain_2': 'Ez elég gyors – de sokkal lassabb, mint a fény!',
    'dori_speed_explain_3': 'Ezt a sebességet hangsebességnek nevezzük.',
    'dori_speed_formula_1': 'A v = s / t képlettel számolhatunk.',
    'dori_speed_formula_2':
        'v a sebesség (velocity)\ns a távolság (space)\nt az idő (time)',
    'dori_speed_formula_3':
        'Ha két értéket ismerünk, kiszámolhatjuk a harmadikat!',
    'dori_speed_exercise_start':
        'Most próbáljuk ki! A vihar {distance} km-re van.',

    // Exercise UI
    'speed_of_sound_label': 'Hangsebesség',
    'speed_of_sound_value': 'v = 340 m/s',
    'the_formula': 'A képlet',
    'velocity_equals': 'Sebesség = Távolság / Idő',
    'storm_distance': 'Vihar távolsága',
    'distance_label': 'Távolság',
    'time_label': 'Idő',
    'dori_explains': 'Dóri elmagyarázza:',
    'start_countdown': 'Visszaszámlálás indítása',
    'hand_placed_test': 'Kéz elhelyezve (Teszt)',
    'estimation_instruction':
        'Villámot fogsz látni a képernyőn.\n\nAmikor úgy gondolod, hogy a mennydörgés elért téged, tedd a kezedet bárhová a hangszeren.',
    'get_ready': 'Készülj...',
    'lightning_now':
        '⚡ VILLÁM! Az idő ketyeg...\n\nTedd a kezedet a hangszerre, amikor hallanád a mennydörgést!',
    'time_stopped':
        '🎉 Idő leállítva!\n\nA becslésed: {time} másodperc.\n\nA végén megtudod, helyes volt-e!',
    'unit_conversion_instruction':
        'A v = s/t képlettel való számoláshoz méterben kell a távolság.\n\nVáltsd át a távolságot!',
    'formula_understanding_question': 'Miért használjuk ezt a képletet?',
    'formula_option_a':
        'A: A képletet azért használjuk, mert a sebességet mindig fejből kell tudni.',
    'formula_option_b':
        'B: A képlet megmutatja, mennyi távolságot tesz meg egy idő alatt, és segít kiszámolni a harmadik értéket két ismert értékből.',
    'formula_option_c': 'C: A képletet csak viharoknál használjuk.',
    'formula_option_d':
        'D: A képlet azért van így felépítve, mert az idő mindig fontosabb, mint a távolság.',
    'time_formula_instruction':
        'Ismerjük a távolságot s-t és a sebességet v-t.\n\nMost át kell rendeznünk a képletet t-re (idő).',
    'rearrangement_help': 'Segítség az átrendezéshez',
    'step_1_multiply': '1. lépés: Mindkét oldalt szorozzuk t-vel',
    'step_1_content':
        'v · t = (s/t) · t\n\nJobb oldalon a t kiesik:\nv · t = s',
    'step_2_solve': '2. lépés: Oldjuk meg t-re',
    'step_2_content':
        'A t-t még mindig v szorozza.\nEnnek visszavonásához osszunk v-vel:\n\nt = s / v',
    'time_calculation_instruction':
        'Megvan az átrendezett képlet: t = s / v\n\nMost számold ki az időt t.\nKerekíts 2 tizedesjegyre.',
    'distance_formula_instruction':
        'Most gyakoroljuk az átrendezést a távolságra s.',
    'distance_calculation_situation':
        'Most egy új helyzet:\n\nA mennydörgést 6 másodperccel a villám után hallod.\nMilyen messze van a vihar?',
    'comparison_instruction':
        'Most hasonlítsuk össze a becslésedet a számítással!',
    'your_estimate': 'A becslésed:',
    'calculated_time': 'Számított idő:',
    'calculate_difference': 'Számold ki a különbséget:',
    'check': 'Ellenőrzés',
    'starting_formula': 'Kiindulási képlet',
    'insert_values': 'Helyettesítsd be az értékeket és számolj',
    'speed_exercise_complete_title': 'Gyakorlat befejezve!',
    'speed_exercise_complete_message':
        'Megtanultad, hogyan számolj távolságokat és időket a hangsebesség segítségével.',
    'memory_tip': '💡 Emlékeztető',
    'memory_tip_content':
        'A villámot szinte azonnal látod – a mennydörgésnek idő kell.',
    'try_again_btn': 'Újra',
    'finished_btn': 'Kész',
    'correct_feedback': 'Helyes!',
    'incorrect_feedback': 'Még nem egészen helyes.',
    'check_calculation': 'Ellenőrizd a számításodat.',
    'please_enter_number': 'Kérlek, adj meg egy számot.',
    'excellent_estimate':
        '🟢 Kiváló!\nA becslésed nagyon pontos volt!\nEltérés: csak {seconds} másodperc.',
    'good_estimate':
        '🟡 Szép munka!\nA becslésed reális volt.\nEltérés: {seconds} másodperc.',
    'off_estimate':
        '🔴 A becslésed kicsit mellément.\nEltérés: {seconds} másodperc.\nA képlettel pontosabban ki tudod számolni!',
    'next_step': 'Következő lépés →',
    'show_help': 'Segítség mutatása',

    // Distance formula help steps
    'distance_help_step_1_title': '1. lépés: Mi zavar?',
    'distance_help_step_1_content':
        'A t a nevezőben van.\nTehát: oldjuk fel a törtet.\n\n👉 Szorozzuk mindkét oldalt t-vel:\nv · t = (s/t) · t',
    'distance_help_step_2_title': '2. lépés: Egyszerűsítés',
    'distance_help_step_2_content': 'Jobb oldalon a t kiesik:\n\nv · t = s',
    'distance_help_step_3_title': '3. lépés: Írd le',
    'distance_help_step_3_content': 's = v · t\n\n✅ Kész!',

    // Feedback messages for speed of sound exercise
    'unit_correct': 'Helyes! {km} km = {m} m',
    'unit_wrong':
        'Még nem egészen. Ne feledd:\n1 km = 1000 m\n\nTehát: {km} km × 1000 = ?',
    'formula_correct':
        'Pontosan! A képlet megmutatja a távolság, idő és sebesség közötti összefüggést.',
    'formula_wrong':
        'Ez nem egészen helyes. Gondolkodj: Mit mond nekünk a v = s/t képlet?',
    'time_formula_correct': 'Nagyon jó! t = s/v a helyes átrendezés.',
    'time_formula_wrong':
        'Ez még nem helyes. Használd a segítséget (?), ha elakadtál.',
    'time_calc_correct': 'Helyes! t ≈ {time} s',
    'time_calc_wrong':
        'Ellenőrizd a számításodat.\nt = s/v = {distance} m / 340 m/s = ?',
    'distance_formula_correct': 'Helyes! s = v · t',
    'distance_formula_wrong':
        'Ez még nem helyes. Használd a segítséget (?), ha elakadtál.',
    'distance_calc_correct':
        'Helyes! s = 340 m/s × 6 s = {distance} m\nEz kb. {km} km.',
    'distance_calc_wrong':
        'Ellenőrizd a számításodat.\ns = v · t = 340 m/s × 6 s = ?',
    'comparison_correct_close':
        '🟢 Kiváló!\nA becslésed nagyon pontos volt!\nEltérés: csak {delta} másodperc.',
    'comparison_off':
        '🔴 A becslésed kicsit mellément.\nEltérés: {delta} másodperc.\nA képlettel pontosabban ki tudod számolni!',
    'comparison_check_wrong':
        'Ellenőrizd a számításodat.\nΔt = |{estimate} - {actual}| = ?',

    // ============================================
    // OBERSTUFE INTRO
    // ============================================
    'oberstufe_intro':
        'Fedezd fel a haladó akusztikai jelenségeket és mélyítsd el a hang megértését',

    // ============================================
    // LEBEGÉS (BEAT) EXERCISE
    // ============================================
    'beat_title': 'Lebegés',
    'beat_description':
        'Tanuld meg, hogyan kombinálódik két hasonló frekvencia pulzáló ritmus létrehozásához hullám-szuperpozíció által',
    'beat_full_desc':
        'Tanuld meg, hogyan hoznak létre két hasonló frekvencia a lenyűgöző lebegés jelenségét',

    // Dóri dialogue - Introduction
    'dori_beat_intro_1':
        'Üdvözöllek a lebegések világában! 🎵 Észrevetted már azt a furcsa pulzáló hangot, amikor két hangszer majdnem ugyanazt a hangot játssza?',
    'dori_beat_intro_2':
        'Ezt LEBEGÉSNEK hívják - és ma felfedezzük ennek a lenyűgöző jelenségnek a fizikáját!',

    // Dóri dialogue - Concept
    'dori_beat_concept_1':
        'Amikor két hanghullámnak kissé eltérő a frekvenciája, INTERFERÁLNAK egymással.',
    'dori_beat_concept_2':
        'Néha a hullámok összeadódnak (hangosabb), néha kioltják egymást (halkabb). Ez hozza létre a pulzáló hatást!',
    'dori_beat_concept_3':
        'A hallott lebegésnek olyan frekvenciája van, amely egyenlő a két eredeti frekvencia KÜLÖNBSÉGÉVEL.',

    // Dóri dialogue - Math
    'dori_beat_math_1': 'Itt az egyszerű képlet: f_lebegés = |f₁ - f₂|',
    'dori_beat_math_2':
        'Például: 440 Hz és 442 Hz 2 Hz-es lebegést hoz létre - ez másodpercenként 2 pulzust jelent!',

    // Dóri dialogue - Examples
    'dori_beat_examples_1':
        'A zenészek lebegéseket használnak hangszereik hangolásához! Amikor a lebegés eltűnik, a hangok tökéletesen be vannak hangolva.',
    'dori_beat_examples_2':
        'A zongorahangolók a húrok közötti lebegéseket hallgatják, hogy minden hang tisztán szóljon.',

    // Dóri dialogue - Exercise intro
    'dori_beat_exercise_intro_1':
        'Most rajtad a sor, hogy felfedezd a lebegéseket! 🎨',
    'dori_beat_exercise_intro_2':
        'Állíts be két frekvenciát és hallgasd meg a kialakuló lebegési mintát.',

    // Dóri dialogue - Exercise
    'dori_beat_exercise_start':
        'Használd a csúszkákat a két frekvencia beállításához. Figyeld a hullámvizualizációt és hallgasd a lebegést!',

    // Placeholders for animations
    'beat_waves_placeholder': 'Lebegési hullámok vizualizációja',
    'beat_formula_placeholder': 'Lebegési frekvencia képlete',
    'beat_examples_placeholder': 'Valós alkalmazások',
    'beat_preview_placeholder': 'Próbáld ki magad',

    // Example cards
    'piano_tuning': 'Zongorahangolás',
    'piano_tuning_desc':
        'A hangolók lebegéseket hallgatnak a húrfrekvenciák egyeztetéséhez',
    'guitar_tuning': 'Gitárhangolás',
    'guitar_tuning_desc': 'Használj lebegéseket a húrok egymáshoz hangolásához',

    // Exercise UI
    'beat_exercise_instruction':
        'Állítsd be a két frekvencia csúszkát és figyeld, hogyan változik a lebegési minta. Amikor a frekvenciák megegyeznek, a lebegés eltűnik!',

    // Completion
    'beat_completion_title': 'Kiváló munka! 🎉',
    'beat_completion_message':
        'Most már érted, hogyan működnek a lebegési frekvenciák! Jegyezd meg: a lebegési frekvencia egyenlő két hangfrekvencia különbségével. Ezt az elvet használják a zenészek világszerte hangszereik hangolásához.',

    // Beat Exercise UI - Phase titles
    'beat_phase_try': 'Kipróbálás',
    'beat_phase_experiment': 'Kísérletezés',
    'beat_phase_quiz': 'Kvíz',
    'beat_phase_explanation': 'Magyarázat',
    'beat_phase_analysis': 'Elemzés',
    'beat_phase_physics': 'Fizika',
    'beat_phase_math': 'Matematika',
    'beat_phase_applications': 'Alkalmazások',
    'beat_phase_summary': 'Összefoglaló',

    // Beat Exercise - Dóri instructions per phase
    'beat_dori_phase0':
        'Ebben a feladatban a lebegésről tanulsz – egy lenyűgöző akusztikai jelenségről! A hangszeren enyhén eltérő frekvenciák láthatók, szimmetrikusan elrendezve mindkét oldalon. Helyezd a kezeidet a jelölt területekre. Minél távolabb helyezed a kezeidet a hangszer közepétől, annál magasabbak lesznek a frekvenciák – szimmetrikusan mindkét oldalon!',
    'beat_dori_phase1':
        'Mi történik, ha mindkét kéz ugyanazon a frekvencián van? Mi van, ha különbözőn?',
    'beat_dori_phase2': 'Válaszolj a kérdésre a megfigyeléseid alapján.',
    'beat_dori_phase3': 'A jelenség, amit hallottál, lebegésnek nevezik.',
    'beat_dori_phase4': 'Figyeld a grafikonokat, miközben játszol!',
    'beat_dori_phase5': 'Itt megismered a lebegés fizikai alapjait.',
    'beat_dori_phase6': 'Most nézzük meg a mögötte lévő matematikát.',
    'beat_dori_phase7': 'A lebegésnek sok gyakorlati alkalmazása van!',
    'beat_dori_phase8': 'Íme egy rövid összefoglaló arról, amit megtanultál.',

    // Beat Exercise - Experiment tips
    'beat_tip_same_freq': 'Ugyanaz a frekvencia: Mindkét kéz pl. 440 Hz-en',
    'beat_tip_diff_freq': 'Különböző: pl. bal 440 Hz, jobb 442 Hz',
    'beat_tip_listen': 'Figyelj jól: Mi változik?',

    // Beat Exercise - Quiz
    'beat_quiz_intro': 'Két hang a következő frekvenciákkal',
    'beat_quiz_question':
        'egyszerre szól.\n\nEgy egyenletes hangot hallasz, amelynek hangereje periodikusan nő és csökken.\n\nMelyik állítás írja le helyesen ezt a jelenséget?',
    'beat_quiz_option_a':
        'A) A hangmagasság periodikusan változik, mert a hangforrás frekvenciája folyamatosan változik.',
    'beat_quiz_option_b':
        'B) A hangerő periodikusan változik, mert két közel azonos frekvenciájú szinuszhullám szuperponálódik.',
    'beat_quiz_option_c':
        'C) Létrejön egy harmadik hang f = |f₂ − f₁| frekvenciával, amely hallható.',
    'beat_quiz_option_d':
        'D) A hangerő-ingadozást a hangszer egyenetlen energialeadása okozza.',

    // Beat Exercise - Explanation
    'beat_explanation_main':
        'Amikor két majdnem azonos frekvenciájú hang egyszerre szól, rezgéseik szuperponálódnak.',
    'beat_pitch': 'Hangmagasság',
    'beat_pitch_stays': 'változatlan marad',
    'beat_loudness': 'Hangerő',
    'beat_loudness_pulses': 'pulzál',
    'beat_frequency_label': 'Lebegési frekvencia',

    // Beat Exercise - Physics
    'beat_physics_title': 'Fizikai alapok',
    'beat_what_is': 'Mi a lebegés?',
    'beat_what_is_desc':
        'A lebegés egy interferencia-jelenség, amely akkor következik be, amikor két enyhén eltérő frekvenciájú hanghullám szuperponálódik. Az eredmény egy hang, amelynek hangereje periodikusan nő és csökken.',
    'beat_superposition': 'Szuperpozíció elve',
    'beat_superposition_desc':
        'Amikor két hullám találkozik, kitéréseik összeadódnak. Azonos fázis esetén erősítik egymást (konstruktív interferencia); ellentétes fázis esetén kioltják egymást (destruktív interferencia).',
    'beat_interference_intro':
        'A lebegésnél a konstruktív és destruktív interferencia periodikusan váltakozik:',
    'beat_constructive': 'Konstruktív',
    'beat_constructive_desc': 'Hullámok fázisban\n→ Erősítés\n→ HANGOS',
    'beat_destructive': 'Destruktív',
    'beat_destructive_desc': 'Hullámok ellenfázisban\n→ Kioltás\n→ HALK',
    'beat_freq_formula_desc':
        'Azt a frekvenciát, amellyel a hangerő pulzál, lebegési frekvenciának nevezzük. Egyenlő a két kiindulási frekvencia különbségének abszolút értékével:\n\nf_lebegés = |f₂ − f₁|',
    'beat_example': 'Példa',
    'beat_example_calc':
        'Két hang f₁ = 440 Hz és f₂ = 442 Hz frekvenciával:\n\nf_lebegés = |442 − 440| = 2 Hz\n\n→ A hangerő másodpercenként 2-szer pulzál.',

    // Beat Exercise - Math
    'beat_math_title': 'A matematika',
    'beat_math_step1': '1. Két szinuszhullám szuperponálódik:',
    'beat_math_quiz1_instruction': '👆 Kattints a helyes válaszra:',
    'beat_math_quiz1_question': 'Mi történik, ha összeadjuk y₁ + y₂-t?',
    'beat_math_quiz1_opt1': 'A hullámok mindig erősítik egymást',
    'beat_math_quiz1_opt2': 'A hangerő pulzál',
    'beat_math_quiz1_opt3': 'A frekvencia megduplázódik',
    'beat_math_quiz1_correct':
        'Pontosan! A szuperpozíció pulzáló hangerőt hoz létre.',
    'beat_math_step2': '2. Az eredő lebegés:',
    'beat_math_step2_observe': 'Figyeld meg, hogyan változik az amplitúdó periodikusan:',
    'beat_envelope_label': 'A fehér burkoló a hangerőt mutatja',
    'beat_math_quiz2_instruction': '👆 Válaszd ki a helyes választ:',
    'beat_math_quiz2_question': 'Mit mutat a burkoló (fehér vonal)?',
    'beat_math_quiz2_opt1': 'A hangmagasságot',
    'beat_math_quiz2_opt2': 'A hangerőt',
    'beat_math_quiz2_opt3': 'A hullámhosszt',
    'beat_math_quiz2_correct':
        'Helyes! A burkoló megmutatja, milyen hangos a hang minden pillanatban.',
    'beat_formula_title': '🎯 A lebegés képlete',
    'beat_calc_instruction': '👆 Számold ki és kattints az eredményre:',
    'beat_calc_question':
        'Mekkora a lebegési frekvencia f₁ = 436 Hz és f₂ = 444 Hz esetén?',
    'beat_calc_correct':
        'Szuper! |444 − 436| = 8 Hz\n→ Másodpercenként 8 hangerő-pulzust hallasz.',
    'beat_calc_your_turn': 'Most te! Számolj magad:',
    'beat_pulses_per_second': 'hangerő-pulzus másodpercenként',

    // Beat Exercise - Applications
    'beat_applications_title': 'Gyakorlati alkalmazások',
    'beat_app_tuning_title': 'Hangszerek hangolása',
    'beat_app_tuning_desc':
        'A zongorahangolók lebegést használnak a húrok pontos hangolásához. Amikor két hang majdnem egyforma, lassú lebegés hallható. Minél közelebb a frekvenciák, annál lassabb a lebegés – tökéletes egyezésnél eltűnik.',
    'beat_app_tuning_example':
        'Példa: Hangvilla (440 Hz) + zongorahúr → A lebegés mutatja az elhangolódást',
    'beat_app_digital_title': 'Elektronikus hangolók',
    'beat_app_digital_desc':
        'A digitális hangolók mérik a lebegési frekvenciát a játszott hang és a referencia frekvencia között. A kijelző mutatja, hogy a hang túl magas vagy túl alacsony.',
    'beat_app_digital_example': 'Cél: Lebegési frekvencia → 0 Hz',
    'beat_app_theremin_title': 'Theremin (Elektronikus hangszer)',
    'beat_app_theremin_desc':
        'A theremin két nagyfrekvenciás oszcillátor lebegéséből hoz létre hangokat. A játékos keze megváltoztatja a kapacitást és ezzel az egyik frekvenciát – a lebegés a hallható tartományba keverődik.',
    'beat_app_theremin_example': 'Működési elv: Heterodin módszer',
    'beat_app_medical_title': 'Doppler ultrahang (Orvostudomány)',
    'beat_app_medical_desc':
        'Az orvosi diagnosztikában a kibocsátott és visszavert ultrahang közötti lebegést használják a véráramlási sebesség mérésére.',
    'beat_app_medical_example':
        'A mozgó vér által okozott frekvenciaeltolódás mérhető lebegést hoz létre',
    'beat_app_binaural_title': 'Binaurális ütemek',
    'beat_app_binaural_desc':
        'Ha mindkét fülbe enyhén eltérő hangot juttatunk, az agy lebegést érzékel, annak ellenére, hogy fizikai szuperpozíció nem történik. Ezt relaxációs és meditációs alkalmazásokban használják.',
    'beat_app_binaural_example':
        'Bal: 400 Hz, Jobb: 410 Hz → Érzékelt: 10 Hz "ütem"',

    // Beat Exercise - Summary
    'beat_summary_title': 'Összefoglalás',
    'beat_summary_content':
        '• A lebegés hasonló frekvenciájú hullámok szuperpozíciójából jön létre\n\n• A lebegési frekvencia f_lebegés = |f₂ − f₁|\n\n• Az érzékelt hangmagasság az átlagnak felel meg (f₁ + f₂) / 2\n\n• Alkalmazások: Hangszerhangolás, elektronika, orvostudomány',

    // Beat Exercise - Completion
    'beat_excellent': 'Kiváló!',
    'beat_you_understand':
        'Most már érted a lebegés jelenségét!',

    // Beat Exercise - Navigation
    'beat_back': 'Vissza',
    'beat_continue': 'Tovább',
    'beat_finish': 'Befejezés',

    // Beat Exercise - BLE
    'beat_connect_instrument': 'Csatlakoztasd a STEAMflow hangszert',
    'beat_ble_required_title': 'STEAMflow csatlakozás szükséges',
    'beat_ble_required_desc': 'Ez a gyakorlat egy csatlakoztatott STEAMflow eszközt igényel a hangok kezeddel való játszásához. Kérjük, csatlakoztasd az eszközöd a folytatáshoz.',
    'beat_ble_connect_btn': 'STEAMflow csatlakoztatása',
    'beat_ble_required_hint': 'A gyakorlat automatikusan folytatódik, amint a kapcsolat létrejön.',

    // Beat Exercise - Direction labels
    'beat_left': 'Bal',
    'beat_right': 'Jobb',
  };
}

/// Extension to provide easy access to localization
extension LocalizationExtension on BuildContext {
  /// Get the localization service
  LocalizationService get l10n => LocalizationService.instance;

  /// Translate a key to the current language
  String tr(String key) => LocalizationService.instance.translate(key);
}

/// Widget that rebuilds when language changes
class LocalizedBuilder extends StatelessWidget {
  final Widget Function(BuildContext context, LocalizationService l10n) builder;

  const LocalizedBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocalizationService.instance,
      builder: (context, _) => builder(context, LocalizationService.instance),
    );
  }
}
