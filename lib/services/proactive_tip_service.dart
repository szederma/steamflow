// lib/services/proactive_tip_service.dart
// Generates contextual AI tips based on user state, page, device, and learning progress
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'ai_memory_service.dart';
import 'learning_progress_service.dart';
import 'localization_service.dart';

/// Types of proactive tips
enum TipType {
  /// First time visiting a page
  firstVisit,
  /// User hasn't done anything for a while
  inactivity,
  /// User achieved something (streak, completion)
  achievement,
  /// User is struggling with an exercise
  struggling,
  /// Device-related feedback (sensor quality, connection)
  deviceStatus,
  /// Learning progress suggestion
  learningProgress,
  /// Exercise help during gameplay
  exerciseHelp,
}

/// A proactive tip to show to the user
class ProactiveTip {
  final String id;
  final String message;
  final TipType type;
  final String? actionId; // Optional action to take when tapped
  final String? navigateTo; // Optional navigation route
  final int priority; // Higher = more important
  final DateTime generatedAt;

  ProactiveTip({
    required this.id,
    required this.message,
    required this.type,
    this.actionId,
    this.navigateTo,
    this.priority = 0,
    DateTime? generatedAt,
  }) : generatedAt = generatedAt ?? DateTime.now();
}

/// Context for generating tips
class TipContext {
  final String currentPage;
  final String? currentExercise;
  final bool isDeviceConnected;
  final int? leftSensorReading;
  final int? rightSensorReading;
  final bool? isExerciseActive;
  final int? currentScore;
  final int? wrongAnswers;
  final Duration? timeOnPage;
  final String? lastWrongAnswer;

  TipContext({
    required this.currentPage,
    this.currentExercise,
    this.isDeviceConnected = false,
    this.leftSensorReading,
    this.rightSensorReading,
    this.isExerciseActive,
    this.currentScore,
    this.wrongAnswers,
    this.timeOnPage,
    this.lastWrongAnswer,
  });
}

/// Service for generating and managing proactive AI tips
class ProactiveTipService extends ChangeNotifier {
  static final ProactiveTipService _instance = ProactiveTipService._internal();
  static ProactiveTipService get instance => _instance;
  factory ProactiveTipService() => _instance;
  ProactiveTipService._internal();

  // OpenAI API configuration (injected at runtime, not hard-coded)
  static String? _apiKey;
  static const String _apiUrl = 'https://api.openai.com/v1/chat/completions';

  // Current tip to display
  ProactiveTip? _currentTip;
  ProactiveTip? get currentTip => _currentTip;

  // Page visit tracking
  final Set<String> _visitedPages = {};
  
  // Inactivity tracking
  Timer? _inactivityTimer;
  
  // Exercise tracking
  int _consecutiveWrongAnswers = 0;
  
  // Rate limiting
  DateTime? _lastTipShownTime;
  static const Duration _minTimeBetweenTips = Duration(seconds: 30);

  /// Initialize the service
  ///
  /// [openAIApiKey] must be provided from a secure source (for example,
  /// from environment variables, remote config, or platform-specific
  /// configuration). It is intentionally not stored in source control.
  void initialize({required String openAIApiKey}) {
    _apiKey = openAIApiKey;
    // Service initialized
  }

  /// Record user activity (resets inactivity timer)
  void recordActivity() {
    _inactivityTimer?.cancel();
  }

  /// Start tracking inactivity on a page
  void startInactivityTracking(String page, {Duration timeout = const Duration(seconds: 45)}) {
    _inactivityTimer?.cancel();
    _inactivityTimer = Timer(timeout, () {
      _generateInactivityTip(page);
    });
  }

  /// Stop tracking inactivity
  void stopInactivityTracking() {
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
  }

  /// Check if this is the first visit to a page
  bool isFirstVisit(String page) => !_visitedPages.contains(page);

  /// Mark a page as visited
  void markPageVisited(String page) {
    _visitedPages.add(page);
  }

  /// Record a wrong answer in an exercise
  void recordWrongAnswer() {
    _consecutiveWrongAnswers++;
  }

  /// Record a correct answer in an exercise
  void recordCorrectAnswer() {
    _consecutiveWrongAnswers = 0;
  }

  /// Clear the current tip
  void clearTip() {
    _currentTip = null;
    notifyListeners();
  }

  /// Dismiss the current tip
  Future<void> dismissCurrentTip() async {
    if (_currentTip != null) {
      await AIMemoryService.instance.dismissTip(_currentTip!.id);
      _currentTip = null;
      notifyListeners();
    }
  }

  /// Check if we can show a new tip (rate limiting)
  bool _canShowTip() {
    if (_lastTipShownTime == null) return true;
    return DateTime.now().difference(_lastTipShownTime!) > _minTimeBetweenTips;
  }

  /// Generate a tip for the current context
  Future<ProactiveTip?> generateTip(TipContext context) async {
    if (!_canShowTip()) return null;

    final memory = AIMemoryService.instance;
    final progress = LearningProgressService.instance;
    final l10n = LocalizationService.instance;

    // Priority order for tip generation:
    // 1. Device status issues (high priority)
    // 2. Exercise help (if struggling)
    // 3. Achievement celebration
    // 4. First visit tips
    // 5. Learning progress suggestions
    // 6. Inactivity prompts

    // 1. Device status check
    if (context.isDeviceConnected && context.leftSensorReading != null) {
      final deviceTip = _checkDeviceStatus(context, l10n.languageCode);
      if (deviceTip != null && !memory.isTipDismissed(deviceTip.id)) {
        _showTip(deviceTip);
        return deviceTip;
      }
    }

    // 2. Exercise help (struggling detection)
    if (context.isExerciseActive == true && _consecutiveWrongAnswers >= 3) {
      final helpTip = await _generateExerciseHelpTip(context, l10n.languageCode);
      if (helpTip != null) {
        _showTip(helpTip);
        _consecutiveWrongAnswers = 0; // Reset after showing help
        return helpTip;
      }
    }

    // 3. Achievement celebration
    final achievementTip = _checkAchievements(memory, progress, l10n.languageCode);
    if (achievementTip != null && !memory.isTipDismissed(achievementTip.id)) {
      _showTip(achievementTip);
      return achievementTip;
    }

    // 4. First visit tips
    if (isFirstVisit(context.currentPage)) {
      final firstVisitTip = _getFirstVisitTip(context.currentPage, l10n.languageCode);
      if (firstVisitTip != null && !memory.isTipDismissed(firstVisitTip.id)) {
        markPageVisited(context.currentPage);
        _showTip(firstVisitTip);
        return firstVisitTip;
      }
    }

    // 5. Learning progress suggestions
    final progressTip = _getLearningProgressTip(progress, context, l10n.languageCode);
    if (progressTip != null && !memory.isTipDismissed(progressTip.id)) {
      _showTip(progressTip);
      return progressTip;
    }

    return null;
  }

  void _showTip(ProactiveTip tip) {
    _currentTip = tip;
    _lastTipShownTime = DateTime.now();
    AIMemoryService.instance.markTipAsShown(tip.id);
    notifyListeners();
  }

  /// Generate inactivity tip
  void _generateInactivityTip(String page) {
    final memory = AIMemoryService.instance;
    final l10n = LocalizationService.instance;
    final tipId = 'inactivity_$page';
    
    if (memory.isTipDismissed(tipId) || !_canShowTip()) return;

    String message;
    switch (l10n.languageCode) {
      case 'de':
        message = 'Brauchst du Hilfe? Tippe auf mich, wenn du Fragen hast! 💭';
        break;
      case 'hu':
        message = 'Segítségre van szükséged? Koppints rám, ha kérdésed van! 💭';
        break;
      default:
        message = 'Need some help? Tap on me if you have questions! 💭';
    }

    final tip = ProactiveTip(
      id: tipId,
      message: message,
      type: TipType.inactivity,
      priority: 1,
    );

    _showTip(tip);
  }

  /// Check device status and generate tips
  ProactiveTip? _checkDeviceStatus(TipContext context, String lang) {
    final left = context.leftSensorReading;
    final right = context.rightSensorReading;

    // Check for very high readings (might indicate no hand detected)
    if (left != null && left > 400 && right != null && right > 400) {
      return ProactiveTip(
        id: 'device_no_hands',
        message: _getLocalizedMessage(
          lang,
          en: 'Place your hands above the sensors to start playing! ✋',
          de: 'Halte deine Hände über die Sensoren, um zu spielen! ✋',
          hu: 'Tartsd a kezeidet a szenzorok fölé a játékhoz! ✋',
        ),
        type: TipType.deviceStatus,
        priority: 3,
      );
    }

    // Check for very close readings (might indicate hands too close)
    if ((left != null && left < 20) || (right != null && right < 20)) {
      return ProactiveTip(
        id: 'device_too_close',
        message: _getLocalizedMessage(
          lang,
          en: 'Your hand is very close! Try raising it a bit for better control. 📏',
          de: 'Deine Hand ist sehr nah! Hebe sie etwas an für bessere Kontrolle. 📏',
          hu: 'A kezed nagyon közel van! Emeld fel egy kicsit a jobb irányításhoz. 📏',
        ),
        type: TipType.deviceStatus,
        priority: 2,
      );
    }

    // Check for stable readings (positive feedback)
    if (left != null && right != null) {
      final leftStable = left > 50 && left < 300;
      final rightStable = right > 50 && right < 300;
      
      if (leftStable && rightStable) {
        // Only show this occasionally
        final memory = AIMemoryService.instance;
        if (!memory.hasTipBeenShown('device_stable_${DateTime.now().day}')) {
          return ProactiveTip(
            id: 'device_stable_${DateTime.now().day}',
            message: _getLocalizedMessage(
              lang,
              en: 'Great sensor positioning! Your readings are nice and stable. 👍',
              de: 'Super Sensorposition! Deine Messwerte sind schön stabil. 👍',
              hu: 'Remek szenzor pozíció! Az értékeid szépen stabilak. 👍',
            ),
            type: TipType.deviceStatus,
            priority: 1,
          );
        }
      }
    }

    return null;
  }

  /// Generate exercise help tip using AI
  Future<ProactiveTip?> _generateExerciseHelpTip(TipContext context, String lang) async {
    if (context.currentExercise == null) return null;

    try {
      if (_apiKey == null || _apiKey!.isEmpty) {
        throw Exception('OpenAI API key is not configured.');
      }

      final response = await http.post(
        Uri.parse(_apiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'gpt-4o',
          'messages': [
            {
              'role': 'system',
              'content': '''You are Dóri, a helpful music education assistant. 
Generate a SHORT, encouraging hint for a student who is struggling with an exercise.
Language: ${lang == 'de' ? 'German' : lang == 'hu' ? 'Hungarian' : 'English'}
Exercise: ${context.currentExercise}
${context.lastWrongAnswer != null ? 'Last wrong answer: ${context.lastWrongAnswer}' : ''}

Keep it under 100 characters. Be encouraging and give a helpful tip. Use one emoji.'''
            },
            {
              'role': 'user',
              'content': 'Generate a helpful hint for this struggling student.'
            }
          ],
          'max_tokens': 100,
          'temperature': 0.7,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final message = data['choices'][0]['message']['content'] as String;
        
        return ProactiveTip(
          id: 'exercise_help_${DateTime.now().millisecondsSinceEpoch}',
          message: message.trim(),
          type: TipType.exerciseHelp,
          priority: 4,
        );
      }
    } catch (e) {
      debugPrint('Error generating exercise help tip: $e');
    }

    // Fallback tip
    return ProactiveTip(
      id: 'exercise_help_fallback',
      message: _getLocalizedMessage(
        lang,
        en: 'Take your time! Listen carefully and try again. You\'ve got this! 💪',
        de: 'Lass dir Zeit! Hör genau hin und versuch es nochmal. Du schaffst das! 💪',
        hu: 'Lassan a testtel! Figyelj oda és próbáld újra. Meg tudod csinálni! 💪',
      ),
      type: TipType.exerciseHelp,
      priority: 4,
    );
  }

  /// Check for achievements and generate celebration tips
  ProactiveTip? _checkAchievements(AIMemoryService memory, LearningProgressService progress, String lang) {
    final streak = memory.currentStreak;
    
    // Streak milestones
    if (streak == 3 && !memory.hasTipBeenShown('streak_3')) {
      return ProactiveTip(
        id: 'streak_3',
        message: _getLocalizedMessage(
          lang,
          en: '3-day streak! You\'re on fire! Keep it up! 🔥',
          de: '3-Tage-Serie! Du bist on fire! Weiter so! 🔥',
          hu: '3 napos sorozat! Szuper vagy! Így tovább! 🔥',
        ),
        type: TipType.achievement,
        priority: 5,
      );
    }
    
    if (streak == 7 && !memory.hasTipBeenShown('streak_7')) {
      return ProactiveTip(
        id: 'streak_7',
        message: _getLocalizedMessage(
          lang,
          en: 'WOW! A whole week of practice! You\'re amazing! 🌟',
          de: 'WOW! Eine ganze Woche üben! Du bist toll! 🌟',
          hu: 'WOW! Egy egész hét gyakorlás! Fantasztikus vagy! 🌟',
        ),
        type: TipType.achievement,
        priority: 5,
      );
    }

    // Exercise completion achievements
    final completed = progress.progress.totalExercisesCompleted;
    if (completed == 1 && !memory.hasTipBeenShown('first_exercise')) {
      return ProactiveTip(
        id: 'first_exercise',
        message: _getLocalizedMessage(
          lang,
          en: 'You completed your first exercise! Great start! 🎉',
          de: 'Du hast deine erste Übung geschafft! Super Start! 🎉',
          hu: 'Teljesítetted az első gyakorlatodat! Remek kezdés! 🎉',
        ),
        type: TipType.achievement,
        priority: 5,
      );
    }

    if (completed == 5 && !memory.hasTipBeenShown('five_exercises')) {
      return ProactiveTip(
        id: 'five_exercises',
        message: _getLocalizedMessage(
          lang,
          en: '5 exercises completed! You\'re really learning! 📚',
          de: '5 Übungen geschafft! Du lernst wirklich viel! 📚',
          hu: '5 gyakorlat teljesítve! Tényleg tanulsz! 📚',
        ),
        type: TipType.achievement,
        priority: 5,
      );
    }

    return null;
  }

  /// Get first visit tip for a page
  ProactiveTip? _getFirstVisitTip(String page, String lang) {
    switch (page) {
      case '/':
      case '/home':
        return ProactiveTip(
          id: 'first_visit_home',
          message: _getLocalizedMessage(
            lang,
            en: 'Welcome! I\'m Dóri, your music guide. Tap on me anytime! 👋',
            de: 'Willkommen! Ich bin Dóri, dein Musik-Guide. Tippe jederzeit auf mich! 👋',
            hu: 'Üdv! Én vagyok Dóri, a zenei segítőd. Bármikor koppints rám! 👋',
          ),
          type: TipType.firstVisit,
          priority: 2,
        );
      case '/control':
        return ProactiveTip(
          id: 'first_visit_control',
          message: _getLocalizedMessage(
            lang,
            en: 'Move your hands above the sensors to create music! ✋🎵',
            de: 'Bewege deine Hände über die Sensoren um Musik zu machen! ✋🎵',
            hu: 'Mozgasd a kezeidet a szenzorok felett zenéléshez! ✋🎵',
          ),
          type: TipType.firstVisit,
          priority: 2,
        );
      case '/learn':
        return ProactiveTip(
          id: 'first_visit_learn',
          message: _getLocalizedMessage(
            lang,
            en: 'Start with Elementary level to learn the basics! 📖',
            de: 'Beginne mit der Grundstufe um die Basics zu lernen! 📖',
            hu: 'Kezdd az Elemi szinttel az alapok megtanulásához! 📖',
          ),
          type: TipType.firstVisit,
          priority: 2,
        );
      case '/instruments':
      case '/tone-configuration':
        return ProactiveTip(
          id: 'first_visit_tones',
          message: _getLocalizedMessage(
            lang,
            en: 'Set your comfortable high and low tone ranges here! 🎼',
            de: 'Stell hier deine bequemen Hoch- und Tiefton-Bereiche ein! 🎼',
            hu: 'Itt állítsd be a kényelmes magas és mély hangterületeket! 🎼',
          ),
          type: TipType.firstVisit,
          priority: 2,
        );
      case '/connection':
        return ProactiveTip(
          id: 'first_visit_connection',
          message: _getLocalizedMessage(
            lang,
            en: 'Make sure Bluetooth is on and your device is powered! 📱',
            de: 'Stell sicher, dass Bluetooth an ist und dein Gerät eingeschaltet! 📱',
            hu: 'Győződj meg, hogy a Bluetooth be van kapcsolva és a készülék működik! 📱',
          ),
          type: TipType.firstVisit,
          priority: 2,
        );
      default:
        return null;
    }
  }

  /// Get learning progress suggestion
  ProactiveTip? _getLearningProgressTip(LearningProgressService progress, TipContext context, String lang) {
    final memory = AIMemoryService.instance;
    final exercises = progress.progress.exercises;
    
    // Check if user is on learn page and has completed exercises
    if (context.currentPage.startsWith('/learn')) {
      // Find next suggested exercise
      final completedExercises = exercises.entries
          .where((e) => e.value.isCompleted)
          .map((e) => e.key)
          .toSet();
      
      // Suggest next exercise based on completion
      if (completedExercises.contains('high_low_tones') && 
          !completedExercises.contains('tone_recognition')) {
        final tipId = 'suggest_tone_recognition';
        if (!memory.hasTipBeenShown(tipId)) {
          return ProactiveTip(
            id: tipId,
            message: _getLocalizedMessage(
              lang,
              en: 'You completed High/Low Tones! Ready to try Tone Recognition? 🎯',
              de: 'Du hast Hoch/Tief Töne geschafft! Bereit für Tonerkennung? 🎯',
              hu: 'Teljesítetted a Magas/Mély hangokat! Készen állsz a Hangfelismerésre? 🎯',
            ),
            type: TipType.learningProgress,
            navigateTo: '/learn/elementary/tone_recognition',
            priority: 3,
          );
        }
      }

      // Check for exercises that need more practice
      for (final entry in exercises.entries) {
        final ex = entry.value;
        if (ex.isCompleted && ex.bestAccuracy != null && ex.bestAccuracy! < 70) {
          final tipId = 'practice_more_${entry.key}';
          if (!memory.hasTipBeenShown(tipId)) {
            return ProactiveTip(
              id: tipId,
              message: _getLocalizedMessage(
                lang,
                en: 'Want to improve your score on ${entry.key}? Practice makes perfect! 💪',
                de: 'Möchtest du dein Ergebnis bei ${entry.key} verbessern? Übung macht den Meister! 💪',
                hu: 'Szeretnéd javítani az eredményed itt: ${entry.key}? A gyakorlat teszi a mestert! 💪',
              ),
              type: TipType.learningProgress,
              navigateTo: '/learn/elementary/${entry.key}',
              priority: 2,
            );
          }
        }
      }
    }

    return null;
  }

  /// Helper to get localized message
  String _getLocalizedMessage(String lang, {
    required String en,
    required String de,
    required String hu,
  }) {
    switch (lang) {
      case 'de': return de;
      case 'hu': return hu;
      default: return en;
    }
  }

  /// Dispose resources
  @override
  void dispose() {
    _inactivityTimer?.cancel();
    super.dispose();
  }
}
