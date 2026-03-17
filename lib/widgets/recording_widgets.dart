// lib/widgets/recording_widgets.dart
import 'package:flutter/material.dart';
import '../services/localization_service.dart';

// Recording button widget
class RecordingButton extends StatelessWidget {
  final bool isRecording;
  final Duration duration;
  final VoidCallback onToggle;

  const RecordingButton({
    super.key,
    required this.isRecording,
    required this.duration,
    required this.onToggle,
  });

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isRecording
              ? const Color(0xFF4A90FF).withValues(alpha:0.5)
              : Colors.white.withValues(alpha:0.1),
          width: isRecording ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onToggle,
              customBorder: const CircleBorder(),
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: isRecording
                      ? const Color(0xFF4A90FF)
                      : Colors.white.withValues(alpha:0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isRecording
                      ? Icons.stop_rounded
                      : Icons.fiber_manual_record_rounded,
                  color: Colors.white,
                  size: isRecording ? 28 : 32,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      isRecording ? l10n.tr('recording') : l10n.tr('record_session'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (isRecording) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Color(0xFF4A90FF),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  isRecording
                      ? _formatDuration(duration)
                      : l10n.tr('tap_to_start_recording'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha:0.6),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Save recording dialog
class SaveRecordingDialog extends StatefulWidget {
  final Duration duration;

  const SaveRecordingDialog({super.key, required this.duration});

  @override
  State<SaveRecordingDialog> createState() => _SaveRecordingDialogState();
}

class _SaveRecordingDialogState extends State<SaveRecordingDialog> {
  final _controller = TextEditingController();
  final l10n = LocalizationService.instance;

  @override
  void initState() {
    super.initState();
    // Default name with timestamp
    final now = DateTime.now();
    _controller.text =
        '${l10n.tr('recording')} ${now.month}/${now.day} ${now.hour}:${now.minute.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes;
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(l10n.tr('save_recording')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${l10n.tr('duration')}: ${_formatDuration(widget.duration)}',
            style: TextStyle(
              color: Colors.white.withValues(alpha:0.7),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.tr('recording_name'),
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) {
              if (_controller.text.trim().isNotEmpty) {
                Navigator.of(context).pop(_controller.text.trim());
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.tr('discard')),
        ),
        FilledButton(
          onPressed: () {
            if (_controller.text.trim().isNotEmpty) {
              Navigator.of(context).pop(_controller.text.trim());
            }
          },
          child: Text(l10n.tr('save')),
        ),
      ],
    );
  }
}
