// lib/pages/songs_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import '../models/song.dart';
import '../utils/haptics.dart';
import '../services/audio_service.dart';
import '../services/localization_service.dart';
import '../instruments/unified_audio_engine.dart' as engine;

enum SongMode { learn, play }

class SongsPage extends StatefulWidget {
  final Function(Song, SongMode)? onSongSelected;
  final VoidCallback? onBack;

  const SongsPage({
    super.key,
    this.onSongSelected,
    this.onBack,
  });

  @override
  State<SongsPage> createState() => _SongsPageState();
}

class _SongsPageState extends State<SongsPage> {
  late final engine.AudioEngine _audio;
  String? _playingSongId;

  @override
  void initState() {
    super.initState();
    _audio = engine.createAudioEngine();
    // Use AudioService to ensure proper initialization
    AudioService.instance.ensureInitialized().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    // Don't dispose the singleton engine - it's shared across the app
    super.dispose();
  }

  void _showModeSelector(Song song) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha:0.05),
            width: 1,
          ),
        ),
        child: Builder(
          builder: (context) {
            final l10n = LocalizationService.instance;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  song.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.tr('choose_practice_mode'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha:0.6),
                    fontSize: 14,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),

                // Learn mode button
                _ModeButton(
                  icon: Icons.school_rounded,
                  title: l10n.tr('learn_mode'),
                  description: l10n.tr('learn_mode_desc'),
                  color: const Color(0xFF9D7BF2),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onSongSelected?.call(song, SongMode.learn);
                  },
                ),
                const SizedBox(height: 12),

                // Play mode button
                _ModeButton(
                  icon: Icons.play_arrow_rounded,
                  title: l10n.tr('play_mode'),
                  description: l10n.tr('play_mode_desc'),
                  color: const Color(0xFF52C980),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onSongSelected?.call(song, SongMode.play);
                  },
                ),
                const SizedBox(height: 12),

                // Cancel button
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    l10n.tr('cancel'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha:0.6),
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _playSongPreview(Song song) async {
    if (_playingSongId == song.id) {
      // Stop if already playing
      setState(() => _playingSongId = null);
      return;
    }

    setState(() => _playingSongId = song.id);
    AppHaptics.light();

    // Play each note in the song
    for (final note in song.notes) {
      if (_playingSongId != song.id) break; // Stop if cancelled

      // Play the primary tone
      _audio.onPress(note.tone, volume: 1.0);

      // If it's a chord, also play the second tone
      if (note.isChord && note.secondTone != null) {
        _audio.onPress(note.secondTone!, volume: 1.0);
      }

      await Future.delayed(Duration(milliseconds: note.duration));

      // Release both tones
      _audio.onRelease(note.tone);
      if (note.isChord && note.secondTone != null) {
        _audio.onRelease(note.secondTone!);
      }

      // Small gap between notes
      await Future.delayed(const Duration(milliseconds: 50));
    }

    if (mounted && _playingSongId == song.id) {
      setState(() => _playingSongId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Back button
                Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        if (widget.onBack != null) {
                          widget.onBack!();
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: LocalizationService.instance.tr('back'),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha:0.1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Header
                Text(
                  LocalizationService.instance.tr('learn_songs'),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  LocalizationService.instance.tr('learn_songs_desc'),
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: colors.onSurface.withValues(alpha:0.6),
                      ),
                ),
                const SizedBox(height: 24),

                // Song Cards
                ...Songs.allSongs.asMap().entries.map((entry) {
                  final index = entry.key;
                  final song = entry.value;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: index < Songs.allSongs.length - 1 ? 16.0 : 0,
                    ),
                    child: _SongCard(
                      song: song,
                      isPlaying: _playingSongId == song.id,
                      onTap: () => _showModeSelector(song),
                      onPlayPreview: () => _playSongPreview(song),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SongCard extends StatefulWidget {
  final Song song;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPlayPreview;

  const _SongCard({
    required this.song,
    required this.isPlaying,
    required this.onTap,
    required this.onPlayPreview,
  });

  @override
  State<_SongCard> createState() => _SongCardState();
}

class _SongCardState extends State<_SongCard> {
  bool _isHovered = false;

  Color _getDifficultyColor() {
    switch (widget.song.difficulty.toLowerCase()) {
      case 'easy':
        return const Color(0xFF52C980);
      case 'medium':
        return const Color(0xFFFFB84D);
      case 'hard':
        return const Color(0xFFFF6B9D);
      default:
        return Colors.grey;
    }
  }

  IconData _getSongIcon() {
    // Different icons for different songs for variety
    final icons = [
      Icons.music_note_rounded,
      Icons.piano_rounded,
      Icons.celebration_rounded,
      Icons.favorite_rounded,
    ];
    return icons[widget.song.id.hashCode.abs() % icons.length];
  }

  @override
  Widget build(BuildContext context) {
    final difficultyColor = _getDifficultyColor();

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScale(
        scale: _isHovered ? 1.01 : 1.0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            // Clean solid background
            color: const Color(0xFF1A1A1A),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _isHovered
                  ? Colors.white.withValues(alpha:0.12)
                  : Colors.white.withValues(alpha:0.06),
              width: 1,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha:0.3),
                      blurRadius: 16,
                      spreadRadius: 0,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha:0.08),
                      blurRadius: 8,
                      spreadRadius: 0,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    // Clean icon container
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: difficultyColor.withValues(alpha:0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        _getSongIcon(),
                        color: difficultyColor,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    // Content
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.song.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              // Clean difficulty badge
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: difficultyColor.withValues(alpha:0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.star_rounded,
                                      size: 11,
                                      color: difficultyColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      widget.song.difficulty.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: difficultyColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Notes count badge
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha:0.05),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.music_note_rounded,
                                      size: 11,
                                      color: Colors.white.withValues(alpha:0.6),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${widget.song.notes.length}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white.withValues(alpha:0.6),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Clean play preview button
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: widget.isPlaying
                            ? difficultyColor.withValues(alpha:0.15)
                            : Colors.white.withValues(alpha:0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: IconButton(
                        onPressed: widget.onPlayPreview,
                        icon: Icon(
                          widget.isPlaying
                              ? Icons.stop_rounded
                              : Icons.play_arrow_rounded,
                          color: widget.isPlaying
                              ? difficultyColor
                              : Colors.white.withValues(alpha:0.7),
                          size: 20,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Mode button widget
class _ModeButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final Color color;
  final VoidCallback onTap;

  const _ModeButton({
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: color.withValues(alpha:0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: color.withValues(alpha:0.25),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha:0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: color,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha:0.6),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
