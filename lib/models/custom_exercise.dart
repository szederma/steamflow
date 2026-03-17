// lib/models/custom_exercise.dart
// Data model for user-created custom exercises (block-based lesson builder).

/// How the exercise language is determined at runtime.
enum ExerciseLanguageMode {
  /// Show the exercise in the student's own preferred language (from their profile).
  userPreferred,

  /// Always show the exercise in the specific language chosen by the teacher.
  fixed,
}

/// Type of a step in a custom exercise.
enum ExerciseStepType {
  explanation,
  animation,
  distanceTask,
  soundTask,
  holdTask,
  sequenceTask,
  quiz,
  matching,
  fillBlanks,
  trueFalse,
  ordering,
  infoCard,
  freeResponse,
  calculation,
  sortCategories,
  toneTargetGame,
  /// Maths with device: hit (x,y) on coordinate system (left sensor = Y, right = X).
  coordinateTarget,
  /// Maths with device: reach a target value on one axis (X or Y).
  singleAxisTarget,
}

/// How the target is defined for a tone target game challenge.
enum ToneTargetKind {
  single,
  range,
  tonePlusMinusOne,
}

/// One challenge in a tone target game: instruction + target (single tone, range, or ±1).
class ToneTargetChallenge {
  const ToneTargetChallenge({
    this.instruction = '',
    this.kind = ToneTargetKind.single,
    this.toneSingle,
    this.toneRangeMin,
    this.toneRangeMax,
    this.toneCenter,
  });

  final String instruction;
  final ToneTargetKind kind;
  final String? toneSingle;
  final String? toneRangeMin;
  final String? toneRangeMax;
  final String? toneCenter;

  Map<String, dynamic> toMap() => {
        'instruction': instruction,
        'kind': kind.name,
        'toneSingle': toneSingle,
        'toneRangeMin': toneRangeMin,
        'toneRangeMax': toneRangeMax,
        'toneCenter': toneCenter,
      };

  factory ToneTargetChallenge.fromMap(Map<String, dynamic> map) {
    ToneTargetKind k = ToneTargetKind.single;
    if (map['kind'] == 'range') k = ToneTargetKind.range;
    if (map['kind'] == 'tonePlusMinusOne') k = ToneTargetKind.tonePlusMinusOne;
    return ToneTargetChallenge(
      instruction: (map['instruction'] as String?) ?? '',
      kind: k,
      toneSingle: map['toneSingle'] as String?,
      toneRangeMin: map['toneRangeMin'] as String?,
      toneRangeMax: map['toneRangeMax'] as String?,
      toneCenter: map['toneCenter'] as String?,
    );
  }

  ToneTargetChallenge copyWith({
    String? instruction,
    ToneTargetKind? kind,
    String? toneSingle,
    String? toneRangeMin,
    String? toneRangeMax,
    String? toneCenter,
  }) =>
      ToneTargetChallenge(
        instruction: instruction ?? this.instruction,
        kind: kind ?? this.kind,
        toneSingle: toneSingle ?? this.toneSingle,
        toneRangeMin: toneRangeMin ?? this.toneRangeMin,
        toneRangeMax: toneRangeMax ?? this.toneRangeMax,
        toneCenter: toneCenter ?? this.toneCenter,
      );
}

enum ToneTargetCompletionMode { all, count }

/// Step: play target tones on STEAMflow device; one or more tries per target, random order, complete all or N.
class ToneTargetGameStep extends ExerciseStep {
  const ToneTargetGameStep({
    required super.id,
    required super.order,
    this.instructions = '',
    this.challenges = const [],
    this.triesPerTarget = 1,
    this.completionMode = ToneTargetCompletionMode.all,
    this.completionCount = 3,
    this.shuffleChallenges = true,
    this.successMessage,
  }) : super(type: ExerciseStepType.toneTargetGame);

  final String instructions;
  final List<ToneTargetChallenge> challenges;
  final int triesPerTarget;
  final ToneTargetCompletionMode completionMode;
  final int completionCount;
  final bool shuffleChallenges;
  final String? successMessage;

  @override
  Map<String, dynamic> toMap() => {
        'id': id,
        'order': order,
        'type': 'tone_target_game',
        'instructions': instructions,
        'challenges': challenges.map((c) => c.toMap()).toList(),
        'triesPerTarget': triesPerTarget,
        'completionMode': completionMode.name,
        'completionCount': completionCount,
        'shuffleChallenges': shuffleChallenges,
        'successMessage': successMessage,
      };

  factory ToneTargetGameStep.fromMap(Map<String, dynamic> map) {
    final list = map['challenges'];
    return ToneTargetGameStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      instructions: (map['instructions'] as String?) ?? '',
      challenges: list is List
          ? (list).map((e) => ToneTargetChallenge.fromMap(Map<String, dynamic>.from(e as Map))).toList()
          : [],
      triesPerTarget: (map['triesPerTarget'] as num?)?.toInt() ?? 1,
      completionMode: _parseCompletionMode(map['completionMode']),
      completionCount: (map['completionCount'] as num?)?.toInt() ?? 3,
      shuffleChallenges: (map['shuffleChallenges'] as bool?) ?? true,
      successMessage: map['successMessage'] as String?,
    );
  }

  static ToneTargetCompletionMode _parseCompletionMode(dynamic v) {
    if (v == 'count') return ToneTargetCompletionMode.count;
    return ToneTargetCompletionMode.all;
  }

  @override
  ToneTargetGameStep copyWithOrder(int order) => ToneTargetGameStep(
        id: id,
        order: order,
        instructions: instructions,
        challenges: challenges,
        triesPerTarget: triesPerTarget,
        completionMode: completionMode,
        completionCount: completionCount,
        shuffleChallenges: shuffleChallenges,
        successMessage: successMessage,
      );

  ToneTargetGameStep copyWith({
    String? id,
    int? order,
    String? instructions,
    List<ToneTargetChallenge>? challenges,
    int? triesPerTarget,
    ToneTargetCompletionMode? completionMode,
    int? completionCount,
    bool? shuffleChallenges,
    String? successMessage,
  }) =>
      ToneTargetGameStep(
        id: id ?? this.id,
        order: order ?? this.order,
        instructions: instructions ?? this.instructions,
        challenges: challenges ?? this.challenges,
        triesPerTarget: triesPerTarget ?? this.triesPerTarget,
        completionMode: completionMode ?? this.completionMode,
        completionCount: completionCount ?? this.completionCount,
        shuffleChallenges: shuffleChallenges ?? this.shuffleChallenges,
        successMessage: successMessage ?? this.successMessage,
      );
}

/// Which axis is used for single-axis target (left sensor = Y, right = X).
enum DeviceAxis { x, y }

/// How the target point(s) are defined: fixed by teacher or random within range.
enum CoordinateTargetMode { fixed, random }

/// When target is random: any value, whole numbers only, or half-step (0.5) granularity.
enum CoordinateRandomStyle { any, wholeNumbers, halfSteps }

/// A single (x, y) point for coordinate target steps.
class CoordinatePoint {
  const CoordinatePoint({this.x = 0, this.y = 0});
  final double x;
  final double y;
  Map<String, dynamic> toMap() => {'x': x, 'y': y};
  factory CoordinatePoint.fromMap(Map<String, dynamic> map) => CoordinatePoint(
        x: (map['x'] as num?)?.toDouble() ?? 0,
        y: (map['y'] as num?)?.toDouble() ?? 0,
      );
}

/// Step: hit a point (x, y) on a coordinate system using STEAMflow (left = Y, right = X).
/// Axis bounds are teacher-set; cm→coord mapping uses user's device config at runtime.
class CoordinateTargetStep extends ExerciseStep {
  const CoordinateTargetStep({
    required super.id,
    required super.order,
    this.instructions = '',
    this.xMin = 0,
    this.xMax = 10,
    this.yMin = 0,
    this.yMax = 10,
    this.targetX = 5,
    this.targetY = 5,
    this.tolerance = 0.5,
    this.showTargetPoint = true,
    this.holdDurationSeconds = 2.0,
    this.targetMode = CoordinateTargetMode.fixed,
    this.numberOfTargets = 1,
    this.targetPoints = const [],
    this.randomStyle = CoordinateRandomStyle.wholeNumbers,
    this.successMessage,
  }) : super(type: ExerciseStepType.coordinateTarget);

  final String instructions;
  final double xMin;
  final double xMax;
  final double yMin;
  final double yMax;
  final double targetX;
  final double targetY;
  /// How close (in coordinate units) the student must get to count as success.
  final double tolerance;
  /// Whether to show the target point on the coordinate system.
  final bool showTargetPoint;
  /// Seconds the student must hold position at the target to confirm (only then marked correct).
  final double holdDurationSeconds;
  /// Fixed = teacher-defined point(s); random = generated within axis range.
  final CoordinateTargetMode targetMode;
  /// How many points the student must complete (1 or more).
  final int numberOfTargets;
  /// For fixed mode with multiple targets: list of (x,y). For single fixed, use targetX/targetY if empty.
  final List<CoordinatePoint> targetPoints;
  /// When targetMode is random: any decimal, whole numbers only, or 0.5 steps.
  final CoordinateRandomStyle randomStyle;
  final String? successMessage;

  @override
  Map<String, dynamic> toMap() => {
        'id': id,
        'order': order,
        'type': 'coordinate_target',
        'instructions': instructions,
        'xMin': xMin,
        'xMax': xMax,
        'yMin': yMin,
        'yMax': yMax,
        'targetX': targetX,
        'targetY': targetY,
        'tolerance': tolerance,
        'showTargetPoint': showTargetPoint,
        'holdDurationSeconds': holdDurationSeconds,
        'targetMode': targetMode.name,
        'numberOfTargets': numberOfTargets,
        'targetPoints': targetPoints.map((p) => p.toMap()).toList(),
        'randomStyle': randomStyle.name,
        'successMessage': successMessage,
      };

  factory CoordinateTargetStep.fromMap(Map<String, dynamic> map) {
    CoordinateTargetMode mode = CoordinateTargetMode.fixed;
    if (map['targetMode'] == 'random') mode = CoordinateTargetMode.random;
    CoordinateRandomStyle rStyle = CoordinateRandomStyle.wholeNumbers;
    if (map['randomStyle'] == 'any') rStyle = CoordinateRandomStyle.any;
    if (map['randomStyle'] == 'halfSteps') rStyle = CoordinateRandomStyle.halfSteps;
    final ptsRaw = map['targetPoints'];
    final targetPoints = ptsRaw is List
        ? (ptsRaw).map((e) => CoordinatePoint.fromMap(Map<String, dynamic>.from(e as Map))).toList()
        : <CoordinatePoint>[];
    return CoordinateTargetStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      instructions: (map['instructions'] as String?) ?? '',
      xMin: (map['xMin'] as num?)?.toDouble() ?? 0,
      xMax: (map['xMax'] as num?)?.toDouble() ?? 10,
      yMin: (map['yMin'] as num?)?.toDouble() ?? 0,
      yMax: (map['yMax'] as num?)?.toDouble() ?? 10,
      targetX: (map['targetX'] as num?)?.toDouble() ?? 5,
      targetY: (map['targetY'] as num?)?.toDouble() ?? 5,
      tolerance: (map['tolerance'] as num?)?.toDouble() ?? 0.5,
      showTargetPoint: (map['showTargetPoint'] as bool?) ?? true,
      holdDurationSeconds: (map['holdDurationSeconds'] as num?)?.toDouble() ?? 2.0,
      targetMode: mode,
      numberOfTargets: (map['numberOfTargets'] as num?)?.toInt() ?? 1,
      targetPoints: targetPoints,
      randomStyle: rStyle,
      successMessage: map['successMessage'] as String?,
    );
  }

  @override
  CoordinateTargetStep copyWithOrder(int order) => CoordinateTargetStep(
        id: id,
        order: order,
        instructions: instructions,
        xMin: xMin,
        xMax: xMax,
        yMin: yMin,
        yMax: yMax,
        targetX: targetX,
        targetY: targetY,
        tolerance: tolerance,
        showTargetPoint: showTargetPoint,
        holdDurationSeconds: holdDurationSeconds,
        targetMode: targetMode,
        numberOfTargets: numberOfTargets,
        targetPoints: targetPoints,
        randomStyle: randomStyle,
        successMessage: successMessage,
      );

  CoordinateTargetStep copyWith({
    String? id,
    int? order,
    String? instructions,
    double? xMin,
    double? xMax,
    double? yMin,
    double? yMax,
    double? targetX,
    double? targetY,
    double? tolerance,
    bool? showTargetPoint,
    double? holdDurationSeconds,
    CoordinateTargetMode? targetMode,
    int? numberOfTargets,
    List<CoordinatePoint>? targetPoints,
    CoordinateRandomStyle? randomStyle,
    String? successMessage,
  }) =>
      CoordinateTargetStep(
        id: id ?? this.id,
        order: order ?? this.order,
        instructions: instructions ?? this.instructions,
        xMin: xMin ?? this.xMin,
        xMax: xMax ?? this.xMax,
        yMin: yMin ?? this.yMin,
        yMax: yMax ?? this.yMax,
        targetX: targetX ?? this.targetX,
        targetY: targetY ?? this.targetY,
        tolerance: tolerance ?? this.tolerance,
        showTargetPoint: showTargetPoint ?? this.showTargetPoint,
        holdDurationSeconds: holdDurationSeconds ?? this.holdDurationSeconds,
        targetMode: targetMode ?? this.targetMode,
        numberOfTargets: numberOfTargets ?? this.numberOfTargets,
        targetPoints: targetPoints ?? this.targetPoints,
        randomStyle: randomStyle ?? this.randomStyle,
        successMessage: successMessage ?? this.successMessage,
      );
}

/// Step: reach a target value on one axis (X or Y) using one sensor.
class SingleAxisTargetStep extends ExerciseStep {
  const SingleAxisTargetStep({
    required super.id,
    required super.order,
    this.instructions = '',
    this.axis = DeviceAxis.x,
    this.axisMin = 0,
    this.axisMax = 10,
    this.targetValue = 5,
    this.tolerance = 0.5,
    this.successMessage,
  }) : super(type: ExerciseStepType.singleAxisTarget);

  final String instructions;
  final DeviceAxis axis;
  final double axisMin;
  final double axisMax;
  final double targetValue;
  final double tolerance;
  final String? successMessage;

  @override
  Map<String, dynamic> toMap() => {
        'id': id,
        'order': order,
        'type': 'single_axis_target',
        'instructions': instructions,
        'axis': axis.name,
        'axisMin': axisMin,
        'axisMax': axisMax,
        'targetValue': targetValue,
        'tolerance': tolerance,
        'successMessage': successMessage,
      };

  factory SingleAxisTargetStep.fromMap(Map<String, dynamic> map) {
    DeviceAxis a = DeviceAxis.x;
    if (map['axis'] == 'y') a = DeviceAxis.y;
    return SingleAxisTargetStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      instructions: (map['instructions'] as String?) ?? '',
      axis: a,
      axisMin: (map['axisMin'] as num?)?.toDouble() ?? 0,
      axisMax: (map['axisMax'] as num?)?.toDouble() ?? 10,
      targetValue: (map['targetValue'] as num?)?.toDouble() ?? 5,
      tolerance: (map['tolerance'] as num?)?.toDouble() ?? 0.5,
      successMessage: map['successMessage'] as String?,
    );
  }

  @override
  SingleAxisTargetStep copyWithOrder(int order) => SingleAxisTargetStep(
        id: id,
        order: order,
        instructions: instructions,
        axis: axis,
        axisMin: axisMin,
        axisMax: axisMax,
        targetValue: targetValue,
        tolerance: tolerance,
        successMessage: successMessage,
      );

  SingleAxisTargetStep copyWith({
    String? id,
    int? order,
    String? instructions,
    DeviceAxis? axis,
    double? axisMin,
    double? axisMax,
    double? targetValue,
    double? tolerance,
    String? successMessage,
  }) =>
      SingleAxisTargetStep(
        id: id ?? this.id,
        order: order ?? this.order,
        instructions: instructions ?? this.instructions,
        axis: axis ?? this.axis,
        axisMin: axisMin ?? this.axisMin,
        axisMax: axisMax ?? this.axisMax,
        targetValue: targetValue ?? this.targetValue,
        tolerance: tolerance ?? this.tolerance,
        successMessage: successMessage ?? this.successMessage,
      );
}

/// Supported animation types for steps (clean, understandable visuals).
enum AnimationType {
  soundWave,
  distanceMeter,
  echoDiagram,
  propagation,
  particles,
  lightning,
  character,
  mapOverlay,
  custom,
  illustration,
}

/// Base class for a single step in a custom exercise.
abstract class ExerciseStep {
  const ExerciseStep({
    required this.id,
    required this.order,
    required this.type,
  });

  final String id;
  final int order;
  final ExerciseStepType type;

  Map<String, dynamic> toMap();
  ExerciseStep copyWithOrder(int order);
}

/// Explanation block: rich text, optional images, optional animation.
class ExplanationStep extends ExerciseStep {
  const ExplanationStep({
    required super.id,
    required super.order,
    this.content = '',
    this.imageUrls = const [],
    this.animationDescription,
    this.animationType,
    this.animationConfig = const {},
    this.animationConversationId,
  }) : super(type: ExerciseStepType.explanation);

  final String content;
  final List<String> imageUrls;
  final String? animationDescription;
  final String? animationType;
  final Map<String, dynamic> animationConfig;
  /// Firestore conversation id for animation chat so history loads when reopening.
  final String? animationConversationId;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'explanation',
      'content': content,
      'imageUrls': List<String>.from(imageUrls),
      'animationDescription': animationDescription,
      'animationType': animationType,
      'animationConfig': Map<String, dynamic>.from(animationConfig),
      if (animationConversationId != null) 'animationConversationId': animationConversationId,
    };
  }

  factory ExplanationStep.fromMap(Map<String, dynamic> map) {
    final config = map['animationConfig'];
    return ExplanationStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      content: (map['content'] as String?) ?? '',
      imageUrls: (map['imageUrls'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      animationDescription: map['animationDescription'] as String?,
      animationType: map['animationType'] as String?,
      animationConfig: config is Map ? Map<String, dynamic>.from(config) : {},
      animationConversationId: map['animationConversationId'] as String?,
    );
  }

  @override
  ExplanationStep copyWithOrder(int order) {
    return ExplanationStep(
      id: id,
      order: order,
      content: content,
      imageUrls: imageUrls,
      animationDescription: animationDescription,
      animationType: animationType,
      animationConfig: animationConfig,
      animationConversationId: animationConversationId,
    );
  }

  ExplanationStep copyWith({
    String? id,
    int? order,
    String? content,
    List<String>? imageUrls,
    String? animationDescription,
    String? animationType,
    Map<String, dynamic>? animationConfig,
    String? animationConversationId,
    bool clearAnimationConversationId = false,
  }) {
    return ExplanationStep(
      id: id ?? this.id,
      order: order ?? this.order,
      content: content ?? this.content,
      imageUrls: imageUrls ?? this.imageUrls,
      animationDescription: animationDescription ?? this.animationDescription,
      animationType: animationType ?? this.animationType,
      animationConfig: animationConfig ?? this.animationConfig,
      animationConversationId: clearAnimationConversationId ? null : (animationConversationId ?? this.animationConversationId),
    );
  }

  bool get hasAnimation =>
      (animationType != null && animationType!.isNotEmpty) ||
      (animationDescription != null && animationDescription!.isNotEmpty);
}

/// Animation-only step: caption + AI-generated animation (type + config).
class AnimationStep extends ExerciseStep {
  const AnimationStep({
    required super.id,
    required super.order,
    this.caption = '',
    this.animationDescription = '',
    this.animationType = 'schema',
    this.animationConfig = const {},
    this.animationConversationId,
  }) : super(type: ExerciseStepType.animation);

  final String caption;
  final String animationDescription;
  final String animationType;
  final Map<String, dynamic> animationConfig;
  /// Firestore conversation id for animation chat so history loads when reopening.
  final String? animationConversationId;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'animation',
      'caption': caption,
      'animationDescription': animationDescription,
      'animationType': animationType,
      'animationConfig': Map<String, dynamic>.from(animationConfig),
      if (animationConversationId != null) 'animationConversationId': animationConversationId,
    };
  }

  factory AnimationStep.fromMap(Map<String, dynamic> map) {
    final config = map['animationConfig'];
    return AnimationStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      caption: (map['caption'] as String?) ?? '',
      animationDescription: (map['animationDescription'] as String?) ?? '',
      animationType: (map['animationType'] as String?) ?? 'schema',
      animationConfig: config is Map ? Map<String, dynamic>.from(config) : {},
      animationConversationId: map['animationConversationId'] as String?,
    );
  }

  @override
  AnimationStep copyWithOrder(int order) {
    return AnimationStep(
      id: id,
      order: order,
      caption: caption,
      animationDescription: animationDescription,
      animationType: animationType,
      animationConfig: animationConfig,
      animationConversationId: animationConversationId,
    );
  }

  AnimationStep copyWith({
    String? id,
    int? order,
    String? caption,
    String? animationDescription,
    String? animationType,
    Map<String, dynamic>? animationConfig,
    String? animationConversationId,
    bool clearAnimationConversationId = false,
  }) {
    return AnimationStep(
      id: id ?? this.id,
      order: order ?? this.order,
      caption: caption ?? this.caption,
      animationDescription: animationDescription ?? this.animationDescription,
      animationType: animationType ?? this.animationType,
      animationConfig: animationConfig ?? this.animationConfig,
      animationConversationId: clearAnimationConversationId ? null : (animationConversationId ?? this.animationConversationId),
    );
  }
}

/// Which sensor hand/side the task applies to.
enum SensorSide {
  left,
  right,
  both,
}

/// Success condition for sensor tasks.
enum SensorSuccessCondition {
  anyReading,
  withinRange,
  exactValue,
}

/// Sensor task: distance, tone match, hold, or sequence using STEAMflow device.
class SensorTaskStep extends ExerciseStep {
  const SensorTaskStep({
    required super.id,
    required super.order,
    this.instructions = '',
    this.taskType = SensorTaskType.distanceReading,
    this.sensorSide = SensorSide.both,
    this.successCondition = SensorSuccessCondition.anyReading,
    this.targetValueCm,
    this.rangeMinCm,
    this.rangeMaxCm,
    this.holdDurationSeconds,
    this.targetFrequencyHz,
    this.targetTone,
    this.targetTones = const [],
    this.successMessage,
  }) : super(
          type: taskType == SensorTaskType.distanceReading
              ? ExerciseStepType.distanceTask
              : taskType == SensorTaskType.toneMatch
                  ? ExerciseStepType.soundTask
                  : taskType == SensorTaskType.holdDistance
                      ? ExerciseStepType.holdTask
                      : ExerciseStepType.sequenceTask,
        );

  final String instructions;
  final SensorTaskType taskType;
  /// Which hand/sensor side the task targets (left, right, or both).
  final SensorSide sensorSide;
  final SensorSuccessCondition successCondition;
  final double? targetValueCm;
  final double? rangeMinCm;
  final double? rangeMaxCm;
  /// For holdDistance: hold hand in range for this many seconds.
  final int? holdDurationSeconds;
  final double? targetFrequencyHz;
  /// For toneMatch: single tone to play (e.g. "C4").
  final String? targetTone;
  /// For toneSequence: tones to play in order (e.g. ["C3", "E3", "G3"]).
  final List<String> targetTones;
  final String? successMessage;

  @override
  Map<String, dynamic> toMap() {
    final typeStr = taskType == SensorTaskType.distanceReading
        ? 'distance_task'
        : taskType == SensorTaskType.toneMatch
            ? 'sound_task'
            : taskType == SensorTaskType.holdDistance
                ? 'hold_task'
                : 'sequence_task';
    return {
      'id': id,
      'order': order,
      'type': typeStr,
      'instructions': instructions,
      'taskType': taskType.name,
      'sensorSide': sensorSide.name,
      'successCondition': successCondition.name,
      'targetValueCm': targetValueCm,
      'rangeMinCm': rangeMinCm,
      'rangeMaxCm': rangeMaxCm,
      'holdDurationSeconds': holdDurationSeconds,
      'targetFrequencyHz': targetFrequencyHz,
      'targetTone': targetTone,
      'targetTones': List<String>.from(targetTones),
      'successMessage': successMessage,
    };
  }

  factory SensorTaskStep.fromMap(Map<String, dynamic> map) {
    final typeStr = (map['type'] as String?) ?? 'distance_task';
    final taskType = typeStr == 'sound_task'
        ? SensorTaskType.toneMatch
        : typeStr == 'hold_task'
            ? SensorTaskType.holdDistance
            : typeStr == 'sequence_task'
                ? SensorTaskType.toneSequence
                : SensorTaskType.distanceReading;
    final tonesRaw = map['targetTones'];
    return SensorTaskStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      instructions: (map['instructions'] as String?) ?? '',
      taskType: taskType,
      sensorSide: _parseSensorSide(map['sensorSide']),
      successCondition: _parseSuccessCondition(map['successCondition']),
      targetValueCm: (map['targetValueCm'] as num?)?.toDouble(),
      rangeMinCm: (map['rangeMinCm'] as num?)?.toDouble(),
      rangeMaxCm: (map['rangeMaxCm'] as num?)?.toDouble(),
      holdDurationSeconds: (map['holdDurationSeconds'] as num?)?.toInt(),
      targetFrequencyHz: (map['targetFrequencyHz'] as num?)?.toDouble(),
      targetTone: map['targetTone'] as String?,
      targetTones: tonesRaw is List
          ? (tonesRaw).map((e) => e.toString()).toList()
          : [],
      successMessage: map['successMessage'] as String?,
    );
  }

  static SensorSide _parseSensorSide(dynamic v) {
    if (v == null) return SensorSide.both;
    if (v is String) {
      return SensorSide.values.firstWhere(
        (e) => e.name == v,
        orElse: () => SensorSide.both,
      );
    }
    return SensorSide.both;
  }

  static SensorSuccessCondition _parseSuccessCondition(dynamic v) {
    if (v == null) return SensorSuccessCondition.anyReading;
    if (v is String) {
      return SensorSuccessCondition.values.firstWhere(
        (e) => e.name == v,
        orElse: () => SensorSuccessCondition.anyReading,
      );
    }
    return SensorSuccessCondition.anyReading;
  }

  @override
  SensorTaskStep copyWithOrder(int order) {
    return SensorTaskStep(
      id: id,
      order: order,
      instructions: instructions,
      taskType: taskType,
      sensorSide: sensorSide,
      successCondition: successCondition,
      targetValueCm: targetValueCm,
      rangeMinCm: rangeMinCm,
      rangeMaxCm: rangeMaxCm,
      holdDurationSeconds: holdDurationSeconds,
      targetFrequencyHz: targetFrequencyHz,
      targetTone: targetTone,
      targetTones: targetTones,
      successMessage: successMessage,
    );
  }

  SensorTaskStep copyWith({
    String? id,
    int? order,
    String? instructions,
    SensorTaskType? taskType,
    SensorSide? sensorSide,
    SensorSuccessCondition? successCondition,
    double? targetValueCm,
    double? rangeMinCm,
    double? rangeMaxCm,
    int? holdDurationSeconds,
    double? targetFrequencyHz,
    String? targetTone,
    List<String>? targetTones,
    String? successMessage,
  }) {
    return SensorTaskStep(
      id: id ?? this.id,
      order: order ?? this.order,
      instructions: instructions ?? this.instructions,
      taskType: taskType ?? this.taskType,
      sensorSide: sensorSide ?? this.sensorSide,
      successCondition: successCondition ?? this.successCondition,
      targetValueCm: targetValueCm ?? this.targetValueCm,
      rangeMinCm: rangeMinCm ?? this.rangeMinCm,
      rangeMaxCm: rangeMaxCm ?? this.rangeMaxCm,
      holdDurationSeconds: holdDurationSeconds ?? this.holdDurationSeconds,
      targetFrequencyHz: targetFrequencyHz ?? this.targetFrequencyHz,
      targetTone: targetTone ?? this.targetTone,
      targetTones: targetTones ?? this.targetTones,
      successMessage: successMessage ?? this.successMessage,
    );
  }
}

enum SensorTaskType {
  distanceReading,
  toneMatch,
  holdDistance,
  toneSequence,
}

/// A single quiz option (answer choice).
class QuizOption {
  const QuizOption({required this.text, this.isCorrect = false});
  final String text;
  final bool isCorrect;

  Map<String, dynamic> toMap() => {'text': text, 'isCorrect': isCorrect};
  factory QuizOption.fromMap(Map<String, dynamic> map) {
    return QuizOption(
      text: (map['text'] as String?) ?? '',
      isCorrect: (map['isCorrect'] as bool?) ?? false,
    );
  }
}

/// Quiz block: multiple choice question.
class QuizStep extends ExerciseStep {
  const QuizStep({
    required super.id,
    required super.order,
    this.question = '',
    this.options = const [],
    this.explanation,
  }) : super(type: ExerciseStepType.quiz);

  final String question;
  final List<QuizOption> options;
  final String? explanation;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'quiz',
      'question': question,
      'options': options.map((o) => o.toMap()).toList(),
      'explanation': explanation,
    };
  }

  factory QuizStep.fromMap(Map<String, dynamic> map) {
    final optionsList = map['options'] as List<dynamic>?;
    return QuizStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      question: (map['question'] as String?) ?? '',
      options: optionsList
              ?.map((e) => QuizOption.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      explanation: map['explanation'] as String?,
    );
  }

  @override
  QuizStep copyWithOrder(int order) {
    return QuizStep(
      id: id,
      order: order,
      question: question,
      options: options,
      explanation: explanation,
    );
  }

  QuizStep copyWith({
    String? id,
    int? order,
    String? question,
    List<QuizOption>? options,
    String? explanation,
  }) {
    return QuizStep(
      id: id ?? this.id,
      order: order ?? this.order,
      question: question ?? this.question,
      options: options ?? this.options,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// A single matching pair for the matching step.
class MatchingPair {
  const MatchingPair({required this.item, required this.category});
  final String item;
  final String category;

  Map<String, dynamic> toMap() => {'item': item, 'category': category};
  factory MatchingPair.fromMap(Map<String, dynamic> map) {
    return MatchingPair(
      item: (map['item'] as String?) ?? '',
      category: (map['category'] as String?) ?? '',
    );
  }
}

/// Matching step: drag items into correct categories.
class MatchingStep extends ExerciseStep {
  const MatchingStep({
    required super.id,
    required super.order,
    this.instructions = '',
    this.pairs = const [],
    this.explanation,
  }) : super(type: ExerciseStepType.matching);

  final String instructions;
  final List<MatchingPair> pairs;
  final String? explanation;

  List<String> get categories =>
      pairs.map((p) => p.category).toSet().toList()..sort();

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'matching',
      'instructions': instructions,
      'pairs': pairs.map((p) => p.toMap()).toList(),
      'explanation': explanation,
    };
  }

  factory MatchingStep.fromMap(Map<String, dynamic> map) {
    final pairsRaw = map['pairs'] as List<dynamic>?;
    return MatchingStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      instructions: (map['instructions'] as String?) ?? '',
      pairs: pairsRaw
              ?.map((e) => MatchingPair.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      explanation: map['explanation'] as String?,
    );
  }

  @override
  MatchingStep copyWithOrder(int order) => MatchingStep(
        id: id, order: order, instructions: instructions,
        pairs: pairs, explanation: explanation,
      );

  MatchingStep copyWith({
    String? id, int? order, String? instructions,
    List<MatchingPair>? pairs, String? explanation,
  }) {
    return MatchingStep(
      id: id ?? this.id,
      order: order ?? this.order,
      instructions: instructions ?? this.instructions,
      pairs: pairs ?? this.pairs,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// Fill-in-the-blanks step: text with `___` gaps for user to complete.
class FillBlanksStep extends ExerciseStep {
  const FillBlanksStep({
    required super.id,
    required super.order,
    this.textWithBlanks = '',
    this.answers = const [],
    this.explanation,
  }) : super(type: ExerciseStepType.fillBlanks);

  /// Text with `___` placeholders (three underscores per blank, in order).
  final String textWithBlanks;
  /// Correct answers in order (one per blank).
  final List<String> answers;
  final String? explanation;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'fill_blanks',
      'textWithBlanks': textWithBlanks,
      'answers': List<String>.from(answers),
      'explanation': explanation,
    };
  }

  factory FillBlanksStep.fromMap(Map<String, dynamic> map) {
    return FillBlanksStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      textWithBlanks: (map['textWithBlanks'] as String?) ?? '',
      answers: (map['answers'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      explanation: map['explanation'] as String?,
    );
  }

  @override
  FillBlanksStep copyWithOrder(int order) => FillBlanksStep(
        id: id, order: order, textWithBlanks: textWithBlanks,
        answers: answers, explanation: explanation,
      );

  FillBlanksStep copyWith({
    String? id, int? order, String? textWithBlanks,
    List<String>? answers, String? explanation,
  }) {
    return FillBlanksStep(
      id: id ?? this.id,
      order: order ?? this.order,
      textWithBlanks: textWithBlanks ?? this.textWithBlanks,
      answers: answers ?? this.answers,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// True/False step: a statement the user marks as true or false.
class TrueFalseStep extends ExerciseStep {
  const TrueFalseStep({
    required super.id,
    required super.order,
    this.statement = '',
    this.isTrue = true,
    this.explanation,
  }) : super(type: ExerciseStepType.trueFalse);

  final String statement;
  final bool isTrue;
  final String? explanation;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'true_false',
      'statement': statement,
      'isTrue': isTrue,
      'explanation': explanation,
    };
  }

  factory TrueFalseStep.fromMap(Map<String, dynamic> map) {
    return TrueFalseStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      statement: (map['statement'] as String?) ?? '',
      isTrue: (map['isTrue'] as bool?) ?? true,
      explanation: map['explanation'] as String?,
    );
  }

  @override
  TrueFalseStep copyWithOrder(int order) => TrueFalseStep(
        id: id, order: order, statement: statement,
        isTrue: isTrue, explanation: explanation,
      );

  TrueFalseStep copyWith({
    String? id, int? order, String? statement,
    bool? isTrue, String? explanation,
  }) {
    return TrueFalseStep(
      id: id ?? this.id,
      order: order ?? this.order,
      statement: statement ?? this.statement,
      isTrue: isTrue ?? this.isTrue,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// Ordering step: put items in the correct sequence.
class OrderingStep extends ExerciseStep {
  const OrderingStep({
    required super.id,
    required super.order,
    this.instructions = '',
    this.correctOrder = const [],
    this.explanation,
  }) : super(type: ExerciseStepType.ordering);

  final String instructions;
  /// Items in correct order. Presented shuffled; user must reorder.
  final List<String> correctOrder;
  final String? explanation;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'ordering',
      'instructions': instructions,
      'correctOrder': List<String>.from(correctOrder),
      'explanation': explanation,
    };
  }

  factory OrderingStep.fromMap(Map<String, dynamic> map) {
    return OrderingStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      instructions: (map['instructions'] as String?) ?? '',
      correctOrder: (map['correctOrder'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      explanation: map['explanation'] as String?,
    );
  }

  @override
  OrderingStep copyWithOrder(int order) => OrderingStep(
        id: id, order: order, instructions: instructions,
        correctOrder: correctOrder, explanation: explanation,
      );

  OrderingStep copyWith({
    String? id, int? order, String? instructions,
    List<String>? correctOrder, String? explanation,
  }) {
    return OrderingStep(
      id: id ?? this.id,
      order: order ?? this.order,
      instructions: instructions ?? this.instructions,
      correctOrder: correctOrder ?? this.correctOrder,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// Style variants for the info card.
enum InfoCardStyle { tip, warning, keyConcept, funFact }

/// Info card step: highlighted key takeaway, tip, or Merksatz.
class InfoCardStep extends ExerciseStep {
  const InfoCardStep({
    required super.id,
    required super.order,
    this.title = '',
    this.content = '',
    this.cardStyle = InfoCardStyle.keyConcept,
  }) : super(type: ExerciseStepType.infoCard);

  final String title;
  final String content;
  final InfoCardStyle cardStyle;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'info_card',
      'title': title,
      'content': content,
      'cardStyle': cardStyle.name,
    };
  }

  factory InfoCardStep.fromMap(Map<String, dynamic> map) {
    return InfoCardStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      title: (map['title'] as String?) ?? '',
      content: (map['content'] as String?) ?? '',
      cardStyle: _parseInfoCardStyle(map['cardStyle']),
    );
  }

  static InfoCardStyle _parseInfoCardStyle(dynamic v) {
    if (v is String) {
      return InfoCardStyle.values.firstWhere(
        (e) => e.name == v,
        orElse: () => InfoCardStyle.keyConcept,
      );
    }
    return InfoCardStyle.keyConcept;
  }

  @override
  InfoCardStep copyWithOrder(int order) => InfoCardStep(
        id: id, order: order, title: title,
        content: content, cardStyle: cardStyle,
      );

  InfoCardStep copyWith({
    String? id, int? order, String? title,
    String? content, InfoCardStyle? cardStyle,
  }) {
    return InfoCardStep(
      id: id ?? this.id,
      order: order ?? this.order,
      title: title ?? this.title,
      content: content ?? this.content,
      cardStyle: cardStyle ?? this.cardStyle,
    );
  }
}

/// Free-response step: student writes answer in own words, AI verifies against
/// teacher-defined criteria.
class FreeResponseStep extends ExerciseStep {
  const FreeResponseStep({
    required super.id,
    required super.order,
    this.prompt = '',
    this.sampleAnswer = '',
    this.gradingCriteria = '',
    this.minWords = 0,
    this.requireCorrectBeforeContinue = false,
  }) : super(type: ExerciseStepType.freeResponse);

  /// The question/instruction shown to the student.
  final String prompt;
  /// A sample correct answer (shown to teacher, used by AI for reference).
  final String sampleAnswer;
  /// Description for the AI on what constitutes a correct/acceptable answer.
  final String gradingCriteria;
  /// Optional minimum word count (0 = no minimum).
  final int minWords;
  /// When true, student must retry until AI accepts their answer before they can continue.
  final bool requireCorrectBeforeContinue;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'free_response',
      'prompt': prompt,
      'sampleAnswer': sampleAnswer,
      'gradingCriteria': gradingCriteria,
      'minWords': minWords,
      'requireCorrectBeforeContinue': requireCorrectBeforeContinue,
    };
  }

  factory FreeResponseStep.fromMap(Map<String, dynamic> map) {
    return FreeResponseStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      prompt: (map['prompt'] as String?) ?? '',
      sampleAnswer: (map['sampleAnswer'] as String?) ?? '',
      gradingCriteria: (map['gradingCriteria'] as String?) ?? '',
      minWords: (map['minWords'] as num?)?.toInt() ?? 0,
      requireCorrectBeforeContinue: (map['requireCorrectBeforeContinue'] as bool?) ?? false,
    );
  }

  @override
  FreeResponseStep copyWithOrder(int order) => FreeResponseStep(
        id: id, order: order, prompt: prompt,
        sampleAnswer: sampleAnswer, gradingCriteria: gradingCriteria,
        minWords: minWords, requireCorrectBeforeContinue: requireCorrectBeforeContinue,
      );

  FreeResponseStep copyWith({
    String? id, int? order, String? prompt,
    String? sampleAnswer, String? gradingCriteria, int? minWords,
    bool? requireCorrectBeforeContinue,
  }) {
    return FreeResponseStep(
      id: id ?? this.id,
      order: order ?? this.order,
      prompt: prompt ?? this.prompt,
      sampleAnswer: sampleAnswer ?? this.sampleAnswer,
      gradingCriteria: gradingCriteria ?? this.gradingCriteria,
      minWords: minWords ?? this.minWords,
      requireCorrectBeforeContinue: requireCorrectBeforeContinue ?? this.requireCorrectBeforeContinue,
    );
  }
}

/// Calculation step: student enters a numeric answer, checked with tolerance.
class CalculationStep extends ExerciseStep {
  const CalculationStep({
    required super.id,
    required super.order,
    this.question = '',
    this.correctAnswer = 0,
    this.tolerance = 0,
    this.unit = '',
    this.hint = '',
    this.explanation,
  }) : super(type: ExerciseStepType.calculation);

  final String question;
  final double correctAnswer;
  /// Accepted deviation from correctAnswer (e.g. 0.5 means +-0.5).
  final double tolerance;
  final String unit;
  final String hint;
  final String? explanation;

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'calculation',
      'question': question,
      'correctAnswer': correctAnswer,
      'tolerance': tolerance,
      'unit': unit,
      'hint': hint,
      'explanation': explanation,
    };
  }

  factory CalculationStep.fromMap(Map<String, dynamic> map) {
    return CalculationStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      question: (map['question'] as String?) ?? '',
      correctAnswer: (map['correctAnswer'] as num?)?.toDouble() ?? 0,
      tolerance: (map['tolerance'] as num?)?.toDouble() ?? 0,
      unit: (map['unit'] as String?) ?? '',
      hint: (map['hint'] as String?) ?? '',
      explanation: map['explanation'] as String?,
    );
  }

  @override
  CalculationStep copyWithOrder(int order) => CalculationStep(
        id: id, order: order, question: question,
        correctAnswer: correctAnswer, tolerance: tolerance,
        unit: unit, hint: hint, explanation: explanation,
      );

  CalculationStep copyWith({
    String? id, int? order, String? question,
    double? correctAnswer, double? tolerance, String? unit,
    String? hint, String? explanation,
  }) {
    return CalculationStep(
      id: id ?? this.id,
      order: order ?? this.order,
      question: question ?? this.question,
      correctAnswer: correctAnswer ?? this.correctAnswer,
      tolerance: tolerance ?? this.tolerance,
      unit: unit ?? this.unit,
      hint: hint ?? this.hint,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// A category bucket for the sort-categories step.
class SortCategory {
  const SortCategory({required this.name, required this.items});
  final String name;
  final List<String> items;

  Map<String, dynamic> toMap() => {'name': name, 'items': List<String>.from(items)};
  factory SortCategory.fromMap(Map<String, dynamic> map) {
    return SortCategory(
      name: (map['name'] as String?) ?? '',
      items: (map['items'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

/// Sort-categories step: student sorts items into multiple named buckets.
class SortCategoriesStep extends ExerciseStep {
  const SortCategoriesStep({
    required super.id,
    required super.order,
    this.instructions = '',
    this.categories = const [],
    this.explanation,
  }) : super(type: ExerciseStepType.sortCategories);

  final String instructions;
  final List<SortCategory> categories;
  final String? explanation;

  List<String> get allItems =>
      categories.expand((c) => c.items).toList();

  @override
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'order': order,
      'type': 'sort_categories',
      'instructions': instructions,
      'categories': categories.map((c) => c.toMap()).toList(),
      'explanation': explanation,
    };
  }

  factory SortCategoriesStep.fromMap(Map<String, dynamic> map) {
    final catsRaw = map['categories'] as List<dynamic>?;
    return SortCategoriesStep(
      id: map['id'] as String,
      order: (map['order'] as num).toInt(),
      instructions: (map['instructions'] as String?) ?? '',
      categories: catsRaw
              ?.map((e) => SortCategory.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      explanation: map['explanation'] as String?,
    );
  }

  @override
  SortCategoriesStep copyWithOrder(int order) => SortCategoriesStep(
        id: id, order: order, instructions: instructions,
        categories: categories, explanation: explanation,
      );

  SortCategoriesStep copyWith({
    String? id, int? order, String? instructions,
    List<SortCategory>? categories, String? explanation,
  }) {
    return SortCategoriesStep(
      id: id ?? this.id,
      order: order ?? this.order,
      instructions: instructions ?? this.instructions,
      categories: categories ?? this.categories,
      explanation: explanation ?? this.explanation,
    );
  }
}

/// Parses a step from map (used when loading exercise).
ExerciseStep stepFromMap(Map<String, dynamic> map) {
  final type = map['type'] as String?;
  switch (type) {
    case 'explanation':
      return ExplanationStep.fromMap(map);
    case 'animation':
      return AnimationStep.fromMap(map);
    case 'distance_task':
    case 'sound_task':
    case 'hold_task':
    case 'sequence_task':
      return SensorTaskStep.fromMap(map);
    case 'quiz':
      return QuizStep.fromMap(map);
    case 'matching':
      return MatchingStep.fromMap(map);
    case 'fill_blanks':
      return FillBlanksStep.fromMap(map);
    case 'true_false':
      return TrueFalseStep.fromMap(map);
    case 'ordering':
      return OrderingStep.fromMap(map);
    case 'info_card':
      return InfoCardStep.fromMap(map);
    case 'free_response':
      return FreeResponseStep.fromMap(map);
    case 'calculation':
      return CalculationStep.fromMap(map);
    case 'sort_categories':
      return SortCategoriesStep.fromMap(map);
    case 'tone_target_game':
      return ToneTargetGameStep.fromMap(map);
    case 'coordinate_target':
      return CoordinateTargetStep.fromMap(map);
    case 'single_axis_target':
      return SingleAxisTargetStep.fromMap(map);
    default:
      return ExplanationStep.fromMap(map);
  }
}

/// Full custom exercise (creator-built sequence of steps).
class CustomExercise {
  CustomExercise({
    required this.id,
    required this.creatorId,
    this.title = '',
    this.description = '',
    this.targetGradeMin = 1,
    this.targetGradeMax = 12,
    this.steps = const [],
    this.tags = const [],
    this.isPublished = false,
    this.languageMode = ExerciseLanguageMode.userPreferred,
    this.fixedLanguage,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  final String creatorId;
  final String title;
  final String description;
  final int targetGradeMin;
  final int targetGradeMax;
  final List<ExerciseStep> steps;
  final List<String> tags;
  final bool isPublished;
  /// Whether the exercise uses the student's preferred language or a fixed one.
  final ExerciseLanguageMode languageMode;
  /// Language code ('en', 'de', 'hu') used when [languageMode] is [ExerciseLanguageMode.fixed].
  final String? fixedLanguage;
  final DateTime createdAt;
  final DateTime updatedAt;

  CustomExercise copyWith({
    String? id,
    String? creatorId,
    String? title,
    String? description,
    int? targetGradeMin,
    int? targetGradeMax,
    List<ExerciseStep>? steps,
    List<String>? tags,
    bool? isPublished,
    ExerciseLanguageMode? languageMode,
    String? fixedLanguage,
    bool clearFixedLanguage = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CustomExercise(
      id: id ?? this.id,
      creatorId: creatorId ?? this.creatorId,
      title: title ?? this.title,
      description: description ?? this.description,
      targetGradeMin: targetGradeMin ?? this.targetGradeMin,
      targetGradeMax: targetGradeMax ?? this.targetGradeMax,
      steps: steps ?? this.steps,
      tags: tags ?? this.tags,
      isPublished: isPublished ?? this.isPublished,
      languageMode: languageMode ?? this.languageMode,
      fixedLanguage: clearFixedLanguage ? null : (fixedLanguage ?? this.fixedLanguage),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'creatorId': creatorId,
      'title': title,
      'description': description,
      'targetGradeMin': targetGradeMin,
      'targetGradeMax': targetGradeMax,
      'steps': steps.map((s) => s.toMap()).toList(),
      'tags': List<String>.from(tags),
      'isPublished': isPublished,
      'languageMode': languageMode.name,
      if (fixedLanguage != null) 'fixedLanguage': fixedLanguage,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory CustomExercise.fromMap(Map<String, dynamic> map) {
    final stepsList = map['steps'] as List<dynamic>?;
    ExerciseLanguageMode langMode = ExerciseLanguageMode.userPreferred;
    if (map['languageMode'] == 'fixed') langMode = ExerciseLanguageMode.fixed;
    return CustomExercise(
      id: map['id'] as String,
      creatorId: (map['creatorId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      targetGradeMin: (map['targetGradeMin'] as num?)?.toInt() ?? 1,
      targetGradeMax: (map['targetGradeMax'] as num?)?.toInt() ?? 12,
      steps: stepsList
              ?.map((e) => stepFromMap(Map<String, dynamic>.from(e as Map)))
              .toList() ??
          [],
      tags: (map['tags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      isPublished: (map['isPublished'] as bool?) ?? false,
      languageMode: langMode,
      fixedLanguage: map['fixedLanguage'] as String?,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
