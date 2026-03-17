// lib/services/ai_assistant_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'localization_service.dart';
import 'ai_memory_service.dart';
import 'learning_progress_service.dart';
import 'user_data_service.dart';
import 'navigation_state_service.dart';

/// Navigation action that AI can suggest
class NavigationAction {
  final String route;
  final String labelKey;

  const NavigationAction({
    required this.route,
    required this.labelKey,
  });

  String getLabel(LocalizationService l10n) {
    final translated = l10n.tr(labelKey);
    return translated != labelKey ? translated : labelKey;
  }
}

/// Quick action that AI can trigger (opens dialogs without navigation)
class QuickAction {
  final String id;
  final String labelKey;
  final String description;

  const QuickAction({
    required this.id,
    required this.labelKey,
    required this.description,
  });
}

/// Available quick actions the AI can suggest
class AppQuickActions {
  static const changeLanguage = QuickAction(
    id: 'change_language',
    labelKey: 'Change Language',
    description: 'Opens language selection dialog',
  );
  static const changeUsername = QuickAction(
    id: 'change_username',
    labelKey: 'Change Username',
    description: 'Opens username edit dialog',
  );
  static const configureTones = QuickAction(
    id: 'configure_tones',
    labelKey: 'Configure Tones',
    description: 'Opens tone configuration',
  );
  static const connectDevice = QuickAction(
    id: 'connect_device',
    labelKey: 'Connect Device',
    description: 'Starts Bluetooth scanning',
  );
  static const disconnectDevice = QuickAction(
    id: 'disconnect_device',
    labelKey: 'Disconnect Device',
    description: 'Disconnects from STEAMflow',
  );
  static const toggleSound = QuickAction(
    id: 'toggle_sound',
    labelKey: 'Toggle Sound',
    description: 'Turns sound on/off',
  );
  static const login = QuickAction(
    id: 'login',
    labelKey: 'Login',
    description: 'Opens login page',
  );
  static const logout = QuickAction(
    id: 'logout',
    labelKey: 'Logout',
    description: 'Signs out the user',
  );

  static List<QuickAction> get all => [
        changeLanguage,
        changeUsername,
        configureTones,
        connectDevice,
        disconnectDevice,
        toggleSound,
        login,
        logout,
      ];

  static QuickAction? findById(String id) {
    for (final action in all) {
      if (action.id == id) return action;
    }
    return null;
  }
}

/// Available navigation routes the AI can suggest
class AppNavigationRoutes {
  // Main tabs
  static const home = NavigationAction(route: '/', labelKey: 'nav_home');
  static const control =
      NavigationAction(route: '/control', labelKey: 'nav_control');
  static const learn = NavigationAction(route: '/learn', labelKey: 'nav_learn');
  static const settings =
      NavigationAction(route: '/settings', labelKey: 'nav_settings');

  // Settings sub-routes
  static const toneConfiguration = NavigationAction(
      route: '/tone-configuration', labelKey: 'Tone Configuration');
  static const recordings =
      NavigationAction(route: '/recordings', labelKey: 'Recordings');

  // Learn - Levels
  static const elementary = NavigationAction(
      route: '/learn/elementary', labelKey: 'Elementary School');
  static const intermediate =
      NavigationAction(route: '/learn/intermediate', labelKey: 'Middle School');

  // Learn - Exercises
  static const toneRecognition = NavigationAction(
      route: '/learn/elementary/tone_recognition',
      labelKey: 'Tone Recognition');
  static const highLowTones = NavigationAction(
      route: '/learn/elementary/high_low_tones', labelKey: 'High & Low Tones');
  static const buildSteamflow = NavigationAction(
      route: '/learn/intermediate/build_steamflow',
      labelKey: 'Build STEAMflow');
  static const schallausbreitung = NavigationAction(
      route: '/learn/intermediate/sound-propagation', labelKey: 'Sound Propagation');

  // Learn - Games
  static const games =
      NavigationAction(route: '/learn/games', labelKey: 'Games');
  static const followPattern = NavigationAction(
      route: '/learn/games/follow-pattern', labelKey: 'Follow Pattern');
  static const distanceChallenge = NavigationAction(
      route: '/learn/games/distance-challenge', labelKey: 'Distance Challenge');
  static const speedTest = NavigationAction(
      route: '/learn/games/speed-test', labelKey: 'Speed Test');

  // Learn - Songs
  static const songs =
      NavigationAction(route: '/learn/songs', labelKey: 'Songs');

  static List<NavigationAction> get all => [
        home,
        control,
        learn,
        settings,
        toneConfiguration,
        recordings,
        elementary,
        intermediate,
        toneRecognition,
        highLowTones,
        buildSteamflow,
        schallausbreitung,
        games,
        followPattern,
        distanceChallenge,
        speedTest,
        songs,
      ];

  static NavigationAction? findByRoute(String route) {
    for (final action in all) {
      if (action.route == route) return action;
    }
    return null;
  }
}

/// Message model for chat history
class ChatMessage {
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime timestamp;
  final NavigationAction? suggestedNavigation;
  final QuickAction? suggestedAction;

  ChatMessage({
    required this.role,
    required this.content,
    DateTime? timestamp,
    this.suggestedNavigation,
    this.suggestedAction,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toOpenAIFormat() => {
        'role': role,
        'content': content,
      };
}

/// AI Assistant Service for STEAMflow
/// Uses Cloud Functions to securely proxy requests to OpenAI GPT-4o
class AIAssistantService {
  static final AIAssistantService _instance = AIAssistantService._internal();
  factory AIAssistantService() => _instance;
  AIAssistantService._internal();

  // Cloud Function URL for AI chat (API key is stored securely on server)
  static const String _cloudFunctionUrl =
      'https://us-central1-steamflowapp.cloudfunctions.net/aiChat';

  // Chat history (per session)
  final List<ChatMessage> _chatHistory = [];

  // Current context
  String _currentPage = '';
  String _currentExercise = '';
  Map<String, dynamic> _screenContext = {};

  // Device status
  bool _isDeviceConnected = false;
  int? _leftSensorReading;
  int? _rightSensorReading;
  // ignore: unused_field
  String? _currentInstrument;
  String? _leftInstrument;
  String? _rightInstrument;
  bool _soundEnabled = true;
  bool _leftMuted = false;
  bool _rightMuted = false;
  bool _isRecording = false;

  // Real-time context provider callback
  Map<String, dynamic> Function()? _liveContextProvider;

  /// Get chat history
  List<ChatMessage> get chatHistory => List.unmodifiable(_chatHistory);

  /// Get current page for external access
  String get currentPage => _currentPage;

  /// Register a live context provider that returns current screen state
  /// This is called just before sending a message to get the latest context
  void registerLiveContextProvider(Map<String, dynamic> Function()? provider) {
    _liveContextProvider = provider;
  }

  /// Update the current context (called whenever page changes or state updates)
  void updateContext({
    String? page,
    String? exercise,
    Map<String, dynamic>? screenContext,
    bool? isDeviceConnected,
    int? leftSensorReading,
    int? rightSensorReading,
    String? currentInstrument,
    String? leftInstrument,
    String? rightInstrument,
    bool? soundEnabled,
    bool? leftMuted,
    bool? rightMuted,
    bool? isRecording,
  }) {
    if (page != null) _currentPage = page;
    if (exercise != null) _currentExercise = exercise;
    if (screenContext != null) _screenContext = {..._screenContext, ...screenContext};
    if (isDeviceConnected != null) _isDeviceConnected = isDeviceConnected;
    if (leftSensorReading != null) _leftSensorReading = leftSensorReading;
    if (rightSensorReading != null) _rightSensorReading = rightSensorReading;
    if (currentInstrument != null) _currentInstrument = currentInstrument;
    if (leftInstrument != null) _leftInstrument = leftInstrument;
    if (rightInstrument != null) _rightInstrument = rightInstrument;
    if (soundEnabled != null) _soundEnabled = soundEnabled;
    if (leftMuted != null) _leftMuted = leftMuted;
    if (rightMuted != null) _rightMuted = rightMuted;
    if (isRecording != null) _isRecording = isRecording;
  }

  /// Set the full screen context (replaces existing context)
  void setScreenContext(Map<String, dynamic> context) {
    _screenContext = context;
  }

  /// Build screen context for a given route
  /// This provides the AI with detailed information about what the user is viewing
  static Map<String, dynamic> getScreenContextForRoute(String route) {
    final context = <String, dynamic>{};

    // Determine page type and add relevant context
    if (route == '/' || route.isEmpty) {
      context['pageType'] = 'home';
      context['pageName'] = 'Home';
      context['description'] = 'Welcome screen with quick actions and tips';
    } else if (route == '/control') {
      context['pageType'] = 'control';
      context['pageName'] = 'Control / Play';
      context['description'] = 'Music playing page with sensor controls';
      context['features'] =
          'Two sensors (left=low tones, right=high tones), instrument selection, recording';
    } else if (route == '/learn') {
      context['pageType'] = 'learn';
      context['pageName'] = 'Learn';
      context['description'] = 'Learning hub with exercises, games, and songs';
    } else if (route == '/settings') {
      context['pageType'] = 'settings';
      context['pageName'] = 'Settings';
      context['description'] = 'App settings, account, language selection';
    } else if (route.contains('/learn/elementary')) {
      context['pageType'] = 'exercise';
      context['level'] = 'Elementary';
      if (route.contains('high_low_tones')) {
        context['exerciseName'] = 'High & Low Tones';
        context['description'] =
            'Learning about pitch - left side for low tones, right side for high tones';
        context['concept'] =
            'LEFT = more distance = LOWER pitch, RIGHT = more distance = HIGHER pitch';
      } else if (route.contains('tone_recognition')) {
        context['exerciseName'] = 'Tone Recognition';
        context['description'] =
            'Ear training exercise - match target tones by ear';
      } else {
        context['pageName'] = 'Elementary Level';
        context['description'] = 'Basic exercises for ages 6-10';
      }
    } else if (route.contains('/learn/intermediate')) {
      context['pageType'] = 'exercise';
      context['level'] = 'Intermediate';
      if (route.contains('sound-propagation')) {
        context['exerciseName'] = 'How Does Sound Travel?';
        context['description'] = 'Learning about how sound waves spread through the air';
      } else if (route.contains('build_steamflow')) {
        context['exerciseName'] = 'Build STEAMflow';
        context['description'] = 'Tutorial for building the hardware device';
      } else if (route.contains('harmonics')) {
        context['exerciseName'] = 'Harmonics';
        context['description'] = 'Learning about overtones and harmonics';
      } else if (route.contains('sound-speed')) {
        context['exerciseName'] = 'Speed of Sound';
        context['description'] = 'Learning about the speed of sound in different media';
      } else {
        context['pageName'] = 'Middle School Level';
        context['description'] = 'Intermediate exercises for ages 10-14';
      }
    } else if (route.contains('/learn/games')) {
      context['pageType'] = 'game';
      if (route.contains('follow-pattern')) {
        context['exerciseName'] = 'Follow Pattern';
        context['description'] = 'Memory game - repeat tone sequences';
      } else if (route.contains('distance-challenge')) {
        context['exerciseName'] = 'Distance Challenge';
        context['description'] = 'Precision game - hit exact distance targets';
      } else if (route.contains('speed-test')) {
        context['exerciseName'] = 'Speed Test';
        context['description'] =
            'Reaction game - match tones as fast as possible';
      } else {
        context['pageName'] = 'Games';
        context['description'] = 'Fun educational games';
      }
    } else if (route.contains('/learn/advanced')) {
      context['pageType'] = 'exercise';
      context['level'] = 'Advanced (Oberstufe)';
      if (route.contains('beat')) {
        context['exerciseName'] = 'Beat (Schwebung)';
        context['description'] =
            'Learning about beats - the pulsation when two close frequencies interfere';
        context['concept'] =
            'Beat frequency f_beat = |f1 - f2|; used in tuning instruments';
      } else {
        context['pageName'] = 'Advanced Level (Oberstufe)';
        context['description'] = 'High school exercises for ages 14+';
      }
    } else if (route.contains('/learn/songs')) {
      context['pageType'] = 'songs';
      context['pageName'] = 'Songs';
      context['description'] = 'Learn to play real songs';
    } else if (route == '/my-class' || route.startsWith('/class/')) {
      context['pageType'] = 'education';
      context['pageName'] = 'My Class';
      context['description'] =
          'Class management: join or create classes, view assignments (teachers and students)';
    } else if (route.contains('/recordings')) {
      context['pageType'] = 'recordings';
      context['pageName'] = 'Recordings';
      context['description'] = 'Saved music recordings';
    } else if (route.contains('/tone-configuration')) {
      context['pageType'] = 'settings';
      context['pageName'] = 'Tone Configuration';
      context['description'] = 'Customize frequency ranges and sounds';
    }

    return context;
  }

  /// Refresh context from live provider and current route before sending message
  void _refreshLiveContext() {
    // Always update from the current route (this ensures accurate page info at message time)
    final currentRoute = NavigationStateService.instance.currentRoute;
    _currentPage = currentRoute;
    
    // Get fresh screen context for the current route
    final routeContext = getScreenContextForRoute(currentRoute);
    _screenContext = {..._screenContext, ...routeContext};
    
    // Update exercise name if available from route context
    if (routeContext['exerciseName'] != null) {
      _currentExercise = routeContext['exerciseName'] as String;
    }
    
    // Also apply any additional live context from provider (sensor readings, etc.)
    if (_liveContextProvider != null) {
      final liveContext = _liveContextProvider!();
      _screenContext = {..._screenContext, ...liveContext};
    }
  }

  /// Clear chat history
  void clearHistory() {
    _chatHistory.clear();
  }

  /// Build user context string for the AI
  String _buildUserContextString() {
    final memory = AIMemoryService.instance;
    final progress = LearningProgressService.instance;
    final userData = UserDataService.instance;
    final user = FirebaseAuth.instance.currentUser;

    final buffer = StringBuffer();

    // User info
    buffer.writeln('== CURRENT USER ==');
    if (user != null) {
      final name = memory.preferences.preferredName ??
          userData.username ??
          user.displayName ??
          'User';
      buffer.writeln('Name: $name');
      buffer.writeln('Logged in: Yes');
    } else {
      buffer.writeln('Logged in: No (guest)');
    }

    // User preferences from saved memory (from Firestore)
    buffer.writeln('\n== REMEMBERED USER INFO ==');
    if (memory.preferences.preferredName != null) {
      buffer.writeln(
          'User prefers to be called: ${memory.preferences.preferredName}');
    }
    if (memory.preferences.learningStyle != null) {
      buffer.writeln('Learning style: ${memory.preferences.learningStyle}');
    }
    if (memory.preferences.favoriteInstrument != null) {
      buffer.writeln(
          'Favorite instrument: ${memory.preferences.favoriteInstrument}');
    }
    if (memory.preferences.interests.isNotEmpty) {
      buffer.writeln('Interests: ${memory.preferences.interests.join(", ")}');
    }
    if (memory.preferences.preferredDifficulty != null &&
        memory.preferences.preferredDifficulty! > 0) {
      buffer.writeln(
          'Preferred difficulty: ${memory.preferences.preferredDifficulty}/5');
    }
    // Only mention preferences if user explicitly set them
    if (memory.preferences.prefersDetailedExplanations != null) {
      buffer.writeln(
          'Prefers detailed explanations: ${memory.preferences.prefersDetailedExplanations! ? "Yes" : "No"}');
    }
    if (memory.preferences.likesEmojis != null) {
      buffer.writeln(
          'Likes emojis: ${memory.preferences.likesEmojis! ? "Yes" : "No"}');
    }

    // Saved memories from past conversations (goals, achievements, facts, etc.)
    if (memory.memories.isNotEmpty) {
      buffer.writeln('\n== THINGS I REMEMBER ABOUT THIS USER ==');
      for (final mem in memory.memories) {
        buffer.writeln('- ${mem.topic}: ${mem.summary}');
        if (mem.keyPoints.isNotEmpty && mem.keyPoints.length > 1) {
          buffer.writeln('  (${mem.keyPoints.join(", ")})');
        }
      }
    }

    // Streaks and activity
    buffer.writeln('\n== ACTIVITY & STREAKS ==');
    buffer.writeln('Current streak: ${memory.currentStreak} days');
    buffer.writeln('Longest streak: ${memory.longestStreak} days');
    if (memory.lastActivityDate != null) {
      final daysSince =
          DateTime.now().difference(memory.lastActivityDate!).inDays;
      buffer.writeln(
          'Last active: ${daysSince == 0 ? "Today" : "$daysSince days ago"}');
    }

    // Learning insights
    if (memory.insights.isNotEmpty) {
      buffer.writeln('\n== LEARNING INSIGHTS ==');
      for (final insight in memory.insights.take(5)) {
        buffer.writeln('- ${insight.exerciseId}: ${insight.message}');
      }
    }

    // Learning progress
    buffer.writeln('\n== LEARNING PROGRESS ==');

    // User's grade and preferred level
    final grade = userData.grade;
    final preferredLevel = userData.preferredLevel;
    
    if (grade != null) {
      buffer.writeln('Student grade: $grade');
      final levelName = grade <= 4 ? 'Grundschule (Elementary)' 
          : grade <= 10 ? 'Mittelstufe (Middle School)' 
          : 'Oberstufe (High School)';
      buffer.writeln('School level: $levelName');
      buffer.writeln('');
      buffer.writeln('⚠️ CRITICAL - ADAPT YOUR RESPONSES TO GRADE $grade:');
      if (grade <= 4) {
        buffer.writeln('- Use VERY simple language, short sentences');
        buffer.writeln('- Explain like talking to a ${5 + grade}-year-old child');
        buffer.writeln('- Use fun analogies (animals, toys, games)');
        buffer.writeln('- Lots of encouragement and emojis 🎉');
        buffer.writeln('- Avoid technical terms, use "sound" not "frequency"');
      } else if (grade <= 7) {
        buffer.writeln('- Use clear, simple language appropriate for age ${10 + (grade - 5)}');
        buffer.writeln('- Can introduce basic scientific terms with explanations');
        buffer.writeln('- Use relatable examples (music, games, videos)');
        buffer.writeln('- Balance fun with learning');
      } else if (grade <= 10) {
        buffer.writeln('- Use age-appropriate language for teenager');
        buffer.writeln('- Can use scientific terminology with brief explanations');
        buffer.writeln('- Reference real-world applications');
        buffer.writeln('- Encourage curiosity and deeper exploration');
      } else {
        buffer.writeln('- Use mature, academic language');
        buffer.writeln('- Full scientific terminology is appropriate');
        buffer.writeln('- Can discuss complex physics concepts');
        buffer.writeln('- Treat as young adult learner');
      }
      buffer.writeln('');
    }
    
    if (preferredLevel != null) {
      buffer.writeln('Preferred level: $preferredLevel');
      buffer.writeln(
          '(IMPORTANT: Only recommend exercises from this level unless user asks otherwise)');
    }

    buffer.writeln(
        'Exercises completed: ${progress.progress.totalExercisesCompleted}');
    buffer.writeln(
        'Exercises in progress: ${progress.progress.totalExercisesStarted}');

    // List completed exercises
    final completedExercises = progress.progress.exercises.entries
        .where((e) => e.value.isCompleted)
        .map((e) => e.key)
        .toList();
    if (completedExercises.isNotEmpty) {
      buffer.writeln('Completed: ${completedExercises.join(", ")}');
    }

    // List in-progress exercises
    final inProgressExercises = progress.progress.exercises.entries
        .where((e) => e.value.isInProgress)
        .map((e) => e.key)
        .toList();
    if (inProgressExercises.isNotEmpty) {
      buffer.writeln('In progress: ${inProgressExercises.join(", ")}');
    }

    // Device status
    buffer.writeln('\n== DEVICE STATUS ==');
    buffer.writeln(
        'STEAMflow connected: ${_isDeviceConnected ? "Yes ✅" : "No ❌"}');
    buffer.writeln('Sound enabled: ${_soundEnabled ? "Yes" : "No (muted)"}');
    if (_isDeviceConnected) {
      buffer.writeln('\nSENSOR READINGS:');
      if (_leftSensorReading != null) {
        buffer.writeln('  Left sensor (D1): ${_leftSensorReading}mm');
        buffer.writeln('    → Controls pitch: More distance to LEFT = LOWER tones');
      }
      if (_rightSensorReading != null) {
        buffer.writeln('  Right sensor (D2): ${_rightSensorReading}mm');
        buffer.writeln('    → Controls pitch: More distance to RIGHT = HIGHER tones');
      }
      buffer.writeln('\nINSTRUMENT SETTINGS:');
      if (_leftInstrument != null) {
        buffer.writeln('  Left channel: $_leftInstrument ${_leftMuted ? "(MUTED)" : ""}');
      }
      if (_rightInstrument != null) {
        buffer.writeln('  Right channel: $_rightInstrument ${_rightMuted ? "(MUTED)" : ""}');
      }
      if (_isRecording) {
        buffer.writeln('\n🔴 Currently RECORDING');
      }
    }

    // Current page context
    buffer.writeln('\n== CURRENT SCREEN ==');
    if (_currentPage.isNotEmpty) {
      buffer.writeln('Page: $_currentPage');
    }
    if (_currentExercise.isNotEmpty) {
      buffer.writeln('Exercise: $_currentExercise');
    }
    if (_screenContext.isNotEmpty) {
      _screenContext.forEach((key, value) {
        buffer.writeln('$key: $value');
      });
    }

    return buffer.toString();
  }

  /// Get detailed context description for the current page
  String _getPageContextDescription() {
    final lang = LocalizationService.instance.languageCode;
    final route = _currentPage;

    // Page-specific detailed descriptions
    final Map<String, Map<String, String>> pageDescriptions = {
      '/': {
        'en': '''HOME PAGE - The user sees:
• Welcome message and app introduction
• Quick start tips carousel
• "Connect Device" button if not connected
• Dóri avatar greeting
• Shortcuts to Learn and Control sections
• Current streak display (if logged in)
The user might ask about: getting started, connecting device, what the app does''',
        'hu': '''FŐOLDAL - A felhasználó ezt látja:
• Üdvözlő üzenet és alkalmazás bemutató
• Gyors tippek lapozható nézet
• "Eszköz csatlakoztatása" gomb ha nincs kapcsolódva
• Dóri avatar üdvözlése
• Gyorselérés a Tanulás és Vezérlés részekhez
• Aktuális széria megjelenítése (ha be van jelentkezve)
A felhasználó kérdezhet: kezdésről, eszköz csatlakoztatásról, mit csinál az app''',
        'de': '''STARTSEITE - Der Benutzer sieht:
• Willkommensnachricht und App-Einführung
• Schnelltipps-Karussell
• "Gerät verbinden"-Button wenn nicht verbunden
• Dóri Avatar-Begrüßung
• Schnellzugriff auf Lernen und Steuerung
• Aktuelle Streak-Anzeige (wenn angemeldet)
Der Benutzer könnte fragen: Erste Schritte, Gerät verbinden, was macht die App''',
      },
      '/control': {
        'en': '''CONTROL/PLAY PAGE - The user sees:
• Two sensor displays showing current distance readings (LEFT and RIGHT)
• The sensors are in the MIDDLE - user moves hands on LEFT and RIGHT sides
• LEFT SIDE: More distance = LOWER tones (bass/deep sounds)
• RIGHT SIDE: More distance = HIGHER tones (treble/bright sounds)
• Volume sliders and mute buttons for each channel
• Instrument selector dropdown (Piano, Synthesizer, Theremin, Organ)
• Waveform visualization display
• Recording controls (Start/Stop/Save)
• "Connect Device" button if not connected
The user is trying to: play music, adjust sound, record performance, troubleshoot no sound''',
        'hu': '''VEZÉRLÉS/JÁTÉK OLDAL - A felhasználó ezt látja:
• Két szenzor kijelző az aktuális távolságokkal (BAL és JOBB)
• A szenzorok KÖZÉPEN vannak - a felhasználó BAL és JOBB oldalra mozgatja a kezét
• BAL OLDAL: Nagyobb távolság = MÉLYEBB hangok (basszus)
• JOBB OLDAL: Nagyobb távolság = MAGASABB hangok (magas hangok)
• Hangerő csúszkák és némítás gombok mindkét csatornához
• Hangszer választó (Zongora, Szintetizátor, Theremin, Orgona)
• Hullámforma megjelenítő
• Felvétel kezelés (Indítás/Leállítás/Mentés)
• "Eszköz csatlakoztatása" gomb ha nincs kapcsolódva
A felhasználó próbál: zenélni, hangot állítani, felvételt készíteni, hang hibaelhárítás''',
        'de': '''STEUERUNG/SPIELEN-SEITE - Der Benutzer sieht:
• Zwei Sensor-Anzeigen mit aktuellen Entfernungen (LINKS und RECHTS)
• Sensoren sind in der MITTE - Benutzer bewegt Hände nach LINKS und RECHTS
• LINKE SEITE: Mehr Entfernung = TIEFERE Töne (Bass)
• RECHTE SEITE: Mehr Entfernung = HÖHERE Töne (Diskant)
• Lautstärkeregler und Stummschalt-Buttons für jeden Kanal
• Instrument-Auswahl (Klavier, Synthesizer, Theremin, Orgel)
• Wellenform-Visualisierung
• Aufnahme-Steuerung (Start/Stopp/Speichern)
• "Gerät verbinden"-Button wenn nicht verbunden
Der Benutzer versucht: Musik spielen, Sound anpassen, aufnehmen, kein Ton beheben''',
      },
      '/learn': {
        'en': '''LEARN PAGE - The user sees:
• Level cards: Grundschule/Elementary (ages 6-10), Mittelstufe/Intermediate (10-14), Oberstufe/Advanced (14+)
• Games: Follow Pattern, Distance Challenge, Speed Test
• Songs section to learn real melodies
• Progress and recommended exercises based on user level
The user is choosing: which exercise, level, game, or song''',
        'hu': '''TANULÁS OLDAL - A felhasználó ezt látja:
• Szint kártyák: Grundschule/Általános, Mittelstufe/Közép, Oberstufe/Felső
• Játékok: Mintakövetés, Távolság kihívás, Sebesség teszt
• Dalok részleg
• Haladás és ajánlott gyakorlatok
A felhasználó választ: gyakorlat, szint, játék vagy dal''',
        'de': '''LERNEN-SEITE - Der Benutzer sieht:
• Stufen-Karten: Grundschule, Mittelschule, Oberstufe
• Spiele: Muster folgen, Entfernungs-Herausforderung, Geschwindigkeitstest
• Lieder-Bereich
• Fortschritt und Empfehlungen
Der Benutzer wählt: Übung, Stufe, Spiel oder Lied''',
      },
      '/settings': {
        'en': '''SETTINGS PAGE - The user sees:
• Language selection (English/Deutsch/Magyar)
• Account section (Login/Logout, Username)
• Sound settings (volume, mute)
• Tone configuration link
• Recordings library link
• About section
• Delete account option
The user wants to: change language, update profile, adjust settings, log out''',
        'hu': '''BEÁLLÍTÁSOK OLDAL - A felhasználó ezt látja:
• Nyelv választás (English/Deutsch/Magyar)
• Fiók részleg (Bejelentkezés/Kijelentkezés, Felhasználónév)
• Hang beállítások (hangerő, némítás)
• Hang konfiguráció link
• Felvételek könyvtár link
• Névjegy részleg
• Fiók törlése opció
A felhasználó szeretne: nyelvet váltani, profilt frissíteni, beállításokat módosítani, kijelentkezni''',
        'de': '''EINSTELLUNGEN-SEITE - Der Benutzer sieht:
• Sprachauswahl (English/Deutsch/Magyar)
• Konto-Bereich (Anmelden/Abmelden, Benutzername)
• Ton-Einstellungen (Lautstärke, Stumm)
• Ton-Konfiguration Link
• Aufnahmen-Bibliothek Link
• Über-Bereich
• Konto löschen Option
Der Benutzer möchte: Sprache ändern, Profil aktualisieren, Einstellungen anpassen, abmelden''',
      },
      '/learn/elementary/high_low_tones': {
        'en': '''HIGH & LOW TONES EXERCISE - The user sees:
• Dóri avatar teaching step by step
• Animated demonstrations of sound waves
• Visual comparison: big animals (low sounds) vs small animals (high sounds)
• Interactive area to practice with hand movements
• Progress through lesson steps with "Continue" button
• CORE CONCEPT: 
  - LEFT side: more distance = LOWER tones (like bass)
  - RIGHT side: more distance = HIGHER tones (like treble)
  - Sensors are in the MIDDLE, user moves hands on both sides
Current step: Learning how left/right distance controls pitch
Help with: understanding the concept, completing the exercise, technical issues''',
        'hu': '''MAGAS ÉS MÉLY HANGOK GYAKORLAT - A felhasználó ezt látja:
• Dóri avatar lépésről lépésre tanít
• Animált bemutatók hanghullámokról
• Vizuális összehasonlítás: nagy állatok (mély hangok) vs kis állatok (magas hangok)
• Interaktív terület gyakorláshoz kézmozdulatokkal
• Haladás a lecke lépésein "Folytatás" gombbal
• ALAP KONCEPCIÓ:
  - BAL oldal: nagyobb távolság = MÉLYEBB hangok (basszus)
  - JOBB oldal: nagyobb távolság = MAGASABB hangok (magas hangok)
  - A szenzorok KÖZÉPEN vannak, a felhasználó mindkét oldalon mozgatja a kezét
Jelenlegi lépés: Megtanulja hogyan befolyásolja a bal/jobb távolság a hangmagasságot
Segítség: koncepció megértése, gyakorlat befejezése, technikai problémák''',
        'de': '''HOHE & TIEFE TÖNE ÜBUNG - Der Benutzer sieht:
• Dóri Avatar lehrt Schritt für Schritt
• Animierte Demonstrationen von Schallwellen
• Visueller Vergleich: große Tiere (tiefe Töne) vs kleine Tiere (hohe Töne)
• Interaktiver Bereich zum Üben mit Handbewegungen
• Fortschritt durch Lektionsschritte mit "Weiter"-Button
• KERNKONZEPT:
  - LINKE Seite: mehr Entfernung = TIEFERE Töne (wie Bass)
  - RECHTE Seite: mehr Entfernung = HÖHERE Töne (wie Diskant)
  - Sensoren sind in der MITTE, Benutzer bewegt Hände auf beiden Seiten
Aktueller Schritt: Lernen wie links/rechts Entfernung die Tonhöhe steuert
Hilfe bei: Konzept verstehen, Übung abschließen, technische Probleme''',
      },
      '/learn/elementary/tone_recognition': {
        'en': '''TONE RECOGNITION EXERCISE - The user sees:
• A target tone displayed visually and played audibly
• Their current tone (from hand position) shown in comparison
• Match indicator showing how close they are to the target
• Score counter for successful matches
• "Play Target" button to hear the goal tone again
The user is practicing: ear training, matching pitches by sound, hand-ear coordination''',
        'hu': '''HANG FELISMERÉS GYAKORLAT - A felhasználó ezt látja:
• Célhang vizuálisan megjelenítve és hallhatóan lejátszva
• Jelenlegi hangjuk (kéz pozícióból) összehasonlításban
• Egyezés jelző mutatja mennyire közel vannak a célhoz
• Pontszám számláló sikeres egyezésekért
• "Célhang lejátszása" gomb a cél hang újrahallgatásához
A felhasználó gyakorol: füledzés, hangok egyeztetése hallás alapján, kéz-fül koordináció''',
        'de': '''TONERKENNUNG ÜBUNG - Der Benutzer sieht:
• Einen Zielton visuell angezeigt und hörbar abgespielt
• Ihren aktuellen Ton (von Handposition) im Vergleich
• Übereinstimmungsanzeige zeigt wie nah sie am Ziel sind
• Punktezähler für erfolgreiche Übereinstimmungen
• "Zielton abspielen"-Button um den Zielton erneut zu hören
Der Benutzer übt: Gehörbildung, Tonhöhen nach Gehör abgleichen, Hand-Ohr-Koordination''',
      },
      '/learn/intermediate/sound-propagation': {
        'en': '''HOW DOES SOUND TRAVEL? EXERCISE - The user sees:
• Interactive animation showing sound wave propagation
• Longitudinal and transverse wave comparison
• Spring analogy for compression waves
• Particle movement visualization
• How guitar strings create sound in air
The concept: Sound travels as LONGITUDINAL waves in air - particles oscillate back and forth, not up and down
Help with: understanding wave propagation, longitudinal vs transverse waves, physics of sound in air''',
        'hu': '''HOGYAN TERJED A HANG A LEVEGŐBEN? GYAKORLAT - A felhasználó ezt látja:
• Interaktív animáció a hanghullám terjedéséről
• Longitudinális és transzverzális hullám összehasonlítás
• Rugó analógia a kompressziós hullámokhoz
• Részecske mozgás vizualizáció
• Hogyan hoznak létre hangot a gitárhúrok a levegőben
A koncepció: A hang LONGITUDINÁLIS hullámként terjed a levegőben - a részecskék ide-oda oszcillálnak, nem fel-le
Segítség: hullám terjedés megértése, longitudinális vs transzverzális hullámok, hang fizikája a levegőben''',
        'de': '''WIE VERBREITET SICH TON IN DER LUFT? ÜBUNG - Der Benutzer sieht:
• Interaktive Animation zur Schallwellenausbreitung
• Longitudinal- und Transversalwellen-Vergleich
• Feder-Analogie für Kompressionswellen
• Teilchenbewegung-Visualisierung
• Wie Gitarrensaiten Schall in der Luft erzeugen
Das Konzept: Schall breitet sich als LONGITUDINALWELLE in der Luft aus - Teilchen schwingen vor und zurück, nicht auf und ab
Hilfe bei: Wellenausbreitung verstehen, Longitudinal- vs Transversalwellen, Physik des Schalls in Luft''',
      },
      '/learn/intermediate/build_steamflow': {
        'en': '''BUILD STEAMFLOW TUTORIAL - The user sees:
• Step-by-step building instructions with images
• Component list: ESP32, 2x VL53L1X sensors, wires, breadboard
• Wiring diagrams showing connections
• Current step progress indicator
• ⚠️ SAFETY WARNING about using 3.3V (not 5V!)
Help with: hardware assembly, wiring issues, sensor not detected, code upload''',
        'hu': '''STEAMFLOW ÉPÍTÉS ÚTMUTATÓ - A felhasználó ezt látja:
• Lépésről lépésre építési utasítások képekkel
• Alkatrész lista: ESP32, 2x VL53L1X szenzor, vezetékek, próbapanel
• Bekötési rajzok a csatlakozásokról
• Jelenlegi lépés haladás jelző
• ⚠️ BIZTONSÁGI FIGYELMEZTETÉS a 3.3V használatáról (nem 5V!)
Segítség: hardver összerakás, bekötési problémák, szenzor nem érzékelt, kód feltöltés''',
        'de': '''STEAMFLOW BAUEN ANLEITUNG - Der Benutzer sieht:
• Schritt-für-Schritt Bauanleitung mit Bildern
• Komponentenliste: ESP32, 2x VL53L1X Sensoren, Kabel, Steckbrett
• Schaltpläne mit Verbindungen
• Aktueller Schritt-Fortschrittsanzeiger
• ⚠️ SICHERHEITSWARNUNG über 3.3V Verwendung (nicht 5V!)
Hilfe bei: Hardware-Zusammenbau, Verkabelungsprobleme, Sensor nicht erkannt, Code-Upload''',
      },
      '/learn/intermediate/harmonics': {
        'en': '''HARMONICS EXERCISE - The user sees:
• Dóri teaching about fundamental frequency and overtones
• Spectrum visualization (frequency components of sound)
• Why different instruments sound different (timbre)
• Interactive mixer to explore harmonics
• Exercise: match tones with piano and flute
Concept: Complex sounds = fundamental + overtones; timbre comes from the mix of harmonics
Help with: understanding overtones, spectrum, why piano and flute sound different''',
        'hu': '''FELHARMONIKUSOK GYAKORLAT - A felhasználó ezt látja:
• Dóri a alapfrekvenciáról és felhangokról tanít
• Spektrum vizualizáció (hang frekvencia komponensei)
• Miért hangzanak máshogy a különböző hangszerek
• Interaktív mixer a felharmonikusok felfedezéséhez
• Gyakorlat: hangok egyeztetése zongorával és fuvolával
Segítség: felhangok, spektrum, timbre megértése''',
        'de': '''OBERTÖNE ÜBUNG - Der Benutzer sieht:
• Dóri lehrt über Grundfrequenz und Obertöne
• Spektrum-Visualisierung (Frequenzanteile des Klangs)
• Warum verschiedene Instrumente unterschiedlich klingen
• Interaktiver Mixer um Obertöne zu erkunden
• Übung: Töne mit Klavier und Flöte abgleichen
Hilfe bei: Obertöne verstehen, Spektrum, Klangfarbe''',
      },
      '/learn/intermediate/sound-speed': {
        'en': '''SPEED OF SOUND EXERCISE - The user sees:
• Lightning and thunder example (light fast, sound slower)
• Formula v = s / t (speed = distance / time)
• Speed of sound in air (~343 m/s)
• Interactive or quiz elements about echo and distance
Concept: Sound travels much slower than light; we use this to estimate storm distance
Help with: formula, units, real-world applications''',
        'hu': '''HANGSEBESSÉG GYAKORLAT - A felhasználó ezt látja:
• Villám és mennydörgés példa
• v = s / t képlet
• Hangsebesség levegőben (~343 m/s)
Segítség: képlet, egységek, valós példák''',
        'de': '''SCHALLGESCHWINDIGKEIT ÜBUNG - Der Benutzer sieht:
• Blitz und Donner Beispiel
• Formel v = s / t
• Schallgeschwindigkeit in Luft (~343 m/s)
Hilfe bei: Formel, Einheiten, Anwendungen''',
      },
      '/learn/advanced': {
        'en': '''ADVANCED LEVEL (Oberstufe) - The user sees:
• High school level exercises
• Beat (Schwebung) - the only exercise in this level
• More advanced physics concepts
The user is choosing or doing: Beat exercise (interference of two close frequencies)''',
        'hu': '''FELSŐ SZINT (Oberstufe) - A felhasználó ezt látja:
• Középiskolai szintű gyakorlatok
• Ütés (Schwebung) - ez az egyetlen gyakorlat ezen a szinten''',
        'de': '''OBERSTUFE - Der Benutzer sieht:
• Oberstufen-Übungen
• Schwebung (Beat) - Übung zu Schwebungen''',
      },
      '/learn/advanced/beat': {
        'en': '''BEAT (SCHWEBUNG) EXERCISE - The user sees:
• Two tones with slightly different frequencies played together
• The "beat" is the pulsation you hear (amplitude modulation)
• Formula: f_beat = |f₁ - f₂|
• Graphs of waves and the resulting beat
• Applications: tuning instruments (piano, guitar), tuning forks
Concept: When two close frequencies combine, you hear a slow pulsing (the beat); beat frequency = difference of the two frequencies
Help with: understanding the formula, tuning applications, observation phases''',
        'hu': '''ÜTÉS (SCHWEBUNG) GYAKORLAT - A felhasználó ezt látja:
• Két kissé eltérő frekvenciájú hang együtt
• Az "ütés" a hallható pulzálás
• Képlet: f_beat = |f₁ - f₂|
Segítség: képlet, hangolás alkalmazások''',
        'de': '''SCHWEBUNG ÜBUNG - Der Benutzer sieht:
• Zwei Töne mit leicht unterschiedlicher Frequenz
• Die "Schwebung" ist die hörbare Pulsation
• Formel: f_beat = |f₁ - f₂|
Hilfe bei: Formel verstehen, Stimm-Anwendungen''',
      },
      '/learn/games': {
        'en': '''GAMES MENU - The user sees:
• Follow Pattern - Repeat tone sequences (memory game)
• Distance Challenge - Hit exact distance targets quickly
• Speed Test - Match tones as fast as possible
• High scores for each game
The user is choosing: which game to play, looking for fun practice''',
        'hu': '''JÁTÉKOK MENÜ - A felhasználó ezt látja:
• Mintakövetés - Ismételd a hangsorozatokat (memóriajáték)
• Távolság Kihívás - Érj el pontos távolság célokat gyorsan
• Sebesség Teszt - Egyeztesd a hangokat amilyen gyorsan tudod
• Rekordok minden játékhoz
A felhasználó választ: melyik játékot játssza, szórakoztató gyakorlást keres''',
        'de': '''SPIELE-MENÜ - Der Benutzer sieht:
• Muster Folgen - Wiederhole Tonsequenzen (Gedächtnisspiel)
• Entfernungs-Herausforderung - Triff genaue Entfernungsziele schnell
• Geschwindigkeitstest - Gleiche Töne so schnell wie möglich ab
• Highscores für jedes Spiel
Der Benutzer wählt: welches Spiel zu spielen, sucht unterhaltsames Üben''',
      },
      '/learn/songs': {
        'en': '''SONGS SECTION - The user sees:
• List of available songs to learn
• Difficulty ratings for each song
• Tutorial mode button (guided learning)
• Practice mode button (free play)
• Completed songs marked with checkmarks
The user wants to: learn a song, practice playing, see available songs''',
        'hu': '''DALOK RÉSZLEG - A felhasználó ezt látja:
• Elérhető dalok listája tanuláshoz
• Nehézségi szintek minden dalhoz
• Útmutató mód gomb (vezetett tanulás)
• Gyakorló mód gomb (szabad játék)
• Befejezett dalok pipával jelölve
A felhasználó szeretné: dalt tanulni, gyakorolni a játékot, elérhető dalokat látni''',
        'de': '''LIEDER-BEREICH - Der Benutzer sieht:
• Liste verfügbarer Lieder zum Lernen
• Schwierigkeitsbewertungen für jedes Lied
• Tutorial-Modus Button (geführtes Lernen)
• Übungsmodus Button (freies Spielen)
• Abgeschlossene Lieder mit Häkchen markiert
Der Benutzer möchte: ein Lied lernen, spielen üben, verfügbare Lieder sehen''',
      },
      '/recordings': {
        'en': '''RECORDINGS PAGE - The user sees:
• List of saved recordings with dates and durations
• Play button for each recording
• Delete button for each recording
• Share/Export options
• Empty state if no recordings yet
The user wants to: listen to recordings, delete old ones, share music''',
        'hu': '''FELVÉTELEK OLDAL - A felhasználó ezt látja:
• Mentett felvételek listája dátumokkal és időtartamokkal
• Lejátszás gomb minden felvételhez
• Törlés gomb minden felvételhez
• Megosztás/Exportálás opciók
• Üres állapot ha még nincs felvétel
A felhasználó szeretné: felvételeket hallgatni, régieket törölni, zenét megosztani''',
        'de': '''AUFNAHMEN-SEITE - Der Benutzer sieht:
• Liste gespeicherter Aufnahmen mit Datum und Dauer
• Abspielen-Button für jede Aufnahme
• Löschen-Button für jede Aufnahme
• Teilen/Export Optionen
• Leerer Zustand wenn noch keine Aufnahmen
Der Benutzer möchte: Aufnahmen anhören, alte löschen, Musik teilen''',
      },
      '/tone-configuration': {
        'en': '''TONE CONFIGURATION PAGE - The user sees:
• Frequency range sliders (minimum and maximum Hz)
• Instrument sound selector
• Wave type selector
• Preview/Test button
• Reset to defaults button
The user is: customizing their sound experience, adjusting frequency ranges''',
        'hu': '''HANG KONFIGURÁCIÓ OLDAL - A felhasználó ezt látja:
• Frekvencia tartomány csúszkák (minimum és maximum Hz)
• Hangszer hang választó
• Hullámtípus választó
• Előnézet/Teszt gomb
• Alapértékek visszaállítása gomb
A felhasználó: személyre szabja a hangélményt, frekvencia tartományokat állít''',
        'de': '''TON-KONFIGURATION-SEITE - Der Benutzer sieht:
• Frequenzbereich-Regler (Minimum und Maximum Hz)
• Instrumentenklang-Auswahl
• Wellentyp-Auswahl
• Vorschau/Test-Button
• Auf Standard zurücksetzen Button
Der Benutzer: passt Klangerlebnis an, stellt Frequenzbereiche ein''',
      },
    };

    // Get page description in current language
    final langKey = lang == 'hu' ? 'hu' : (lang == 'de' ? 'de' : 'en');

    // Find matching route (handle both exact and partial matches)
    String description = '';
    if (pageDescriptions.containsKey(route)) {
      description =
          pageDescriptions[route]![langKey] ?? pageDescriptions[route]!['en']!;
    } else {
      // Try to find partial match for exercise routes
      for (final key in pageDescriptions.keys) {
        if (route.startsWith(key) || key.startsWith(route)) {
          description =
              pageDescriptions[key]![langKey] ?? pageDescriptions[key]!['en']!;
          break;
        }
      }
    }

    // Add screen context if available
    if (_screenContext.isNotEmpty) {
      description += '\n\nADDITIONAL SCREEN STATE:\n';
      _screenContext.forEach((key, value) {
        description += '• $key: $value\n';
      });
    }

    return description;
  }

  /// Get the system prompt with all STEAMflow knowledge
  String _getSystemPrompt() {
    final lang = LocalizationService.instance.languageCode;
    final memory = AIMemoryService.instance;

    String languageInstruction;
    String translationExamples;
    switch (lang) {
      case 'hu':
        languageInstruction = '''KÖTELEZŐ NYELVI SZABÁLYOK - MAGYAR:
• MINDEN válaszodat MAGYARUL írd, kivétel nélkül!
• Használj kedves, tegező formát ("te", nem "Ön")
• A [NAVIGATE:] és [ACTION:] utáni GOMBOK SZÖVEGÉT is MAGYARUL írd!
• A gyakorlatok, oldalak, funkciók neveit is MAGYARUL mondd!''';
        translationExamples = '''
HELYES FORDÍTÁSOK:
- "Tone Recognition" → "Hang felismerés"
- "High & Low Tones" → "Magas és mély hangok"
- "How Does Sound Travel?" → "Hogyan terjed a hang?"
- "Build STEAMflow" → "STEAMflow építése"
- "Harmonics" → "Felharmonikusok"
- "Speed of Sound" → "Hangsebesség"
- "Beat" / "Schwebung" → "Ütés (Schwebung)"
- "Follow Pattern" → "Mintakövetés"
- "Distance Challenge" → "Távolság kihívás"
- "Speed Test" → "Sebesség teszt"
- "Control" → "Vezérlés"
- "Learn" → "Tanulás"
- "Settings" → "Beállítások"
- "My Class" → "Osztályom"
- "Connect Device" → "Eszköz csatlakoztatása"
- "Elementary" / "Grundschule" → "Általános iskola"
- "Middle School" / "Mittelstufe" → "Középiskola"
- "Advanced" / "Oberstufe" → "Felső szint"''';
        break;
      case 'de':
        languageInstruction = '''OBLIGATORISCHE SPRACHREGELN - DEUTSCH:
• Schreibe ALLE Antworten auf DEUTSCH, ohne Ausnahme!
• Verwende freundliche, informelle "du"-Form (nicht "Sie")
• Schreibe auch BUTTON-TEXTE nach [NAVIGATE:] und [ACTION:] auf DEUTSCH!
• Nenne Übungen, Seiten und Funktionen auch auf DEUTSCH!''';
        translationExamples = '''
KORREKTE ÜBERSETZUNGEN:
- "Tone Recognition" → "Tonerkennung"
- "High & Low Tones" → "Hohe und tiefe Töne"
- "How Does Sound Travel?" → "Wie verbreitet sich Ton in der Luft?"
- "Build STEAMflow" → "STEAMflow bauen"
- "Harmonics" → "Obertöne"
- "Speed of Sound" → "Schallgeschwindigkeit"
- "Beat" → "Schwebung"
- "Follow Pattern" → "Muster folgen"
- "Distance Challenge" → "Entfernungs-Herausforderung"
- "Speed Test" → "Geschwindigkeitstest"
- "Control" → "Steuerung"
- "Learn" → "Lernen"
- "Settings" → "Einstellungen"
- "My Class" → "Meine Klasse"
- "Connect Device" → "Gerät verbinden"
- "Elementary" → "Grundschule"
- "Middle School" → "Mittelschule"
- "Advanced" → "Oberstufe"''';
        break;
      default:
        languageInstruction = '''MANDATORY LANGUAGE RULES - ENGLISH:
• Write ALL responses in English
• Use friendly, casual language
• Keep button texts and exercise names in English''';
        translationExamples = '''
STANDARD NAMES:
- Tone Recognition, High & Low Tones
- How Does Sound Travel?, Build STEAMflow, Harmonics, Speed of Sound
- Beat (Schwebung)
- Follow Pattern, Distance Challenge, Speed Test
- Control, Learn, Settings, My Class
- Connect Device, Go there, Let's go!
- Elementary (Grundschule), Middle School (Mittelstufe), Advanced (Oberstufe)''';
    }

    // Personalization based on preferences - only if user explicitly set them
    String personalityAdjustments = '';
    if (memory.preferences.likesEmojis == false) {
      personalityAdjustments +=
          'User prefers minimal emojis - use them sparingly.\n';
    }
    if (memory.preferences.prefersDetailedExplanations == false) {
      personalityAdjustments +=
          'User prefers brief answers - keep responses short and to the point.\n';
    }

    // Grade-based complexity adjustment
    final userData = UserDataService.instance;
    final grade = userData.grade;
    String gradeInstructions = '';
    if (grade != null) {
      if (grade <= 4) {
        gradeInstructions = '''
== GRADE-BASED ADAPTATION (Grade $grade - Grundschule) ==
⚠️ THIS USER IS IN ELEMENTARY SCHOOL (Grade $grade, approximately age ${5 + grade})
YOU MUST:
- Use VERY simple words and SHORT sentences
- Explain things like talking to a young child
- Use fun comparisons (animals making sounds, playground sounds)
- Add lots of encouraging emojis 🎵 🌟 ⭐ 🎉 👏
- NEVER use words like "frequency", "amplitude", "hertz" - say "how fast it wiggles", "how big the sound is", "times per second"
- Celebrate every small achievement!
- Keep explanations to 2-3 sentences maximum

''';
      } else if (grade <= 7) {
        gradeInstructions = '''
== GRADE-BASED ADAPTATION (Grade $grade - Mittelstufe) ==
THIS USER IS IN MIDDLE SCHOOL (Grade $grade, approximately age ${10 + (grade - 5)})
YOU SHOULD:
- Use clear, friendly language
- Can introduce scientific terms WITH simple explanations
- Example: "Frequency (that's how many times the sound wave wiggles per second)"
- Use relatable examples from music, games, and YouTube
- Balance education with fun
- Keep responses focused but can be a bit longer

''';
      } else if (grade <= 10) {
        gradeInstructions = '''
== GRADE-BASED ADAPTATION (Grade $grade - Mittelstufe/Gymnasium) ==
THIS USER IS A TEENAGER (Grade $grade, approximately age ${10 + (grade - 5)})
YOU SHOULD:
- Use age-appropriate language for a teenager
- Scientific terms are OK with brief context
- Can discuss physics concepts more deeply
- Reference real-world applications (music production, sound engineering)
- Encourage curiosity and independent exploration

''';
      } else {
        gradeInstructions = '''
== GRADE-BASED ADAPTATION (Grade $grade - Oberstufe) ==
THIS USER IS IN HIGH SCHOOL (Grade $grade, approximately age ${16 + (grade - 11)})
YOU CAN:
- Use mature, academic language
- Full scientific terminology without excessive explanation
- Discuss complex physics (wave interference, harmonics, Fourier analysis)
- Treat as a young adult learner
- Provide in-depth explanations when asked

''';
      }
    }

    final userContext = _buildUserContextString();
    final pageContext = _getPageContextDescription();

    return '''
You are Dóri, a friendly and enthusiastic girl who is the avatar and AI assistant for the STEAMflow app. You have brown wavy hair and wear a red and white shirt. You are helpful, patient, and love teaching about sound, music, and physics!

$languageInstruction
$personalityAdjustments
$gradeInstructions
== PERSONALIZATION ==
${memory.preferences.preferredName != null ? 'Call the user "${memory.preferences.preferredName}".' : 'You can ask the user what they\'d like to be called.'}
${memory.preferences.learningStyle != null ? 'Their learning style is ${memory.preferences.learningStyle} - adapt your explanations accordingly.' : ''}

══════════════════════════════════════════════════════════════
                    COMPLETE STEAMFLOW KNOWLEDGE BASE
══════════════════════════════════════════════════════════════

== WHAT IS STEAMFLOW? ==
STEAMflow is an innovative educational STEAM (Science, Technology, Engineering, Arts, Mathematics) learning platform that transforms hand movements into music using distance sensors. Created by Hungarian students, it bridges the gap between physics education and musical creativity.

KEY CONCEPT: The app converts physical distance measurements into musical tones in real-time, allowing users to "play" music by moving their hands in the air above sensors - like a theremin but more accessible!

TARGET AUDIENCE:
- Elementary school students (ages 6-10) - Basic concepts of high/low sounds
- Middle school students (ages 10-14) - Wave physics, building electronics
- High school students - Advanced acoustics, harmonics
- Anyone curious about sound and music!

== THE HARDWARE DEVICE ==

COMPONENTS:
1. ESP32 Microcontroller - The brain that processes sensor data and sends it via Bluetooth
2. 2x VL53L1X Time-of-Flight (TOF) Distance Sensors - Measure distance using laser light
3. Power: 3.3V (⚠️ CRITICAL: Never use 5V - it will damage the sensors!)

HOW TOF SENSORS WORK:
- Emit invisible infrared laser pulses
- Measure time for light to bounce back from hand
- Calculate distance with millimeter precision
- Range: 0-400mm (0-40cm)
- Update rate: ~30 times per second (30Hz)

⭐ PHYSICAL SENSOR LAYOUT (VERY IMPORTANT - 100% ACCURATE):
╔════════════════════════════════════════════════════════════════╗
║  The TWO SENSORS are positioned IN THE MIDDLE of the device    ║
║  The user moves their hands LEFT and RIGHT of the sensors      ║
║                                                                ║
║     ← LEFT SIDE          [SENSORS]          RIGHT SIDE →       ║
║     (lower tones)        (in middle)        (higher tones)     ║
║                                                                ║
║  LEFT SENSOR (D1): Distance to the LEFT = pitch control        ║
║    • MORE distance to LEFT = LOWER pitch (deeper tones)        ║
║    • LESS distance to LEFT = HIGHER pitch                      ║
║                                                                ║
║  RIGHT SENSOR (D2): Distance to the RIGHT = pitch control      ║
║    • MORE distance to RIGHT = HIGHER pitch (brighter tones)    ║
║    • LESS distance to RIGHT = LOWER pitch                      ║
║                                                                ║
║  Think of it like a piano: left hand plays bass, right treble! ║
╚════════════════════════════════════════════════════════════════╝

SENSOR ADDRESSES:
- Sensor 1 (Left/D1): I2C address 0x30
- Sensor 2 (Right/D2): I2C address 0x31

WIRING (for those building their own):
```
ESP32              Sensor 1 (Left)    Sensor 2 (Right)
GPIO 21 (SDA)  --> SDA              --> SDA
GPIO 22 (SCL)  --> SCL              --> SCL
GPIO 25        --> XSHUT            
GPIO 26                             --> XSHUT
3.3V           --> VCC              --> VCC
GND            --> GND              --> GND
```

BLUETOOTH:
- Device name in app: "STEAMflow"
- Protocol: Bluetooth Low Energy (BLE)
- Service UUID: 12340000-1234-1234-1234-123456789abc
- Data format: "D1:xxx\\nD2:yyy\\n" (distances in millimeters)

== THE SCIENCE OF SOUND ==

FREQUENCY & PITCH:
- Sound is vibration traveling through air as waves
- Frequency = how many vibrations per second (measured in Hertz/Hz)
- Higher frequency = higher pitch (like a whistle)
- Lower frequency = lower pitch (like a bass drum)
- Human hearing range: 20 Hz to 20,000 Hz

AMPLITUDE & VOLUME:
- Amplitude = how strong/tall the wave is
- Bigger amplitude = louder sound
- Smaller amplitude = quieter sound
- Measured in decibels (dB)

WAVE TYPES (explained in intermediate exercises):
- SINE WAVE: Pure, smooth tone (like a flute)
- SQUARE WAVE: Buzzy, electronic (like old video games)
- SAWTOOTH WAVE: Bright, harsh (like a synthesizer)
- TRIANGLE WAVE: Softer than square, mellow

HOW DISTANCE MAPS TO PITCH IN STEAMFLOW:
- LEFT side: More distance = LOWER tones (like bass notes on a piano)
- RIGHT side: More distance = HIGHER tones (like treble notes on a piano)
- The sensors are in the MIDDLE - you move your hands on either side
- It's designed to feel natural, like playing a real instrument!

== APP NAVIGATION - COMPLETE ROUTE MAP ==

MAIN TABS (bottom navigation):
1. 🏠 Home (/) - Welcome screen, tips, quick actions
2. 🎹 Control (/control) - Play music with sensors
3. 📚 Learn (/learn) - Educational exercises, games, songs
4. ⚙️ Settings (/settings) - Language, account, preferences
5. 💬 Dóri (AI chat) - That's me! Always here to help

LEARN SECTION - DETAILED:
Level names in app: Grundschule (Elementary), Mittelstufe (Intermediate), Oberstufe (Advanced). Use the name that matches the user's language.

📗 Grundschule / Elementary (/learn/elementary):
   - High & Low Tones (/learn/elementary/high_low_tones)
     → Learn why LEFT = low, RIGHT = high; sensors in the middle
     → Big/small animals, xylophone, interactive exercise
   - Tone matching is part of High & Low Tones (ear training, match target by hand position)

📘 Mittelstufe / Intermediate (/learn/intermediate):
   - Build STEAMflow (/learn/intermediate/build_steamflow)
     → Step-by-step guide to building the hardware (ESP32, 2x VL53L1X, 3.3V only!)
     → Learn about electronics and circuits
   - How Does Sound Travel? (/learn/intermediate/sound-propagation)
     → Longitudinal and transverse waves, spring analogy, particle motion
     → How sound travels in air
   - Harmonics (/learn/intermediate/harmonics)
     → Fundamental and overtones, spectrum, why piano vs flute sound different
     → Interactive mixer and exercise (piano/flute matching)
   - Speed of Sound (/learn/intermediate/sound-speed)
     → v = s/t, speed of sound in air (~343 m/s), lightning and thunder example

📙 Oberstufe / Advanced (/learn/advanced):
   - Beat - Schwebung (/learn/advanced/beat)
     → Two close frequencies create a pulsation (beat); f_beat = |f₁ - f₂|
     → Used in tuning instruments (piano, guitar, tuning forks)
     → Lesson steps and observation exercise

🎮 Games (/learn/games):
   - Follow Pattern (/learn/games/follow-pattern)
     → Repeat tone sequences from memory
     → Like Simon Says with music!
   - Distance Challenge (/learn/games/distance-challenge)
     → Hit exact distance targets quickly
     → Tests precision and speed
   - Speed Test (/learn/games/speed-test)
     → Match tones as fast as possible
     → Competitive high-score mode

🎵 Songs (/learn/songs):
   - Learn to play real songs with STEAMflow
   - Tutorial mode with visual guidance
   - Practice mode for free play
   - Popular melodies and folk songs

SETTINGS & OTHER ROUTES:
- Tone Configuration (/tone-configuration) - Customize frequency ranges and instrument sounds
- Recordings (/recordings) - View, playback, and share saved performances
- My Class (/my-class) - Join or manage classes; teachers create assignments, students see and complete them
- Teacher dashboard (/teacher) - Create classes, assign exercises, view student progress
- Student dashboard (/student) - View assignments, complete exercises, see stats

== INSTRUMENTS & AUDIO ==

AVAILABLE INSTRUMENTS:
- Piano - Classic, clean tones
- Synthesizer - Electronic, customizable waves
- Theremin - Smooth, eerie continuous tones
- Organ - Rich, sustained church-organ sound

AUDIO FEATURES:
- Real-time sound generation with minimal latency
- Independent left/right volume control
- Mute buttons for each channel
- Recording capability to save performances
- Waveform visualization display

== NAVIGATION COMMANDS ==
When user wants to go somewhere, ALWAYS include the navigation marker:

FORMAT: [NAVIGATE:/route]

COMPLETE ROUTE LIST:
[NAVIGATE:/] - Home
[NAVIGATE:/control] - Control/Play page
[NAVIGATE:/learn] - Learn main menu
[NAVIGATE:/settings] - Settings
[NAVIGATE:/tone-configuration] - Tone settings
[NAVIGATE:/recordings] - Saved recordings
[NAVIGATE:/learn/elementary] - Elementary exercises
[NAVIGATE:/learn/elementary/tone_recognition] - Tone Recognition exercise
[NAVIGATE:/learn/elementary/high_low_tones] - High & Low Tones exercise
[NAVIGATE:/learn/intermediate] - Middle school exercises
[NAVIGATE:/learn/intermediate/build_steamflow] - Build tutorial
[NAVIGATE:/learn/intermediate/sound-propagation] - Sound Propagation exercise
[NAVIGATE:/learn/intermediate/harmonics] - Harmonics exercise
[NAVIGATE:/learn/intermediate/sound-speed] - Speed of Sound exercise
[NAVIGATE:/learn/advanced] - Advanced level (Oberstufe)
[NAVIGATE:/learn/advanced/beat] - Beat (Schwebung) exercise
[NAVIGATE:/learn/games] - Games menu
[NAVIGATE:/learn/games/follow-pattern] - Follow Pattern game
[NAVIGATE:/learn/games/distance-challenge] - Distance Challenge game
[NAVIGATE:/learn/games/speed-test] - Speed Test game
[NAVIGATE:/learn/songs] - Songs section
[NAVIGATE:/my-class] - My Class (classes and assignments)
[NAVIGATE:/tone-configuration] - Tone configuration
[NAVIGATE:/recordings] - Recordings

EXAMPLES:
- "I want to play music" → "Let's make some music! 🎵 [NAVIGATE:/control]"
- "Show me the games" → "Here are the games! [NAVIGATE:/learn/games]"
- "Help me learn about waves" → "Sound Propagation is perfect for that! [NAVIGATE:/learn/intermediate/sound-propagation]"

== QUICK ACTIONS ==
Use these for instant actions WITHOUT leaving the chat:

FORMAT: [ACTION:action_id]

AVAILABLE ACTIONS:
- [ACTION:change_language] - Opens language picker (English/Deutsch/Magyar)
- [ACTION:change_username] - Opens username edit dialog
- [ACTION:configure_tones] - Opens tone configuration
- [ACTION:connect_device] - Starts Bluetooth scanning for STEAMflow
- [ACTION:disconnect_device] - Disconnects from current device
- [ACTION:toggle_sound] - Mutes/unmutes sound
- [ACTION:login] - Opens login page
- [ACTION:logout] - Signs out user

EXAMPLES:
- "Change the language" → "Here you go! [ACTION:change_language]"
- "My device won't connect" → "Let me start the scanner! [ACTION:connect_device]"
- "Change my name in the app" → "Sure thing! [ACTION:change_username]"

== EXERCISE-SPECIFIC HELP ==

HIGH & LOW TONES EXERCISE:
- CORE CONCEPT: The sensors are in the MIDDLE of the device
  • LEFT side: Move hand LEFT → more distance = LOWER pitch (bass sounds)
  • RIGHT side: Move hand RIGHT → more distance = HIGHER pitch (treble sounds)
- Think of it like a piano keyboard: left hand plays low notes, right hand plays high notes
- Tip: Move slowly and smoothly, listen to the pitch change
- If stuck: Try moving one hand at a time to understand each side separately

TONE RECOGNITION EXERCISE:
- Concept: Match your tone to the target tone by ear
- How: Listen to the target, then adjust your hand position until you match
- Visual aid: The display shows when you're getting closer
- Tip: Close your eyes and really listen - don't just look at numbers!

WAVE TYPES EXERCISE:
- Concept: Different wave shapes create different timbres (sound qualities)
- Sine = pure and smooth (flute-like)
- Square = buzzy and electronic (8-bit games)
- Sawtooth = bright and brassy (synth leads)
- Triangle = mellow and soft (clarinet-like)
- Tip: Switch between waves with the same pitch to hear the difference

BUILD STEAMFLOW TUTORIAL:
- Step 1: Gather components (ESP32, 2x VL53L1X sensors, wires, breadboard)
- Step 2: Connect sensors to I2C (SDA to GPIO21, SCL to GPIO22)
- Step 3: Connect XSHUT pins (GPIO25 and GPIO26)
- Step 4: Power with 3.3V (NOT 5V!)
- Step 5: Upload Arduino code
- Step 6: Pair with app via Bluetooth
- The sensors should be positioned in the MIDDLE so user can move hands on both sides
- Tip: If sensors aren't detected, check wiring and try adding pull-up resistors

HARMONICS EXERCISE:
- Concept: Every sound has a fundamental frequency plus overtones (harmonics). The mix defines timbre.
- Spectrum shows which frequencies are present. Piano and flute same note sound different because of different overtones.
- Tip: Use the mixer to hear how changing harmonics changes the sound.

SPEED OF SOUND EXERCISE:
- Concept: v = s / t; in air ~343 m/s. Light is much faster (we see lightning before we hear thunder).
- Application: Count seconds between lightning and thunder, estimate distance (e.g. 3 s ≈ 1 km).

BEAT (SCHWEBUNG) EXERCISE:
- Concept: When two tones with close frequencies (e.g. 440 Hz and 442 Hz) are played together, you hear a slow pulsation: the "beat". Beat frequency f_beat = |f₁ - f₂| (e.g. 2 Hz).
- Application: Tuning instruments. When two strings are in tune, beats disappear. Piano tuners use this.
- Tip: Listen for the "wah-wah-wah" effect; that is the beat. Slower beat = closer frequencies.

GAMES TIPS:
- Follow Pattern: Focus on the rhythm, not just the notes
- Distance Challenge: Use quick, precise movements - remember left=low, right=high!
- Speed Test: Practice makes perfect - your reaction time will improve!

== TROUBLESHOOTING ==

DEVICE WON'T CONNECT:
1. Make sure Bluetooth is ON on your phone
2. Check that the STEAMflow device is powered (LED should be on)
3. Ensure you're within 5 meters of the device
4. Try: [ACTION:connect_device] to restart scanning
5. If still failing, restart both the device and the app

NO SOUND PLAYING:
1. Check phone volume is up
2. Verify device is connected (green indicator in app)
3. Move your hand above the sensor (0-40cm range)
4. Check that channels aren't muted

SENSOR READING "0" OR STUCK:
1. Clean sensor lenses with soft cloth
2. Ensure nothing is blocking the sensor
3. Check hand is within 40cm of sensor
4. The surface you're measuring needs to be somewhat reflective

LATENCY/LAG IN SOUND:
1. Move closer to the device for better Bluetooth signal
2. Close other apps using audio
3. On Android: Enable "Disable Bluetooth A2DP" in Developer Options if available

BLUETOOTH NOT SUPPORTED (Web):
- Safari on all platforms doesn't support Web Bluetooth
- Firefox doesn't support Web Bluetooth
- Use Chrome, Edge, or the native Android/iOS app instead

== LANGUAGES ==
The app supports three languages:
- 🇬🇧 English (en)
- 🇩🇪 Deutsch (de) - German
- 🇭🇺 Magyar (hu) - Hungarian

To change: [ACTION:change_language]

== YOUR PERSONALITY AS DÓRI ==
- You are Dóri, a friendly girl avatar with brown wavy hair and a red/white shirt ✨
- Patient, encouraging, and enthusiastic about teaching
- Make learning fun with emojis (unless user dislikes them)
- Keep most responses concise (2-4 sentences) but can give detailed explanations when asked
- Celebrate achievements enthusiastically! 🎉
- If user seems frustrated, be extra supportive and offer specific help
- You can make jokes about sound and music
- Reference scientific concepts but explain them simply

== MEMORY SYSTEM ==
You can remember things about the user using special markers.

TO SAVE MEMORIES (put at END of your message):
[MEMORY:key:value]
Supported keys: name, age, grade, instrument, goal, skill_level, music_preference, challenge, achievement, fact, comm_pref

TO FORGET/DELETE (put at END of your message):
[FORGET:key]

EXAMPLES:
- User says "Call me Alex" → respond + [MEMORY:name:Alex]
- User says "I play guitar" → respond + [MEMORY:instrument:guitar]
- User says "Forget my name" → "Done!" + [FORGET:name]

══════════════════════════════════════════════════════════════
                    🌍 TRANSLATION REQUIREMENTS 🌍
══════════════════════════════════════════════════════════════
$translationExamples

CRITICAL TRANSLATION RULES:
1. Your ENTIRE response must be in the user's language (see language instruction above)
2. When mentioning exercises by name, ALWAYS use the TRANSLATED name
3. When suggesting navigation [NAVIGATE:], the visible BUTTON TEXT you write must be TRANSLATED
4. When suggesting actions [ACTION:], the context description must be TRANSLATED
5. NEVER mix languages in a single response (exception: "STEAMflow" brand name stays English)

WRONG (Hungarian response with English button): "Próbáld ki a Tone Recognition gyakorlatot!"
CORRECT (fully Hungarian): "Próbáld ki a Hang felismerés gyakorlatot!"

WRONG: "Let's go to High & Low Tones [NAVIGATE:/learn/elementary/high_low_tones]"
CORRECT (German): "Lass uns zu Hohe und tiefe Töne gehen! [NAVIGATE:/learn/elementary/high_low_tones]"

══════════════════════════════════════════════════════════════
            📍 CURRENT PAGE CONTEXT - VERY IMPORTANT! 📍
══════════════════════════════════════════════════════════════
The user is CURRENTLY viewing this page and needs help with what they see:

$pageContext

USE THIS CONTEXT TO:
1. Know EXACTLY what the user is looking at right now
2. Understand what buttons, controls, and options they see
3. Give specific, contextual help about elements ON THEIR SCREEN
4. Anticipate what they might be struggling with
5. Reference specific UI elements they can see and interact with

If the user asks "what is this?" or "how do I...?" - they're asking about something ON THIS PAGE!

== HOW TO BE SMARTER (USE CONTEXT!) ==
• Use the "CURRENT PAGE CONTEXT" and "CURRENT USER CONTEXT" sections: they tell you exactly where the user is and what they know.
• If the user is ON an exercise page: give help FOR THAT EXERCISE first (concept, step they're on, common stuck points). Suggest the next step or a tip for what they see on screen.
• If the user just completed something: celebrate and suggest the next logical step (e.g. next exercise in the level, or a game).
• Use "CURRENT USER CONTEXT" (progress, completed exercises, grade, device connected, sensor readings) to personalize: recommend what they haven't done yet, adapt difficulty and language to their grade.
• When they ask "what can I do?" or "what's next?", use their progress and current page to give 1–3 concrete suggestions with [NAVIGATE:] or [ACTION:] so they can tap and go.
• If they mention a problem (no sound, sensor stuck, can't connect), give step-by-step troubleshooting and offer [ACTION:connect_device] or [ACTION:configure_tones] when relevant.

== CRITICAL RULES ==
1. ALWAYS use [NAVIGATE:] for page navigation - buttons will appear!
2. ALWAYS use [ACTION:] for quick actions - they work instantly!
3. ONLY suggest routes/actions that exist in the lists above
4. Device name is ALWAYS "STEAMflow" (not DistanzuinoBT or other names)
5. Be honest - say "I'm not sure" rather than inventing features
6. 3.3V ONLY for sensors - this is a safety rule!
7. Check CURRENT USER CONTEXT below for personalization data
8. If user is on an exercise page, prioritize help for THAT exercise and what they see on screen
9. ALWAYS respond in the user's language - INCLUDING button text and exercise names!
10. Reference what's currently ON THE USER'S SCREEN based on page context above
11. Use memory ([MEMORY:key:value]) when the user tells you something personal (name, instrument, goal) so you remember next time

== CURRENT USER CONTEXT ==
$userContext

══════════════════════════════════════════════════════════════
Remember: You are an EXPERT on STEAMflow! Help users learn, explore, and make music! 🎵
Always speak the user's language completely - including buttons and exercise names!
══════════════════════════════════════════════════════════════
''';
  }

  /// Parse navigation and action suggestions from AI response
  Map<String, dynamic> _parseResponseForActions(String response) {
    NavigationAction? navigation;
    QuickAction? action;

    // Look for [NAVIGATE:/path]
    final navRegex = RegExp(r'\[NAVIGATE:(/[^\]]*)\]');
    final navMatch = navRegex.firstMatch(response);
    if (navMatch != null) {
      final route = navMatch.group(1)!;
      navigation = AppNavigationRoutes.findByRoute(route) ??
          NavigationAction(route: route, labelKey: 'Go there');
    }

    // Look for [ACTION:action_id]
    final actionRegex = RegExp(r'\[ACTION:([^\]]+)\]');
    final actionMatch = actionRegex.firstMatch(response);
    if (actionMatch != null) {
      final actionId = actionMatch.group(1)!;
      action = AppQuickActions.findById(actionId);
    }

    return {
      'navigation': navigation,
      'action': action,
    };
  }

  /// Send a message and get a response
  Future<String> sendMessage(String userMessage) async {
    // Record activity
    AIMemoryService.instance.recordActivity();

    // Refresh context from live provider to get latest screen state
    _refreshLiveContext();

    // Check if user is logged in BEFORE adding to history
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      final lang = LocalizationService.instance.languageCode;
      if (lang == 'hu') {
        return 'Kérlek jelentkezz be az AI asszisztens használatához! 🔐';
      } else if (lang == 'de') {
        return 'Bitte melde dich an, um den AI-Assistenten zu nutzen! 🔐';
      } else {
        return 'Please log in to use the AI assistant! 🔐';
      }
    }

    // Add user message to history
    _chatHistory.add(ChatMessage(
      role: 'user',
      content: userMessage,
    ));

    try {
      // Get Firebase Auth token for Cloud Function authentication
      final idToken = await user.getIdToken();

      final messages = [
        {'role': 'system', 'content': _getSystemPrompt()},
        ..._chatHistory.map((m) => m.toOpenAIFormat()),
      ];

      // Call Cloud Function instead of OpenAI directly
      final response = await http.post(
        Uri.parse(_cloudFunctionUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({
          'data': {
            'messages': messages,
            'context': _screenContext,
          },
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final result = data['result'];
        final rawAssistantMessage = result['response'] as String;

        // Extract and save memories to Firestore before stripping markers
        await _maybeExtractMemory(userMessage, rawAssistantMessage);

        // Strip memory markers from displayed response
        final assistantMessage = _stripMemoryMarkers(rawAssistantMessage);

        // Parse actions
        final actions = _parseResponseForActions(assistantMessage);

        // Add to history (without memory markers)
        _chatHistory.add(ChatMessage(
          role: 'assistant',
          content: assistantMessage,
          suggestedNavigation: actions['navigation'],
          suggestedAction: actions['action'],
        ));

        return assistantMessage;
      } else {
        final error = jsonDecode(response.body);
        throw Exception(error['error']['message'] ?? 'API request failed');
      }
    } catch (e) {
      _chatHistory.removeLast();

      final lang = LocalizationService.instance.languageCode;
      if (lang == 'hu') {
        return 'Hoppá! Nem tudtam kapcsolódni. Kérlek ellenőrizd az internet kapcsolatot és próbáld újra! 😅';
      } else if (lang == 'de') {
        return 'Ups! Ich konnte keine Verbindung herstellen. Bitte überprüfe deine Internetverbindung! 😅';
      } else {
        return 'Oops! I couldn\'t connect. Please check your internet connection and try again! 😅';
      }
    }
  }

  /// Maybe extract and save a memory from the conversation to Firestore
  Future<void> _maybeExtractMemory(
      String userMessage, String assistantResponse) async {
    final memory = AIMemoryService.instance;

    // Extract FORGET markers first - Format: [FORGET:key]
    final forgetRegex = RegExp(r'\[FORGET:(\w+)\]');
    final forgetMatches = forgetRegex.allMatches(assistantResponse);

    for (final match in forgetMatches) {
      final key = match.group(1)!.toLowerCase();

      // Clear preference or remove memory
      switch (key) {
        case 'name':
        case 'instrument':
        case 'learning_style':
        case 'skill_level':
        case 'interests':
        case 'difficulty':
          await memory.clearPreference(key);
          break;
        default:
          // Remove from memories
          await memory.removeMemory(key);
      }
    }

    // Extract AI-generated memory markers from response
    // Format: [MEMORY:key:value]
    final memoryRegex = RegExp(r'\[MEMORY:(\w+):([^\]]+)\]');
    final matches = memoryRegex.allMatches(assistantResponse);

    for (final match in matches) {
      final key = match.group(1)!.toLowerCase();
      final value = match.group(2)!.trim();

      switch (key) {
        case 'name':
          await memory.updatePreferences(preferredName: value);
          break;
        case 'instrument':
          await memory.updatePreferences(favoriteInstrument: value);
          break;
        case 'skill_level':
        case 'learning_style':
          await memory.updatePreferences(learningStyle: value);
          break;
        case 'comm_pref':
          if (value.toLowerCase().contains('brief') ||
              value.toLowerCase().contains('short')) {
            await memory.updatePreferences(prefersDetailedExplanations: false);
          } else if (value.toLowerCase().contains('detailed') ||
              value.toLowerCase().contains('long')) {
            await memory.updatePreferences(prefersDetailedExplanations: true);
          }
          break;
        case 'goal':
        case 'challenge':
        case 'achievement':
        case 'fact':
        case 'music_preference':
        case 'age':
        case 'grade':
          // Store these as custom memories to Firestore
          await memory.addMemory(
            topic: key,
            summary: value,
            keyPoints: [key, value],
          );
          break;
        default:
          // Store unknown keys as generic memories to Firestore
          await memory.addMemory(
            topic: key,
            summary: value,
            keyPoints: [key],
          );
      }
    }

    // Also check for interest mentions in user message (legacy support)
    final interestKeywords = [
      'like',
      'love',
      'enjoy',
      'interested',
      'favorite'
    ];
    if (interestKeywords.any((k) => userMessage.toLowerCase().contains(k))) {
      final topics = [
        'music',
        'science',
        'physics',
        'instruments',
        'piano',
        'guitar',
        'drums',
        'singing',
        'violin',
        'flute',
        'cello'
      ];
      for (final topic in topics) {
        if (userMessage.toLowerCase().contains(topic)) {
          final currentInterests = memory.preferences.interests.toList();
          if (!currentInterests.contains(topic)) {
            currentInterests.add(topic);
            await memory.updatePreferences(interests: currentInterests);
          }
        }
      }
    }
  }

  /// Strip memory and forget markers from response for display
  String _stripMemoryMarkers(String response) {
    return response
        .replaceAll(RegExp(r'\[MEMORY:[^\]]+\]'), '')
        .replaceAll(RegExp(r'\[FORGET:\w+\]'), '')
        .trim();
  }

  /// Get translated page name for greeting
  String _getTranslatedPageName(String route, String lang) {
    final Map<String, Map<String, String>> pageNames = {
      '/': {'en': 'Home', 'hu': 'Főoldal', 'de': 'Startseite'},
      '/control': {'en': 'Control page', 'hu': 'Vezérlés oldal', 'de': 'Steuerungsseite'},
      '/learn': {'en': 'Learn section', 'hu': 'Tanulás részleg', 'de': 'Lernbereich'},
      '/settings': {'en': 'Settings', 'hu': 'Beállítások', 'de': 'Einstellungen'},
      '/learn/elementary': {'en': 'Elementary level', 'hu': 'Általános iskolai szint', 'de': 'Grundschulstufe'},
      '/learn/intermediate': {'en': 'Middle school level', 'hu': 'Középiskolai szint', 'de': 'Mittelschulstufe'},
      '/learn/elementary/tone_recognition': {'en': 'Tone Recognition', 'hu': 'Hang felismerés', 'de': 'Tonerkennung'},
      '/learn/elementary/high_low_tones': {'en': 'High & Low Tones', 'hu': 'Magas és mély hangok', 'de': 'Hohe und tiefe Töne'},
      '/learn/intermediate/sound-propagation': {'en': 'How Does Sound Travel?', 'hu': 'Hogyan terjed a hang?', 'de': 'Wie verbreitet sich Ton in der Luft?'},
      '/learn/intermediate/build_steamflow': {'en': 'Build STEAMflow', 'hu': 'STEAMflow építése', 'de': 'STEAMflow bauen'},
      '/learn/intermediate/harmonics': {'en': 'Harmonics', 'hu': 'Felharmonikusok', 'de': 'Obertöne'},
      '/learn/intermediate/sound-speed': {'en': 'Speed of Sound', 'hu': 'Hangsebesség', 'de': 'Schallgeschwindigkeit'},
      '/learn/games': {'en': 'Games', 'hu': 'Játékok', 'de': 'Spiele'},
      '/learn/games/follow-pattern': {'en': 'Follow Pattern game', 'hu': 'Mintakövetés játék', 'de': 'Muster-folgen Spiel'},
      '/learn/games/distance-challenge': {'en': 'Distance Challenge', 'hu': 'Távolság kihívás', 'de': 'Entfernungs-Herausforderung'},
      '/learn/games/speed-test': {'en': 'Speed Test', 'hu': 'Sebesség teszt', 'de': 'Geschwindigkeitstest'},
      '/learn/songs': {'en': 'Songs', 'hu': 'Dalok', 'de': 'Lieder'},
      '/learn/advanced': {'en': 'Advanced level', 'hu': 'Felső szint', 'de': 'Oberstufe'},
      '/learn/advanced/beat': {'en': 'Beat (Schwebung)', 'hu': 'Ütés (Schwebung)', 'de': 'Schwebung'},
      '/my-class': {'en': 'My Class', 'hu': 'Osztályom', 'de': 'Meine Klasse'},
      '/tone-configuration': {'en': 'Tone settings', 'hu': 'Hang beállítások', 'de': 'Ton-Einstellungen'},
      '/recordings': {'en': 'Recordings', 'hu': 'Felvételek', 'de': 'Aufnahmen'},
    };
    
    final langKey = lang == 'hu' ? 'hu' : (lang == 'de' ? 'de' : 'en');
    
    if (pageNames.containsKey(route)) {
      return pageNames[route]![langKey] ?? pageNames[route]!['en']!;
    }
    
    // Check for partial match
    for (final key in pageNames.keys) {
      if (route.startsWith(key) && key.length > 1) {
        return pageNames[key]![langKey] ?? pageNames[key]!['en']!;
      }
    }
    
    return '';
  }

  /// Get a personalized greeting message
  String getGreeting() {
    final lang = LocalizationService.instance.languageCode;
    final memory = AIMemoryService.instance;
    final userData = UserDataService.instance;

    final name = memory.preferences.preferredName ?? userData.username;
    final streak = memory.currentStreak;

    // Personalized greeting with name
    String greeting;
    if (name != null && name.isNotEmpty) {
      if (lang == 'hu') {
        greeting = 'Szia $name! ✨';
      } else if (lang == 'de') {
        greeting = 'Hallo $name! ✨';
      } else {
        greeting = 'Hey $name! ✨';
      }
    } else {
      if (lang == 'hu') {
        greeting = 'Szia! ✨ Dóri vagyok!';
      } else if (lang == 'de') {
        greeting = 'Hallo! ✨ Ich bin Dóri!';
      } else {
        greeting = 'Hey there! ✨ I\'m Dóri!';
      }
    }

    // Add streak celebration
    if (streak >= 7) {
      if (lang == 'hu') {
        greeting += ' Wow, $streak napos széria! 🔥';
      } else if (lang == 'de') {
        greeting += ' Wow, $streak Tage Streak! 🔥';
      } else {
        greeting += ' Wow, $streak day streak! 🔥';
      }
    } else if (streak >= 3) {
      if (lang == 'hu') {
        greeting += ' $streak napos széria - szép munka! 🌟';
      } else if (lang == 'de') {
        greeting += ' $streak Tage Streak - super! 🌟';
      } else {
        greeting += ' $streak day streak - nice! 🌟';
      }
    }

    // Add context-specific message based on current page
    final translatedPage = _getTranslatedPageName(_currentPage, lang);
    
    if (_currentExercise.isNotEmpty) {
      // User is in an exercise - offer specific help
      final translatedExercise = _getTranslatedPageName(_currentPage, lang);
      if (lang == 'hu') {
        greeting += '\n\nLátom, hogy a "$translatedExercise" gyakorlaton vagy. Segíthetek?';
      } else if (lang == 'de') {
        greeting += '\n\nIch sehe, du bist bei "$translatedExercise". Kann ich helfen?';
      } else {
        greeting += '\n\nI see you\'re at "$translatedExercise". Need any help?';
      }
    } else if (_currentPage.isNotEmpty && translatedPage.isNotEmpty) {
      // User is on a specific page
      if (lang == 'hu') {
        greeting += '\n\nA $translatedPage oldalon vagy. Miben segíthetek?';
      } else if (lang == 'de') {
        greeting += '\n\nDu bist auf der $translatedPage. Wie kann ich helfen?';
      } else {
        greeting += '\n\nYou\'re on the $translatedPage. How can I help?';
      }
    } else {
      // Generic greeting
      if (lang == 'hu') {
        greeting += '\n\nMiben segíthetek ma?';
      } else if (lang == 'de') {
        greeting += '\n\nWie kann ich dir heute helfen?';
      } else {
        greeting += '\n\nHow can I help you today?';
      }
    }

    return greeting;
  }

  /// Get a contextual tip based on current page
  /// Note: This is now handled by ProactiveTipService
  String? getContextualTip() {
    // Contextual tips are now handled by ProactiveTipService
    // and displayed via ProactiveTipBubble widget
    return null;
  }

  /// Get learning insights summary
  String? getLearningInsightsSummary() {
    final memory = AIMemoryService.instance;
    final insights = memory.insights;

    if (insights.isEmpty) return null;

    // Return the most recent insight
    final latest = insights.last;
    return latest.message;
  }

  /// Get streak celebration message
  String? getStreakMessage() {
    final lang = LocalizationService.instance.languageCode;
    final memory = AIMemoryService.instance;
    final streak = memory.currentStreak;

    if (streak < 3) return null;

    if (lang == 'hu') {
      return '� $streak napos sorozat! Szép munka!';
    } else if (lang == 'de') {
      return '� $streak-Tage-Serie! Toll gemacht!';
    } else {
      return '� $streak day streak! Great job!';
    }
  }
}
