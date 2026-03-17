// lib/models/song.dart

/// Represents a musical note with duration
/// Can represent a single note or a chord (multiple notes played simultaneously)
class Note {
  final String tone; // e.g., 'C3', 'D3', 'E3', etc.
  final int duration; // Duration in milliseconds
  final String?
      secondTone; // For chords - plays simultaneously with tone (must be from different hand)

  const Note({
    required this.tone,
    required this.duration,
    this.secondTone,
  });

  /// Returns true if this is a chord (two notes played simultaneously)
  bool get isChord => secondTone != null;

  /// Returns all tones in this note (single note or chord)
  List<String> get allTones =>
      secondTone != null ? [tone, secondTone!] : [tone];

  Note copyWith({
    String? tone,
    int? duration,
    String? secondTone,
  }) {
    return Note(
      tone: tone ?? this.tone,
      duration: duration ?? this.duration,
      secondTone: secondTone ?? this.secondTone,
    );
  }

  @override
  String toString() => isChord
      ? 'Chord($tone + $secondTone, ${duration}ms)'
      : 'Note($tone, ${duration}ms)';
}

/// Represents a song that can be learned
class Song {
  final String id;
  final String title;
  final String description;
  final String composer;
  final List<Note> notes;
  final int tempo; // BPM (beats per minute)
  final String difficulty; // 'easy', 'medium', 'hard'

  const Song({
    required this.id,
    required this.title,
    required this.description,
    required this.composer,
    required this.notes,
    this.tempo = 120,
    this.difficulty = 'easy',
  });

  Song copyWith({
    String? id,
    String? title,
    String? description,
    String? composer,
    List<Note>? notes,
    int? tempo,
    String? difficulty,
  }) {
    return Song(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      composer: composer ?? this.composer,
      notes: notes ?? this.notes,
      tempo: tempo ?? this.tempo,
      difficulty: difficulty ?? this.difficulty,
    );
  }
}

/// Predefined songs for learning
class Songs {
  Songs._();

  static const List<Song> allSongs = [
    odeToJoy,
    twinkleTwinkleLittleStar,
    happyBirthday,
    maryHadALittleLamb,
    simpleHarmony,
    chopsticks,
    furElise,
    cannonInD,
    heartAndSoul,
    morningMood,
  ];

  // Ode to Joy by Beethoven (simplified version)
  static const Song odeToJoy = Song(
    id: 'ode_to_joy',
    title: 'Ode to Joy',
    description:
        'A beautiful and uplifting melody from Beethoven\'s 9th Symphony',
    composer: 'Ludwig van Beethoven',
    difficulty: 'easy',
    tempo: 120,
    notes: [
      Note(tone: 'E4', duration: 500),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'F4', duration: 500),
      Note(tone: 'G4', duration: 500),
      Note(tone: 'G4', duration: 500),
      Note(tone: 'F4', duration: 500),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'C4', duration: 500),
      Note(tone: 'C4', duration: 500),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'E4', duration: 750),
      Note(tone: 'D4', duration: 250),
      Note(tone: 'D4', duration: 1000),
    ],
  );

  // Twinkle Twinkle Little Star
  static const Song twinkleTwinkleLittleStar = Song(
    id: 'twinkle_twinkle',
    title: 'Twinkle Twinkle Little Star',
    description: 'A classic children\'s lullaby, perfect for beginners',
    composer: 'Traditional',
    difficulty: 'easy',
    tempo: 120,
    notes: [
      Note(tone: 'C4', duration: 500),
      Note(tone: 'C4', duration: 500),
      Note(tone: 'G4', duration: 500),
      Note(tone: 'G4', duration: 500),
      Note(tone: 'A4', duration: 500),
      Note(tone: 'A4', duration: 500),
      Note(tone: 'G4', duration: 1000),
      Note(tone: 'F4', duration: 500),
      Note(tone: 'F4', duration: 500),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'C4', duration: 1000),
    ],
  );

  // Happy Birthday
  static const Song happyBirthday = Song(
    id: 'happy_birthday',
    title: 'Happy Birthday',
    description: 'The most recognized song in the world',
    composer: 'Traditional',
    difficulty: 'easy',
    tempo: 120,
    notes: [
      Note(tone: 'C4', duration: 375),
      Note(tone: 'C4', duration: 125),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'C4', duration: 500),
      Note(tone: 'F4', duration: 500),
      Note(tone: 'E4', duration: 1000),
      Note(tone: 'C4', duration: 375),
      Note(tone: 'C4', duration: 125),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'C4', duration: 500),
      Note(tone: 'G4', duration: 500),
      Note(tone: 'F4', duration: 1000),
    ],
  );

  // Mary Had a Little Lamb
  static const Song maryHadALittleLamb = Song(
    id: 'mary_lamb',
    title: 'Mary Had a Little Lamb',
    description: 'A simple and catchy nursery rhyme',
    composer: 'Traditional',
    difficulty: 'easy',
    tempo: 120,
    notes: [
      Note(tone: 'E4', duration: 500),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'C4', duration: 500),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'E4', duration: 1000),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'D4', duration: 500),
      Note(tone: 'D4', duration: 1000),
      Note(tone: 'E4', duration: 500),
      Note(tone: 'G4', duration: 500),
      Note(tone: 'G4', duration: 1000),
    ],
  );

  // Simple Harmony - perfect for learning two-hand coordination (medium difficulty)
  static const Song simpleHarmony = Song(
    id: 'simple_harmony',
    title: 'Simple Harmony',
    description:
        'Every single note uses both hands - perfect coordination exercise',
    composer: 'Traditional',
    difficulty: 'medium',
    tempo: 100,
    notes: [
      // Every note is a chord - both hands all the time!
      Note(tone: 'C4', duration: 600, secondTone: 'C3'),
      Note(tone: 'D4', duration: 600, secondTone: 'D3'),
      Note(tone: 'E4', duration: 600, secondTone: 'E3'),
      Note(tone: 'F4', duration: 600, secondTone: 'F3'),
      Note(tone: 'G4', duration: 600, secondTone: 'G3'),
      Note(tone: 'A4', duration: 600, secondTone: 'A3'),
      Note(tone: 'G4', duration: 600, secondTone: 'G3'),
      Note(tone: 'F4', duration: 600, secondTone: 'F3'),
      Note(tone: 'E4', duration: 600, secondTone: 'E3'),
      Note(tone: 'D4', duration: 600, secondTone: 'D3'),
      Note(tone: 'C4', duration: 1200, secondTone: 'C3'),
    ],
  );

  // Chopsticks - requires both hands playing together (medium difficulty)
  static const Song chopsticks = Song(
    id: 'chopsticks',
    title: 'Chopsticks',
    description:
        'Every note uses both hands simultaneously - great for coordination!',
    composer: 'Euphemia Allen',
    difficulty: 'medium',
    tempo: 140,
    notes: [
      // Both hands together from the start!
      Note(tone: 'G4', duration: 500, secondTone: 'C3'),
      Note(tone: 'G4', duration: 500, secondTone: 'C3'),
      Note(tone: 'F4', duration: 500, secondTone: 'H3'),
      Note(tone: 'F4', duration: 500, secondTone: 'H3'),
      Note(tone: 'E4', duration: 500, secondTone: 'A3'),
      Note(tone: 'E4', duration: 500, secondTone: 'A3'),
      Note(tone: 'F4', duration: 500, secondTone: 'H3'),
      Note(tone: 'F4', duration: 500, secondTone: 'H3'),
      // Second phrase - continuous two-hand
      Note(tone: 'G4', duration: 500, secondTone: 'E3'),
      Note(tone: 'G4', duration: 500, secondTone: 'E3'),
      Note(tone: 'F4', duration: 500, secondTone: 'D3'),
      Note(tone: 'F4', duration: 500, secondTone: 'D3'),
      Note(tone: 'E4', duration: 500, secondTone: 'C3'),
      Note(tone: 'E4', duration: 500, secondTone: 'C3'),
      Note(tone: 'D4', duration: 500, secondTone: 'H3'),
      Note(tone: 'C4', duration: 1000, secondTone: 'C3'),
    ],
  );

  // Für Elise - opening with chords (hard difficulty)
  static const Song furElise = Song(
    id: 'fur_elise',
    title: 'Für Elise',
    description: 'Beethoven\'s famous masterpiece with melodic patterns',
    composer: 'Ludwig van Beethoven',
    difficulty: 'hard',
    tempo: 120,
    notes: [
      // Opening melody
      Note(tone: 'E4', duration: 400),
      Note(tone: 'D4', duration: 400),
      Note(tone: 'E4', duration: 400),
      Note(tone: 'D4', duration: 400),
      Note(tone: 'E4', duration: 400),
      Note(tone: 'H3', duration: 400),
      Note(tone: 'D4', duration: 400),
      Note(tone: 'C4', duration: 400),
      Note(tone: 'A3', duration: 800),
      // With bass accompaniment
      Note(tone: 'C4', duration: 400, secondTone: 'E3'),
      Note(tone: 'E4', duration: 400, secondTone: 'E3'),
      Note(tone: 'A3', duration: 400, secondTone: 'E3'),
      Note(tone: 'H3', duration: 800, secondTone: 'E3'),
      Note(tone: 'E4', duration: 400, secondTone: 'E3'),
      Note(tone: 'G4', duration: 400, secondTone: 'C3'),
      Note(tone: 'H3', duration: 400, secondTone: 'E3'),
      Note(tone: 'C4', duration: 800, secondTone: 'E3'),
    ],
  );

  // Canon in D - with harmony (hard difficulty)
  static const Song cannonInD = Song(
    id: 'canon_in_d',
    title: 'Canon in D',
    description: 'Pachelbel\'s beautiful canon with harmonic progression',
    composer: 'Johann Pachelbel',
    difficulty: 'hard',
    tempo: 100,
    notes: [
      // Main melody with bass line
      Note(tone: 'F4', duration: 600, secondTone: 'D3'),
      Note(tone: 'E4', duration: 600, secondTone: 'A3'),
      Note(tone: 'D4', duration: 600, secondTone: 'H3'),
      Note(tone: 'C4', duration: 600, secondTone: 'F3'),
      Note(tone: 'H3', duration: 600, secondTone: 'G3'),
      Note(tone: 'A3', duration: 600, secondTone: 'D3'),
      Note(tone: 'H3', duration: 600, secondTone: 'G3'),
      Note(tone: 'C4', duration: 600, secondTone: 'A3'),
      // Ascending sequence
      Note(tone: 'D4', duration: 600, secondTone: 'D3'),
      Note(tone: 'E4', duration: 600, secondTone: 'A3'),
      Note(tone: 'F4', duration: 600, secondTone: 'H3'),
      Note(tone: 'G4', duration: 600, secondTone: 'F3'),
      Note(tone: 'A4', duration: 600, secondTone: 'G3'),
      Note(tone: 'G4', duration: 600, secondTone: 'D3'),
      Note(tone: 'F4', duration: 600, secondTone: 'G3'),
      Note(tone: 'E4', duration: 1200, secondTone: 'A3'),
    ],
  );

  // Heart and Soul - classic duet with constant two-hand playing (hard difficulty)
  static const Song heartAndSoul = Song(
    id: 'heart_and_soul',
    title: 'Heart and Soul',
    description: 'Classic piano duet with both hands playing throughout',
    composer: 'Hoagy Carmichael',
    difficulty: 'hard',
    tempo: 120,
    notes: [
      // Opening - both hands from the start
      Note(tone: 'C4', duration: 500, secondTone: 'C3'),
      Note(tone: 'C4', duration: 500, secondTone: 'G3'),
      Note(tone: 'C4', duration: 500, secondTone: 'A3'),
      Note(tone: 'C4', duration: 500, secondTone: 'G3'),
      // Melody with bass
      Note(tone: 'E4', duration: 500, secondTone: 'C3'),
      Note(tone: 'E4', duration: 500, secondTone: 'G3'),
      Note(tone: 'E4', duration: 500, secondTone: 'A3'),
      Note(tone: 'E4', duration: 500, secondTone: 'G3'),
      // Continue pattern
      Note(tone: 'G4', duration: 500, secondTone: 'C3'),
      Note(tone: 'G4', duration: 500, secondTone: 'G3'),
      Note(tone: 'A4', duration: 500, secondTone: 'A3'),
      Note(tone: 'G4', duration: 500, secondTone: 'G3'),
      // Resolution
      Note(tone: 'F4', duration: 500, secondTone: 'F3'),
      Note(tone: 'E4', duration: 500, secondTone: 'E3'),
      Note(tone: 'D4', duration: 500, secondTone: 'D3'),
      Note(tone: 'C4', duration: 1000, secondTone: 'C3'),
    ],
  );

  // Morning Mood - Grieg's famous piece with rich harmonies (hard difficulty)
  static const Song morningMood = Song(
    id: 'morning_mood',
    title: 'Morning Mood',
    description: 'Grieg\'s Peer Gynt suite with beautiful two-hand harmonies',
    composer: 'Edvard Grieg',
    difficulty: 'hard',
    tempo: 90,
    notes: [
      // Opening theme with harmony
      Note(tone: 'E4', duration: 600, secondTone: 'C3'),
      Note(tone: 'F4', duration: 600, secondTone: 'D3'),
      Note(tone: 'G4', duration: 600, secondTone: 'E3'),
      Note(tone: 'F4', duration: 600, secondTone: 'D3'),
      Note(tone: 'E4', duration: 600, secondTone: 'C3'),
      Note(tone: 'F4', duration: 600, secondTone: 'D3'),
      // Rising sequence
      Note(tone: 'G4', duration: 600, secondTone: 'E3'),
      Note(tone: 'A4', duration: 600, secondTone: 'F3'),
      Note(tone: 'G4', duration: 600, secondTone: 'E3'),
      Note(tone: 'F4', duration: 600, secondTone: 'D3'),
      // Climax with rich chords
      Note(tone: 'E4', duration: 800, secondTone: 'C3'),
      Note(tone: 'D4', duration: 800, secondTone: 'H3'),
      Note(tone: 'C4', duration: 1200, secondTone: 'A3'),
    ],
  );

  /// Get a song by its ID
  static Song? getSongById(String id) {
    try {
      return allSongs.firstWhere((song) => song.id == id);
    } catch (e) {
      return null;
    }
  }
}
