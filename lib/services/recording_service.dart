// lib/services/recording_service.dart
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/recording.dart';

class RecordingService {
  static final RecordingService instance = RecordingService._();
  RecordingService._();

  final _recordingsController = StreamController<List<Recording>>.broadcast();
  Stream<List<Recording>> get recordingsStream => _recordingsController.stream;

  bool _isRecording = false;
  bool get isRecording => _isRecording;

  DateTime? _recordingStartTime;
  final List<ToneEvent> _currentEvents = [];
  double? _lastLeftCm;
  double? _lastRightCm;
  String? _lastLeftInstrument;
  String? _lastRightInstrument;

  // Start a new recording
  void startRecording({String? leftInstrument, String? rightInstrument}) {
    if (_isRecording) return;

    _isRecording = true;
    _recordingStartTime = DateTime.now();
    _currentEvents.clear();
    _lastLeftCm = null;
    _lastRightCm = null;
    _lastLeftInstrument = leftInstrument;
    _lastRightInstrument = rightInstrument;
  }

  // Update current instruments (for when user changes during recording)
  void updateInstruments({String? leftInstrument, String? rightInstrument}) {
    if (leftInstrument != null) _lastLeftInstrument = leftInstrument;
    if (rightInstrument != null) _lastRightInstrument = rightInstrument;
  }

  // Record a tone press event
  void recordTonePress(String tone,
      {double? leftCm, double? rightCm, double? volume, String? instrument, EmbeddedPresetData? presetData}) {
    if (!_isRecording || _recordingStartTime == null) return;

    _lastLeftCm = leftCm ?? _lastLeftCm;
    _lastRightCm = rightCm ?? _lastRightCm;

    final timestamp =
        DateTime.now().difference(_recordingStartTime!).inMilliseconds;
    final event = ToneEvent(
      tone: tone,
      timestampMs: timestamp,
      isPress: true,
      leftCm: _lastLeftCm,
      rightCm: _lastRightCm,
      volume: volume,
      instrument: instrument,
      presetData: presetData,
    );
    _currentEvents.add(event);
    print(
        'Recorded tone press: $tone at ${timestamp}ms, volume: $volume, instrument: $instrument (total events: ${_currentEvents.length})');
  }

  // Record a tone release event
  void recordToneRelease(String tone, {double? volume, String? instrument, EmbeddedPresetData? presetData}) {
    if (!_isRecording || _recordingStartTime == null) return;

    final timestamp =
        DateTime.now().difference(_recordingStartTime!).inMilliseconds;
    final event = ToneEvent(
      tone: tone,
      timestampMs: timestamp,
      isPress: false,
      leftCm: _lastLeftCm,
      rightCm: _lastRightCm,
      volume: volume,
      instrument: instrument,
      presetData: presetData,
    );
    _currentEvents.add(event);
    print(
        'Recorded tone release: $tone at ${timestamp}ms, volume: $volume, instrument: $instrument (total events: ${_currentEvents.length})');
  }

  // Stop recording and save
  Future<Recording?> stopRecording(
    String name, {
    double? leftVolume,
    double? rightVolume,
    bool? leftMuted,
    bool? rightMuted,
    String? leftInstrument,
    String? rightInstrument,
  }) async {
    if (!_isRecording || _recordingStartTime == null) {
      print('Stop recording called but not recording');
      return null;
    }

    _isRecording = false;
    final duration =
        DateTime.now().difference(_recordingStartTime!).inMilliseconds;

    if (_currentEvents.isEmpty) {
      print('No events recorded');
      return null;
    }

    print(
        'Stopping recording with ${_currentEvents.length} events, duration: $duration ms');

    final recording = Recording(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      createdAt: DateTime.now(),
      durationMs: duration,
      events: List.from(_currentEvents),
      userId: FirebaseAuth.instance.currentUser?.uid,
      leftVolume: leftVolume,
      rightVolume: rightVolume,
      leftMuted: leftMuted,
      rightMuted: rightMuted,
      leftInstrument: leftInstrument ?? _lastLeftInstrument,
      rightInstrument: rightInstrument ?? _lastRightInstrument,
    );

    await _saveRecording(recording);
    return recording;
  }

  // Cancel current recording
  void cancelRecording() {
    _isRecording = false;
    _recordingStartTime = null;
    _currentEvents.clear();
  }

  // Save recording locally and to cloud
  Future<void> _saveRecording(Recording recording) async {
    try {
      print('Starting to save recording: ${recording.name}');

      // Save locally first (using ISO date string)
      try {
        final prefs = await SharedPreferences.getInstance();
        final recordings = await getLocalRecordings();
        recordings.add(recording);

        print('Current recordings count: ${recordings.length}');

        final jsonList = recordings.map((r) => r.toJsonLocal()).toList();
        final jsonString = json.encode(jsonList);
        print('JSON string length: ${jsonString.length}');

        await prefs.setString('recordings', jsonString);
        print('Saved to local storage successfully');
      } catch (e) {
        print('Warning: Could not save to local storage: $e');
        // Continue anyway to try cloud save
      }

      // Save to cloud if user is signed in AND (email verified OR anonymous)
      final user = FirebaseAuth.instance.currentUser;
      final canSaveToCloud = user != null && (user.isAnonymous || user.emailVerified);
      if (canSaveToCloud) {
        print('Saving recording to Firestore: ${recording.id}');
        print('User status: anonymous=${user.isAnonymous}, emailVerified=${user.emailVerified}');
        final data = recording.toJson();

        try {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .collection('recordings')
              .doc(recording.id)
              .set(data);

          print('Recording saved successfully to Firestore');
        } catch (e) {
          print('FIRESTORE SAVE FAILED: $e');
          rethrow; // Make sure the error bubbles up
        }

        // If local storage failed but Firestore succeeded, notify stream with cloud data
        _recordingsController.add([recording]);
      } else {
        print('User not signed in or email not verified (user: ${user != null}, emailVerified: ${user?.emailVerified}), recording saved locally only');
        // Still notify stream even if only local
        final recordings = await getLocalRecordings();
        _recordingsController.add(recordings);
      }

      print('Recording service completed successfully');
    } catch (e, stackTrace) {
      print('Error saving recording: $e');
      print('Stack trace: $stackTrace');
      rethrow; // Re-throw to see the error in the UI
    }
  }

  // Get local recordings
  Future<List<Recording>> getLocalRecordings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString('recordings');
      if (jsonString == null) return [];

      final jsonList = json.decode(jsonString) as List;
      return jsonList
          .map((json) => Recording.fromJson(json as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (e) {
      print('Error loading recordings from local storage: $e');
      return [];
    }
  }

  // Delete recording
  Future<void> deleteRecording(String recordingId) async {
    try {
      print('Deleting recording: $recordingId');

      // Delete locally
      try {
        final prefs = await SharedPreferences.getInstance();
        final recordings = await getLocalRecordings();
        final beforeCount = recordings.length;
        recordings.removeWhere((r) => r.id == recordingId);
        final afterCount = recordings.length;

        print('Local recordings: before=$beforeCount, after=$afterCount');

        final jsonList = recordings.map((r) => r.toJsonLocal()).toList();
        await prefs.setString('recordings', json.encode(jsonList));
        print('Deleted from local storage');
      } catch (e) {
        print('Warning: Could not delete from local storage: $e');
      }

      // Delete from cloud if user is signed in and (email verified OR anonymous)
      final user = FirebaseAuth.instance.currentUser;
      final canDeleteFromCloud = user != null && (user.isAnonymous || user.emailVerified);
      if (canDeleteFromCloud) {
        print('Deleting from Firestore...');
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('recordings')
            .doc(recordingId)
            .delete();
        print('Deleted from Firestore successfully');
      }

      // Reload and notify
      final updatedRecordings = await getLocalRecordings();
      _recordingsController.add(updatedRecordings);
      print('Delete completed successfully');
    } catch (e, stackTrace) {
      print('Error deleting recording: $e');
      print('Stack trace: $stackTrace');
      rethrow;
    }
  }

  // Clear all local recordings (for logout/account deletion)
  Future<void> clearLocalRecordings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('recordings');
      _recordingsController.add([]);
      print('Cleared all local recordings');
    } catch (e) {
      print('Error clearing local recordings: $e');
    }
  }

  void dispose() {
    _recordingsController.close();
  }
}
