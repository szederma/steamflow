// lib/pages/recordings_page.dart
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/recording.dart';
import '../services/recording_service.dart';
import '../services/playback_service.dart';
import '../services/audio_service.dart';
import '../services/localization_service.dart';
import '../utils/haptics.dart';
import '../instruments/unified_audio_engine.dart' as engine;

class RecordingsPage extends StatefulWidget {
  final VoidCallback? onBack;

  const RecordingsPage({super.key, this.onBack});

  @override
  State<RecordingsPage> createState() => _RecordingsPageState();
}

class _RecordingsPageState extends State<RecordingsPage> {
  late final engine.AudioEngine _audio;
  late final PlaybackService _playback;
  List<Recording> _recordings = [];
  bool _loading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _audio = engine.createAudioEngine();
    _playback = PlaybackService(_audio);
    // Use AudioService to ensure proper initialization
    AudioService.instance.ensureInitialized().then((_) => _loadRecordings());
  }

  Future<void> _loadRecordings() async {
    print('Loading recordings...');

    if (mounted) {
      setState(() {
        _errorMessage = null;
        _loading = true;
      });
    }

    // Start with local recordings
    final recordings = await RecordingService.instance.getLocalRecordings();
    print('Loaded ${recordings.length} local recordings');

    // Also try to load from Firestore if user is signed in
    final user = FirebaseAuth.instance.currentUser;
    print('Current user: ${user?.uid ?? "not signed in"}');

    if (user != null) {
      try {
        print('Fetching recordings from Firestore...');
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('recordings')
            .orderBy('createdAt', descending: true)
            .get();

        print('Firestore returned ${snapshot.docs.length} recordings');

        final cloudRecordings = snapshot.docs.map((doc) {
          print('Processing recording: ${doc.id}');
          return Recording.fromJson(doc.data());
        }).toList();

        print('Parsed ${cloudRecordings.length} cloud recordings');

        // Merge local and cloud recordings (prefer cloud if duplicate IDs)
        final Map<String, Recording> recordingsMap = {};
        for (var rec in recordings) {
          recordingsMap[rec.id] = rec;
        }
        for (var rec in cloudRecordings) {
          recordingsMap[rec.id] = rec;
        }

        final mergedRecordings = recordingsMap.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

        print('Total merged recordings: ${mergedRecordings.length}');

        if (mounted) {
          setState(() {
            _recordings = mergedRecordings;
            _loading = false;
          });
        }
      } catch (e, stackTrace) {
        print('Error loading from Firestore: $e');
        print('Stack trace: $stackTrace');
        if (mounted) {
          setState(() {
            _recordings = recordings;
            _loading = false;
            _errorMessage = LocalizationService.instance.tr('cloud_sync_failed');
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${LocalizationService.instance.tr("failed_load_cloud")}: $e'),
              backgroundColor: Colors.orange,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    } else {
      print('User not signed in, showing only local recordings');
      if (mounted) {
        setState(() {
          _recordings = recordings;
          _loading = false;
          _errorMessage = LocalizationService.instance.tr('not_signed_in_local_only');
        });
      }
    }
  }

  @override
  void dispose() {
    _playback.stop();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _deleteRecording(String id) async {
    try {
      // Stop playback if this recording is playing
      if (_playback.currentRecording?.id == id) {
        await _playback.stop();
      }

      print('Attempting to delete recording: $id');
      await RecordingService.instance.deleteRecording(id);
      print('Delete completed, reloading recordings...');
      await _loadRecordings();
      print('Recordings reloaded');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(LocalizationService.instance.tr('recording_deleted'))),
        );
      }
    } catch (e) {
      print('Error deleting recording: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${LocalizationService.instance.tr("error_deleting_recording")}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  // Top row with back button and refresh button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      IconButton(
                        icon: const Icon(Icons.refresh),
                        onPressed: () {
                          setState(() => _loading = true);
                          _loadRecordings();
                        },
                        tooltip: LocalizationService.instance.tr('refresh'),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha:0.1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // Content
                  Expanded(
                    child: _loading
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Color(0xFF4A90FF),
                            ),
                          )
                        : _recordings.isEmpty
                            ? _EmptyState()
                            : Column(
                                children: [
                                  if (_errorMessage != null)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      color: Colors.orange.withValues(alpha:0.2),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.warning_amber,
                                              color: Colors.orange, size: 20),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              _errorMessage!,
                                              style: const TextStyle(
                                                  color: Colors.orange,
                                                  fontSize: 13),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  Expanded(
                                    child: ListView.builder(
                                      padding: const EdgeInsets.all(16),
                                      itemCount: _recordings.length,
                                      itemBuilder: (context, index) {
                                        final recording = _recordings[index];
                                        return _RecordingCard(
                                          key: ValueKey(recording.id),
                                          recording: recording,
                                          playback: _playback,
                                          onDelete: () =>
                                              _deleteRecording(recording.id),
                                          onPlayStateChanged: () =>
                                              setState(() {}),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.music_note_outlined,
              size: 80,
              color: Colors.white.withValues(alpha:0.3),
            ),
            const SizedBox(height: 24),
            Text(
              l10n.tr('no_recordings_yet'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha:0.9),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tr('start_recording_prompt'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Colors.white.withValues(alpha:0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordingCard extends StatefulWidget {
  final Recording recording;
  final PlaybackService playback;
  final VoidCallback onDelete;
  final VoidCallback onPlayStateChanged;

  const _RecordingCard({
    super.key,
    required this.recording,
    required this.playback,
    required this.onDelete,
    required this.onPlayStateChanged,
  });

  @override
  State<_RecordingCard> createState() => _RecordingCardState();
}

class _RecordingCardState extends State<_RecordingCard>
    with SingleTickerProviderStateMixin {
  double _progress = 0.0;
  bool _isHovered = false;
  Ticker? _ticker;
  DateTime? _playStartTime;
  double _playStartProgress = 0.0;
  bool _wasPlaying = false;

  @override
  void initState() {
    super.initState();
    // Listen for progress updates from the service (for initial sync and pause/resume)
    widget.playback.progressStream.listen((progress) {
      if (mounted &&
          widget.playback.currentRecording?.id == widget.recording.id) {
        // Only use service progress when not using ticker
        if (_ticker == null) {
          setState(() => _progress = progress);
        }
      }
    });
    // Listen for state changes to start/stop smooth animation
    widget.playback.stateStream.listen((_) {
      if (mounted) _updateTickerState();
    });
  }

  @override
  void didUpdateWidget(covariant _RecordingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Check state on widget update as well
    _updateTickerState();
  }

  void _updateTickerState() {
    final isThisPlaying = widget.playback.state == PlaybackState.playing &&
        widget.playback.currentRecording?.id == widget.recording.id;

    if (isThisPlaying && !_wasPlaying) {
      // Start smooth animation
      _wasPlaying = true;
      _playStartTime = DateTime.now();
      _playStartProgress = _progress;
      _ticker?.stop();
      _ticker?.dispose();
      _ticker = createTicker(_onTick);
      _ticker!.start();
    } else if (!isThisPlaying && _wasPlaying) {
      // Stop animation
      _wasPlaying = false;
      _ticker?.stop();
      _ticker?.dispose();
      _ticker = null;
      _playStartTime = null;
      // Reset progress if stopped (not paused)
      if (widget.playback.state == PlaybackState.stopped ||
          widget.playback.currentRecording?.id != widget.recording.id) {
        setState(() => _progress = 0.0);
      }
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted || _playStartTime == null) return;

    final durationMs = widget.recording.durationMs;
    if (durationMs <= 0) return;

    // Calculate progress based on elapsed time since play started
    final elapsedMs = DateTime.now().difference(_playStartTime!).inMilliseconds;
    final progressIncrement = elapsedMs / durationMs;
    final newProgress = (_playStartProgress + progressIncrement).clamp(0.0, 1.0);

    setState(() => _progress = newProgress);

    // Stop ticker if we've reached the end
    if (newProgress >= 1.0) {
      _ticker?.stop();
    }
  }

  @override
  void dispose() {
    _ticker?.stop();
    _ticker?.dispose();
    super.dispose();
  }

  /// Get time ranges where tones are being played
  List<(double, double)> _getActivityRanges() {
    final events = widget.recording.events;
    final duration = widget.recording.durationMs;
    if (events.isEmpty || duration <= 0) return [];

    final ranges = <(double, double)>[];
    final activeNotes = <String, int>{}; // tone -> start timestamp

    for (final event in events) {
      if (event.isPress) {
        activeNotes[event.tone] = event.timestampMs;
      } else {
        final start = activeNotes.remove(event.tone);
        if (start != null) {
          final startRatio = start / duration;
          final endRatio = event.timestampMs / duration;
          ranges.add((startRatio.clamp(0.0, 1.0), endRatio.clamp(0.0, 1.0)));
        }
      }
    }

    // Close any notes that weren't released
    for (final entry in activeNotes.entries) {
      final startRatio = entry.value / duration;
      ranges.add((startRatio.clamp(0.0, 1.0), 1.0));
    }

    return ranges;
  }

  bool get _isPlaying {
    return widget.playback.state == PlaybackState.playing &&
        widget.playback.currentRecording?.id == widget.recording.id;
  }

  bool get _isPaused {
    return widget.playback.state == PlaybackState.paused &&
        widget.playback.currentRecording?.id == widget.recording.id;
  }

  Future<void> _togglePlayback() async {
    AppHaptics.light();

    if (_isPlaying) {
      widget.playback.pause();
    } else if (_isPaused) {
      widget.playback.resume();
    } else {
      await widget.playback.play(widget.recording);
    }

    widget.onPlayStateChanged();
  }

  Future<void> _confirmDelete() async {
    final l10n = LocalizationService.instance;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.tr('delete_recording')),
        content:
            Text(l10n.tr('confirm_delete_recording').replaceAll('{name}', widget.recording.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF4A90FF),
            ),
            child: Text(l10n.tr('delete')),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = _isPlaying || _isPaused
        ? const Color(0xFF4A90FF)
        : const Color(0xFF9F6BFF);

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
          margin: const EdgeInsets.only(bottom: 14),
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
              onTap: _togglePlayback,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Clean play button
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha:0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _togglePlayback,
                              customBorder: const CircleBorder(),
                              child: Icon(
                                _isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: accentColor,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.recording.name,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  // Clean duration badge
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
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
                                          Icons.timer_outlined,
                                          size: 11,
                                          color: Colors.white.withValues(alpha:0.6),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          widget.recording.formattedDuration,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                Colors.white.withValues(alpha:0.6),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  // Clean date badge
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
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
                                          Icons.calendar_today_rounded,
                                          size: 10,
                                          color: Colors.white.withValues(alpha:0.6),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          _formatDate(
                                              widget.recording.createdAt),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                Colors.white.withValues(alpha:0.6),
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
                        // Clean delete button
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha:0.05),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: _confirmDelete,
                            color: Colors.white.withValues(alpha:0.5),
                            iconSize: 18,
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Animated progress bar with activity segments
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        height: 6,
                        child: CustomPaint(
                          painter: _ActivityProgressPainter(
                            progress: _progress,
                            activityRanges: _getActivityRanges(),
                            accentColor: accentColor,
                            backgroundColor: Colors.white.withValues(alpha:0.08),
                            activityColor: accentColor.withValues(alpha:0.35),
                          ),
                          size: Size.infinite,
                        ),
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

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    final l10n = LocalizationService.instance;

    if (diff.inDays == 0) {
      return l10n.tr('today');
    } else if (diff.inDays == 1) {
      return l10n.tr('yesterday');
    } else if (diff.inDays < 7) {
      return l10n.tr('days_ago').replaceAll('{days}', '${diff.inDays}');
    } else {
      return '${date.month}/${date.day}/${date.year}';
    }
  }
}

/// Custom painter for progress bar with activity segments
class _ActivityProgressPainter extends CustomPainter {
  final double progress;
  final List<(double, double)> activityRanges;
  final Color accentColor;
  final Color backgroundColor;
  final Color activityColor;

  _ActivityProgressPainter({
    required this.progress,
    required this.activityRanges,
    required this.accentColor,
    required this.backgroundColor,
    required this.activityColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final backgroundPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;

    final activityPaint = Paint()
      ..color = activityColor
      ..style = PaintingStyle.fill;

    final progressPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;

    // Draw background
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        const Radius.circular(4),
      ),
      backgroundPaint,
    );

    // Draw activity ranges (where notes were played)
    for (final range in activityRanges) {
      final startX = range.$1 * size.width;
      final endX = range.$2 * size.width;
      canvas.drawRect(
        Rect.fromLTWH(startX, 0, endX - startX, size.height),
        activityPaint,
      );
    }

    // Draw progress (smooth animated)
    if (progress > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width * progress, size.height),
          const Radius.circular(4),
        ),
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityProgressPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activityRanges != activityRanges ||
        oldDelegate.accentColor != accentColor;
  }
}
