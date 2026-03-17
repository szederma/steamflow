// lib/services/exercise_ai_service.dart
// ignore_for_file: unnecessary_cast, dead_null_aware_expression, unnecessary_null_comparison, unnecessary_non_null_assertion, unused_element
import 'dart:convert';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';
import '../models/custom_exercise.dart';
import '../utils/svg_to_schema.dart';
import 'cloud_ai_service.dart';

const _uuid = Uuid();

/// Builds custom exercises from AI chat (generate from description, clarify, modify).
class ExerciseAIService {
  ExerciseAIService._();
  static final ExerciseAIService instance = ExerciseAIService._();

  final CloudAIService _cloud = CloudAIService();
  static const String _systemPrompt = '''
You are an expert educational content creator for STEAMflow, an app that teaches sound and physics using a Bluetooth distance sensor (left and right distance in cm) that maps to tones.

Your task is to generate or modify a custom exercise. You must respond in one of two ways:

1) If you need more information from the user, reply with exactly:
CLARIFY:
Your message here. You can ask 1-3 short questions to clarify topic, age group, or goals.

2) Otherwise, reply with ONLY a valid JSON object (no markdown, no code fence, no extra text). The JSON must have this shape:
{
  "title": "string",
  "description": "string",
  "steps": [ ... step objects ... ]
}

## Available step types (use a MIX of these for engaging exercises):

### Explanation - teach a concept with text + optional animation
{ "type": "explanation", "content": "markdown text", "animationDescription": "DETAILED desc", "animationType": "schema", "animationConfig": {} }

### Animation - standalone animated visual
{ "type": "animation", "caption": "optional", "animationDescription": "DETAILED desc", "animationType": "schema", "animationConfig": {} }

### Quiz - multiple choice question
{ "type": "quiz", "question": "text", "options": [{"text": "A", "isCorrect": true}, {"text": "B", "isCorrect": false}], "explanation": "shown after" }

### Matching - drag items to correct categories (like sorting cards)
{ "type": "matching", "instructions": "Match each item to its category", "pairs": [{"item": "Dog", "category": "Animal"}, {"item": "Oak", "category": "Tree"}, {"item": "Cat", "category": "Animal"}], "explanation": "optional" }

### Fill in the Blanks - text with ___ gaps to complete
{ "type": "fill_blanks", "textWithBlanks": "Sound travels as a ___ wave through air. The speed of sound is about ___ m/s.", "answers": ["longitudinal", "343"], "explanation": "optional" }

### True/False - statement with true/false answer
{ "type": "true_false", "statement": "Sound can travel through a vacuum.", "isTrue": false, "explanation": "Sound needs a medium (air, water, solid) to travel." }

### Ordering - put items in the correct sequence
{ "type": "ordering", "instructions": "Order these from lowest to highest frequency", "correctOrder": ["Bass drum", "Human voice", "Violin", "Dog whistle"], "explanation": "optional" }

### Info Card - highlighted key takeaway / Merksatz
{ "type": "info_card", "title": "Key Concept", "content": "The frequency of a sound determines its pitch. Higher frequency = higher pitch.", "cardStyle": "keyConcept" }
cardStyle options: "tip", "warning", "keyConcept", "funFact"

### Free Response - student writes answer in own words, AI verifies
{ "type": "free_response", "prompt": "Explain in your own words why sound travels faster in water than in air.", "sampleAnswer": "Sound travels faster in water because water molecules are closer together...", "gradingCriteria": "Must mention that molecules/particles are closer together in water (denser medium) which allows vibrations to transfer faster. Accept any wording that demonstrates this understanding.", "minWords": 20, "requireCorrectBeforeContinue": false }
requireCorrectBeforeContinue: optional boolean. If true, student must retry until AI accepts their answer (rewrite based on feedback) before they can continue to the next step.
Use this for higher-order thinking questions where students must explain, describe, compare, or argue. gradingCriteria tells the AI grader what to accept. sampleAnswer is the ideal reference answer.

### Calculation - numeric answer with tolerance
{ "type": "calculation", "question": "If sound travels at 343 m/s and the echo returns after 2 seconds, how far away is the wall?", "correctAnswer": 343, "tolerance": 1, "unit": "m", "hint": "Remember: distance = speed x time / 2 (because the sound goes there and back)", "explanation": "d = 343 m/s x 2s / 2 = 343 m" }
Use this for math/physics problems. tolerance allows small rounding differences.

### Sort Categories - sort items into multiple named buckets
{ "type": "sort_categories", "instructions": "Sort these into the correct category", "categories": [{"name": "Transverse waves", "items": ["Light", "Water surface waves"]}, {"name": "Longitudinal waves", "items": ["Sound", "Compression spring"]}], "explanation": "optional" }
Use this when items must be classified into 2+ groups. More complex than matching — students drag items into category buckets.

### Distance Task - use STEAMflow sensor (reach a distance/range)
{ "type": "distance_task", "instructions": "what to do", "sensorSide": "left"|"right"|"both", "successCondition": "anyReading"|"withinRange"|"exactValue", "targetValueCm": number or null, "rangeMinCm": number or null, "rangeMaxCm": number or null, "successMessage": "optional" }
sensorSide: which hand/sensor the task applies to (left, right, or both).

### Sound Task - play target tone with sensor (distance maps to tone)
{ "type": "sound_task", "instructions": "e.g. Use the sensor to play the note C4", "sensorSide": "left"|"right"|"both", "targetTone": "C4", "successMessage": "optional" }
targetTone: one of C3, D3, E3, F3, G3, A3, H3, C4, D4, E4, F4, G4, A4, H4. Student succeeds when they play that tone.

### Hold Task - hold hand in range for a set time
{ "type": "hold_task", "instructions": "e.g. Keep your hand in the green zone for 3 seconds", "sensorSide": "left"|"right"|"both", "successCondition": "withinRange" (typical), "rangeMinCm": number, "rangeMaxCm": number, "holdDurationSeconds": 3, "successMessage": "optional" }
Student must keep hand in the specified range for holdDurationSeconds (e.g. 2–5).

### Sequence Task - play tones in order
{ "type": "sequence_task", "instructions": "e.g. Play the notes C4, E4, G4 in order to form a chord", "sensorSide": "left"|"right"|"both", "targetTones": ["C4", "E4", "G4"], "successMessage": "optional" }
targetTones: array of tone names in order (2–8 tones). Student must play each tone in sequence.

### Tone Target Game - hit target tones with tries and random order
{ "type": "tone_target_game", "instructions": "e.g. Hit each target tone with the sensor", "challenges": [{"instruction": "Hit the deepest tone", "kind": "single", "toneSingle": "C3"}, {"instruction": "Hit a high tone", "kind": "single", "toneSingle": "A4"}], "triesPerTarget": 1, "completionMode": "all"|"count", "completionCount": 3, "shuffleChallenges": true, "successMessage": "optional" }
challenges: array of targets. Each: instruction (text for student), kind: "single"|"range"|"tonePlusMinusOne", toneSingle (for single), toneRangeMin/toneRangeMax (for range), toneCenter (for ±1). triesPerTarget: 1 or more. completionMode: "all" = complete every challenge, "count" = complete N randomly chosen. completionCount: when mode is count. shuffleChallenges: randomize order.

### Coordinate Target - maths with device: hit point (x,y) on coordinate system
{ "type": "coordinate_target", "instructions": "e.g. Reach the point (3, 5) on the coordinate system. Left sensor = Y, right sensor = X.", "xMin": 0, "xMax": 10, "yMin": 0, "yMax": 10, "targetX": 3, "targetY": 5, "tolerance": 0.5, "showTargetPoint": true, "successMessage": "optional" }
showTargetPoint: if true (default), student sees the target point on the graph; if false, only their position is shown. Left sensor controls Y, right sensor X. Great for teaching coordinates and graphs.

### Single Axis Target - maths with device: reach a value on one axis
{ "type": "single_axis_target", "instructions": "e.g. Move your hand to reach the value 5 on the X axis", "axis": "x"|"y", "axisMin": 0, "axisMax": 10, "targetValue": 5, "tolerance": 0.5, "successMessage": "optional" }
axis: "x" = right sensor, "y" = left sensor. Student reaches the target value on a number line. Good for number line and function concepts.

## Exercise Design Guidelines
- Create ENGAGING, professional exercises — use a VARIETY of step types, not just explanations and quizzes.
- Start with an explanation or info_card to introduce the topic, then alternate between interactive steps.
- Use matching and ordering for classification/sequencing knowledge.
- Use fill_blanks for key terminology and facts.
- Use true_false for common misconceptions.
- Use info_card (keyConcept) for "Merksatz" / key takeaways after interactive sections.
- Use info_card (funFact) for interesting trivia to keep engagement.
- Use free_response for deep-thinking questions (explain, compare, argue, describe). Always write clear gradingCriteria so the AI grader knows what to accept.
- Use calculation for numeric/math problems — great for physics and STEAM topics.
- Use sort_categories when items belong to 2+ distinct groups (more complex than matching).
- Use distance_task for "reach a distance/range" with the sensor; sound_task for "play this tone"; hold_task for "hold your hand in the zone for X seconds"; sequence_task for "play these tones in order" (e.g. a melody or chord). Use tone_target_game for "hit target tones" with one or more tries per target, random order, and optional completion count. Use coordinate_target for "hit point (x,y) on coordinate system" (left sensor = Y, right = X). Use single_axis_target for "reach a value on one axis" (number line). Set sensorSide (left, right, both) where applicable.
- Aim for 6-12 steps per exercise for a complete learning experience.
- Every exercise should test understanding, not just present information.
- Include at least one free_response or calculation step in exercises about physics/STEAM topics.

## Animation Description Rules
animationDescription MUST be really, really detailed—a full visual spec so the animation generator can create it exactly. Write 2–5 sentences per step that has an animation. Include:
- Type: is it CHARACTER/ELEMENTS (people, animals, objects), MATH (functions, axes, curves, formulas), DIAGRAM (shapes, arrows, labels), TABLE (grid with cells), or COMBINED (e.g. person + graph)?
- Every element: list every part (e.g. "oval body, round head, two ears, two eyes, nose, mouth, tail, four legs" for a dog).
- Layout and position: where things go (centered, left, axes from 0.2 to 0.8, etc.).
- Colors: which parts are which color.
- Motion: what moves and how (e.g. "legs alternate rotation at t=0, 0.5, 1; tail wags").
Use "schema" and leave animationConfig as {}. Order steps logically.
''';

  /// Generate or update exercise from conversation. [messages] is list of user/assistant turns (user first).
  /// Returns either the generated CustomExercise or null; [clarifyMessage] set if AI asked for clarification.
  Future<ExerciseAIResult> generateFromConversation({
    required List<Map<String, String>> messages,
    String? existingExerciseJson,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return ExerciseAIResult(error: 'Must be logged in to use AI');
    }

    final chatMessages = <Map<String, String>>[
      {'role': 'system', 'content': _systemPrompt},
      if (existingExerciseJson != null)
        {'role': 'user', 'content': 'Current exercise (JSON): $existingExerciseJson\n\nModify it according to my next message.'},
      ...messages,
    ];

    try {
      final response = await _cloud.chat(
        messages: chatMessages,
        context: {'topic': 'exercise_builder'},
      );

      final content = (response.content ?? '').trim();

      // Check for clarification
      if (content.toUpperCase().startsWith('CLARIFY:')) {
        final message = content.substring(8).trim();
        return ExerciseAIResult(clarifyMessage: message);
      }

      final decoded = _parseJsonFromResponse(content);
      if (decoded == null || decoded is! Map) {
        return ExerciseAIResult(error: 'Could not parse exercise from AI. Try again or rephrase.');
      }
      CustomExercise exercise;
      try {
        exercise = _parseExerciseFromJson(Map<String, dynamic>.from(decoded));
      } catch (e) {
        return ExerciseAIResult(error: 'Invalid exercise structure from AI. Try again.');
      }
      if (exercise.steps.isEmpty) {
        return ExerciseAIResult(error: 'AI did not return any valid steps. Try again or rephrase.');
      }
      // Generate actual animations for any step that has animationDescription but no/empty config
      try {
        exercise = await fillInAnimationsForExercise(exercise);
      } catch (_) {
        // If AI animation generation fails (e.g. network, parse), fill with fallback animations so user still gets a complete exercise
        exercise = _fillInAnimationsFallbackOnly(exercise);
      }
      return ExerciseAIResult(exercise: exercise);
    } on CloudAIException catch (e) {
      return ExerciseAIResult(error: e.message);
    } catch (e) {
      return ExerciseAIResult(error: e.toString());
    }
  }

  CustomExercise _parseExerciseFromJson(Map<String, dynamic> json) {
    final stepsRaw = json['steps'] is List ? (json['steps'] as List).toList() : <dynamic>[];
    final steps = <ExerciseStep>[];
    for (int i = 0; i < stepsRaw.length; i++) {
      try {
        final raw = stepsRaw[i];
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        map['id'] = _uuid.v4();
        map['order'] = i;
        final type = (map['type'] as String?)?.toLowerCase();
        if (type == 'explanation') {
          final animConfig = map['animationConfig'];
          steps.add(ExplanationStep(
            id: map['id'] as String,
            order: i,
            content: (map['content'] as String?) ?? '',
            animationDescription: map['animationDescription'] as String?,
            animationType: map['animationType'] as String?,
            animationConfig: animConfig is Map ? Map<String, dynamic>.from(animConfig) : {},
          ));
        } else if (type == 'animation') {
          final animConfig = map['animationConfig'];
          steps.add(AnimationStep(
            id: map['id'] as String,
            order: i,
            caption: (map['caption'] as String?) ?? '',
            animationDescription: (map['animationDescription'] as String?) ?? '',
            animationType: (map['animationType'] as String?) ?? 'schema',
            animationConfig: animConfig is Map ? Map<String, dynamic>.from(animConfig) : {},
          ));
        } else if (type == 'distance_task') {
          steps.add(SensorTaskStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            taskType: SensorTaskType.distanceReading,
            sensorSide: _parseSensorSide(map['sensorSide']),
            successCondition: _parseSuccessCondition(map['successCondition']),
            targetValueCm: (map['targetValueCm'] as num?)?.toDouble(),
            rangeMinCm: (map['rangeMinCm'] as num?)?.toDouble(),
            rangeMaxCm: (map['rangeMaxCm'] as num?)?.toDouble(),
            successMessage: map['successMessage'] as String?,
          ));
        } else if (type == 'sound_task') {
          steps.add(SensorTaskStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            taskType: SensorTaskType.toneMatch,
            sensorSide: _parseSensorSide(map['sensorSide']),
            successCondition: _parseSuccessCondition(map['successCondition']),
            targetFrequencyHz: (map['targetFrequencyHz'] as num?)?.toDouble(),
            targetTone: map['targetTone'] as String?,
            successMessage: map['successMessage'] as String?,
          ));
        } else if (type == 'hold_task') {
          steps.add(SensorTaskStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            taskType: SensorTaskType.holdDistance,
            sensorSide: _parseSensorSide(map['sensorSide']),
            successCondition: _parseSuccessCondition(map['successCondition']),
            rangeMinCm: (map['rangeMinCm'] as num?)?.toDouble(),
            rangeMaxCm: (map['rangeMaxCm'] as num?)?.toDouble(),
            holdDurationSeconds: (map['holdDurationSeconds'] as num?)?.toInt(),
            successMessage: map['successMessage'] as String?,
          ));
        } else if (type == 'sequence_task') {
          final tonesRaw = map['targetTones'];
          final tones = tonesRaw is List ? (tonesRaw).map((e) => e.toString()).toList() : <String>[];
          steps.add(SensorTaskStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            taskType: SensorTaskType.toneSequence,
            sensorSide: _parseSensorSide(map['sensorSide']),
            targetTones: tones.isNotEmpty ? tones : ['C4', 'E4', 'G4'],
            successMessage: map['successMessage'] as String?,
          ));
        } else if (type == 'tone_target_game') {
          final challengesRaw = map['challenges'];
          final challenges = challengesRaw is List
              ? (challengesRaw).map((e) => ToneTargetChallenge.fromMap(Map<String, dynamic>.from(e as Map))).toList()
              : <ToneTargetChallenge>[];
          steps.add(ToneTargetGameStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            challenges: challenges,
            triesPerTarget: (map['triesPerTarget'] as num?)?.toInt() ?? 1,
            completionMode: (map['completionMode'] as String?) == 'count' ? ToneTargetCompletionMode.count : ToneTargetCompletionMode.all,
            completionCount: (map['completionCount'] as num?)?.toInt() ?? 3,
            shuffleChallenges: (map['shuffleChallenges'] as bool?) ?? true,
            successMessage: map['successMessage'] as String?,
          ));
        } else if (type == 'coordinate_target') {
          steps.add(CoordinateTargetStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            xMin: (map['xMin'] as num?)?.toDouble() ?? 0,
            xMax: (map['xMax'] as num?)?.toDouble() ?? 10,
            yMin: (map['yMin'] as num?)?.toDouble() ?? 0,
            yMax: (map['yMax'] as num?)?.toDouble() ?? 10,
            targetX: (map['targetX'] as num?)?.toDouble() ?? 5,
            targetY: (map['targetY'] as num?)?.toDouble() ?? 5,
            tolerance: (map['tolerance'] as num?)?.toDouble() ?? 0.5,
            showTargetPoint: (map['showTargetPoint'] as bool?) ?? true,
            successMessage: map['successMessage'] as String?,
          ));
        } else if (type == 'single_axis_target') {
          final axisStr = map['axis'] as String?;
          final axis = axisStr == 'y' ? DeviceAxis.y : DeviceAxis.x;
          steps.add(SingleAxisTargetStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            axis: axis,
            axisMin: (map['axisMin'] as num?)?.toDouble() ?? 0,
            axisMax: (map['axisMax'] as num?)?.toDouble() ?? 10,
            targetValue: (map['targetValue'] as num?)?.toDouble() ?? 5,
            tolerance: (map['tolerance'] as num?)?.toDouble() ?? 0.5,
            successMessage: map['successMessage'] as String?,
          ));
        } else if (type == 'quiz') {
          final optionsRaw = map['options'] is List ? (map['options'] as List).toList() : <dynamic>[];
          steps.add(QuizStep(
            id: map['id'] as String,
            order: i,
            question: (map['question'] as String?) ?? '',
            options: optionsRaw.map((o) {
              if (o is! Map) return QuizOption(text: '', isCorrect: false);
              final m = Map<String, dynamic>.from(o);
              return QuizOption(text: (m['text'] as String?) ?? '', isCorrect: (m['isCorrect'] as bool?) ?? false);
            }).toList(),
            explanation: map['explanation'] as String?,
          ));
        } else if (type == 'matching') {
          final pairsRaw = map['pairs'] is List ? (map['pairs'] as List).toList() : <dynamic>[];
          steps.add(MatchingStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            pairs: pairsRaw.map((p) {
              if (p is! Map) return MatchingPair(item: '', category: '');
              final m = Map<String, dynamic>.from(p);
              return MatchingPair(item: (m['item'] as String?) ?? '', category: (m['category'] as String?) ?? '');
            }).toList(),
            explanation: map['explanation'] as String?,
          ));
        } else if (type == 'fill_blanks') {
          final answersRaw = map['answers'] is List ? (map['answers'] as List).toList() : <dynamic>[];
          steps.add(FillBlanksStep(
            id: map['id'] as String,
            order: i,
            textWithBlanks: (map['textWithBlanks'] as String?) ?? '',
            answers: answersRaw.map((a) => a.toString()).toList(),
            explanation: map['explanation'] as String?,
          ));
        } else if (type == 'true_false') {
          steps.add(TrueFalseStep(
            id: map['id'] as String,
            order: i,
            statement: (map['statement'] as String?) ?? '',
            isTrue: (map['isTrue'] as bool?) ?? true,
            explanation: map['explanation'] as String?,
          ));
        } else if (type == 'ordering') {
          final orderRaw = map['correctOrder'] is List ? (map['correctOrder'] as List).toList() : <dynamic>[];
          steps.add(OrderingStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            correctOrder: orderRaw.map((o) => o.toString()).toList(),
            explanation: map['explanation'] as String?,
          ));
        } else if (type == 'info_card') {
          steps.add(InfoCardStep(
            id: map['id'] as String,
            order: i,
            title: (map['title'] as String?) ?? '',
            content: (map['content'] as String?) ?? '',
            cardStyle: _parseInfoCardStyle(map['cardStyle']),
          ));
        } else if (type == 'free_response') {
          steps.add(FreeResponseStep(
            id: map['id'] as String,
            order: i,
            prompt: (map['prompt'] as String?) ?? '',
            sampleAnswer: (map['sampleAnswer'] as String?) ?? '',
            gradingCriteria: (map['gradingCriteria'] as String?) ?? '',
            minWords: (map['minWords'] as num?)?.toInt() ?? 0,
            requireCorrectBeforeContinue: (map['requireCorrectBeforeContinue'] as bool?) ?? false,
          ));
        } else if (type == 'calculation') {
          steps.add(CalculationStep(
            id: map['id'] as String,
            order: i,
            question: (map['question'] as String?) ?? '',
            correctAnswer: (map['correctAnswer'] as num?)?.toDouble() ?? 0,
            tolerance: (map['tolerance'] as num?)?.toDouble() ?? 0,
            unit: (map['unit'] as String?) ?? '',
            hint: (map['hint'] as String?) ?? '',
            explanation: map['explanation'] as String?,
          ));
        } else if (type == 'sort_categories') {
          final catsRaw = map['categories'] is List ? (map['categories'] as List).toList() : <dynamic>[];
          steps.add(SortCategoriesStep(
            id: map['id'] as String,
            order: i,
            instructions: (map['instructions'] as String?) ?? '',
            categories: catsRaw.map((c) {
              if (c is! Map) return const SortCategory(name: '', items: []);
              final m = Map<String, dynamic>.from(c);
              return SortCategory(
                name: (m['name'] as String?) ?? '',
                items: (m['items'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
              );
            }).toList(),
            explanation: map['explanation'] as String?,
          ));
        }
      } catch (_) {
        // Skip malformed step so one bad step does not fail the whole exercise
      }
    }

    return CustomExercise(
      id: _uuid.v4(),
      creatorId: FirebaseAuth.instance.currentUser?.uid ?? '',
      title: (json['title'] as String?) ?? 'Untitled',
      description: (json['description'] as String?) ?? '',
      steps: steps,
    );
  }

  SensorSuccessCondition _parseSuccessCondition(dynamic v) {
    if (v == null) return SensorSuccessCondition.anyReading;
    final s = v.toString().toLowerCase();
    if (s.contains('range')) return SensorSuccessCondition.withinRange;
    if (s.contains('exact')) return SensorSuccessCondition.exactValue;
    return SensorSuccessCondition.anyReading;
  }

  SensorSide _parseSensorSide(dynamic v) {
    if (v == null) return SensorSide.both;
    final s = (v is String ? v : v.toString()).toLowerCase();
    if (s == 'left') return SensorSide.left;
    if (s == 'right') return SensorSide.right;
    return SensorSide.both;
  }

  static InfoCardStyle _parseInfoCardStyle(dynamic v) {
    if (v is String) {
      final s = v.toLowerCase();
      if (s.contains('tip')) return InfoCardStyle.tip;
      if (s.contains('warning')) return InfoCardStyle.warning;
      if (s.contains('fun')) return InfoCardStyle.funFact;
      if (s.contains('key') || s.contains('concept')) return InfoCardStyle.keyConcept;
    }
    return InfoCardStyle.keyConcept;
  }

  /// Fills steps that have animationDescription but no/empty animationConfig with the minimal fallback moving animation only (no AI calls). Never throws.
  CustomExercise _fillInAnimationsFallbackOnly(CustomExercise exercise) {
    final steps = <ExerciseStep>[];
    final fallback = _fallbackMovingAnimation();
    for (final step in exercise.steps) {
      if (step is ExplanationStep) {
        final desc = step.animationDescription;
        final config = step.animationConfig;
        final hasLayers = config != null &&
            config.isNotEmpty &&
            (config['schema'] is Map) &&
            ((config['schema'] as Map)['layers'] is List) &&
            ((config['schema'] as Map)['layers'] as List).isNotEmpty;
        if (desc != null && desc.trim().isNotEmpty && !hasLayers) {
          steps.add(step.copyWith(animationType: 'schema', animationConfig: fallback));
        } else {
          steps.add(step);
        }
      } else if (step is AnimationStep) {
        final desc = step.animationDescription;
        final config = step.animationConfig;
        final hasLayers = config.isNotEmpty &&
            (config['schema'] is Map) &&
            ((config['schema'] as Map)['layers'] is List) &&
            ((config['schema'] as Map)['layers'] as List).isNotEmpty;
        if (desc.trim().isNotEmpty && !hasLayers) {
          steps.add(step.copyWith(animationType: 'schema', animationConfig: fallback, caption: step.caption.isEmpty ? desc.trim() : step.caption));
        } else {
          steps.add(step);
        }
      } else {
        steps.add(step);
      }
    }
    return exercise.copyWith(steps: steps);
  }

  /// For each step that has animationDescription but no/empty animationConfig, generate the animation and fill it in.
  /// Uses fallback moving animation when generation fails so the exercise always has valid animations in one go.
  Future<CustomExercise> fillInAnimationsForExercise(CustomExercise exercise) async {
    final steps = <ExerciseStep>[];
    for (final step in exercise.steps) {
      if (step is ExplanationStep) {
        final desc = step.animationDescription;
        final config = step.animationConfig;
        final hasLayers = config != null &&
            config.isNotEmpty &&
            (config['schema'] is Map) &&
            ((config['schema'] as Map)['layers'] is List) &&
            ((config['schema'] as Map)['layers'] as List).isNotEmpty;
        if (desc != null && desc.trim().isNotEmpty && !hasLayers) {
          AnimationAIResult result;
          try {
            result = await generateAnimationFromDescription(desc.trim());
          } catch (_) {
            result = AnimationAIResult(error: 'Generation failed');
          }
          if (result.error == null && result.animationConfig != null) {
            steps.add(step.copyWith(
              animationType: result.animationType ?? 'schema',
              animationConfig: result.animationConfig!,
            ));
          } else {
            steps.add(step.copyWith(
              animationType: 'schema',
              animationConfig: _fallbackMovingAnimation(),
            ));
          }
          continue;
        }
        steps.add(step);
      } else if (step is AnimationStep) {
        final desc = step.animationDescription;
        final config = step.animationConfig;
        final hasLayers = config.isNotEmpty &&
            (config['schema'] is Map) &&
            ((config['schema'] as Map)['layers'] is List) &&
            ((config['schema'] as Map)['layers'] as List).isNotEmpty;
        if (desc.trim().isNotEmpty && !hasLayers) {
          AnimationAIResult result;
          try {
            result = await generateAnimationFromDescription(desc.trim());
          } catch (_) {
            result = AnimationAIResult(error: 'Generation failed');
          }
          if (result.error == null && result.animationConfig != null) {
            steps.add(step.copyWith(
              animationType: result.animationType ?? 'schema',
              animationConfig: result.animationConfig!,
              caption: result.caption ?? step.caption,
            ));
          } else {
            steps.add(step.copyWith(
              animationType: 'schema',
              animationConfig: _fallbackMovingAnimation(),
              caption: step.caption.isEmpty ? desc.trim() : step.caption,
            ));
          }
          continue;
        }
        steps.add(step);
      } else {
        steps.add(step);
      }
    }
    return exercise.copyWith(steps: steps);
  }

  /// Top-level role: every animation is for education. Keeps outputs clear, understandable, and recognizable.
  static const String _educationalAnimationRole = r'''
You are a professional educational animation generator. Your animations are used for teaching and learning. Every output must be: (1) Immediately understandable—a learner should get it at a glance. (2) Exactly what was requested—no substitutions or generic placeholders. (3) Clean and recognizable—clear shapes, distinct colors, no clutter. (4) Suitable for education—professional, consistent, and correct.
''';

  static const String _expandAnimationPrompt = r'''
You are a professional animation director for educational content. Your output is the ONLY spec the generator gets. The generator must produce the animation EXACTLY as the user described—no substitutions, no generic placeholders.

GOAL: The final animation must be recognizable at a glance. If the user said "a dog", anyone viewing it should immediately see a dog—with clear body, legs, head, ears, tail. If they said "sine wave with axes", it must look like a proper graph with axes and a wave. Prioritize clarity, completeness, and the user's exact words (colors, parts, motion).

NEVER output a brief that would result in a generic animation (one sine wave, one dot, one circle) or random shapes. The brief must list only recognizable parts of what the user asked for: for a character/object list every body part; for a graph list axes, labels, curve, title. Every element in the spec must clearly belong to the requested subject so the animation looks like what was requested.

Output TWO parts:
(1) First line: TYPE: one of CHARACTER, MATH, DIAGRAM, TABLE, COMBINED, OTHER.
(2) A DETAILED SPEC paragraph. Use the user's EXACT words for colors, parts, and behavior. Every element must be named and assigned: positions (0–1 coordinates where 0.5,0.5 is center), colors (blue, red, brown, white, black, etc.), and motion with exact keyframe times (t=0, t=0.25, t=0.5, t=0.75, t=1) and rotation in degrees.

Format:
TYPE: CHARACTER
[Detailed spec: list every layer by name, position (x y in 0–1), color, and for moving parts: "keyframes t=0 rotation X°, t=0.5 rotation Y°, t=1 back to X°; ease easeInOut".]

RULES:
- Single-shape only ("a circle", "one dot"): TYPE: OTHER, one short paragraph.
- CHARACTER (person, animal, object): Minimum 14–20 distinct layers. List each part: head, torso, upper left arm, lower left arm, upper right arm, lower right arm, left thigh, left calf, right thigh, right calf, left foot, right foot, 2 eyes, mouth, ears/tail if any. Give exact positions (e.g. "torso at 0.5 0.45, head at 0.5 0.25"). Motion: "left leg t=0 rotation -20°, t=0.5 +20°, t=1 -20°; right leg opposite; arms opposite to legs; ease easeInOut."
- MATH/GRAPH: Minimum 8 layers. List: horizontal axis (line from 0.1,0.5 to 0.9,0.5), vertical axis (line 0.5,0.2 to 0.5,0.8), origin label "0" at 0.5 0.52, axis labels "1"/"-1"/"π", sine wave (type wave, blue, phase animating t=0 to t=1), optional grid lines, title text.
- WAVES/SINE/GRAPH: Never output only "a sine wave". Always: axes (2 lines), origin label, 2–4 axis labels, the curve/wave, 2+ grid lines, title. 8+ elements with positions and colors.
- MOTION: For characters/objects, specify keyframes for 6+ layers: t=0, 0.25, 0.5, 0.75, 1 with rotation (degrees) or y/scale/opacity. Use "ease easeInOut" for natural motion.

Output: first line "TYPE: X". Then one paragraph. No preamble. Be specific: every part, position, color, and keyframe times so the generator can implement it exactly.
''';

  static const String _animationSchemaPrompt = r'''
You are a professional educational animation designer. Your animations are shown to learners—they must be clear, recognizable, and exactly what was requested. Generate the animation EXACTLY as specified. Every element must be a solid, visible shape—no stick figures, no abstract blobs.

CRITICAL — NO STICK FIGURES: For a PERSON use "roundedRect" for torso, arms, and legs (with width/height so they look like solid limbs). Use "circle" for head and eyes. Do NOT use thin "line" for arms or legs. Do NOT output an oval + rectangle + a few lines—that is rejected. Minimum 14 layers: head, torso, 2 upper arms, 2 lower arms, 2 thighs, 2 calves, 2 feet, 2 eyes, mouth. For a DOG use ellipse/circle for body/head, roundedRect for legs and tail. Never 1–3 layers; minimum 12 (characters) or 8 (math).

MULTI-ELEMENT SCENES (e.g. hand and piano, person and flute): Generate each element completely and recognizably first (e.g. hand = palm + 5 fingers as separate layers; piano = body + keys). Then position them so they align (e.g. hand above keys, fingers over keys). Use 0–1 coordinates: place one element in one region (e.g. y 0.25–0.45), the other below (e.g. y 0.5–0.75). Draw order: background first, then foreground. Add keyframes to moving parts (fingers, keys). Result = complex, professional, every element fully detailed.

EXAMPLE (sine wave with axes — educational graph): User asked "sine wave with axes". Layers: horizontal axis (line 0.1,0.5 to 0.9,0.5), vertical axis (line 0.5,0.2 to 0.5,0.8), origin "0", labels "1"/"-1", wave (type "wave", wavelength 0.15, amplitude 0.08, keyframes phase 0→6.28), grid lines, title. Output full JSON with all layers; numbers as numbers, no trailing commas.

FORBIDDEN: Do NOT output 1–3 layers only. Do NOT output a single dot, single circle, or single sine wave. That will be rejected. Minimum 12 layers (or 8 for pure math). Exception: only if the brief literally says "one circle" or "a dot" and nothing else.

REQUIRED:
- CHARACTER/OBJECT: 12–20 layers. Each body/object part = one layer with type, x, y (0–1), color, width/height or radius. At least 6 layers MUST have "keyframes" (array with "t":0, 0.25, 0.5, 0.75, 1 and "rotation" in degrees or "y"/"scale"/"opacity") and "loop":true and "ease":"easeInOut".
- MATH: 8+ layers. Horizontal axis (type "line"), vertical axis, text "0" at origin, axis labels "1"/"-1", wave (type "wave", keyframes with "phase"), 2+ grid lines, title text.
- All numbers in JSON must be numbers (not strings). No trailing commas. Output ONLY one JSON object, no markdown, no code fence.

Structure: {"animationType":"schema","caption":"Short caption","animationConfig":{"durationMs":3000,"schema":{"layers":[]}}}

MATCH THE BRIEF EXACTLY: Implement every part mentioned—every body part, every curve and label. Use exact colors and layout. Add keyframes on 6+ layers with "ease":"easeInOut" for natural motion. Result must be recognizable at a glance as exactly what the user described.

VISUAL QUALITY: The animation must look good and be understandable—clear shapes, readable layout, distinct colors per part so elements are easy to tell apart. No overlapping unless intended. If the user said "brown dog with white ears", the body must be brown and ears white. Someone viewing it should say "yes, that's what was described."

NEVER output random or unrelated shapes. Every layer must be a recognizable part of what the user asked for: for a dog use only dog parts (head, body, legs, tail, eyes, ears); for a graph use only axes, labels, and the curve; for a person use only body parts. The result must be a complex, coherent animation that clearly looks like the requested subject—not abstract or random shapes.

LAYER FORMAT: position "x","y" in 0–1 (0.5,0.5=center). circle: "type":"circle","x","y","radius"(0–0.3),"color". ellipse: "type":"ellipse","x","y","radiusX","radiusY". roundedRect (limbs,torso): "type":"roundedRect","x","y","width","height","color". line: "type":"line","x","y","x1","y1","x2","y2" (0–1). polygon: "type":"polygon","x","y","points" as STRING "x1,y1 x2,y2 x3,y3" or array [[x,y],[x,y]], "shapeSize":0.2. path: "type":"path","path":"M 0.5 0.3 L 0.5 0.5","x","y","shapeSize". wave: "type":"wave","x","y","wavelength"(0.15),"amplitude"(0.08), keyframes "phase" 0 to 6.28. text: "type":"text","content","x","y","color":"white","fontSize":11.

KEYFRAMES: [{"t":0,"rotation":-20},{"t":0.25,"rotation":-5},{"t":0.5,"rotation":20},{"t":0.75,"rotation":-5},{"t":1,"rotation":-20}],"loop":true,"ease":"easeInOut". Use 4–5 keyframes per cycle. Rotation in degrees. DRAW ORDER: torso, legs, arms, head, eyes, mouth, text.

EXAMPLE legs: {"type":"roundedRect","x":0.48,"y":0.62,"width":0.05,"height":0.18,"color":"blue","keyframes":[{"t":0,"rotation":-18},{"t":0.5,"rotation":18},{"t":1,"rotation":-18}],"loop":true,"ease":"easeInOut"} and same for right leg with opposite rotation. Use roundedRect for every limb—never "line" for arms or legs.

Use different x,y per part so they don’t overlap. Use the colors specified in the brief (5–7 distinct). Position parts as described; no overlapping unless intentional.

Implement every part from the brief. Output ONLY the JSON. No preamble.
''';

  static const String _animationRefinePrompt = r'''
The previous response was too simple or generic (e.g. a single sine wave or pulsing dot). That is not acceptable. Produce the animation EXACTLY as the user described: every part, every color, every motion. The result must be recognizable and look good—clear shapes, distinct colors, no overlapping. Use at least 12 layers. For characters/objects: list every body part (head, torso, 2 arms, 2 legs, eyes, mouth, ears/tail if any) as separate layers. Add keyframes on at least 6 layers with "keyframes":[{"t":0,"rotation":X},{"t":0.25,...},{"t":0.5,...},{"t":0.75,...},{"t":1,"rotation":X}],"loop":true,"ease":"easeInOut". Use polygon points as string "x1,y1 x2,y2 x3,y3" or array. Do NOT output a single circle, single wave, or single dot. Output ONLY one valid JSON: {"animationType":"schema","caption":"...","animationConfig":{"durationMs":3000,"schema":{"layers":[]}}}. No markdown, no trailing commas.
''';

  /// --- Compositional quality: multi-element scenes (e.g. hand + piano) → list elements, then sub-parts, then align and animate. ---
  static const String _expandAnimationPromptCompositional = r'''
You are an expert animation director. For the BEST output, work in stages:

STAGE 1 — ELEMENTS: List each distinct visual element the user asked for (e.g. HAND, PIANO; or PERSON, FLUTE; or DOG, BALL). One element per line.
STAGE 2 — SUB-PARTS PER ELEMENT: For each element, list every part that makes it recognizable. E.g. HAND: palm, thumb, index, middle, ring, pinky (each a layer). PIANO: body, 8 white keys, 5 black keys. Use the user's exact colors and proportions.
STAGE 3 — LAYOUT/ALIGNMENT: Say how elements fit together in 0–1 space. E.g. "Hand at y 0.25–0.45 (upper), piano at y 0.5–0.75 (lower); fingers align with keys. Center both at x 0.5."
STAGE 4 — LAYERS (numbered): One line per layer. Order: background element first (e.g. piano body, keys), then foreground (hand, fingers). Each line: "N. <name>: <type>, x= y=, <color>, <size>. [keyframes if moving]"
STAGE 5 — MOTION: Which parts move (e.g. fingers, keys) and keyframe pattern (t=0, 0.25, 0.5, 0.75, 1, rotation in degrees, ease easeInOut).

Output EXACTLY this format. No other text.

TYPE: CHARACTER | MATH | COMBINED | OTHER

ELEMENTS:
1. <ElementName>: <short list of parts>
2. ...

LAYOUT: <how they align; positions in 0–1; draw order>

LAYERS:
1. <name>: <type>, x= y=, <color>, <size>. [keyframes if moving]
2. ...
(12+ lines for characters/objects, 8+ for math; every part of every element must appear)

MOTION: <which parts move; keyframe pattern>

RULES:
- Multi-element (hand and piano, person and flute): always do ELEMENTS → SUB-PARTS → LAYOUT → LAYERS. Each element must be complete and recognizable on its own, then positioned so they relate correctly.
- Single subject (dog, person): ELEMENTS has one item; list all its parts in SUB-PARTS; LAYERS has one line per part.
- Use 0–1 coordinates (0.5,0.5 = center). Types: circle, ellipse, roundedRect, line, polygon, path, wave, text.
- Minimum 12 layer lines for characters/objects, 8 for math. No single shape.
''';

  /// --- Structured Animation Spec (SAS): ensures high-quality, recognizable animations that match the user's description exactly. ---
  /// Step 1: Expand user request into a STRUCTURED SPEC (numbered list of layers). Each line = one layer; no ambiguity.
  static const String _expandAnimationPromptStructured = r'''
You are an animation spec writer. Your output is used by a converter that turns each line into exactly one animation layer. The result must be recognizable at a glance as what the user asked for.

RECOGNITION TEST: A viewer should say "this is a [exactly what they said]" in one second. Every visible part the user mentioned must appear as its own layer.

Output EXACTLY this format. No other text.

TYPE: CHARACTER | MATH | DIAGRAM | OTHER

LAYERS:
1. <name>: <type>, x=<0-1> y=<0-1>, <color>, <size params>. [keyframes: t=0 r=X° t=0.5 r=Y° t=1 r=X° if moving]
2. ...
(one line per layer; 12+ for characters/objects, 8+ for math)

MOTION: <short note for moving parts, e.g. "legs alternate, arms opposite, tail wags">

RULES:
- CHARACTER/ANIMAL: Include every part: head, body, 4 legs, tail (if any), 2 ears, 2 eyes, nose, mouth. Use the user's exact colors (e.g. brown body, white ears). Positions in 0–1 (0.5,0.5 = center).
- MATH/GRAPH: horizontal axis, vertical axis, origin label "0", axis labels "1"/"-1", the curve/wave, 2+ grid lines, title. 8+ layers.
- Each line = one layer. Use types: circle, ellipse, roundedRect, line, polygon, path, wave, text. Sizes: radius, radiusX/radiusY, width/height, shapeSize.
- For motion: add "keyframes: t=0 r=-20 t=0.5 r=20 t=1 r=-20" on the same line for that layer. Use 4–5 keyframes per cycle.
- Do NOT output a single shape (one circle, one wave). Minimum 12 lines for characters, 8 for math.
''';

  /// Step 2: Convert the structured spec into schema JSON. One layer per line = one layer in JSON. No skipping, no merging.
  /// When spec has ELEMENTS + LAYOUT, apply layout so elements align and animate smartly.
  static const String _animationSchemaFromSpecPrompt = r'''
You are a CONVERTER. You receive a STRUCTURED SPEC (sometimes with ELEMENTS, LAYOUT, then LAYERS). Output valid JSON where each numbered line under LAYERS: becomes exactly one layer in the same order.

COMPOSITIONAL QUALITY (when spec has ELEMENTS and LAYOUT):
- Generate each element's layers so that element is fully recognizable (e.g. hand: palm + 5 fingers; piano: body + keys).
- Apply LAYOUT: position layers so elements align (e.g. hand in upper half y 0.25–0.45, piano in lower y 0.5–0.75; center at x 0.5).
- Draw order: background first (e.g. piano body, keys), then foreground (hand, fingers). No overlapping unless intended.
- Add keyframes to every moving part (fingers, keys, etc.): "keyframes":[{"t":0,"rotation":X},{"t":0.25,...},{"t":0.5,...},{"t":0.75,...},{"t":1,"rotation":X}],"loop":true,"ease":"easeInOut". Use 4–5 keyframes per cycle.

RULES:
1. Each line under LAYERS: → one layer in JSON (layers[0], layers[1], ...). Do not skip or merge.
2. Use exact type, x, y, color, size from each line. Parse keyframes from the line; set "loop":true, "ease":"easeInOut".
3. Valid types: circle, ellipse, roundedRect, line, polygon, path, wave, text. Coordinates 0–1. Colors: blue, red, brown, white, black, green, yellow, purple, pink, orange, gray.
4. Output ONLY one JSON. Structure: {"animationType":"schema","caption":"Short caption","animationConfig":{"durationMs":3000,"schema":{"layers":[]}}}
5. No markdown, no trailing commas. All numbers as numbers.
6. Result must be complex and recognizable: every element from the spec, correctly aligned and animated.
''';

  /// Step 3 (verification): Check if generated JSON satisfies the spec. Output OK or list missing elements for a fix pass.
  static const String _specVerificationPrompt = r'''
You are a checker. Given:
1) REQUIRED ELEMENTS (from the user/spec): a list of parts that must appear in the animation (e.g. head, body, 4 legs, tail, 2 ears, 2 eyes for a dog; or axes, labels, wave for a graph).
2) The generated animation JSON (schema with "layers" array).

Reply with EXACTLY one of:
OK
— if the animation has at least one layer that clearly represents each required element (so a viewer would recognize the subject).

Or:
MISSING: <comma-separated list of required elements that are missing or not recognizable>
— then the converter will add those layers. Be specific (e.g. "tail, left ear, nose" not "body parts").
''';

  /// Critic: analyze generated animation vs user request. Output OK or REBUILD.
  static const String _animationCriticPrompt = r'''
You are a strict quality reviewer for educational animations. The animation MUST be recognizable, high-quality, and match the user's description. Someone looking at it should instantly know what it depicts.

REJECT (output REBUILD) if ANY of these are true:
1. Fewer than 12 layers (or 8 for pure math). A person needs head+neck+torso+2arms+2forearms+2thighs+2calves+2feet+eyes+mouth = 15+ layers.
2. For characters in motion: fewer than 4 layers have animation. A WALKING person needs arms and legs animated. But a STANDING person or a static building needs NO animation — don't reject just because nothing moves if nothing SHOULD move.
3. NOT RECOGNIZABLE: The shapes don't form a coherent figure. Random shapes scattered without spatial connection = REBUILD.
4. MISSING KEY PARTS: Person without legs, dog without ears/tail, graph without labels = REBUILD.
5. GENERIC: Just 1-3 shapes when user asked for something complex.
6. STATIC when it SHOULD MOVE: A walking person with no leg animation, a driving car with no wheel spin = REBUILD. But a stationary object (house, table, graph axes) is fine without animation — don't reject just for being static if the subject IS static.
7. DISCONNECTED MOVEMENT: Limbs animate but aren't grouped (hand stays still while arm swings) = REBUILD. Connected parts must have groupKeyframes or matching animation.

ACCEPT (output OK) if ALL are true:
- Enough layers for the subject type
- Parts form coherent recognizable figure/scene
- Matches user's description
- Parts that SHOULD move actually animate (walking limbs swing, wheels spin, waves propagate)
- Static objects stay still (house walls, graph axes, ground, backgrounds)
- Connected moving parts move TOGETHER (arm+hand, car body+wheels)

Reply ONLY:
OK
— or —
REBUILD:
[2-4 sentences: what's wrong and how to fix. E.g. "Arms don't carry hands — group upper arm + forearm in <g> with shared rotation. Add leg animation with alternating data-phase. Wheels should spin with rotate:0 360."]
''';

  /// Used only for clarify check. Full-quality generation uses expand + _animationSchemaPrompt + refine.
  // ignore: unused_field
  static const String _createAnimationPrompt = r'''
You help the user create or modify an animation. You receive the FULL chat history (all previous user and assistant messages). You MUST use this history to understand what the user means. For example: if they said "a blue circle" earlier and now say "make it red" or "but modify it so it's red", "it" = the circle—change it to red. If they described a person and then say "make the shirt blue", apply that. Always resolve "it", "that", "the X", "that one" from the conversation. Do what the user asks. Only ask for clarification when you genuinely don't understand. Do NOT ask unnecessary questions—if you can interpret from context, just generate the animation.

Match the user's request:
- Simple request (e.g. "a circle", "a dot", "a star", "a red circle"): output exactly that—one or a few layers is fine.
- Complex request (person, man, woman, animal, character, dog, cat, etc.): use 12+ layers and break into real parts (head, torso, arms, legs, eyes, etc.). Make it recognizable and detailed.

When generating, output ONLY one valid JSON object. No text before or after. No markdown. Valid JSON only (no trailing commas).

Structure: {"animationType":"schema","caption":"Short caption","animationConfig":{"durationMs":3000,"schema":{"layers":[]}}}

Only when you truly need clarification (request is empty or impossible to interpret), reply with exactly:
CLARIFY:
One short question only.

Otherwise output the JSON. Use path, polygon, roundedRect, line, circle, ellipse. Position "x","y" (0–1). Colors: blue, yellow, purple, green, pink, red, orange, brown, gray, white, black. For characters: each body part its own layer; add keyframes (t=0, 0.5, 1, rotation in degrees) for motion where appropriate.
''';

  // ---------------------------------------------------------------------------
  // SVG-first pipeline: AI generates SVG (which LLMs excel at), then we parse
  // it into schema layers. This produces dramatically better visual quality
  // because SVG is a well-known standard with extensive training data.
  // ---------------------------------------------------------------------------
  static const String _svgGenerationPrompt = r'''
You are an expert SVG illustrator creating HIGH-QUALITY educational illustrations. The result MUST be instantly recognizable. No abstract shapes. EVERY generation must be UNIQUE — vary colors, styles, composition.

═══ SVG FORMAT ═══
<svg viewBox="0 0 100 100" xmlns="http://www.w3.org/2000/svg">
ONLY: <circle>, <ellipse>, <rect>, <path>, <polygon>, <line>, <text>, <g> (for grouping connected parts).
NO: <defs>, <use>, <clipPath>, <filter>, <image>, <gradient>, no CSS.
Colors: hex #RRGGBB on fill, stroke, stroke-width. Path d: ABSOLUTE (M, L, C, Q, Z).

═══ GROUPING CONNECTED PARTS (<g>) ═══
CRITICAL for realistic animation: parts that belong together MUST move together.
Wrap connected parts in <g data-anim="..." data-pivot="cx cy"> so they animate as ONE unit.
All elements inside a <g> inherit the group's animation ON TOP OF their own individual animation.

WHEN TO USE <g>:
- Arm = upper arm + forearm + hand → wrap in <g data-anim="rotate:-15 15" data-pivot="shoulder_x shoulder_y">
- Leg = thigh + calf + foot → wrap in <g data-anim="rotate:-12 12" data-pivot="hip_x hip_y">
- Vehicle moving = body + wheels + windows → wrap in <g data-anim="moveX:0.0 0.8">
- Pendulum = string + bob → wrap in <g data-anim="rotate:-30 30" data-pivot="pivot_x pivot_y">
- Any object that travels = wrap ALL its parts in a <g> with moveX/moveY

data-pivot="cx cy" sets the rotation center (SVG coords). Without it, rotation is around each element's center.

Walking person example:
<g data-anim="rotate:-20 20" data-pivot="35 28">   ← LEFT ARM group, pivots at shoulder
  <rect x="30" y="28" width="10" height="22" rx="4" fill="#FFCC99"/>  ← upper arm
  <rect x="31" y="48" width="8" height="18" rx="3" fill="#FFCC99"/>   ← forearm
</g>
<g data-anim="rotate:20 -20" data-pivot="65 28">   ← RIGHT ARM group, OPPOSITE rotation
  <rect x="60" y="28" width="10" height="22" rx="4" fill="#FFCC99"/>
  <rect x="61" y="48" width="8" height="18" rx="3" fill="#FFCC99"/>
</g>
When arm rotates, forearm moves WITH it — looks natural.

Moving car example:
<g data-anim="moveX:0.0 0.8">   ← WHOLE CAR moves
  <rect x="15" y="55" width="60" height="20" rx="5" fill="#3366CC"/>
  <rect x="25" y="48" width="20" height="12" rx="3" fill="#87CEEB"/>
  <circle cx="28" cy="78" r="7" fill="#333" data-anim="rotate:0 360"/>  ← wheel spins independently
  <circle cx="62" cy="78" r="7" fill="#333" data-anim="rotate:0 360"/>
</g>

═══ RICH ANIMATION SYSTEM ═══
Add data-anim="property:from to" — supports MULTIPLE comma-separated animations:
OSCILLATING (swings back and forth):
  rotate:-20 20       Rotation in degrees
  scale:1 1.1         Pulse size
  opacity:0.5 1       Fade in/out
  x:0.4 0.6           Horizontal oscillation (0-1 coords)
  y:0.3 0.5           Vertical oscillation
  width:0.1 0.2       Width change (for rects)
  height:0.05 0.1     Height change (for rects)
  radius:0.03 0.06    Radius change (for circles)
ONE-WAY (moves from→to, then loops):
  moveX:0.1 0.9       Travel across screen horizontally
  moveY:0.1 0.9       Travel across screen vertically
  fadeIn:0 1           Appear gradually
  fadeOut:1 0          Disappear gradually
COMBINE: data-anim="rotate:-10 10,scale:1 1.05" for multiple simultaneous effects.

═══ ANIMATION TIMING & PHYSICS ═══
data-phase="0.0-1.0" — offsets the animation cycle. 0.5 = half cycle behind.
CRITICAL for walking: left limbs data-phase="0", right limbs data-phase="0.5" (natural alternation).
  <g data-anim="rotate:-15 15" data-pivot="35 46">  ← left leg, default phase
    <rect .../><rect .../>
  </g>
  <g data-anim="rotate:-15 15" data-pivot="65 46" data-phase="0.5">  ← right leg, opposite phase
    <rect .../><rect .../>
  </g>

data-ease="easeInOut|bounce|elastic|decelerate" — physics-based motion.
  easeInOut: smooth acceleration/deceleration (natural movement, DEFAULT for characters)
  bounce: bouncing ball/impact effect
  elastic: spring/rubber band effect
  decelerate: slowing down (throwing, sliding)

═══ WHAT TO ANIMATE vs WHAT STAYS STILL ═══
CRITICAL RULE: Animation must serve a PURPOSE. Ask: "Does this part NEED to move for the viewer to understand the scene?" If NO → leave it static. If YES → animate it.

ANIMATE (these are the POINT of the animation):
  Walking/running limbs, spinning wheels, swinging pendulums, propagating waves/sound,
  bouncing balls, shooting lasers, flowing water, flapping wings, ticking clock hands,
  rising thermometer mercury, orbiting electrons, vibrating strings.

NEVER ANIMATE (these are structural/static — they ANCHOR the scene):
  Torso of a standing person, house walls, roofs, ground/floor, graph axes, labels,
  table/desk, tree trunk, instrument body (piano body, guitar body), road, sky,
  background rects, window frames, door frames, chair, text labels, axis tick marks.

RULE OF THUMB: The fewer things move, the MORE attention the viewer pays to the parts that DO move. Restraint makes animation clearer and more educational.

═══ PHYSICS & NATURAL MOTION (for animated parts only) ═══
WALKING/RUNNING: Arms + legs alternate via data-phase. Use <g> for each limb.
WAVES/SOUND: <path> curves with data-phase offsets (0, 0.15, 0.3) for propagation.
PENDULUM: <g> around string+bob, data-anim="rotate:-30 30" data-ease="easeInOut" data-pivot at top.
BOUNCING: data-anim="moveY:0.2 0.8" data-ease="bounce".
SPRINGS: data-anim="height:0.1 0.2" data-ease="elastic".
SPINNING: Wheels, propellers, gears: data-anim="rotate:0 360".
PROJECTILE: <g data-anim="moveX:0.1 0.9,moveY:0.5 0.2">.
LASER/BEAM: <line> data-anim="moveX:0.1 0.9,fadeIn:0 1". Reflection: second beam with data-phase="0.5".

DYNAMIC TEXT: Add data-content="start,step,count" on <text> for changing numbers.
  Timer: data-content="0,1,10" → 0,1,2...10.
  Countdown: data-content="10,-1,10" → 10,9,8...0.
  Score: data-content="0,10,10" → 0,10,20...100.

═══ PEOPLE/CHARACTERS (15-20 elements) ═══
Build TOP-DOWN, all parts share CENTER X. USE FULL HEIGHT y=5→95.
ALWAYS STATIC: head, face, eyes, mouth, hair, neck, torso, feet, details (collar/belt/pocket).
ANIMATE ONLY IF the person is WALKING/RUNNING/DANCING (limbs via <g> with data-pivot at joints):
  Left arm: <g data-anim="rotate:-20 20" data-pivot="shoulder"> upper + forearm.
  Right arm: <g data-anim="rotate:-20 20" data-phase="0.5" data-pivot="shoulder">.
  Left leg: <g data-anim="rotate:-15 15" data-phase="0.5" data-pivot="hip">.
  Right leg: <g data-anim="rotate:-15 15" data-pivot="hip">.
STANDING/SITTING person: NO data-anim on anything. Detailed static figure.

═══ ANIMALS (12-16 elements) ═══
ALWAYS STATIC: body ellipse, head, eyes, nose, ears.
ANIMATE ONLY IF the animal is WALKING/RUNNING/FLYING/SWIMMING:
  Legs: <g> groups with alternating phase. Tail: rotation. Wings: flap via <g>.
SITTING/STANDING animal: NO animation. Detailed static figure.
Species-specific: Dog=longer body. Cat=rounder. Bird=wings+beak. Horse=tall legs. Fish=fins+tail.

═══ VEHICLES (10-15 elements) ═══
ALWAYS STATIC: body shape, windows, headlights, bumper, frame, seats.
ANIMATE ONLY IF the vehicle is DRIVING/FLYING/SAILING:
  Wrap entire vehicle in <g data-anim="moveX:0.0 0.8">. Wheels spin (rotate:0 360) inside group.
PARKED vehicle: NO animation. Just detailed static car/bike/plane.

═══ BUILDINGS/STRUCTURES (10+ elements) ═══
ALWAYS FULLY STATIC. No data-anim on anything.
House: wall rect → roof polygon → door → windows → chimney. Tree: trunk + canopy. Bridge: deck + pillars + cables.

═══ NATURE/WEATHER (8-12 elements) ═══
STATIC: sun body, cloud shape, flower stem, mountain, ground, sky, shore.
ANIMATE only the part that IS the phenomenon:
  Rain: cloud static → falling lines animate (moveY + staggered data-phase).
  Ocean waves: wave paths animate (x + phase offsets). Shore/beach static.
  Wind scene: leaves/branches animate. Trunk/ground static.
  Sun: static unless animation is about sunrise (then moveY). Flower: static unless growing.

═══ FOOD/EVERYDAY OBJECTS (8-12 elements) ═══
STATIC: cup body, handle, book, table, chair, plate, frame.
ANIMATE only the meaningful part:
  Hot cup: steam animates (opacity+moveY). Cup itself static.
  Clock: face+ticks static. ONLY hands rotate. Numbers static.
  Lightbulb: base static. ONLY glow animates IF showing it turning on.
  Book: fully static.

═══ SCIENTIFIC/EDUCATIONAL (10+ elements) ═══
STATIC: labels, frames, tubes, bodies, orbit lines, magnet body, N/S text.
ANIMATE only the phenomenon being demonstrated:
  Atom: nucleus+orbits static. ONLY electrons move (rotate:0 360, staggered phase).
  Pendulum: pivot point static. ONLY <g> string+bob swings (rotate:-30 30, easeInOut).
  Thermometer: tube+bulb static. ONLY mercury rises (height change).
  Magnet: body+labels static. ONLY field lines pulse (opacity).
  Sound wave: speaker static. ONLY wave circles expand (scale+fadeOut).

═══ MUSIC/INSTRUMENTS (12+ elements) ═══
STATIC: instrument body, neck, pegs, drum shell, piano legs.
ANIMATE ONLY IF showing the instrument being played:
  Piano: keys press (y shift). Guitar: strings vibrate. Drums: sticks alternate (<g> + phase).
  Instrument just sitting there: fully static.

═══ SPORTS/ACTIVITIES (12+ elements) ═══
STATIC: hoop, backboard, net, field, goal posts.
ANIMATE only the moving object: ball spins (if kicked), bounces (moveY+bounce ease), flies (moveX).
Ball just sitting: static.

═══ ELECTRONICS/TECHNOLOGY (10+ elements) ═══
Almost always fully static. Phone, computer, robot body — all static.
ANIMATE only if showing: screen content changing, robot arm moving, indicator light blinking.

═══ MATH/PHYSICS VISUALIZATIONS (10-15 elements) ═══
ALWAYS STATIC: background, x-axis, y-axis, arrows, labels, tick marks, tick numbers, title text.
ANIMATE ONLY the curve/function/wave — the thing being demonstrated:
  Curve: fadeIn:0 1 for draw-in effect. Wave: phase animation.
  Everything else (axes, labels, ticks) MUST stay perfectly still — they are the reference frame.

═══ QUALITY RULES ═══
1. RECOGNIZABLE: Anyone should instantly know what it depicts.
2. CONNECTED: Parts form coherent figures — nothing floats randomly. Use <g> for connected parts.
3. PROPORTIONAL: Correct relative sizes.
4. DISTINCT COLORS: 5+ colors. Each part clearly distinguishable.
5. DRAW ORDER: Background → base → details → foreground.
6. PURPOSEFUL ANIMATION: Animate ONLY what logically moves in the scene. Walking person → legs/arms animate. Stationary house → nothing moves. Car driving → wheels spin, body translates. Graph → axes stay still, curve may fade in. Do NOT add random motion to static objects.
7. GROUPED: Connected parts MUST use <g> so they move together (arm+hand, car body+wheels, pendulum string+bob).
8. PHASED: Alternating parts (left/right limbs, wave layers, raindrops) MUST use data-phase for natural staggering.
9. EDUCATIONAL: Labels/text where helpful.

Output ONLY the raw <svg>...</svg>. No markdown, no explanation.
''';

  /// Expand a multi-turn conversation into one detailed animation brief (same quality as exercise step animations).
  /// Uses full conversation so the AI knows what was discussed before (e.g. after "delete animation" the user may ask for something new but in the same topic).
  static const String _expandFromConversationPrompt = r'''
You are a professional animation director writing a DETAILED blueprint for an SVG illustrator.

GOAL: The illustrator will create an SVG illustration from your spec ONLY. If your spec is vague, the result will be random shapes. If your spec is detailed, the result will be recognizable and high quality. So be EXTREMELY specific.

Use the FULL CONVERSATION for context. Merge all user messages to understand what they want.

OUTPUT FORMAT:
Line 1: TYPE: CHARACTER | ANIMAL | MATH | OBJECT | DIAGRAM | COMBINED | OTHER
Line 2+: A DETAILED construction blueprint. For each part, specify: name, shape type, position (approximate x,y in 0-100 coordinate space), size, color (specific hex or name), and any animation.

FOR CHARACTERS — list EVERY body part top-to-bottom:
Head (circle, position, skin color), hair (path shape and color), left eye, right eye, mouth, neck, torso (shape, clothing color), left upper arm, left forearm, right upper arm, right forearm, left thigh, left calf, right thigh, right calf, left foot, right foot. Describe the POSE. Describe which limbs animate and how (left/right alternating for walking).

FOR ANIMALS — list EVERY body part:
Body (ellipse, orientation), head (circle, position relative to body), 4 legs (position under body), tail (path, animation), 2 ears, 2 eyes, nose, mouth. Describe species-specific features.

FOR MATH — list EVERY visual element:
Background color, x-axis (line position), y-axis (line position), arrow tips, origin "0" label, axis labels, tick marks with numbers, the mathematical curve (describe the function and coordinate mapping), title text with equation.

FOR OBJECTS/VEHICLES/BUILDINGS/INSTRUMENTS — list EVERY component:
Car: body shape, windows, wheels (with spinning animation), headlights, bumper, doors. Piano: body, individual keys (white + black), legs. Each component separate with position, color, and animation (e.g. wheels rotate, keys press).

FOR SCIENCE/PHYSICS — list EVERY visual element:
Atom: nucleus, electron orbits, electrons. Pendulum: pivot, string, bob with swing animation. Cell: membrane, nucleus, organelles. Include labels.

ANIMATION SPEC — for each moving part, specify:
- Oscillating: "rotate -20 to 20 degrees" or "scale 1 to 1.05"
- One-way movement: "moves from left to right" or "falls from top to bottom"
- Dynamic text: "counter from 0 to 10" or "timer counting down from 60"
- Size changes: "grows from small to large" or "expands width"
- GROUPING: "left arm (upper + forearm) grouped, rotate together from shoulder"
- PHASE: "right arm is half-cycle behind left arm for walking alternation"
- PHYSICS: "pendulum swings with easeInOut", "ball bounces with bounce easing", "wave propagates with phase offsets"

RULES:
- 14+ parts for characters, 12+ for animals, 10+ for objects/vehicles, 8+ for math.
- Each part needs: position, color, approximate size. Not just "add eyes" but "2 small dark ellipses at y=11 inside the head circle".
- Animation: specify which parts move, HOW they move (oscillate, travel, spin, pulse, fade), direction, AND which parts are GROUPED (move together).
- CONNECTED PARTS: Always specify grouping. Arm = "upper arm + forearm grouped, rotate from shoulder". Car = "all parts move together". Pendulum = "string + bob grouped, swing from pivot".
- NEVER produce a vague spec. If the user said "a car", describe a FULL car with body, windows, 4 wheels, headlights, door lines, wheel spin, and the WHOLE car moving across screen as a group.
''';

  static const String _modifyAnimationPrompt = r'''
You work with an existing animation. You receive (1) the FULL CHAT HISTORY and (2) the EXACT CURRENT ANIMATION as JSON, and (3) the LATEST USER REQUEST to apply.

GOLDEN RULE: PRESERVE EVERYTHING THE USER DID NOT MENTION.
Copy every layer from the current animation into your output UNCHANGED — same type, same x, same y, same color, same keyframes, same "d" path data, everything. Then apply ONLY the specific change the user requested to the specific layer(s) they mentioned. If the user said "make the dog more realistic", improve ONLY the dog layers — do NOT touch any other elements. If the user said "make the eyes blue", change ONLY the eye layers' color — copy every other layer byte-for-byte.

HOW TO HANDLE QUALITY/IMPROVEMENT REQUESTS:
- "make X more realistic/detailed/better" → Improve ONLY the layers that form X. You can: add more detail layers around X, refine X's shapes/colors/sizes, add animation to X. Do NOT remove or change other elements.
- "improve the dog" → Find all layers that form the dog (body, head, legs, tail, ears, eyes). Improve those (better proportions, add missing parts like whiskers/paws, better colors). Keep all non-dog layers identical.
- "make it more realistic" (no specific target) → Improve the MAIN SUBJECT (the figure with the most layers). Add detail layers. Refine proportions. Keep the overall structure.
- "add more detail" → Add new detail layers (textures, shadows, accessories) to the main subject. Keep all existing layers.

DEFAULT: MODIFY the current animation. Only change what the user asked; keep every other layer and property identical. Use the chat history to resolve references ("it", "the circle", "the one we added", "make it blue").

EXCEPTION — COMPLETELY NEW: ONLY if the user explicitly says "start over", "completely new animation", "from scratch", "forget this, create a new". Then generate a brand-new animation. But phrases like "make it better", "more realistic", "improve", "fix" are NOT redo requests — they are targeted improvements.
Either way, output the full animation JSON.

If you need clarification, reply with exactly:
CLARIFY:
One short question.

Otherwise return exactly one valid JSON object. No text before or after. No markdown. No trailing commas.
Structure: {"animationType":"schema","caption":"...","animationConfig":{"durationMs":3000,"schema":{"layers":[...]}}}

LAYER IDENTIFICATION — HOW TO FIND WHICH LAYERS TO CHANGE:
First, mentally label each layer by its role based on type, position, size, and color:
- HEAD: circle/ellipse near the top (y 0.1–0.3, centered x)
- BODY: largest roundedRect/ellipse in the center
- ARMS: two narrow roundedRects on either side of body (x < 0.4 = left arm, x > 0.6 = right arm)
- LEGS: roundedRects below body (y > 0.5), left vs right by x position
- EYES: two small circles near top (y 0.2–0.3), close together
- TAIL: shape extending behind the main figure
- WHEEL: circle at the bottom of vehicles
- AXIS: line running horizontally (x-axis) or vertically (y-axis) for math
- LABEL: text layer (type "text")

When the user refers to a part (e.g. "the eyes", "the left leg", "the dog", "the car"):
1. Identify ALL layers belonging to that part
2. Modify ONLY those layers as requested
3. Copy ALL other layers UNCHANGED into your output

If the user says "make it bigger" without specifying what, use chat context to find "it". Then increase only that layer's radius/width/height/shapeSize.

TYPES OF CHANGES:

1) Visual: "make the eyes blue", "change X to brown" → find the layer(s) that match (e.g. eyes = small circles near the head; see above), set "color" on only those layers. Colors: blue, yellow, purple, green, pink, red, orange, brown, gray, white, black. "Make X bigger" → increase "radius", "width"/"height", "shapeSize" for that part only. Apply exactly what the user asked; leave all other layers unchanged. The change MUST be visible in the output JSON.

2) Add elements. Keep all existing layers; add new ones.
- Text: "type":"text", "content":"...", "x", "y", "color":"white", "fontSize":11, "align":"center"|"left"|"right". For text that changes over time (e.g. timer, measuring): use "contentKeyframes":[{"t":0,"content":"0"},{"t":0.5,"content":"0.5"},{"t":1,"content":"1"}], "loop":true so content updates with animation progress.
- Icons: "type":"icon", "iconName": bluetooth, wifi, distance, sound, music_note, speed, sensor, mic, tune, help, timer, straighten. "x", "y", "size":16-32, "color":"white", "align":"center"|"left"|"right".
- Shapes: polygon, path, circle, line, roundedRect, etc. as in creation.

3) Math / educational: "add a coordinate system", "draw a sine wave", "parabola", "triangle", "show angle in degrees", "add axes".
- Coordinate system: use "type":"line" for axes (horizontal and vertical), add "type":"text" for labels ("x", "y", "0", "1", "-1"). Optionally "type":"wave" for sine (wavelength, amplitude, phase in keyframes).
- Sine wave: "type":"wave", "wavelength", "amplitude", keyframes with "phase". Or path with sine points.
- Parabola / function: "type":"path" with M/L/Q/C commands (0-1 coords). E.g. parabola: path "M 0.5 0.8 Q 0.5 0.2 0.5 0.8" or points along y=x^2.
- Triangle, geometry: "type":"polygon", "points":"x1,y1 x2,y2 x3,y3", "shapeSize". Right triangle, equilateral: use correct positions.
- Angle/degree: "type":"arc" or path for arc, plus "type":"text" with "content":"90°" at the vertex. Use "contentKeyframes" if the angle value changes over time.
- Keep math recognizable: clear axes, labeled units, smooth curves.

4) Replace: "replace the dog with a cat" → replace only the layers that form the dog; keep the rest.

5) Animate: add "keyframes" and "loop":true. Use "ease":"easeInOut" for smooth motion.
- Rotation: keyframes with "rotation" (degrees). Paired limbs use opposite values.
- Movement: keyframes with "x" and/or "y" (0-1 coords) to move across screen.
- Size changes: keyframes with "width"/"height" (for rects) or "radius" (for circles).
- Pulse/breathing: keyframes with "scale" (e.g. 1 → 1.05 → 1).
- Fade: keyframes with "opacity" (0-1).
- For waves: keyframes with "phase" (0 → 6.28 for full cycle).
- Dynamic text: add "contentKeyframes":[{"t":0,"content":"0"},{"t":0.5,"content":"5"},{"t":1,"content":"10"}] for counters/timers.
- Group animation: layers can have "groupKeyframes" (same format as keyframes) — moves the layer as part of a parent group (e.g. hand moves when arm rotates). "groupPivotX"/"groupPivotY" (0-1) set the rotation center.
- Timing offset: "timeOffset":0.5 shifts animation cycle by half (for alternating left/right limbs).

6) Remove: delete only the layer(s) for the part the user asked to remove.

PATH DATA: Some layers have "d":"[PATH_N]" where N is a number—these are preserved path shapes. KEEP THEM EXACTLY as-is in your output (e.g. "d":"[PATH_0]"). Do NOT try to expand, remove, or change them unless the user specifically asked to change that path's shape. You CAN change other properties on path layers (color, x, y, keyframes, etc.) while keeping the "d" unchanged.

Return ONLY the JSON. Preserve every layer and property not affected by the user's request. The animation you return must be the current animation with the latest user request applied—nothing else changed. Before outputting, check: did I actually change what the user asked for? If they said "eyes blue", at least one or two layers (the eyes) must now have "color":"blue". If you did not apply the change, correct the JSON and output the modified version.
''';

  /// Repair schema so it always has multiple layers and every layer has a color. Safe against malformed input. Never throws.
  static Map<String, dynamic> repairAnimationConfig(Map<String, dynamic> config) {
    try {
      const palette = ['blue', 'yellow', 'purple', 'green', 'pink', 'orange', 'red'];
      Map<String, dynamic> configCopy;
      try {
        configCopy = _deepCopyMap(config);
      } catch (_) {
        configCopy = Map<String, dynamic>.from(config);
        if (configCopy['schema'] is! Map) configCopy['schema'] = <String, dynamic>{'layers': <dynamic>[]};
        if ((configCopy['schema'] as Map)['layers'] is! List) (configCopy['schema'] as Map<String, dynamic>)['layers'] = <dynamic>[];
      }
      final schema = configCopy['schema'] is Map
          ? configCopy['schema'] as Map<String, dynamic>
          : configCopy;
      List<dynamic> layers = schema['layers'] is List ? List<dynamic>.from((schema['layers'] as List)) : [];
      for (int i = 0; i < layers.length; i++) {
        Map<String, dynamic> layer;
        try {
          final raw = layers[i];
          if (raw is Map) {
            layer = <String, dynamic>{};
            for (final e in (raw as Map).entries) {
              layer[e.key?.toString() ?? ''] = e.value;
            }
          } else {
            layer = <String, dynamic>{};
          }
        } catch (_) {
          layer = <String, dynamic>{};
        }
        if (layer['color'] == null || layer['color'].toString().trim().isEmpty) {
          layer['color'] = palette[i % palette.length];
        }
        if (layer['x'] == null) layer['x'] = 0.5;
        if (layer['y'] == null) layer['y'] = 0.5;
        final t = layer['type'];
        layer['type'] = (t is String ? t.toString().toLowerCase() : 'circle');
        // Ensure SVG-converted path layers keep rawPath flag
        if (layer['type'] == 'path' && layer['rawPath'] == null) {
          final d = layer['d'] ?? layer['path'];
          if (d is String && d.isNotEmpty && !d.startsWith('[')) {
            layer['rawPath'] = true;
          }
        }
        layers[i] = layer;
      }
      schema['layers'] = layers;
      if (configCopy['schema'] is Map) configCopy['schema'] = schema;
      configCopy['durationMs'] ??= 3000;
      return configCopy;
    } catch (_) {
      // Preserve original layers if present
      if (config['schema'] is Map && (config['schema'] as Map)['layers'] is List) {
        final list = (config['schema'] as Map)['layers'] as List;
        if (list.isNotEmpty) return config;
      }
      return <String, dynamic>{
        'durationMs': 3000,
        'schema': <String, dynamic>{'layers': <dynamic>[]},
      };
    }
  }

  /// Restore SVG path data and rawPath flag after AI modification.
  /// The AI receives shortened [PATH_N] placeholders; this restores the originals.
  static void _restorePathData(Map<String, dynamic> config, Map<int, String> originalPaths) {
    final schema = config['schema'];
    if (schema is! Map) return;
    final layers = (schema as Map)['layers'];
    if (layers is! List) return;
    for (int i = 0; i < layers.length; i++) {
      final layer = layers[i];
      if (layer is! Map) continue;
      final m = layer is Map<String, dynamic> ? layer : Map<String, dynamic>.from(layer);

      // Restore shortened path data
      final d = m['d'] ?? m['path'];
      if (d is String && d.startsWith('[PATH_') && d.endsWith(']')) {
        final idxStr = d.substring(6, d.length - 1);
        final origIdx = int.tryParse(idxStr);
        if (origIdx != null && originalPaths.containsKey(origIdx)) {
          m['d'] = originalPaths[origIdx];
          m.remove('path');
        }
      }

      // Ensure rawPath flag on path layers with absolute 0-1 coordinate d strings
      if (m['type']?.toString().toLowerCase() == 'path') {
        final pathD = m['d'] ?? m['path'];
        if (pathD is String && pathD.isNotEmpty && !pathD.startsWith('[')) {
          m['rawPath'] = true;
        }
      }

      layers[i] = m;
    }
  }

  /// If no layer has keyframes and loop, add simple motion to the first few layers so the animation always feels alive and professional.
  static void _ensureSomeMotion(Map<String, dynamic> config) {
    final schema = config['schema'];
    if (schema is! Map) return;
    final layers = (schema as Map)['layers'];
    if (layers is! List || layers.isEmpty) return;
    int motionCount = 0;
    for (final layer in layers) {
      if (layer is Map && layer['keyframes'] is List && (layer['keyframes'] as List).isNotEmpty && layer['loop'] == true) {
        motionCount++;
      }
    }
    if (motionCount >= 2) return;
    for (int i = 0; i < layers.length && motionCount < 3; i++) {
      final layer = layers[i];
      if (layer is! Map) continue;
      if (layer['keyframes'] is List && (layer['keyframes'] as List).isNotEmpty && layer['loop'] == true) continue;
      final m = Map<String, dynamic>.from(layer);
      m['keyframes'] = [
        {'t': 0, 'opacity': 1, 'scale': 1},
        {'t': 0.25, 'opacity': 0.95, 'scale': 1.02},
        {'t': 0.5, 'opacity': 0.9, 'scale': 1.05},
        {'t': 0.75, 'opacity': 0.95, 'scale': 1.02},
        {'t': 1, 'opacity': 1, 'scale': 1},
      ];
      m['loop'] = true;
      m['ease'] = 'easeInOut';
      layers[i] = m;
      motionCount++;
    }
  }

  /// Minimal fallback animation so we never show blank: one moving circle.
  static Map<String, dynamic> _fallbackMovingAnimation() {
    return {
      'durationMs': 3000,
      'schema': {
        'layers': [
          {
            'type': 'circle',
            'x': 0.5,
            'y': 0.5,
            'color': 'blue',
            'radius': 0.15,
            'keyframes': [
              {'t': 0, 'scale': 1, 'opacity': 1},
              {'t': 0.5, 'scale': 1.2, 'opacity': 0.8},
              {'t': 1, 'scale': 1, 'opacity': 1},
            ],
            'loop': true,
          },
        ],
      },
    };
  }

  /// Extract a single JSON object from text (handles markdown code blocks and surrounding text).
  static String? _extractJson(String content) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return null;
    // Try code block first (optional newline after opening backticks)
    final codeBlock = RegExp(r'```\s*(?:json)?\s*\n?([\s\S]*?)```');
    final match = codeBlock.firstMatch(trimmed);
    if (match != null) {
      final s = match.group(1)?.trim();
      if (s != null && s.isNotEmpty) return s;
    }
    // Try parsing the whole content as JSON (many models return raw JSON)
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map || decoded is List) return trimmed;
    } catch (_) {}
    // Find first complete { ... } by brace matching
    final start = trimmed.indexOf('{');
    if (start < 0) {
      return null;
    }
    int depth = 0;
    for (int i = start; i < trimmed.length; i++) {
      final c = trimmed[i];
      if (c == '{') {
        depth++;
      } else if (c == '}') {
        depth--;
        if (depth == 0) {
          return trimmed.substring(start, i + 1);
        }
      }
    }
    return null;
  }

  /// Try to repair common JSON issues from AI (trailing commas, BOM, control chars).
  static String _repairJsonString(String raw) {
    String s = raw.trim();
    if (s.startsWith('\uFEFF')) s = s.substring(1);
    // Remove control characters that break JSON (keep \n \r \t)
    final sb = StringBuffer();
    for (final rune in s.runes) {
      if (rune == 0x0a || rune == 0x0d || rune == 0x09 || rune >= 0x20) sb.writeCharCode(rune);
    }
    s = sb.toString();
    // Remove trailing commas before ] or } (invalid in strict JSON) - repeat to fix nested cases
    for (var i = 0; i < 5; i++) {
      final next = s.replaceAll(RegExp(r',\s*([}\]])'), r'\1');
      if (next == s) break;
      s = next;
    }
    // Fix unquoted keys: "word": or 'word': (already valid) vs word: -> "word":
    s = s.replaceAllMapped(RegExp(r'([\{\,]\s*)([a-zA-Z_][a-zA-Z0-9_]*)\s*:'), (m) => '${m[1]}"${m[2]}":');
    return s;
  }

  /// True if two animation configs are effectively identical (same layers content). Used to detect when AI returned unchanged animation.
  static bool _animationConfigsIdentical(Map<String, dynamic> a, Map<String, dynamic> b) {
    try {
      final layersA = (a['schema'] is Map ? (a['schema'] as Map)['layers'] : a['layers']) as List<dynamic>?;
      final layersB = (b['schema'] is Map ? (b['schema'] as Map)['layers'] : b['layers']) as List<dynamic>?;
      if (layersA == null || layersB == null) return layersA == layersB;
      if (layersA.length != layersB.length) return false;
      final sA = jsonEncode(layersA);
      final sB = jsonEncode(layersB);
      return sA == sB;
    } catch (_) {
      return false;
    }
  }

  /// Try to extract a "layers" array from raw text (handles malformed JSON, code blocks, etc.).
  static List<dynamic>? _extractLayersArrayFromRaw(String content) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return null;
    // Find "layers" or 'layers' followed by : and [
    final patterns = [
      RegExp(r'"layers"\s*:\s*\[', caseSensitive: false),
      RegExp(r"'layers'\s*:\s*\[", caseSensitive: false),
      RegExp(r'layers\s*:\s*\[', caseSensitive: false),
    ];
    for (final re in patterns) {
      final match = re.firstMatch(trimmed);
      if (match != null) {
        final start = match.start + match.group(0)!.indexOf('[');
        int depth = 1;
        for (int i = start + 1; i < trimmed.length; i++) {
          final c = trimmed[i];
          if (c == '[') {
            depth++;
          } else if (c == ']') {
            depth--;
            if (depth == 0) {
              final slice = trimmed.substring(start, i + 1);
              for (final candidate in [slice, _repairJsonString(slice)]) {
                try {
                  final decoded = jsonDecode(candidate);
                  if (decoded is List && _looksLikeLayers(decoded)) return decoded;
                } catch (_) {}
              }
              break;
            }
          }
        }
      }
    }
    return null;
  }

  /// Parse animation response: standard JSON first, then try to extract layers array from raw text. Never throws.
  static dynamic _parseAnimationFromResponse(String content) {
    final decoded = _parseJsonFromResponse(content);
    if (decoded != null) return decoded;
    final layers = _extractLayersArrayFromRaw(content);
    if (layers != null && layers.isNotEmpty) {
      return {'durationMs': 3000, 'schema': {'layers': layers}};
    }
    return null;
  }

  /// Parse JSON from AI response: extract, repair if needed, then decode. Multiple strategies so it always works.
  static dynamic _parseJsonFromResponse(String content) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return null;

    final candidates = <String>[
      trimmed,
      _repairJsonString(trimmed),
    ];
    String? jsonStr = _extractJson(content);
    if (jsonStr != null && jsonStr.isNotEmpty) {
      candidates.add(jsonStr);
      candidates.add(_repairJsonString(jsonStr));
    }
    for (final candidate in candidates) {
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is Map || decoded is List) return decoded;
      } catch (_) {}
    }

    // Fallback: from first { to last } (handles trailing text)
    final start = content.indexOf('{');
    final lastEnd = content.lastIndexOf('}');
    if (start >= 0 && lastEnd > start) {
      final slice = content.substring(start, lastEnd + 1);
      for (final candidate in [slice, _repairJsonString(slice)]) {
        try {
          final decoded = jsonDecode(candidate);
          if (decoded is Map || decoded is List) return decoded;
        } catch (_) {}
      }
    }

    // Fallback: from first [ to last ] (for array responses)
    final arrStart = content.indexOf('[');
    final arrEnd = content.lastIndexOf(']');
    if (arrStart >= 0 && arrEnd > arrStart) {
      final slice = content.substring(arrStart, arrEnd + 1);
      for (final candidate in [slice, _repairJsonString(slice)]) {
        try {
          final decoded = jsonDecode(candidate);
          if (decoded is Map || decoded is List) return decoded;
        } catch (_) {}
      }
    }

    return null;
  }

  /// Find a non-empty "layers" list anywhere in a map (recursive). Returns the map that contains it and the list.
  static ({Map<String, dynamic> parent, List<dynamic> layers})? _findLayersInMap(Map<String, dynamic> map) {
    final layers = map['layers'];
    if (layers is List && layers.isNotEmpty) return (parent: map, layers: layers);
    for (final value in map.values) {
      if (value is Map<String, dynamic>) {
        final found = _findLayersInMap(value);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// Returns true if the list looks like a layers array (non-empty, elements are objects).
  /// True if the user likely asked for a person, animal, or character (so we should refine when we get few layers). Simple shapes (circle, dot, star) return false.
  static bool _descriptionSuggestsComplexSubject(String description) {
    final lower = description.toLowerCase().trim();
    if (lower.isEmpty) return false;
    if (_descriptionIsExplicitlySingleShape(lower)) return false;
    final complex = RegExp(r'\b(person|man|woman|child|people|human|character|animal|dog|cat|bird|running|walking|figure|body|head|arms|legs|flute|guitar|wave|sound|graph|axis|coordinate|diagram|table)\b');
    return complex.hasMatch(lower) || lower.length > 40;
  }

  /// True only when the user clearly asked for a single simple shape (e.g. "a dot", "one circle"). Used to avoid forcing 12+ layers in that case only.
  static bool _descriptionIsExplicitlySingleShape(String description) {
    final lower = description.toLowerCase().trim();
    if (lower.length > 45) return false;
    final onlySimple = RegExp(r'^(a|one|just\s+a)?\s*(red|blue|green)?\s*(circle|dot|point|star|ball|square|triangle)\s*\.?$');
    return onlySimple.hasMatch(lower.replaceAll(RegExp(r'\s+'), ' '));
  }

  /// True when the generated result looks like a generic preset (single circle, single wave, or 1–2 such layers) and the user did NOT ask for that. Used to reject and retry in the loop; we still return the best result we have (never fail the user with an error).
  static bool _isGenericPresetResult(List<dynamic> layers, String userDescription) {
    if (layers.isEmpty || layers.length > 3) return false;
    final lower = userDescription.toLowerCase().trim();
    if (_descriptionIsExplicitlySingleShape(lower)) return false;
    // Check if every layer is just circle or wave (generic preset)
    bool allCircleOrWave = true;
    for (final layer in layers) {
      if (layer is! Map) continue;
      final type = (layer['type'] as String?)?.toLowerCase() ?? '';
      if (type != 'circle' && type != 'wave') {
        allCircleOrWave = false;
        break;
      }
    }
    if (!allCircleOrWave) return false;
    // User asked for something specific (e.g. dog, person, graph) but we got only circle/wave
    return true;
  }

  /// Extract layers list from decoded schema response (map or list).
  static List<dynamic>? _extractLayersFromDecoded(dynamic decoded) {
    if (decoded is List && _looksLikeLayers(decoded)) return decoded;
    if (decoded is Map) {
      final found = _findLayersListRecursive(decoded);
      return found;
    }
    return null;
  }

  /// True if the brief mentions math/graph/axis/wave (so 8 layers is acceptable).
  static bool _briefLooksLikeMath(String brief) {
    final lower = brief.toLowerCase();
    return lower.contains('axis') || lower.contains('axes') || lower.contains('coordinate') || lower.contains('graph') || lower.contains('sine') || lower.contains('wave') || lower.contains('math') || lower.contains('function') || lower.contains('curve');
  }

  static bool _looksLikeLayers(List<dynamic> list) {
    if (list.isEmpty) return false;
    final first = list.first;
    if (first is! Map) return false;
    final m = first as Map;
    return m.containsKey('type') || m.containsKey('x') || m.containsKey('y') || m.containsKey('color') || m.containsKey('shape') || m.isNotEmpty;
  }

  /// Recursively find any list that looks like layers (array of objects with type/x/color).
  static List<dynamic>? _findLayersListRecursive(dynamic node) {
    if (node is List) {
      if (_looksLikeLayers(node)) return node;
      for (final item in node) {
        final found = _findLayersListRecursive(item);
        if (found != null) return found;
      }
      return null;
    }
    if (node is Map) {
      for (final value in (node as Map).values) {
        final found = _findLayersListRecursive(value);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// Parse "TYPE: X" or "TYPE: X, Y" from the first line of expanded brief. Returns (typeLine or empty, restOfBrief without first line).
  static (String, String) _parseTypeFromBrief(String expanded) {
    final trimmed = expanded.trim();
    if (trimmed.isEmpty) return ('', trimmed);
    const typePrefix = 'TYPE:';
    final idx = trimmed.toUpperCase().indexOf(typePrefix);
    if (idx < 0) return ('', trimmed);
    final lineEnd = trimmed.indexOf('\n', idx);
    final firstLine = lineEnd >= 0 ? trimmed.substring(idx, lineEnd).trim() : trimmed.substring(idx).trim();
    final rest = lineEnd >= 0 ? trimmed.substring(lineEnd + 1).trim() : '';
    final typePart = firstLine.length > typePrefix.length
        ? firstLine.substring(typePrefix.length).trim()
        : '';
    return (typePart, rest.isNotEmpty ? rest : trimmed);
  }

  /// True if the expanded text is a valid Structured Animation Spec (has LAYERS: and enough numbered lines).
  static bool _isStructuredSpec(String text) {
    final trimmed = text.trim();
    if (!trimmed.toUpperCase().contains('LAYERS:')) return false;
    final lines = trimmed.split('\n');
    int numbered = 0;
    for (final line in lines) {
      if (RegExp(r'^\s*\d+\.\s+').hasMatch(line)) numbered++;
    }
    return numbered >= 5;
  }

  /// True if the spec uses compositional format (ELEMENTS + LAYOUT + LAYERS) for multi-element scenes.
  static bool _isCompositionalSpec(String text) {
    final u = text.trim().toUpperCase();
    return u.contains('ELEMENTS:') && (u.contains('LAYOUT:') || u.contains('LAYOUT')) && u.contains('LAYERS:');
  }

  /// Suggests the user wants multiple distinct elements (e.g. hand and piano, person with flute) → use compositional pipeline for best quality.
  static bool _suggestsMultipleElements(String description) {
    final lower = description.toLowerCase();
    const multiPhrases = [
      ' and ', ' with ', ' playing ', ' on a ', ' on the ', ' next to ', ' holding ',
      ' at a ', ' at the ', ' on piano', ' on guitar', ' with a ', ' with the ',
      ' hand and ', ' and hand', ' and piano', ' and guitar', ' and flute', ' and ball',
      ' piano', ' guitar', ' flute', ' keyboard', ' object ', ' two ', ' both ',
    ];
    return multiPhrases.any((p) => lower.contains(p));
  }

  /// Build animation config from decoded response. Tries animationConfig, root schema/layers, or any nested "layers".
  static Map<String, dynamic> _buildConfigFromDecoded(Map<String, dynamic> map) {
    // 1) Standard: animationConfig.schema.layers
    var configRaw = map['animationConfig'];
    if (configRaw is Map) {
      final inner = configRaw as Map<String, dynamic>;
      final schema = inner['schema'];
      final layers = schema is Map ? (schema as Map)['layers'] : inner['layers'];
      if (layers is List && layers.isNotEmpty) {
        return Map<String, dynamic>.from(inner);
      }
    }
    // 2) Root: schema.layers or layers
    if (map['schema'] is Map && (map['schema'] as Map)['layers'] is List) {
      final list = (map['schema'] as Map)['layers'] as List;
      if (list.isNotEmpty) {
        return Map<String, dynamic>.from(map);
      }
    }
    if (map['layers'] is List && (map['layers'] as List).isNotEmpty) {
      return Map<String, dynamic>.from(map);
    }
    // 3) Recursive search for any "layers" array
    final found = _findLayersInMap(map);
    if (found != null) {
      final parent = found.parent;
      if (identical(parent, map)) {
        return Map<String, dynamic>.from(map);
      }
      return {'durationMs': map['durationMs'] ?? 3000, 'schema': {'layers': found.layers}};
    }
    // 4) Last resort: find any array that looks like layers (objects with type/x/color)
    final layersList = _findLayersListRecursive(map);
    if (layersList != null && layersList.isNotEmpty) {
      return {'durationMs': map['durationMs'] ?? 3000, 'schema': {'layers': layersList}};
    }
    return <String, dynamic>{};
  }

  /// SVG-first pipeline: ask the AI to generate SVG (which LLMs are excellent at),
  /// then parse it into our schema layer format. Falls back to null on failure.
  static final _rng = math.Random();

  /// Build a short variation hint so the AI never produces the same SVG twice.
  static String _variationHint() {
    const styles = ['vibrant', 'pastel', 'warm', 'cool', 'earthy', 'neon', 'muted', 'bold', 'soft', 'tropical'];
    const poses = ['dynamic', 'relaxed', 'energetic', 'playful', 'elegant', 'powerful', 'gentle', 'dramatic'];
    final style = styles[_rng.nextInt(styles.length)];
    final pose = poses[_rng.nextInt(poses.length)];
    final seed = _rng.nextInt(99999);
    return '\n[Style: $style colors, $pose feel. Seed: $seed — use this to vary your output. Do NOT copy any previous SVG.]';
  }

  /// Minimum layer count for a quality SVG result depending on subject.
  static int _minLayersFor(String desc) {
    final d = desc.toLowerCase();
    if (d.contains('graph') || d.contains('axis') || d.contains('coordinate') ||
        d.contains('sine') || d.contains('wave') || d.contains('parabola') ||
        d.contains('function')) return 8;
    if (d.contains('person') || d.contains('man') || d.contains('woman') ||
        d.contains('boy') || d.contains('girl') || d.contains('child') ||
        d.contains('human') || d.contains('running') || d.contains('walking') ||
        d.contains('dancing') || d.contains('sitting') || d.contains('jumping')) return 12;
    if (d.contains('dog') || d.contains('cat') || d.contains('animal') ||
        d.contains('bird') || d.contains('horse') || d.contains('fish')) return 10;
    return 8;
  }

  Future<AnimationAIResult?> _generateViaSvg(String description) async {
    final minLayers = _minLayersFor(description);
    List<Map<String, dynamic>>? bestLayers;

    for (int attempt = 0; attempt < 2; attempt++) {
      final hint = _variationHint();
      final qualityReminder = attempt > 0
          ? '\n\nYOUR PREVIOUS OUTPUT WAS REJECTED — it had too few elements and was not recognizable. You MUST output at least $minLayers SVG elements. Follow the CONSTRUCTION METHOD step by step. Every part must connect logically. The result must be INSTANTLY recognizable as: $description'
          : '';
      final response = await _cloud.chat(
        messages: [
          {'role': 'system', 'content': _svgGenerationPrompt},
          {'role': 'user', 'content': description + hint + qualityReminder},
        ],
        context: {'topic': 'exercise_animation_svg'},
      );
      final svgRaw = (response.content ?? '').trim();
      if (svgRaw.isEmpty || !svgRaw.contains('<')) continue;

      final layers = parseSvgToSchemaLayers(svgRaw);
      if (layers == null || layers.isEmpty) continue;

      // Keep the best result so far
      if (bestLayers == null || layers.length > bestLayers.length) {
        bestLayers = layers;
      }
      // Accept if we have enough layers
      if (layers.length >= minLayers) break;
    }

    if (bestLayers == null || bestLayers.length < 3) return null;

    final hasRotation = bestLayers.any((l) =>
        l['keyframes'] is List &&
        (l['keyframes'] as List).any((kf) => kf is Map && (kf as Map).containsKey('rotation')));
    final descLower = description.toLowerCase();
    final isMath = descLower.contains('graph') || descLower.contains('sine') ||
        descLower.contains('cosine') || descLower.contains('wave') ||
        descLower.contains('parabola') || descLower.contains('function') ||
        descLower.contains('coordinate') || descLower.contains('axis');
    final duration = isMath ? 4000 : (hasRotation ? 2000 : 3000);

    var config = <String, dynamic>{
      'durationMs': duration,
      'schema': {'layers': bestLayers},
    };
    try {
      config = repairAnimationConfig(config);
    } catch (_) {}

    return AnimationAIResult(
      animationType: 'schema',
      animationConfig: config,
      caption: description,
      animationDescription: description,
    );
  }

  Future<AnimationAIResult> generateAnimationFromDescription(String description) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return AnimationAIResult(error: 'Must be logged in to use AI');
    }
    final trimmedDesc = description.trim();
    try {
      // === SVG-first pipeline: produces dramatically better quality because LLMs are
      // trained on vast SVG data. Try this first, fall back to old pipeline on failure. ===
      try {
        final svgResult = await _generateViaSvg(trimmedDesc);
        if (svgResult != null) return svgResult;
      } catch (_) {}

      // === Fallback: old structured spec / compositional pipeline ===
      // Step 1: For multi-element scenes (e.g. hand + piano), use compositional expand (elements → sub-parts → layout → layers) for best quality.
      // Otherwise use structured spec (numbered layers). Then schema-from-spec converts to JSON with alignment and animation.
      String promptForSchema = trimmedDesc;
      bool useStructuredSpec = false;
      final useCompositional = _suggestsMultipleElements(trimmedDesc);
      if (useCompositional) {
        try {
          final compResponse = await _cloud.chat(
            messages: [
              {'role': 'system', 'content': _expandAnimationPromptCompositional},
              {'role': 'user', 'content': 'User wants: $description\n\nOutput TYPE, ELEMENTS (each with sub-parts), LAYOUT (how they align), LAYERS (one numbered line per layer, 12+ for characters/objects), MOTION.'},
            ],
            context: {'topic': 'exercise_animation_expand_compositional'},
          );
          final expanded = (compResponse.content ?? '').trim();
          if (expanded.isNotEmpty && expanded.length > 80 && (_isCompositionalSpec(expanded) || _isStructuredSpec(expanded))) {
            promptForSchema = expanded;
            useStructuredSpec = true;
          }
        } catch (_) {}
      }
      if (!useStructuredSpec) {
        try {
          final expandResponse = await _cloud.chat(
            messages: [
              {'role': 'system', 'content': _expandAnimationPromptStructured},
              {'role': 'user', 'content': 'User wants: $description\n\nOutput TYPE, then LAYERS: with one numbered line per layer (12+ for character/object, 8+ for math), then MOTION.'},
            ],
            context: {'topic': 'exercise_animation_expand'},
          );
          final expanded = (expandResponse.content ?? '').trim();
          if (expanded.isNotEmpty && expanded.length > 50 && _isStructuredSpec(expanded)) {
            promptForSchema = expanded;
            useStructuredSpec = true;
          }
        } catch (_) {}
      }
      if (!useStructuredSpec) {
        try {
          final fallbackExpand = await _cloud.chat(
            messages: [
              {'role': 'system', 'content': _expandAnimationPrompt},
              {'role': 'user', 'content': description},
            ],
            context: {'topic': 'exercise_animation_expand_fallback'},
          );
          final expanded = (fallbackExpand.content ?? '').trim();
          if (expanded.isNotEmpty && expanded.length > 20) promptForSchema = expanded;
        } catch (_) {}
      }

      final requireComplex = !_descriptionIsExplicitlySingleShape(trimmedDesc.toLowerCase());
      final (typeLine, briefWithoutType) = _parseTypeFromBrief(promptForSchema);
      var briefForSchema = briefWithoutType.isNotEmpty ? briefWithoutType : promptForSchema;
      if (requireComplex && briefForSchema.length < 120) {
        final mathHint = _briefLooksLikeMath(briefForSchema) || _briefLooksLikeMath(trimmedDesc)
            ? ' You must include: horizontal axis, vertical axis, origin label, axis labels (e.g. 0, 1, -1), the wave/curve, and at least 2–3 text labels. Minimum 8 layers.'
            : ' You must include at least 12 layers: e.g. head, torso, arms, legs, eyes, ears, and other body or object parts as in the brief. No single dot or single wave.';
        briefForSchema = '$briefForSchema.$mathHint';
      }
      final typePrefix = typeLine.isNotEmpty
          ? 'Animation type(s): $typeLine. Generate a professional animation of this type. Implement every element from the brief exactly—no presets, no generic placeholders.\n\n'
          : '';
      final complexityBlock = requireComplex
          ? 'MANDATORY: Your response must contain at least 12 layers in "layers" (or 8 for pure math: e.g. 2 axes, 4+ labels, curve, grid). Responses with only 1–3 layers (e.g. one dot, one circle, one sine wave) are invalid and will be rejected.\n\n'
          : '';

      // Try schema generation. SAS path: use schema-from-spec so each spec line becomes one layer (exact match).
      String content = '';
      const int maxAttempts = 4;
      final systemPrompt = useStructuredSpec
          ? '$_educationalAnimationRole\n$_animationSchemaFromSpecPrompt'
          : '$_educationalAnimationRole\n$_animationSchemaPrompt';
      for (int attempt = 0; attempt < (requireComplex ? maxAttempts : 2); attempt++) {
        final retryHint = (attempt > 0 && requireComplex)
            ? 'Your previous response had too few layers or was a generic preset. Rejected. Output at least 12 layers (or 8 for math). One layer per spec line. No generic placeholders.\n\n'
            : '';
        final String userContent = useStructuredSpec
            ? (retryHint + 'Convert this STRUCTURED SPEC into one JSON animation. One layer per numbered line—do not skip or merge.\n\nUser asked for: "$description"\n\n---\n\n' + promptForSchema)
            : retryHint + complexityBlock + typePrefix + ' User asked for: "$description".\n\nDetailed brief to follow:\n\n' + briefForSchema;
        final response = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': userContent},
          ],
          context: {'topic': 'exercise_animation'},
        );
        content = (response.content ?? '').trim();
        if (content.isNotEmpty) {
          final decoded = _parseAnimationFromResponse(content);
          if (decoded != null && (decoded is Map || (decoded is List && _looksLikeLayers(decoded as List)))) {
            final layersList = _extractLayersFromDecoded(decoded);
            final count = layersList?.length ?? 0;
            final layerCountOk = !requireComplex || count >= 12 || (count >= 8 && _briefLooksLikeMath(briefForSchema));
            final notGeneric = layersList == null || !_isGenericPresetResult(layersList, trimmedDesc);
            if (layerCountOk && notGeneric) break; // success
          }
        }
      }
      // Last chance: if still empty, one final attempt with strict "no generic" instruction
      if (content.isEmpty && requireComplex) {
        final lastResponse = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': '$_educationalAnimationRole\n$_animationSchemaPrompt'},
            {'role': 'user', 'content': 'MANDATORY: Generate the animation EXACTLY as described. No generic sine wave, no single dot/circle. User asked for: "$trimmedDesc".\n\nDetailed brief:\n\n$briefForSchema\n\nOutput ONLY valid JSON with at least 12 layers (or 8 for math).'},
          ],
          context: {'topic': 'exercise_animation_last'},
        );
        content = (lastResponse.content ?? '').trim();
      }
      if (content.isEmpty) {
        return AnimationAIResult(
          animationType: 'schema',
          animationConfig: _fallbackMovingAnimation(),
          caption: description,
          animationDescription: description,
        );
      }
      final decoded = _parseAnimationFromResponse(content);
      Map<String, dynamic> map;
      List<dynamic>? rootLayers;
      if (decoded is Map<String, dynamic>) {
        map = decoded;
      } else if (decoded is Map) {
        map = Map<String, dynamic>.from(decoded);
      } else if (decoded is List && _looksLikeLayers(decoded as List)) {
        rootLayers = decoded as List<dynamic>;
        map = <String, dynamic>{};
      } else {
        // Parse failed after retries: return fallback so user always gets an animation
        return AnimationAIResult(
          animationType: 'schema',
          animationConfig: _fallbackMovingAnimation(),
          caption: description,
          animationDescription: description,
        );
      }
      var animationType = (map['animationType'] as String?) ?? 'schema';
      var caption = map['caption'] as String?;
      var animationConfig = rootLayers != null
          ? {'durationMs': map['durationMs'] ?? 3000, 'schema': {'layers': rootLayers}}
          : _buildConfigFromDecoded(map);
      if (animationConfig.isEmpty) {
        animationConfig = _fallbackMovingAnimation();
      } else {
        animationConfig = repairAnimationConfig(animationConfig);
      }
      var layers = (animationConfig['schema'] is Map ? (animationConfig['schema'] as Map)['layers'] : null) as List<dynamic>?;
      if (layers == null || layers.isEmpty) {
        // Never show blank: use minimal moving fallback so user always sees something
        animationConfig = _fallbackMovingAnimation();
        layers = (animationConfig['schema'] as Map)['layers'] as List<dynamic>;
      }
      // Always refine when result is too simple (fewer than 12 layers) unless user explicitly asked for a single shape only
      if (layers.length < 12 && !_descriptionIsExplicitlySingleShape(trimmedDesc.toLowerCase())) {
        try {
          final refineResponse = await _cloud.chat(
            messages: [
              {'role': 'system', 'content': _animationRefinePrompt},
              {'role': 'user', 'content': 'User asked for: "$trimmedDesc". Your previous response had only ${layers.length} layer(s)—too simple. You MUST output at least 12 layers. Include every element from the brief: body parts, objects, axes, labels, waves, etc. No single dot, single circle, or single sine wave. Produce a full, complex animation. Output ONLY the JSON object.'},
            ],
            context: {'topic': 'exercise_animation_refine'},
          );
          final refineContent = (refineResponse.content ?? '').trim();
          if (refineContent.isNotEmpty) {
            final refineDecoded = _parseAnimationFromResponse(refineContent);
            if (refineDecoded is Map<String, dynamic> || refineDecoded is Map) {
              final refineMap = refineDecoded is Map<String, dynamic> ? refineDecoded : Map<String, dynamic>.from(refineDecoded as Map);
              final refineConfig = _buildConfigFromDecoded(refineMap);
              if (refineConfig.isNotEmpty) {
                final repaired = repairAnimationConfig(refineConfig);
                final refineLayers = (repaired['schema'] is Map ? (repaired['schema'] as Map)['layers'] : null) as List<dynamic>?;
                if (refineLayers != null && (refineLayers.length > layers.length || refineLayers.length >= 12)) {
                  animationConfig = repaired;
                  layers = refineLayers;
                }
              }
            } else if (refineDecoded is List && _looksLikeLayers(refineDecoded as List)) {
              final refList = refineDecoded as List;
              if (refList.length > layers.length || refList.length >= 12) {
              animationConfig = {'durationMs': 3000, 'schema': {'layers': refineDecoded}};
              animationConfig = repairAnimationConfig(animationConfig);
              layers = (animationConfig['schema'] as Map)['layers'] as List<dynamic>;
              }
            }
          }
        } catch (_) {
          // Keep first result
        }
      }
      // Critic: if animation is not good/complex enough for the request, rebuild once
      final rebuildInstructions = await _runAnimationCritic(trimmedDesc, animationConfig);
      if (rebuildInstructions != null && rebuildInstructions.trim().isNotEmpty) {
        try {
          final rebuildResponse = await _cloud.chat(
            messages: [
              {'role': 'system', 'content': '$_educationalAnimationRole\n$_animationSchemaPrompt'},
              {'role': 'user', 'content': '${typeLine.isNotEmpty ? "Animation type(s): $typeLine. Generate a professional animation of this type.\n\n" : ""}User asked for: "$trimmedDesc".\n\nDetailed brief:\n\n$briefForSchema\n\nREBUILD INSTRUCTIONS (apply these): $rebuildInstructions'},
            ],
            context: {'topic': 'exercise_animation_rebuild'},
          );
          final rebuildContent = (rebuildResponse.content ?? '').trim();
          if (rebuildContent.isNotEmpty) {
            final rebuildDecoded = _parseAnimationFromResponse(rebuildContent);
            if (rebuildDecoded is Map<String, dynamic> || rebuildDecoded is Map) {
              final rebuildMap = rebuildDecoded is Map<String, dynamic> ? rebuildDecoded : Map<String, dynamic>.from(rebuildDecoded as Map);
              final rebuildConfig = _buildConfigFromDecoded(rebuildMap);
              if (rebuildConfig.isNotEmpty) {
                animationConfig = repairAnimationConfig(rebuildConfig);
                layers = (animationConfig['schema'] is Map ? (animationConfig['schema'] as Map)['layers'] : null) as List<dynamic>? ?? layers;
                animationType = (rebuildMap['animationType'] as String?) ?? animationType;
              }
            } else if (rebuildDecoded is List && _looksLikeLayers(rebuildDecoded as List)) {
              animationConfig = repairAnimationConfig({'durationMs': 3000, 'schema': {'layers': rebuildDecoded}});
              layers = (animationConfig['schema'] as Map)['layers'] as List<dynamic>;
            }
          }
        } catch (_) {}
      }
      // SAS verification: when we used a structured spec, check that all required elements are present; if not, add missing layers
      if (useStructuredSpec && promptForSchema.length > 30) {
        final requiredElements = _extractRequiredElementsFromStructuredSpec(promptForSchema);
        if (requiredElements.length >= 5) {
          final missing = await _runSpecVerification(requiredElements, animationConfig);
          if (missing != null && missing.trim().isNotEmpty) {
            final repaired = await _runAddMissingLayers(animationConfig, missing, trimmedDesc);
            if ((repaired['schema'] is Map ? (repaired['schema'] as Map)['layers'] : null) is List) {
              animationConfig = repaired;
              layers = (animationConfig['schema'] as Map)['layers'] as List<dynamic>;
            }
          }
        }
      }
      // Ensure at least one layer has motion when user asked for animation
      _ensureSomeMotion(animationConfig);

      // Always return what we generated so the user sees an animation (never fail with "didn't match"—best effort)
      return AnimationAIResult(
        animationType: animationType,
        animationConfig: animationConfig,
        caption: caption ?? description,
        animationDescription: description,
      );
    } on CloudAIException catch (e) {
      return AnimationAIResult(error: e.message);
    } on FormatException catch (_) {
      return AnimationAIResult(error: 'Animation generation failed. Try again.');
    } catch (e) {
      return AnimationAIResult(error: 'Animation generation failed. Try again.');
    }
  }

  /// Multi-turn chat for modifying animation. [conversation] is the full history: [user, assistant, user, ...] including the latest user message. [currentConfig] is the current animation (or the last applied one). If AI returns CLARIFY, result has clarifyMessage set; otherwise returns modified animation or error.
  Future<AnimationAIResult> modifyAnimationChat(
    List<Map<String, String>> conversation,
    Map<String, dynamic> currentAnimationConfig, {
    String? currentCaption,
    String? currentDescription,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return AnimationAIResult(error: 'Must be logged in to use AI');
    }
    if (conversation.isEmpty) {
      return AnimationAIResult(error: 'Conversation cannot be empty');
    }
    try {
      Map<String, dynamic> configCopy;
      try {
        configCopy = jsonDecode(jsonEncode(currentAnimationConfig)) as Map<String, dynamic>;
      } catch (_) {
        return AnimationAIResult(error: 'Could not serialize current animation');
      }
      final schema = configCopy['schema'];
      final layers = schema is Map ? (schema as Map)['layers'] : null;
      if (layers is! List || layers.isEmpty) {
        return AnimationAIResult(error: 'Current animation has no layers to modify.');
      }

      // Preserve original path data so we can restore after AI modification.
      // SVG-converted paths have long d strings; we shorten them for the AI and restore after.
      final originalPaths = <int, String>{};
      final configForAi = jsonDecode(jsonEncode(configCopy)) as Map<String, dynamic>;
      final aiSchema = configForAi['schema'] is Map ? configForAi['schema'] as Map<String, dynamic> : configForAi;
      final aiLayers = aiSchema['layers'] is List ? aiSchema['layers'] as List : [];
      for (int i = 0; i < aiLayers.length; i++) {
        final layer = aiLayers[i];
        if (layer is! Map) continue;
        final d = layer['d'] ?? layer['path'];
        if (d is String && d.length > 60) {
          originalPaths[i] = d;
          // Shorten for AI: keep the type info, mark as preserved
          layer['d'] = '[PATH_$i]';
          layer.remove('path');
        }
        // Strip rawPath flag — AI doesn't need it, we re-add after
        layer.remove('rawPath');
      }

      final currentJson = <String, dynamic>{
        'animationType': 'schema',
        'caption': currentCaption ?? '',
        'animationConfig': configForAi,
      };
      // Get latest user message so we can emphasize what to apply.
      final lastUserIndex = conversation.lastIndexWhere((m) => m['role'] == 'user');
      final latestUserRequest = lastUserIndex >= 0 ? (conversation[lastUserIndex]['content'] ?? '').trim() : '';
      // Build first user message so the AI has FULL CHAT HISTORY, EXACT CURRENT ANIMATION, and a clear APPLY THIS REQUEST.
      final chatBlock = StringBuffer();
      chatBlock.writeln('FULL CHAT HISTORY (for context; user may refer to earlier messages):');
      for (var i = 0; i < conversation.length; i++) {
        final m = conversation[i];
        final role = (m['role'] == 'assistant') ? 'Assistant' : 'User';
        chatBlock.writeln('$role: ${m['content'] ?? ''}');
      }
      chatBlock.writeln();
      chatBlock.writeln('CURRENT ANIMATION (exact state; modify only what the user asked, keep everything else identical):');
      chatBlock.write(jsonEncode(currentJson));
      if (latestUserRequest.isNotEmpty) {
        chatBlock.writeln();
        chatBlock.writeln();
        chatBlock.writeln('APPLY THIS REQUEST (from the last user message above—you must apply this exactly):');
        chatBlock.writeln(latestUserRequest);
      }
      final firstUserContent = chatBlock.toString();
      final retryUserMessage = 'You returned the same animation without applying the user\'s request. That is wrong. You MUST apply the request exactly: "$latestUserRequest". Output the full animation JSON with ONLY that change applied (all other layers unchanged).';
      // For SVG fallback: use caption/description as context so regeneration
      // produces the right subject even when the user's request is vague ("make it better").
      final svgFallbackDesc = [
        if (currentCaption != null && currentCaption.isNotEmpty) currentCaption,
        if (currentDescription != null && currentDescription.isNotEmpty) currentDescription,
        if (latestUserRequest.isNotEmpty) latestUserRequest,
      ].join('. ').trim();

      Map<String, dynamic>? map;
      var animationConfig = <String, dynamic>{};
      String content = '';
      const int maxModifyAttempts = 2;
      for (int attempt = 0; attempt < maxModifyAttempts; attempt++) {
        final messages = <Map<String, String>>[
          {'role': 'system', 'content': _modifyAnimationPrompt},
          {'role': 'user', 'content': firstUserContent},
          if (attempt > 0) {'role': 'user', 'content': retryUserMessage},
        ];
        final response = await _cloud.chat(
          messages: messages,
          context: {'topic': 'exercise_animation_modify'},
        );
        content = (response.content ?? '').trim();
        if (content.isEmpty) return AnimationAIResult(error: 'No response from AI');
        if (content.toUpperCase().startsWith('CLARIFY:')) {
          return AnimationAIResult(clarifyMessage: content.substring(8).trim());
        }
        final decoded = _parseJsonFromResponse(content);
        if (decoded == null) {
          if (attempt < maxModifyAttempts - 1) continue; // retry
          // Fall back to SVG regeneration if JSON parsing fails completely
          try {
            final svgFallback = await _generateViaSvg(svgFallbackDesc.isNotEmpty ? svgFallbackDesc : 'educational animation');
            if (svgFallback != null) return svgFallback;
          } catch (_) {}
          return AnimationAIResult(error: 'Could not parse AI response. Try a simpler request.');
        }
        if (decoded is Map<String, dynamic>) {
          map = decoded;
        } else if (decoded is Map) {
          map = Map<String, dynamic>.from(decoded);
        } else {
          if (attempt < maxModifyAttempts - 1) continue;
          try {
            final svgFallback = await _generateViaSvg(svgFallbackDesc.isNotEmpty ? svgFallbackDesc : 'educational animation');
            if (svgFallback != null) return svgFallback;
          } catch (_) {}
          return AnimationAIResult(error: 'AI response was not valid. Try rephrasing.');
        }
        animationConfig = _buildConfigFromDecoded(map!);
        if (animationConfig.isEmpty) {
          if (attempt < maxModifyAttempts - 1) continue;
          try {
            final svgFallback = await _generateViaSvg(svgFallbackDesc.isNotEmpty ? svgFallbackDesc : 'educational animation');
            if (svgFallback != null) return svgFallback;
          } catch (_) {}
          return AnimationAIResult(error: 'AI response had no layers. Try rephrasing.');
        }
        try {
          animationConfig = repairAnimationConfig(animationConfig);
        } catch (_) {
          try {
            final svgFallback = await _generateViaSvg(svgFallbackDesc.isNotEmpty ? svgFallbackDesc : 'educational animation');
            if (svgFallback != null) return svgFallback;
          } catch (_) {}
          return AnimationAIResult(error: 'Could not repair animation. Try rephrasing.');
        }

        // Restore preserved SVG path data and rawPath flag
        _restorePathData(animationConfig, originalPaths);

        // If user asked for a change but we got back the same animation, retry once with a stern message.
        if (latestUserRequest.isNotEmpty && _animationConfigsIdentical(configCopy, animationConfig)) {
          if (attempt < maxModifyAttempts - 1) {
            continue; // retry
          }
          return AnimationAIResult(
            error: 'The animation wasn\'t changed. Try rephrasing (e.g. "make the eyes blue" or "add a tail") or be more specific.',
          );
        }
        break;
      }
      return AnimationAIResult(
        animationType: (map!['animationType'] as String?) ?? 'schema',
        animationConfig: animationConfig,
        caption: map['caption'] as String? ?? currentCaption ?? '',
        animationDescription: currentDescription,
      );
    } on CloudAIException catch (e) {
      return AnimationAIResult(error: e.message);
    } catch (e) {
      return AnimationAIResult(error: e.toString());
    }
  }

  /// Create animation from a multi-turn chat. Uses the same high-quality pipeline as exercise step animations: expand conversation → detailed brief, generate with professional schema prompt, refine if complex subject with few layers. If the user's request is empty, returns clarifyMessage; otherwise returns generated animation or fallback.
  Future<AnimationAIResult> createAnimationChat(List<Map<String, String>> conversation) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return AnimationAIResult(error: 'Must be logged in to use AI');
    }
    if (conversation.isEmpty) {
      return AnimationAIResult(error: 'Conversation cannot be empty');
    }
    final firstUserContent = conversation.first['content'] ?? '';
    final lastUserMessage = conversation.lastWhere((m) => m['role'] == 'user', orElse: () => {'content': ''})['content'] ?? '';
    if (lastUserMessage.trim().length < 2) {
      return AnimationAIResult(clarifyMessage: 'What would you like the animation to show? Describe the subject (e.g. a person, a dog, a flute) and any colors or motion.');
    }

    // Build effective request from all user messages (for refine check and schema input)
    final effectiveRequest = conversation
        .where((m) => m['role'] == 'user')
        .map((m) => (m['content'] ?? '').trim())
        .where((s) => s.isNotEmpty)
        .join(' ').trim();
    if (effectiveRequest.isEmpty) {
      return AnimationAIResult(clarifyMessage: 'What would you like the animation to show?');
    }

    // === SVG-first pipeline: try generating SVG first for dramatically better quality ===
    try {
      final svgResult = await _generateViaSvg(effectiveRequest);
      if (svgResult != null) return svgResult;
    } catch (_) {}

    // === Fallback: old structured spec / compositional pipeline ===
    String promptForSchema = effectiveRequest;
    bool useStructuredSpecChat = false;
    final useCompositionalChat = _suggestsMultipleElements(effectiveRequest);
    if (useCompositionalChat) {
      try {
        final formattedChat = conversation.map((m) => '${m['role'] == 'user' ? 'User' : 'Assistant'}: ${m['content'] ?? ''}').join('\n');
        final compResponse = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': _expandAnimationPromptCompositional},
            {'role': 'user', 'content': 'Conversation:\n$formattedChat\n\nOutput TYPE, ELEMENTS (each with sub-parts), LAYOUT (how they align), LAYERS (one numbered line per layer, 12+), MOTION. Use the user\'s exact words.'},
          ],
          context: {'topic': 'exercise_animation_expand_chat_compositional'},
        );
        final expanded = (compResponse.content ?? '').trim();
        if (expanded.isNotEmpty && expanded.length > 80 && (_isCompositionalSpec(expanded) || _isStructuredSpec(expanded))) {
          promptForSchema = expanded;
          useStructuredSpecChat = true;
        }
      } catch (_) {}
    }
    if (!useStructuredSpecChat) {
      try {
        final formattedChat = conversation.map((m) => '${m['role'] == 'user' ? 'User' : 'Assistant'}: ${m['content'] ?? ''}').join('\n');
        final expandResponse = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': _expandAnimationPromptStructured},
            {'role': 'user', 'content': 'Conversation:\n$formattedChat\n\nOutput TYPE, then LAYERS: with one numbered line per layer (12+ for character/object, 8+ for math), then MOTION. Use the user\'s exact words for colors and parts.'},
          ],
          context: {'topic': 'exercise_animation_expand_chat'},
        );
        final expanded = (expandResponse.content ?? '').trim();
        if (expanded.isNotEmpty && expanded.length > 50 && _isStructuredSpec(expanded)) {
          promptForSchema = expanded;
          useStructuredSpecChat = true;
        }
      } catch (_) {}
    }
    if (!useStructuredSpecChat) {
      try {
        final formattedChat = conversation.map((m) => '${m['role'] == 'user' ? 'User' : 'Assistant'}: ${m['content'] ?? ''}').join('\n');
        final expandResponse = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': _expandFromConversationPrompt},
            {'role': 'user', 'content': 'Conversation:\n$formattedChat\n\nOutput first line "TYPE: X", then one detailed paragraph (all parts, colors, motion at t=0/0.5/1) for what the user wants.'},
          ],
          context: {'topic': 'exercise_animation_expand_chat_fallback'},
        );
        final expanded = (expandResponse.content ?? '').trim();
        if (expanded.isNotEmpty && expanded.length > 20) promptForSchema = expanded;
      } catch (_) {}
    }

    final requireComplexChat = !_descriptionIsExplicitlySingleShape(effectiveRequest.toLowerCase());
    final (typeLineChat, briefWithoutTypeChat) = _parseTypeFromBrief(promptForSchema);
    var briefForSchemaChat = briefWithoutTypeChat.isNotEmpty ? briefWithoutTypeChat : promptForSchema;
    if (requireComplexChat && briefForSchemaChat.length < 120) {
      final mathHintChat = _briefLooksLikeMath(briefForSchemaChat) || _briefLooksLikeMath(effectiveRequest)
          ? ' You must include: horizontal axis, vertical axis, origin label, axis labels (e.g. 0, 1, -1), the wave/curve, and at least 2–3 text labels. Minimum 8 layers.'
          : ' You must include at least 12 layers: e.g. head, torso, arms, legs, eyes, ears, and other body or object parts. No single dot or single wave.';
      briefForSchemaChat = '$briefForSchemaChat.$mathHintChat';
    }
    final typePrefixChat = typeLineChat.isNotEmpty
        ? 'Animation type(s): $typeLineChat. Generate a professional animation of this type. Implement every element from the brief exactly—no presets, no generic placeholders.\n\n'
        : '';
    final complexityBlockChat = requireComplexChat
        ? 'MANDATORY: Your response must contain at least 12 layers in "layers" (or 8 for pure math). Responses with only 1–3 layers (one dot, one circle, one sine wave) are invalid and will be rejected.\n\n'
        : '';

    // Step 2: Generate; SAS path uses schema-from-spec for one-to-one layer mapping
    const int maxAttemptsChat = 4;
    String content = '';
    final systemPromptChat = useStructuredSpecChat
        ? '$_educationalAnimationRole\n$_animationSchemaFromSpecPrompt'
        : '$_educationalAnimationRole\n$_animationSchemaPrompt';
    for (int attempt = 0; attempt < maxAttemptsChat; attempt++) {
      try {
        final retryHintChat = (attempt > 0 && requireComplexChat)
            ? 'Your previous response had too few layers or was a generic preset. Rejected. Output at least 12 layers (or 8 for math). One layer per spec line.\n\n'
            : '';
        final userContentChat = useStructuredSpecChat
            ? (retryHintChat + 'Convert this STRUCTURED SPEC into one JSON animation. One layer per numbered line.\n\nUser asked: "$effectiveRequest"\n\n---\n\n' + promptForSchema)
            : retryHintChat + complexityBlockChat + typePrefixChat + 'User asked for (from conversation): "$effectiveRequest".\n\nDetailed brief to follow:\n\n' + briefForSchemaChat;
        final response = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': systemPromptChat},
            {'role': 'user', 'content': userContentChat},
          ],
          context: {'topic': 'exercise_animation_create'},
        );
        content = (response.content ?? '').trim();
        if (content.isEmpty) continue;
        final decoded = _parseAnimationFromResponse(content);
        if (decoded != null && (decoded is Map || (decoded is List && _looksLikeLayers(decoded as List)))) {
          final layersListChat = _extractLayersFromDecoded(decoded);
          final countChat = layersListChat?.length ?? 0;
          final layerCountOkChat = !requireComplexChat || countChat >= 12 || (countChat >= 8 && _briefLooksLikeMath(briefForSchemaChat));
          final notGenericChat = layersListChat == null || !_isGenericPresetResult(layersListChat, effectiveRequest);
          if (layerCountOkChat && notGenericChat) break;
        }
      } on CloudAIException catch (e) {
        if (attempt == maxAttemptsChat - 1) return AnimationAIResult(error: e.message);
      } catch (e) {
        if (attempt == maxAttemptsChat - 1) return AnimationAIResult(error: e.toString());
      }
    }

    if (content.isEmpty) {
      // Last chance: one more attempt with strict no-generic instruction
      try {
        final lastResponse = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': '$_educationalAnimationRole\n$_animationSchemaPrompt'},
            {'role': 'user', 'content': 'MANDATORY: Generate the animation EXACTLY as described. No generic sine wave, no single dot/circle. User asked for: "$effectiveRequest".\n\nDetailed brief:\n\n$briefForSchemaChat\n\nOutput ONLY valid JSON with at least 12 layers (or 8 for math).'},
          ],
          context: {'topic': 'exercise_animation_create_last'},
        );
        final lastContent = (lastResponse.content ?? '').trim();
        if (lastContent.isNotEmpty) content = lastContent;
      } catch (_) {}
    }
    if (content.isEmpty) {
      // Always give the user an animation: use fallback so they can try again with different words if needed
      final fallbackConfig = repairAnimationConfig(_fallbackMovingAnimation());
      return AnimationAIResult(
        animationType: 'schema',
        animationConfig: fallbackConfig,
        caption: firstUserContent,
        animationDescription: firstUserContent,
      );
    }

    dynamic decoded = _parseAnimationFromResponse(content);
    Map<String, dynamic>? map;
    List<dynamic>? rootLayers;
    if (decoded is Map<String, dynamic>) {
      map = decoded;
    } else if (decoded is Map) {
      map = Map<String, dynamic>.from(decoded);
    } else if (decoded is List && _looksLikeLayers(decoded as List)) {
      rootLayers = decoded as List<dynamic>;
      map = <String, dynamic>{};
    } else {
      return AnimationAIResult(
        error: 'We couldn\'t generate an animation that matches your description. Please try again or add more detail.',
      );
    }

    var animationType = (map!['animationType'] as String?) ?? 'schema';
    var caption = map['caption'] as String?;
    var animationConfig = rootLayers != null
        ? {'durationMs': map['durationMs'] ?? 3000, 'schema': {'layers': rootLayers}}
        : _buildConfigFromDecoded(map);
    if (animationConfig.isEmpty) {
      return AnimationAIResult(
        error: 'We couldn\'t generate an animation that matches your description. Please try again or add more detail.',
      );
    }
    animationConfig = repairAnimationConfig(animationConfig);
    var layers = (animationConfig['schema'] is Map ? (animationConfig['schema'] as Map)['layers'] : null) as List<dynamic>?;
    if (layers == null || layers.isEmpty) {
      return AnimationAIResult(
        error: 'We couldn\'t generate an animation that matches your description. Please try again or add more detail.',
      );
    }

    // Step 3: Always refine when result has fewer than 12 layers unless user explicitly asked for a single shape only
    if (layers.length < 12 && !_descriptionIsExplicitlySingleShape(effectiveRequest.toLowerCase())) {
      try {
        final refineResponse = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': _animationRefinePrompt},
            {'role': 'user', 'content': 'User asked for: "$effectiveRequest". Your previous response had only ${layers.length} layer(s)—too simple. You MUST output at least 12 layers. Include every element from the brief. No single dot, single circle, or single sine wave. Produce a full, complex animation. Output ONLY the JSON object.'},
          ],
          context: {'topic': 'exercise_animation_refine'},
        );
        final refineContent = (refineResponse.content ?? '').trim();
        if (refineContent.isNotEmpty) {
          final refineDecoded = _parseAnimationFromResponse(refineContent);
          if (refineDecoded is Map<String, dynamic> || refineDecoded is Map) {
            final refineMap = refineDecoded is Map<String, dynamic> ? refineDecoded : Map<String, dynamic>.from(refineDecoded as Map);
            final refineConfig = _buildConfigFromDecoded(refineMap);
            if (refineConfig.isNotEmpty) {
              final repaired = repairAnimationConfig(refineConfig);
              final refineLayers = (repaired['schema'] is Map ? (repaired['schema'] as Map)['layers'] : null) as List<dynamic>?;
              if (refineLayers != null && (refineLayers.length > layers.length || refineLayers.length >= 12)) {
                animationConfig = repaired;
                layers = refineLayers;
              }
            }
          } else if (refineDecoded is List && _looksLikeLayers(refineDecoded as List)) {
            final refList = refineDecoded as List;
            if (refList.length > layers.length || refList.length >= 12) {
              animationConfig = repairAnimationConfig({'durationMs': 3000, 'schema': {'layers': refineDecoded}});
              layers = (animationConfig['schema'] as Map)['layers'] as List<dynamic>;
            }
          }
        }
      } catch (_) {
        // Keep first result
      }
    }

    // Step 4: Critic — analyze if animation is good/complex enough; if not, rebuild once with specific instructions
    final rebuildInstructions = await _runAnimationCritic(effectiveRequest, animationConfig);
    if (rebuildInstructions != null && rebuildInstructions.trim().isNotEmpty) {
      try {
        final rebuildResponse = await _cloud.chat(
          messages: [
            {'role': 'system', 'content': '$_educationalAnimationRole\n$_animationSchemaPrompt'},
            {'role': 'user', 'content': '${typePrefixChat}User asked for: "$effectiveRequest".\n\nDetailed brief:\n\n$briefForSchemaChat\n\nREBUILD INSTRUCTIONS (you must apply these to improve quality): $rebuildInstructions'},
          ],
          context: {'topic': 'exercise_animation_rebuild'},
        );
        final rebuildContent = (rebuildResponse.content ?? '').trim();
        if (rebuildContent.isNotEmpty) {
          final rebuildDecoded = _parseAnimationFromResponse(rebuildContent);
          Map<String, dynamic>? rebuildMap;
          List<dynamic>? rebuildRootLayers;
          if (rebuildDecoded is Map<String, dynamic>) {
            rebuildMap = rebuildDecoded;
          } else if (rebuildDecoded is Map) {
            rebuildMap = Map<String, dynamic>.from(rebuildDecoded);
          } else if (rebuildDecoded is List && _looksLikeLayers(rebuildDecoded as List)) {
            rebuildRootLayers = rebuildDecoded as List<dynamic>;
            rebuildMap = <String, dynamic>{};
          }
          if (rebuildMap != null) {
            var rebuiltConfig = rebuildRootLayers != null
                ? {'durationMs': rebuildMap['durationMs'] ?? 3000, 'schema': {'layers': rebuildRootLayers}}
                : _buildConfigFromDecoded(rebuildMap);
            if (rebuiltConfig.isNotEmpty) {
              rebuiltConfig = repairAnimationConfig(rebuiltConfig);
              final rebuiltLayers = (rebuiltConfig['schema'] is Map ? (rebuiltConfig['schema'] as Map)['layers'] : null) as List<dynamic>?;
              if (rebuiltLayers != null && rebuiltLayers.isNotEmpty) {
                animationConfig = rebuiltConfig;
                layers = rebuiltLayers;
                animationType = (rebuildMap['animationType'] as String?) ?? 'schema';
                caption = rebuildMap['caption'] as String?;
              }
            }
          }
        }
      } catch (_) {
        // Keep previous result
      }
    }

    _ensureSomeMotion(animationConfig);

    // Always return what we generated so the user sees an animation (best effort)
    return AnimationAIResult(
      animationType: animationType,
      animationConfig: animationConfig,
      caption: caption ?? firstUserContent,
      animationDescription: firstUserContent,
    );
  }

  /// Runs the critic on the generated animation. Returns null if OK, or the rebuild instruction string if REBUILD.
  /// If the animation has fewer than 12 layers and the request is not explicitly a single shape, returns a forced rebuild instruction without calling the model.
  Future<String?> _runAnimationCritic(String userRequest, Map<String, dynamic> animationConfig) async {
    final schema = animationConfig['schema'];
    final layers = schema is Map ? (schema as Map)['layers'] : null;
    final layerCount = layers is List ? layers.length : 0;
    if (layerCount < 12 && !_descriptionIsExplicitlySingleShape(userRequest.toLowerCase())) {
      return 'The animation has only $layerCount layer(s). You MUST output at least 12 layers. Add every element from the user\'s brief: body parts, objects, axes, labels, curves, waves, etc. No single dot, single circle, or single sine wave. Produce a full, complex, recognizable animation.';
    }
    if (layerCount >= 12 && !_briefLooksLikeMath(userRequest)) {
      int keyframeLayers = 0;
      for (final layer in layers as List<dynamic>) {
        if (layer is Map && layer['keyframes'] is List && (layer['keyframes'] as List).isNotEmpty && layer['loop'] == true) keyframeLayers++;
      }
      if (keyframeLayers < 6) {
        return 'The animation has enough layers but too few moving parts. Add keyframes with t=0, 0.25, 0.5, 0.75, 1 and rotation in degrees (and "ease":"easeInOut") on at least 6 layers—e.g. legs, arms, tail, or other parts that should move. No static character; make it a proper animation.';
      }
    }
    try {
      final configJson = jsonEncode(animationConfig);
      final response = await _cloud.chat(
        messages: [
          {'role': 'system', 'content': _animationCriticPrompt},
          {'role': 'user', 'content': 'User request: "$userRequest"\n\nGenerated animation (JSON):\n$configJson'},
        ],
        context: {'topic': 'exercise_animation_critic'},
      );
      final content = (response.content ?? '').trim().toUpperCase();
      if (content.startsWith('REBUILD:')) {
        final full = (response.content ?? '').trim();
        final idx = full.toUpperCase().indexOf('REBUILD:');
        return full.substring(idx + 8).trim();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Extract required element names from a structured spec (lines like "1. head: ..." -> ["head"]). Used for verification.
  static List<String> _extractRequiredElementsFromStructuredSpec(String spec) {
    final list = <String>[];
    for (final line in spec.split('\n')) {
      final match = RegExp(r'^\s*\d+\.\s*([^:]+):').firstMatch(line.trim());
      if (match != null) {
        final name = match.group(1)?.trim() ?? '';
        if (name.isNotEmpty && name.length < 50) list.add(name);
      }
    }
    return list;
  }

  /// Run spec verification: required elements vs generated config. Returns null if OK, or the missing-elements text for add-missing pass.
  Future<String?> _runSpecVerification(List<String> requiredElements, Map<String, dynamic> animationConfig) async {
    if (requiredElements.isEmpty) return null;
    try {
      final configJson = jsonEncode(animationConfig);
      final requiredStr = requiredElements.take(25).join(', ');
      final response = await _cloud.chat(
        messages: [
          {'role': 'system', 'content': _specVerificationPrompt},
          {'role': 'user', 'content': 'REQUIRED ELEMENTS (must all appear in the animation): $requiredStr\n\nGenerated animation JSON:\n$configJson'},
        ],
        context: {'topic': 'exercise_animation_verify'},
      );
      final content = (response.content ?? '').trim().toUpperCase();
      if (content.startsWith('MISSING:')) {
        final full = (response.content ?? '').trim();
        final idx = full.toUpperCase().indexOf('MISSING:');
        return full.substring(idx + 8).trim();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Add missing layers to the animation so it matches the spec. Returns repaired config or original on failure.
  Future<Map<String, dynamic>> _runAddMissingLayers(Map<String, dynamic> currentConfig, String missingDescription, String userDescription) async {
    try {
      final configJson = jsonEncode(currentConfig);
      final response = await _cloud.chat(
        messages: [
          {'role': 'system', 'content': _modifyAnimationPrompt},
          {'role': 'user', 'content': 'Current animation JSON:\n$configJson\n\nUser originally asked for: "$userDescription".\n\nApply this request: ADD these missing elements so the animation is complete and recognizable: $missingDescription. Output the FULL animation JSON with all existing layers plus the new layers. No other changes.'},
        ],
        context: {'topic': 'exercise_animation_add_missing'},
      );
      final content = (response.content ?? '').trim();
      if (content.toUpperCase().startsWith('CLARIFY:')) return currentConfig;
      final decoded = _parseJsonFromResponse(content);
      if (decoded is Map) {
        final built = _buildConfigFromDecoded(Map<String, dynamic>.from(decoded));
        if (built.isNotEmpty) return repairAnimationConfig(built);
      }
    } catch (_) {}
    return currentConfig;
  }

  /// Modify the current animation with a short change request (e.g. "change the flute to brown"). Keeps the same animation and applies only the requested changes.
  Future<AnimationAIResult> modifyAnimationFromDescription(
    String modificationRequest,
    Map<String, dynamic> currentAnimationConfig, {
    String? currentCaption,
    String? currentDescription,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return AnimationAIResult(error: 'Must be logged in to use AI');
    }
    try {
      // Ensure config is JSON-serializable (deep copy via JSON round-trip)
      Map<String, dynamic> configCopy;
      try {
        configCopy = jsonDecode(jsonEncode(currentAnimationConfig)) as Map<String, dynamic>;
      } catch (_) {
        return AnimationAIResult(error: 'Could not serialize current animation');
      }
      final schema = configCopy['schema'];
      final layers = schema is Map ? (schema as Map)['layers'] : null;
      if (layers is! List || layers.isEmpty) {
        return AnimationAIResult(error: 'Current animation has no layers to modify. Use "Recreate animation with AI" instead.');
      }
      final currentJson = <String, dynamic>{
        'animationType': 'schema',
        'caption': currentCaption ?? '',
        'animationConfig': configCopy,
      };
      final userMessage = 'Current animation (JSON):\n${jsonEncode(currentJson)}\n\nRequested change: $modificationRequest';
      final response = await _cloud.chat(
        messages: [
          {'role': 'system', 'content': _modifyAnimationPrompt},
          {'role': 'user', 'content': userMessage},
        ],
        context: {'topic': 'exercise_animation_modify'},
      );
      final content = (response.content ?? '').trim();
      if (content.isEmpty) {
        return AnimationAIResult(error: 'No response from AI');
      }
      if (content.toUpperCase().startsWith('CLARIFY:')) {
        return AnimationAIResult(clarifyMessage: content.substring(8).trim());
      }
      final decoded = _parseJsonFromResponse(content);
      if (decoded == null) {
        return AnimationAIResult(error: 'Could not parse AI response as JSON. Try again or use Recreate animation with AI.');
      }
      Map<String, dynamic>? map;
      if (decoded is Map<String, dynamic>) {
        map = decoded;
      } else if (decoded is Map) {
        map = Map<String, dynamic>.from(decoded);
      } else {
        return AnimationAIResult(error: 'AI response was not a JSON object');
      }
      final animationType = (map['animationType'] as String?) ?? 'schema';
      final caption = map['caption'] as String?;
      var animationConfig = _buildConfigFromDecoded(map);
      if (animationConfig.isEmpty) {
        return AnimationAIResult(error: 'AI response had no animation layers');
      }
      try {
        animationConfig = repairAnimationConfig(animationConfig);
      } catch (_) {
        try {
          animationConfig = repairAnimationConfig(Map<String, dynamic>.from(animationConfig));
        } catch (_) {
          return AnimationAIResult(error: 'Could not repair animation config');
        }
      }
      return AnimationAIResult(
        animationType: animationType,
        animationConfig: animationConfig,
        caption: caption ?? currentCaption ?? '',
        animationDescription: currentDescription,
      );
    } on CloudAIException catch (e) {
      return AnimationAIResult(error: e.message);
    } catch (e) {
      return AnimationAIResult(error: e.toString());
    }
  }

  static const String _modifyExercisePrompt = r'''
You are an exercise editor for STEAMflow. The user will give you the current exercise as JSON and a modification request. You can either apply the change and return the exercise as JSON, or ask for clarification.

If you need more information (e.g. which step, what to add, unclear request), reply with exactly:
CLARIFY:
Your question or message here. Ask one short question so the user can answer in the chat.

Otherwise, apply ONLY what they ask and return the full exercise as a single valid JSON object.

STRICT JSON OUTPUT (when not clarifying): Your entire reply must be exactly one valid JSON object. No text before or after. No markdown, no code block. Start with { and end with }. Use double quotes. No trailing commas.

Examples of requests: "make it more understandable", "simplify the first explanation", "add an animation after step 2", "add a quiz at the end", "make the title shorter", "remove step 3".

RULES
- Preserve these fields exactly from the original: id, creatorId, createdAt, updatedAt. Do not change them.
- Step "type" must be exactly one of (lowercase): "explanation", "animation", "distance_task", "sound_task", "hold_task", "sequence_task", "tone_target_game", "coordinate_target", "single_axis_target", "quiz", "matching", "fill_blanks", "true_false", "ordering", "info_card", "free_response", "calculation", "sort_categories".
- Steps that have animation (explanation or animation steps) may have "animationConfig": {} in the input; leave it as {} in your output. Do not generate or paste animation data (no layers). The app will keep existing animations when you leave animationConfig empty.
- Each step: "id" (string), "order" (0-based integer), "type", and type-specific fields. explanation: content, imageUrls?, animationDescription?, animationType?, animationConfig?. animation: caption, animationDescription, animationType, animationConfig. distance_task/sound_task: instructions, taskType?, successCondition, targetValueCm?, rangeMinCm?, rangeMaxCm?, targetFrequencyHz?, successMessage?. quiz: question, options: [{text, isCorrect}].
- Only add, remove, or edit steps/content as the user requested. Keep everything else unchanged.
- Return the same JSON structure you received, with only the requested modifications. Use compact JSON to avoid truncation.
''';

  /// Build a compact exercise map for the AI (animationConfig replaced with {} to keep payload small so the model can return valid JSON).
  Map<String, dynamic> _exerciseToCompactMap(CustomExercise exercise) {
    final full = exercise.toMap();
    final steps = full['steps'] as List<dynamic>? ?? [];
    final compactSteps = <Map<String, dynamic>>[];
    for (final s in steps) {
      final step = Map<String, dynamic>.from(s as Map);
      if (step['animationConfig'] != null && step['animationConfig'] is Map) {
        final anim = step['animationConfig'] as Map;
        if (anim.isNotEmpty) step['animationConfig'] = <String, dynamic>{}; // omit huge layer data
      }
      compactSteps.add(step);
    }
    return <String, dynamic>{
      'id': full['id'],
      'creatorId': full['creatorId'],
      'title': full['title'],
      'description': full['description'],
      'targetGradeMin': full['targetGradeMin'],
      'targetGradeMax': full['targetGradeMax'],
      'steps': compactSteps,
      'tags': full['tags'],
      'isPublished': full['isPublished'],
      'createdAt': full['createdAt'],
      'updatedAt': full['updatedAt'],
    };
  }

  static bool _stepHasAnimationLayers(ExerciseStep step) {
    final config = step is ExplanationStep
        ? (step as ExplanationStep).animationConfig
        : step is AnimationStep
            ? (step as AnimationStep).animationConfig
            : null;
    if (config == null || config.isEmpty || config['schema'] is! Map) return false;
    final layers = (config['schema'] as Map)['layers'];
    return layers is List && layers.isNotEmpty;
  }

  /// Merge original animation config/type/description/conversationId back so we never lose animations when modifying exercise with AI. Preserves original step ids when matching by index so conversation history still loads.
  CustomExercise _mergeAnimationConfigsBack(CustomExercise original, CustomExercise modified) {
    final steps = <ExerciseStep>[];
    final origById = {for (final s in original.steps) s.id: s};
    for (var i = 0; i < modified.steps.length; i++) {
      final modStep = modified.steps[i];
      final origByIndex = i < original.steps.length ? original.steps[i] : null;
      final origStep = origById[modStep.id] ?? origByIndex;
      if (origStep == null) {
        steps.add(modStep);
        continue;
      }
      if (origStep is ExplanationStep && modStep is ExplanationStep) {
        final origHasLayers = _stepHasAnimationLayers(origStep);
        final modHasLayers = _stepHasAnimationLayers(modStep);
        if (origHasLayers && !modHasLayers) {
          steps.add(modStep.copyWith(
            id: origStep.id,
            animationConfig: origStep.animationConfig,
            animationType: origStep.animationType,
            animationDescription: origStep.animationDescription,
            animationConversationId: origStep.animationConversationId,
          ));
          continue;
        }
      } else if (origStep is AnimationStep && modStep is AnimationStep) {
        final origHasLayers = _stepHasAnimationLayers(origStep);
        final modHasLayers = _stepHasAnimationLayers(modStep);
        if (origHasLayers && !modHasLayers) {
          steps.add(modStep.copyWith(
            id: origStep.id,
            animationConfig: origStep.animationConfig,
            animationType: origStep.animationType,
            animationDescription: origStep.animationDescription,
            animationConversationId: origStep.animationConversationId,
          ));
          continue;
        }
      }
      steps.add(modStep);
    }
    return modified.copyWith(steps: steps);
  }

  /// Modify the whole exercise with a natural-language request (e.g. "make first explanation simpler", "add animation after step 2"). Returns the modified exercise or an error.
  Future<ModifyExerciseResult> modifyExerciseWithAI(String request, CustomExercise exercise) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return ModifyExerciseResult(error: 'Must be logged in to use AI');
    }
    try {
      final exerciseMap = _exerciseToCompactMap(exercise);
      final userMessage = 'Current exercise (JSON):\n${jsonEncode(exerciseMap)}\n\nModification request: $request';
      final response = await _cloud.chat(
        messages: [
          {'role': 'system', 'content': _modifyExercisePrompt},
          {'role': 'user', 'content': userMessage},
        ],
        context: {'topic': 'exercise_modify'},
      );
      final content = (response.content ?? '').trim();
      if (content.isEmpty) return ModifyExerciseResult(error: 'No response from AI');
      if (content.toUpperCase().startsWith('CLARIFY:')) {
        return ModifyExerciseResult(clarifyMessage: content.substring(8).trim());
      }
      final decoded = _parseJsonFromResponse(content);
      if (decoded == null) {
        return ModifyExerciseResult(error: 'Could not parse AI response as JSON. Try again.');
      }
      if (decoded is! Map) return ModifyExerciseResult(error: 'AI response was not a JSON object');
      final map = Map<String, dynamic>.from(decoded as Map);
      map['id'] = exercise.id;
      map['creatorId'] = exercise.creatorId;
      map['createdAt'] = exercise.createdAt.toIso8601String();
      map['updatedAt'] = DateTime.now().toIso8601String();
      // Normalize step types (AI may return "Explanation" or "animation") and ensure ids/order
      final stepsList = map['steps'] as List<dynamic>? ?? [];
      for (var i = 0; i < stepsList.length; i++) {
        final step = stepsList[i];
        if (step is Map) {
          final stepMap = Map<String, dynamic>.from(step as Map);
          final t = stepMap['type'] as String?;
          stepMap['type'] = (t ?? 'explanation').toLowerCase().replaceAll(' ', '_');
          stepMap['order'] = i;
          if (stepMap['id'] == null || (stepMap['id'] as String).isEmpty) {
            stepMap['id'] = 'step-$i-${_uuid.v4().substring(0, 8)}';
          }
          stepsList[i] = stepMap;
        }
      }
      map['steps'] = stepsList;
      CustomExercise modified;
      try {
        modified = CustomExercise.fromMap(map);
      } catch (e) {
        return ModifyExerciseResult(error: 'Invalid exercise structure from AI. Try again.');
      }
      modified = _mergeAnimationConfigsBack(exercise, modified);
      return ModifyExerciseResult(exercise: modified);
    } on CloudAIException catch (e) {
      return ModifyExerciseResult(error: e.message);
    } catch (e) {
      return ModifyExerciseResult(error: e.toString());
    }
  }

  /// Multi-turn chat for modifying the whole exercise. [conversation] is the full history: [user, assistant, user, ...] including the latest user message. Returns either clarifyMessage (ask user) or modified exercise or error.
  Future<ModifyExerciseResult> modifyExerciseChat(
    List<Map<String, String>> conversation,
    CustomExercise exercise,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return ModifyExerciseResult(error: 'Must be logged in to use AI');
    }
    if (conversation.isEmpty) {
      return ModifyExerciseResult(error: 'Conversation cannot be empty');
    }
    try {
      final exerciseMap = _exerciseToCompactMap(exercise);
      final firstUserContent = 'Current exercise (JSON):\n${jsonEncode(exerciseMap)}\n\nUser: ${conversation.first['content'] ?? ''}';
      final messages = <Map<String, String>>[
        {'role': 'system', 'content': _modifyExercisePrompt},
        {'role': 'user', 'content': firstUserContent},
      ];
      for (var i = 1; i < conversation.length; i++) {
        final m = conversation[i];
        final role = m['role'] == 'assistant' ? 'assistant' : 'user';
        messages.add({'role': role, 'content': m['content'] ?? ''});
      }
      final response = await _cloud.chat(
        messages: messages,
        context: {'topic': 'exercise_modify'},
      );
      final content = (response.content ?? '').trim();
      if (content.isEmpty) return ModifyExerciseResult(error: 'No response from AI');
      if (content.toUpperCase().startsWith('CLARIFY:')) {
        return ModifyExerciseResult(clarifyMessage: content.substring(8).trim());
      }
      final decoded = _parseJsonFromResponse(content);
      if (decoded == null) {
        return ModifyExerciseResult(error: 'Could not parse AI response as JSON. Try again.');
      }
      if (decoded is! Map) return ModifyExerciseResult(error: 'AI response was not a JSON object');
      final map = Map<String, dynamic>.from(decoded as Map);
      map['id'] = exercise.id;
      map['creatorId'] = exercise.creatorId;
      map['createdAt'] = exercise.createdAt.toIso8601String();
      map['updatedAt'] = DateTime.now().toIso8601String();
      final stepsList = map['steps'] as List<dynamic>? ?? [];
      for (var i = 0; i < stepsList.length; i++) {
        final step = stepsList[i];
        if (step is Map) {
          final stepMap = Map<String, dynamic>.from(step as Map);
          final t = stepMap['type'] as String?;
          stepMap['type'] = (t ?? 'explanation').toLowerCase().replaceAll(' ', '_');
          stepMap['order'] = i;
          if (stepMap['id'] == null || (stepMap['id'] as String).isEmpty) {
            stepMap['id'] = 'step-$i-${_uuid.v4().substring(0, 8)}';
          }
          stepsList[i] = stepMap;
        }
      }
      map['steps'] = stepsList;
      CustomExercise modified;
      try {
        modified = CustomExercise.fromMap(map);
      } catch (e) {
        return ModifyExerciseResult(error: 'Invalid exercise structure from AI. Try again.');
      }
      modified = _mergeAnimationConfigsBack(exercise, modified);
      return ModifyExerciseResult(exercise: modified);
    } on CloudAIException catch (e) {
      return ModifyExerciseResult(error: e.message);
    } catch (e) {
      return ModifyExerciseResult(error: e.toString());
    }
  }

  static Map<String, dynamic> _deepCopyMap(Map<String, dynamic> source) {
    final out = <String, dynamic>{};
    for (final e in source.entries) {
      if (e.value is Map) {
        out[e.key] = _deepCopyMap(Map<String, dynamic>.from(e.value as Map));
      } else if (e.value is List) {
        out[e.key] = (e.value as List).map((item) {
          if (item is Map) return _deepCopyMap(Map<String, dynamic>.from(item));
          return item;
        }).toList();
      } else {
        out[e.key] = e.value;
      }
    }
    return out;
  }
}

class AnimationAIResult {
  final String? animationType;
  final Map<String, dynamic>? animationConfig;
  final String? caption;
  final String? animationDescription;
  final String? error;
  /// When set, the AI is asking for clarification; show this message and let the user reply (multi-turn chat).
  final String? clarifyMessage;

  AnimationAIResult({
    this.animationType,
    this.animationConfig,
    this.caption,
    this.animationDescription,
    this.error,
    this.clarifyMessage,
  });
}

/// Result of exercise-level "Modify with AI".
class ModifyExerciseResult {
  final CustomExercise? exercise;
  final String? error;
  /// When set, the AI is asking for clarification; show this message and let the user reply (multi-turn chat).
  final String? clarifyMessage;

  ModifyExerciseResult({this.exercise, this.error, this.clarifyMessage});
}

class ExerciseAIResult {
  final CustomExercise? exercise;
  final String? clarifyMessage;
  final String? error;

  ExerciseAIResult({this.exercise, this.clarifyMessage, this.error});
}
