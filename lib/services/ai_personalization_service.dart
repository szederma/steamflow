// lib/services/ai_personalization_service.dart
// Generates personalized AI suggestions based on user learning progress, device status, and context
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'ai_memory_service.dart';
import 'learning_progress_service.dart';
import 'localization_service.dart';
import '../ble/ble_controller.dart';

/// Types of AI suggestions
enum AISuggestionType {
  /// Learning progress related (completion, next exercise)
  learningProgress,

  /// Achievement celebration (streaks, milestones)
  achievement,

  /// Difficulty adjustment suggestion
  difficultyAdjustment,

  /// Struggling with exercise - offer help
  struggleHelp,

  /// Sensor/device feedback
  sensorFeedback,

  /// Next recommended action
  recommendation,

  /// Real-time exercise hint
  exerciseHint,

  /// General tip or encouragement
  generalTip,

  /// First-time user guidance
  onboarding,
}

/// Priority levels for suggestions
enum SuggestionPriority {
  low,
  medium,
  high,
  critical,
}

/// An AI-generated suggestion
class AISuggestion {
  final String id;
  final String title;
  final String message;
  final AISuggestionType type;
  final SuggestionPriority priority;
  final String? actionLabel;
  final String? actionRoute;
  final String? actionId;
  final String? iconName;
  final DateTime generatedAt;
  final Duration? validFor;

  AISuggestion({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    this.priority = SuggestionPriority.medium,
    this.actionLabel,
    this.actionRoute,
    this.actionId,
    this.iconName,
    DateTime? generatedAt,
    this.validFor,
  }) : generatedAt = generatedAt ?? DateTime.now();

  bool get isExpired {
    if (validFor == null) return false;
    return DateTime.now().isAfter(generatedAt.add(validFor!));
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'message': message,
        'type': type.name,
        'priority': priority.name,
        'actionLabel': actionLabel,
        'actionRoute': actionRoute,
        'actionId': actionId,
        'iconName': iconName,
      };
}

/// Context for generating suggestions
class PersonalizationContext {
  final String currentPage;
  final String? currentExercise;
  final bool isDeviceConnected;
  final int? leftSensorReading;
  final int? rightSensorReading;
  final bool isExerciseActive;
  final int? currentScore;
  final int? wrongAnswers;
  final int? correctAnswers;
  final String? lastWrongAnswerContext;
  final Duration? timeInExercise;

  PersonalizationContext({
    required this.currentPage,
    this.currentExercise,
    this.isDeviceConnected = false,
    this.leftSensorReading,
    this.rightSensorReading,
    this.isExerciseActive = false,
    this.currentScore,
    this.wrongAnswers,
    this.correctAnswers,
    this.lastWrongAnswerContext,
    this.timeInExercise,
  });
}

/// AI Personalization Service
/// Generates smart, contextual suggestions for users across the app
class AIPersonalizationService extends ChangeNotifier {
  static final AIPersonalizationService _instance =
      AIPersonalizationService._internal();
  static AIPersonalizationService get instance => _instance;
  factory AIPersonalizationService() => _instance;
  AIPersonalizationService._internal();

  // OpenAI API configuration (injected at runtime, not hard-coded)
  static String? _apiKey;
  static const String _apiUrl = 'https://api.openai.com/v1/chat/completions';

  // Current suggestions per page
  final Map<String, List<AISuggestion>> _pageSuggestions = {};

  // Exercise-specific suggestions
  final Map<String, List<AISuggestion>> _exerciseSuggestions = {};

  // Real-time exercise hints
  AISuggestion? _currentExerciseHint;
  AISuggestion? get currentExerciseHint => _currentExerciseHint;

  // AI enabled toggle per page
  final Map<String, bool> _aiEnabledForPage = {
    'home': true,
    'learn': true,
    'control': true,
    'exercise': true,
  };

  // Generation state
  bool _isGenerating = false;
  bool get isGenerating => _isGenerating;

  // Cache management
  DateTime? _lastHomeGeneration;
  DateTime? _lastLearnGeneration;
  DateTime? _lastControlGeneration;
  static const Duration _cacheExpiry = Duration(minutes: 5);

  // Exercise tracking
  int _consecutiveWrongAnswers = 0;

  /// Initialize the service
  ///
  /// [openAIApiKey] must be provided from a secure source (for example,
  /// from environment variables, remote config, or platform-specific
  /// configuration). It is intentionally not stored in source control.
  void initialize({required String openAIApiKey}) {
    _apiKey = openAIApiKey;
    // Listen to BLE status changes for sensor feedback
    BleController.I.statusStream.listen((status) {
      if (status == AppBleStatus.connected) {
        _generateSensorSuggestions();
      }
    });

    // Listen to learning progress changes
    LearningProgressService.instance.addListener(_onLearningProgressChanged);
  }

  void _onLearningProgressChanged() {
    // Regenerate suggestions when progress changes
    _generateLearningSuggestions();
  }

  /// Check if AI is enabled for a page
  bool isAIEnabled(String page) => _aiEnabledForPage[page] ?? true;

  /// Toggle AI suggestions for a page
  void toggleAI(String page, bool enabled) {
    _aiEnabledForPage[page] = enabled;
    notifyListeners();
  }

  /// Get suggestions for a specific page
  List<AISuggestion> getSuggestionsForPage(String page) {
    return _pageSuggestions[page]?.where((s) => !s.isExpired).toList() ?? [];
  }

  /// Get exercise-specific suggestions
  List<AISuggestion> getExerciseSuggestions(String exerciseId) {
    return _exerciseSuggestions[exerciseId]
            ?.where((s) => !s.isExpired)
            .toList() ??
        [];
  }

  /// Generate suggestions for home page
  Future<void> generateHomeSuggestions() async {
    if (!isAIEnabled('home')) return;
    if (_lastHomeGeneration != null &&
        DateTime.now().difference(_lastHomeGeneration!) < _cacheExpiry) {
      return; // Use cached suggestions
    }

    _isGenerating = true;
    notifyListeners();

    try {
      final suggestions = await _generateSuggestionsWithAI('home');
      _pageSuggestions['home'] = suggestions;
      _lastHomeGeneration = DateTime.now();
    } catch (e) {
      debugPrint('Error generating home suggestions: $e');
      // Use fallback suggestions
      _pageSuggestions['home'] = _getFallbackHomeSuggestions();
    }

    _isGenerating = false;
    notifyListeners();
  }

  /// Generate suggestions for learn page
  Future<void> generateLearnSuggestions() async {
    if (!isAIEnabled('learn')) return;
    if (_lastLearnGeneration != null &&
        DateTime.now().difference(_lastLearnGeneration!) < _cacheExpiry) {
      return;
    }

    _isGenerating = true;
    notifyListeners();

    try {
      final suggestions = await _generateSuggestionsWithAI('learn');
      _pageSuggestions['learn'] = suggestions;
      _lastLearnGeneration = DateTime.now();
    } catch (e) {
      debugPrint('Error generating learn suggestions: $e');
      _pageSuggestions['learn'] = _getFallbackLearnSuggestions();
    }

    _isGenerating = false;
    notifyListeners();
  }

  /// Generate suggestions for control page
  Future<void> generateControlSuggestions({
    int? leftReading,
    int? rightReading,
  }) async {
    if (!isAIEnabled('control')) return;
    if (_lastControlGeneration != null &&
        DateTime.now().difference(_lastControlGeneration!) < _cacheExpiry) {
      return;
    }

    _isGenerating = true;
    notifyListeners();

    try {
      final suggestions = await _generateSuggestionsWithAI(
        'control',
        leftReading: leftReading,
        rightReading: rightReading,
      );
      _pageSuggestions['control'] = suggestions;
      _lastControlGeneration = DateTime.now();
    } catch (e) {
      debugPrint('Error generating control suggestions: $e');
      _pageSuggestions['control'] = _getFallbackControlSuggestions();
    }

    _isGenerating = false;
    notifyListeners();
  }

  /// Generate real-time exercise hint
  Future<void> generateExerciseHint({
    required String exerciseId,
    required String exerciseType,
    int? wrongAnswers,
    int? correctAnswers,
    String? lastWrongContext,
    Duration? timeSpent,
  }) async {
    if (!isAIEnabled('exercise')) return;

    // Track wrong answers for adaptive help
    if (wrongAnswers != null && wrongAnswers > _consecutiveWrongAnswers) {
      _consecutiveWrongAnswers = wrongAnswers;
    }

    // Only generate hint after multiple wrong answers
    if (_consecutiveWrongAnswers < 2) {
      _currentExerciseHint = null;
      notifyListeners();
      return;
    }

    try {
      final hint = await _generateExerciseHintWithAI(
        exerciseId: exerciseId,
        exerciseType: exerciseType,
        wrongCount: wrongAnswers ?? 0,
        correctCount: correctAnswers ?? 0,
        lastWrongContext: lastWrongContext,
        timeSpent: timeSpent,
      );
      _currentExerciseHint = hint;
    } catch (e) {
      debugPrint('Error generating exercise hint: $e');
      _currentExerciseHint = _getFallbackExerciseHint(exerciseId);
    }

    notifyListeners();
  }

  /// Record correct answer (resets wrong answer counter)
  void recordCorrectAnswer() {
    _consecutiveWrongAnswers = 0;
    _currentExerciseHint = null;
    notifyListeners();
  }

  /// Record wrong answer
  void recordWrongAnswer(String? context) {
    _consecutiveWrongAnswers++;
    notifyListeners();
  }

  /// Clear exercise state
  void clearExerciseState() {
    _consecutiveWrongAnswers = 0;
    _currentExerciseHint = null;
    _currentExerciseId = null;
    _exerciseStartTime = null;
    notifyListeners();
  }

  // Exercise observation state
  String? _currentExerciseId;
  String? _currentExerciseType;
  DateTime? _exerciseStartTime;
  Timer? _exerciseObservationTimer;

  /// Start observing an exercise for real-time help
  void startExerciseObservation({
    required String exerciseId,
    required String exerciseType,
  }) {
    _currentExerciseId = exerciseId;
    _currentExerciseType = exerciseType;
    _exerciseStartTime = DateTime.now();
    _consecutiveWrongAnswers = 0;
    _currentExerciseHint = null;

    // Periodically check if user might be stuck (long time without progress)
    _exerciseObservationTimer?.cancel();
    _exerciseObservationTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _checkExerciseProgress(),
    );
  }

  /// Stop observing the current exercise
  void stopExerciseObservation() {
    _exerciseObservationTimer?.cancel();
    _exerciseObservationTimer = null;
    clearExerciseState();
  }

  /// Check if user might need help based on time spent
  void _checkExerciseProgress() {
    if (_currentExerciseId == null || _exerciseStartTime == null) return;

    final timeSpent = DateTime.now().difference(_exerciseStartTime!);
    
    // If user has been in exercise for 2+ minutes without much progress
    // and has made wrong answers, offer help
    if (timeSpent.inMinutes >= 2 && _consecutiveWrongAnswers >= 1) {
      generateExerciseHint(
        exerciseId: _currentExerciseId!,
        exerciseType: _currentExerciseType ?? 'unknown',
        wrongAnswers: _consecutiveWrongAnswers,
        timeSpent: timeSpent,
      );
    }
  }

  /// Notify about wrong answer with context (why it was wrong)
  Future<void> notifyWrongAnswer({
    required String exerciseId,
    String? expectedAnswer,
    String? userAnswer,
    String? context,
  }) async {
    _consecutiveWrongAnswers++;
    
    // Generate hint after 2 wrong answers
    if (_consecutiveWrongAnswers >= 2) {
      await generateExerciseHint(
        exerciseId: exerciseId,
        exerciseType: _currentExerciseType ?? 'unknown',
        wrongAnswers: _consecutiveWrongAnswers,
        lastWrongContext: context ?? 'Expected: $expectedAnswer, Got: $userAnswer',
        timeSpent: _exerciseStartTime != null
            ? DateTime.now().difference(_exerciseStartTime!)
            : null,
      );
    }
    
    notifyListeners();
  }

  /// Notify about correct answer
  void notifyCorrectAnswer() {
    _consecutiveWrongAnswers = 0;
    _currentExerciseHint = null;
    notifyListeners();
  }

  /// Force refresh suggestions for a page
  Future<void> refreshSuggestions(String page) async {
    switch (page) {
      case 'home':
        _lastHomeGeneration = null;
        await generateHomeSuggestions();
        break;
      case 'learn':
        _lastLearnGeneration = null;
        await generateLearnSuggestions();
        break;
      case 'control':
        _lastControlGeneration = null;
        await generateControlSuggestions();
        break;
    }
  }

  /// Dismiss a suggestion
  void dismissSuggestion(String suggestionId, String page) {
    _pageSuggestions[page]?.removeWhere((s) => s.id == suggestionId);
    notifyListeners();
  }

  // === Private Methods ===

  Future<List<AISuggestion>> _generateSuggestionsWithAI(
    String page, {
    int? leftReading,
    int? rightReading,
  }) async {
    final contextString = _buildContextForPage(
      page,
      leftReading: leftReading,
      rightReading: rightReading,
    );

    final systemPrompt = _getSystemPromptForPage(page);

    try {
      if (_apiKey == null || _apiKey!.isEmpty) {
        throw Exception('OpenAI API key is not configured.');
      }

      final response = await http.post(
        Uri.parse(_apiUrl),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'gpt-4o',
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': contextString},
          ],
          'temperature': 0.7,
          'max_tokens': 500,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final content = data['choices'][0]['message']['content'] as String;
        return _parseSuggestionsFromResponse(content, page);
      } else {
        throw Exception('API error: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('AI suggestion error: $e');
      rethrow;
    }
  }

  Future<AISuggestion?> _generateExerciseHintWithAI({
    required String exerciseId,
    required String exerciseType,
    required int wrongCount,
    required int correctCount,
    String? lastWrongContext,
    Duration? timeSpent,
  }) async {
    final l10n = LocalizationService.instance;
    final langCode = l10n.languageCode;
    final langInstruction = switch (langCode) {
      'hu' => 'Respond in Hungarian (magyarul).',
      'de' => 'Respond in German (auf Deutsch).',
      _ => 'Respond in English.',
    };

    final systemPrompt = '''
You are Dóri, a friendly AI tutor helping with music/sound exercises in STEAMflow app.
Generate a SHORT, encouraging hint (1-2 sentences max) to help the student who is struggling.
$langInstruction
Use emojis sparingly. Be encouraging but give actual useful advice.

Exercise context:
- Exercise ID: $exerciseId
- Exercise Type: $exerciseType
- Wrong answers: $wrongCount
- Correct answers: $correctCount
${lastWrongContext != null ? '- Last mistake context: $lastWrongContext' : ''}
${timeSpent != null ? '- Time spent: ${timeSpent.inMinutes} minutes' : ''}

Respond with ONLY a JSON object:
{"title": "short title", "message": "helpful hint message", "icon": "lightbulb"}
''';

    try {
      final response = await http.post(
        Uri.parse(_apiUrl),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'gpt-4o',
          'messages': [
            {'role': 'system', 'content': systemPrompt},
          ],
          'temperature': 0.7,
          'max_tokens': 150,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final content = data['choices'][0]['message']['content'] as String;
        return _parseExerciseHint(content, exerciseId);
      }
    } catch (e) {
      debugPrint('Exercise hint error: $e');
    }
    return null;
  }

  void _generateSensorSuggestions() {
    // Generate sensor-specific suggestions when connected
    _generateControlSuggestions();
  }

  void _generateLearningSuggestions() {
    // Regenerate learn suggestions when progress changes
    _lastLearnGeneration = null;
    generateLearnSuggestions();
  }

  Future<void> _generateControlSuggestions() async {
    _lastControlGeneration = null;
    await generateControlSuggestions();
  }

  String _buildContextForPage(String page,
      {int? leftReading, int? rightReading}) {
    final memory = AIMemoryService.instance;
    final progress = LearningProgressService.instance;
    final user = FirebaseAuth.instance.currentUser;
    final l10n = LocalizationService.instance;
    final langCode = l10n.languageCode;
    
    final langName = switch (langCode) {
      'hu' => 'Hungarian (Magyar nyelven válaszolj!)',
      'de' => 'German (Antworte auf Deutsch!)',
      _ => 'English',
    };

    final buffer = StringBuffer();

    buffer.writeln('IMPORTANT: You MUST respond in $langName');
    buffer.writeln('Language: $langName');
    buffer.writeln('Page: $page');
    buffer.writeln('User logged in: ${user != null}');

    if (user != null) {
      final name = memory.preferences.preferredName ?? 'User';
      buffer.writeln('User name: $name');
    }

    buffer.writeln('\n== STREAKS ==');
    buffer.writeln('Current streak: ${memory.currentStreak} days');
    buffer.writeln('Longest streak: ${memory.longestStreak} days');

    buffer.writeln('\n== LEARNING PROGRESS ==');
    buffer.writeln(
        'Completed exercises: ${progress.progress.totalExercisesCompleted}');
    buffer.writeln('In progress: ${progress.progress.totalExercisesStarted}');

    // List specific exercise progress
    for (final entry in progress.progress.exercises.entries) {
      final ex = entry.value;
      buffer.writeln(
          '- ${entry.key}: ${ex.status.name}, accuracy: ${ex.bestAccuracy ?? "N/A"}%');
    }

    if (page == 'control') {
      buffer.writeln('\n== DEVICE STATUS ==');
      buffer.writeln(
          'Connected: ${BleController.I.status == AppBleStatus.connected}');
      if (leftReading != null) buffer.writeln('Left sensor: $leftReading mm');
      if (rightReading != null) {
        buffer.writeln('Right sensor: $rightReading mm');
      }
    }

    // Learning insights
    if (memory.insights.isNotEmpty) {
      buffer.writeln('\n== AI INSIGHTS ==');
      for (final insight in memory.insights.take(3)) {
        buffer.writeln('- ${insight.exerciseId}: ${insight.insightType}');
      }
    }

    return buffer.toString();
  }

  String _getSystemPromptForPage(String page) {
    final l10n = LocalizationService.instance;
    final langCode = l10n.languageCode;
    final langInstruction = switch (langCode) {
      'hu' => 'Respond in Hungarian (magyarul).',
      'de' => 'Respond in German (auf Deutsch).',
      _ => 'Respond in English.',
    };

    // IMPORTANT: Only mention features that actually exist in the app
    const existingFeatures = '''
EXISTING APP FEATURES (ONLY suggest these - nothing else):

EXERCISES (Learn section, by level):
- Grundschule (Elementary): "High & Low Tones" - left/right = low/high pitch, sensors in middle
- Mittelstufe (Intermediate): "Build STEAMflow", "How Does Sound Travel?" (sound propagation), "Harmonics" (overtones), "Speed of Sound"
- Oberstufe (Advanced): "Beat" (Schwebung) - f_beat = |f1 - f2|, tuning

GAMES:
- "Follow Pattern" - repeat tone sequences (memory)
- "Distance Challenge" - hit exact distance targets
- "Speed Test" - match tones as fast as possible

SONGS:
- Learn and play real songs (tutorial and practice mode)

CONTROL PAGE:
- Connect STEAMflow via Bluetooth
- Two sensors: LEFT = lower tones (more distance), RIGHT = higher tones (more distance)
- Instruments: Piano, Synthesizer, Theremin, Organ (per channel)
- Recording, waveform display, volume/mute per channel

OTHER:
- Recordings - save and playback performances
- Settings - language, account, tone configuration link
- My Class - join/manage classes, assignments (teachers and students)

DO NOT suggest features that don't exist. Be specific about actual exercise names and routes.
''';

    switch (page) {
      case 'home':
        return '''
You are Dóri, the friendly AI assistant for STEAMflow - a music learning app using distance sensors.
Generate 1-3 SHORT, personalized suggestions for the home page.
$langInstruction Be encouraging and helpful.

$existingFeatures

For each suggestion, consider:
- Celebrate streaks and achievements
- Recommend SPECIFIC exercises from the list above based on progress (Grundschule → Mittelstufe → Oberstufe)
- Encourage returning users; help new users start with High & Low Tones

Respond with ONLY a JSON array:
[{"title": "short title", "message": "helpful message", "type": "achievement|recommendation|generalTip", "actionLabel": "optional button text", "actionRoute": "/learn for learn page", "icon": "star|school|celebration|lightbulb"}]
''';

      case 'learn':
        return '''
You are Dóri, the friendly AI tutor for STEAMflow music learning app.
Generate 1-3 SHORT, personalized learning suggestions.
$langInstruction Be encouraging.

$existingFeatures

EXERCISE PROGRESSION: High & Low Tones (Grundschule) → Build STEAMflow / Sound Propagation / Harmonics / Speed of Sound (Mittelstufe) → Beat (Oberstufe). Games and Songs anytime.

For each suggestion, consider:
- User's completed exercises and accuracy
- If struggling: recommend practice, same exercise, or a simpler one
- If mastered: suggest next exercise in same level or next level
- Always recommend SPECIFIC exercises from the list above

Respond with ONLY a JSON array:
[{"title": "short title", "message": "personalized tip about specific exercise", "type": "learningProgress|difficultyAdjustment|struggleHelp|recommendation", "icon": "school|trending_up|psychology|star"}]
''';

      case 'control':
        return '''
You are Dóri, the AI assistant for STEAMflow's instrument control page.
Generate 1-2 SHORT tips about using the distance sensors and making music.
$langInstruction

$existingFeatures

Consider:
- If device is connected: sensor tips (LEFT = low, RIGHT = high; sensors in middle; 5–40 cm; move hand slowly)
- If not connected: encourage connecting the device
- Instruments: Piano, Synthesizer, Theremin, Organ; recording available

Respond with ONLY a JSON array:
[{"title": "short title", "message": "helpful tip", "type": "sensorFeedback|recommendation|generalTip", "icon": "sensors|music_note|bluetooth|tune"}]
''';

      default:
        return '''
You are Dóri, a friendly AI assistant. Generate a helpful tip.
$langInstruction
Respond with ONLY a JSON array:
[{"title": "title", "message": "message", "type": "generalTip", "icon": "lightbulb"}]
''';
    }
  }

  List<AISuggestion> _parseSuggestionsFromResponse(
      String content, String page) {
    try {
      // Clean up response - remove markdown code blocks if present
      var cleanContent = content.trim();
      if (cleanContent.startsWith('```')) {
        cleanContent =
            cleanContent.replaceAll(RegExp(r'```json?|```'), '').trim();
      }

      final List<dynamic> jsonList = jsonDecode(cleanContent);
      return jsonList.map((item) {
        final type = _parseType(item['type'] as String?);
        return AISuggestion(
          id: '${page}_${DateTime.now().millisecondsSinceEpoch}_${jsonList.indexOf(item)}',
          title: item['title'] as String? ?? '',
          message: item['message'] as String? ?? '',
          type: type,
          priority: _getPriorityForType(type),
          actionLabel: item['actionLabel'] as String?,
          actionRoute: item['actionRoute'] as String?,
          iconName: item['icon'] as String?,
          validFor: const Duration(minutes: 10),
        );
      }).toList();
    } catch (e) {
      debugPrint('Error parsing suggestions: $e');
      return [];
    }
  }

  AISuggestion? _parseExerciseHint(String content, String exerciseId) {
    try {
      var cleanContent = content.trim();
      if (cleanContent.startsWith('```')) {
        cleanContent =
            cleanContent.replaceAll(RegExp(r'```json?|```'), '').trim();
      }

      final Map<String, dynamic> json = jsonDecode(cleanContent);
      return AISuggestion(
        id: 'hint_${exerciseId}_${DateTime.now().millisecondsSinceEpoch}',
        title: json['title'] as String? ?? 'Hint',
        message: json['message'] as String? ?? '',
        type: AISuggestionType.exerciseHint,
        priority: SuggestionPriority.high,
        iconName: json['icon'] as String? ?? 'lightbulb',
        validFor: const Duration(seconds: 30),
      );
    } catch (e) {
      debugPrint('Error parsing exercise hint: $e');
      return null;
    }
  }

  AISuggestionType _parseType(String? typeString) {
    switch (typeString?.toLowerCase()) {
      case 'learningprogress':
        return AISuggestionType.learningProgress;
      case 'achievement':
        return AISuggestionType.achievement;
      case 'difficultyadjustment':
        return AISuggestionType.difficultyAdjustment;
      case 'strugglehelp':
        return AISuggestionType.struggleHelp;
      case 'sensorfeedback':
        return AISuggestionType.sensorFeedback;
      case 'recommendation':
        return AISuggestionType.recommendation;
      case 'exercisehint':
        return AISuggestionType.exerciseHint;
      case 'onboarding':
        return AISuggestionType.onboarding;
      default:
        return AISuggestionType.generalTip;
    }
  }

  SuggestionPriority _getPriorityForType(AISuggestionType type) {
    switch (type) {
      case AISuggestionType.achievement:
        return SuggestionPriority.high;
      case AISuggestionType.struggleHelp:
        return SuggestionPriority.high;
      case AISuggestionType.exerciseHint:
        return SuggestionPriority.critical;
      case AISuggestionType.learningProgress:
        return SuggestionPriority.medium;
      case AISuggestionType.difficultyAdjustment:
        return SuggestionPriority.medium;
      case AISuggestionType.sensorFeedback:
        return SuggestionPriority.medium;
      case AISuggestionType.recommendation:
        return SuggestionPriority.low;
      default:
        return SuggestionPriority.low;
    }
  }

  // === Fallback Suggestions ===

  List<AISuggestion> _getFallbackHomeSuggestions() {
    final memory = AIMemoryService.instance;
    final progress = LearningProgressService.instance;
    final l10n = LocalizationService.instance;
    final langCode = l10n.languageCode;

    final suggestions = <AISuggestion>[];

    // Streak celebration
    if (memory.currentStreak >= 3) {
      suggestions.add(AISuggestion(
        id: 'streak_${memory.currentStreak}',
        title: switch (langCode) {
          'hu' => '🔥 Szuper sorozat!',
          'de' => '🔥 Tolle Serie!',
          _ => '🔥 Great streak!',
        },
        message: switch (langCode) {
          'hu' => '${memory.currentStreak} napos sorozatod van! Így tovább!',
          'de' => 'Du hast eine ${memory.currentStreak}-Tage-Serie! Weiter so!',
          _ => 'You have a ${memory.currentStreak}-day streak! Keep it up!',
        },
        type: AISuggestionType.achievement,
        priority: SuggestionPriority.high,
        iconName: 'local_fire_department',
      ));
    }

    // Progress-based recommendation
    if (progress.progress.totalExercisesCompleted == 0) {
      suggestions.add(AISuggestion(
        id: 'start_learning',
        title: switch (langCode) {
          'hu' => '🎵 Kezdj tanulni!',
          'de' => '🎵 Fang an zu lernen!',
          _ => '🎵 Start learning!',
        },
        message: switch (langCode) {
          'hu' => 'Próbáld ki az első gyakorlatot!',
          'de' => 'Probiere deine erste Übung aus!',
          _ => 'Try your first exercise!',
        },
        type: AISuggestionType.recommendation,
        actionLabel: switch (langCode) {
          'hu' => 'Gyakorlatok',
          'de' => 'Übungen',
          _ => 'Exercises',
        },
        actionRoute: '/learn',
        iconName: 'school',
      ));
    } else if (progress.progress.totalExercisesCompleted < 3) {
      suggestions.add(AISuggestion(
        id: 'continue_learning',
        title: switch (langCode) {
          'hu' => '📚 Folytasd!',
          'de' => '📚 Weiter!',
          _ => '📚 Continue!',
        },
        message: switch (langCode) {
          'hu' => 'Már ${progress.progress.totalExercisesCompleted} gyakorlatot teljesítettél!',
          'de' => 'Du hast bereits ${progress.progress.totalExercisesCompleted} Übungen abgeschlossen!',
          _ => 'You\'ve completed ${progress.progress.totalExercisesCompleted} exercises!',
        },
        type: AISuggestionType.learningProgress,
        actionLabel: switch (langCode) {
          'hu' => 'Tovább',
          'de' => 'Weiter',
          _ => 'Continue',
        },
        actionRoute: '/learn',
        iconName: 'trending_up',
      ));
    }

    return suggestions;
  }

  List<AISuggestion> _getFallbackLearnSuggestions() {
    final progress = LearningProgressService.instance;
    final memory = AIMemoryService.instance;
    final l10n = LocalizationService.instance;
    final langCode = l10n.languageCode;

    final suggestions = <AISuggestion>[];

    // Check for struggling exercises
    for (final insight in memory.insights) {
      if (insight.insightType == 'struggling') {
        suggestions.add(AISuggestion(
          id: 'struggle_${insight.exerciseId}',
          title: switch (langCode) {
            'hu' => '💪 Segítek!',
            'de' => '💪 Ich helfe!',
            _ => '💪 I can help!',
          },
          message: insight.message,
          type: AISuggestionType.struggleHelp,
          priority: SuggestionPriority.high,
          iconName: 'psychology',
        ));
        break;
      }
    }

    // Next exercise recommendation
    if (progress.progress.totalExercisesCompleted == 0) {
      suggestions.add(AISuggestion(
        id: 'first_exercise',
        title: switch (langCode) {
          'hu' => '🎯 Kezdd itt!',
          'de' => '🎯 Fang hier an!',
          _ => '🎯 Start here!',
        },
        message: switch (langCode) {
          'hu' => 'A Hangfelismerés tökéletes kezdőknek!',
          'de' => 'Tonzuordnung ist perfekt für Anfänger!',
          _ => 'Tone Recognition is perfect for beginners!',
        },
        type: AISuggestionType.recommendation,
        actionRoute: '/learn/elementary',
        iconName: 'play_circle',
      ));
    }

    return suggestions;
  }

  List<AISuggestion> _getFallbackControlSuggestions() {
    final l10n = LocalizationService.instance;
    final langCode = l10n.languageCode;
    final isConnected = BleController.I.status == AppBleStatus.connected;

    if (!isConnected) {
      return [
        AISuggestion(
          id: 'connect_device',
          title: switch (langCode) {
            'hu' => '🔌 Csatlakozz!',
            'de' => '🔌 Verbinden!',
            _ => '🔌 Connect!',
          },
          message: switch (langCode) {
            'hu' => 'Csatlakoztasd a STEAMflow eszközödet a zenéléshez!',
            'de' => 'Verbinde dein STEAMflow-Gerät, um Musik zu machen!',
            _ => 'Connect your STEAMflow device to make music!',
          },
          type: AISuggestionType.sensorFeedback,
          actionId: 'connect_device',
          actionLabel: switch (langCode) {
            'hu' => 'Csatlakozás',
            'de' => 'Verbinden',
            _ => 'Connect',
          },
          iconName: 'bluetooth',
        ),
      ];
    }

    return [
      AISuggestion(
        id: 'sensor_tip',
        title: switch (langCode) {
          'hu' => '🎵 Tipp',
          'de' => '🎵 Tipp',
          _ => '🎵 Tip',
        },
        message: switch (langCode) {
          'hu' => 'Mozgasd a kezed lassan a szenzor előtt a tiszta hangokhoz!',
          'de' => 'Bewege deine Hand langsam vor dem Sensor für klare Töne!',
          _ => 'Move your hand slowly in front of the sensor for clear tones!',
        },
        type: AISuggestionType.sensorFeedback,
        iconName: 'sensors',
      ),
    ];
  }

  AISuggestion _getFallbackExerciseHint(String exerciseId) {
    final l10n = LocalizationService.instance;
    final langCode = l10n.languageCode;

    return AISuggestion(
      id: 'hint_fallback_$exerciseId',
      title: switch (langCode) {
        'hu' => '💡 Tipp',
        'de' => '💡 Tipp',
        _ => '💡 Hint',
      },
      message: switch (langCode) {
        'hu' => 'Próbáld meg lassabban! Figyeld a hangok közti különbséget.',
        'de' => 'Versuche es langsamer! Höre genau auf den Unterschied zwischen den Tönen.',
        _ => 'Try going slower! Listen carefully to the difference between tones.',
      },
      type: AISuggestionType.exerciseHint,
      priority: SuggestionPriority.high,
      iconName: 'lightbulb',
    );
  }

  @override
  void dispose() {
    LearningProgressService.instance.removeListener(_onLearningProgressChanged);
    super.dispose();
  }
}
