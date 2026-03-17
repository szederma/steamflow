// lib/pages/control_page.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../ble/ble_controller.dart';
import '../widgets/device_picker.dart';
import '../widgets/tone_player_widget.dart';
import '../widgets/ai_suggestion_widgets.dart';
import '../utils/haptics.dart';
import '../services/recording_service.dart';
import '../services/localization_service.dart';
import '../services/user_guidance_service.dart';
import '../services/sound_preset_service.dart';
import '../models/sound_preset.dart';
import '../widgets/recording_widgets.dart';
import '../widgets/user_guidance_widgets.dart';
import '../widgets/sound_preset_widgets.dart';

class ControlPage extends StatefulWidget {
  final bool isVisible;

  const ControlPage({super.key, this.isVisible = true});

  @override
  State<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends State<ControlPage>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  StreamSubscription<AppBleStatus>? _statusSub;

  // Volume and mute controls
  double _leftVolume = 1.0;
  double _rightVolume = 1.0;
  bool _leftMuted = false;
  bool _rightMuted = false;

  // Recording state
  DateTime? _recordingStartTime;
  Timer? _recordingTimer;
  Duration _recordingDuration = Duration.zero;

  // Instrument selection (separate for left and right)
  String _leftInstrument = 'Piano';
  String _rightInstrument = 'Piano';

  // Live distance display toggle
  bool _showLiveDistances = false;

  // Wave display toggle
  bool _showWaveform = true;

  // First-time guidance tip
  bool _showFirstTimeTip = false;

  @override
  bool get wantKeepAlive => true;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
  )..forward();

  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  late final Animation<Offset> _slide = Tween(
    begin: const Offset(0, 0.02),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  ));

  @override
  void initState() {
    super.initState();
    _loadVolumeSettings();
    _checkFirstTimeVisit();
    // Subscribe to BLE status changes to update UI in real-time
    _statusSub = BleController.I.statusStream.listen((status) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  Future<void> _checkFirstTimeVisit() async {
    final isFirst =
        await UserGuidanceService.instance.isFirstVisit('play_page');
    if (isFirst && mounted) {
      setState(() => _showFirstTimeTip = true);
    }
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _recordingTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadVolumeSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _leftVolume = prefs.getDouble('leftVolume') ?? 1.0;
        _rightVolume = prefs.getDouble('rightVolume') ?? 1.0;
        _leftMuted = prefs.getBool('leftMuted') ?? false;
        _rightMuted = prefs.getBool('rightMuted') ?? false;
        _showLiveDistances = prefs.getBool('showLiveDistances') ?? false;
        _showWaveform = prefs.getBool('showWaveform') ?? true;
      });
    }
  }

  Future<void> _saveVolumeSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('leftVolume', _leftVolume);
    await prefs.setDouble('rightVolume', _rightVolume);
    await prefs.setBool('leftMuted', _leftMuted);
    await prefs.setBool('rightMuted', _rightMuted);
  }

  Future<void> _toggleLiveDistances() async {
    AppHaptics.light();
    setState(() => _showLiveDistances = !_showLiveDistances);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showLiveDistances', _showLiveDistances);
  }

  Future<void> _toggleWaveform() async {
    AppHaptics.light();
    setState(() => _showWaveform = !_showWaveform);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showWaveform', _showWaveform);
  }

  void _toggleRecording() {
    if (RecordingService.instance.isRecording) {
      _stopRecording();
    } else {
      _startRecording();
    }
  }

  void _startRecording() {
    AppHaptics.medium();
    RecordingService.instance.startRecording(
      leftInstrument: _leftInstrument,
      rightInstrument: _rightInstrument,
    );
    setState(() {
      _recordingStartTime = DateTime.now();
      _recordingDuration = Duration.zero;
    });

    _recordingTimer =
        Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (mounted && _recordingStartTime != null) {
        setState(() {
          _recordingDuration = DateTime.now().difference(_recordingStartTime!);
        });
      }
    });
  }

  Future<void> _stopRecording() async {
    AppHaptics.medium();
    _recordingTimer?.cancel();
    _recordingTimer = null;

    final duration = _recordingDuration;
    setState(() {
      _recordingStartTime = null;
      _recordingDuration = Duration.zero;
    });

    if (!mounted) return;

    // Show save dialog
    final name = await showDialog<String>(
      context: context,
      builder: (context) => SaveRecordingDialog(duration: duration),
    );

    if (name != null && name.isNotEmpty) {
      try {
        final recording = await RecordingService.instance.stopRecording(
          name,
          leftVolume: _leftVolume,
          rightVolume: _rightVolume,
          leftMuted: _leftMuted,
          rightMuted: _rightMuted,
          leftInstrument: _leftInstrument,
          rightInstrument: _rightInstrument,
        );
        if (mounted) {
          final l10n = LocalizationService.instance;
          if (recording != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                  content: Text(
                      l10n.tr('recording_saved').replaceAll('{name}', name))),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.tr('recording_failed_no_events')),
                backgroundColor: Colors.red,
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          final l10n = LocalizationService.instance;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${l10n.tr("error_saving_recording")}: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } else {
      // User cancelled, just stop recording without saving
      RecordingService.instance.stopRecording(
        'cancelled',
        leftVolume: _leftVolume,
        rightVolume: _rightVolume,
        leftMuted: _leftMuted,
        rightMuted: _rightMuted,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    final s = BleController.I.status;
    if (s != AppBleStatus.connected) {
      return _NotConnectedView(
        onConnect: () async => await showDevicePicker(context),
      );
    }

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Column(
          children: [
            // Top bar with instrument selector, volume controls, and record button
            _TopBar(
              leftInstrument: _leftInstrument,
              rightInstrument: _rightInstrument,
              onLeftInstrumentChanged: (instrument) {
                setState(() => _leftInstrument = instrument);
                // Update recording service if recording
                if (RecordingService.instance.isRecording) {
                  RecordingService.instance
                      .updateInstruments(leftInstrument: instrument);
                }
              },
              onRightInstrumentChanged: (instrument) {
                setState(() => _rightInstrument = instrument);
                // Update recording service if recording
                if (RecordingService.instance.isRecording) {
                  RecordingService.instance
                      .updateInstruments(rightInstrument: instrument);
                }
              },
              isRecording: RecordingService.instance.isRecording,
              recordingDuration: _recordingDuration,
              onRecordToggle: FirebaseAuth.instance.currentUser != null
                  ? _toggleRecording
                  : null,
              // Volume controls
              leftVolume: _leftVolume,
              rightVolume: _rightVolume,
              leftMuted: _leftMuted,
              rightMuted: _rightMuted,
              onLeftVolumeChanged: (v) {
                setState(() => _leftVolume = v);
                _saveVolumeSettings();
              },
              onRightVolumeChanged: (v) {
                setState(() => _rightVolume = v);
                _saveVolumeSettings();
              },
              onLeftMuteToggle: () {
                AppHaptics.light();
                setState(() => _leftMuted = !_leftMuted);
                _saveVolumeSettings();
              },
              onRightMuteToggle: () {
                AppHaptics.light();
                setState(() => _rightMuted = !_rightMuted);
                _saveVolumeSettings();
              },
              showLiveDistances: _showLiveDistances,
              onToggleLiveDistances: _toggleLiveDistances,
              showWaveform: _showWaveform,
              onToggleWaveform: _toggleWaveform,
            ),
            // Main content with live distances overlay
            Expanded(
              child: Stack(
                children: [
                  // Main content
                  ListView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 100),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1100),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // First-time guidance tip
                              if (_showFirstTimeTip)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: GuidanceTip(
                                    message: LocalizationService.instance
                                        .tr('play_page_tip'),
                                    icon: Icons.waving_hand_rounded,
                                    accentColor: const Color(0xFF52C980),
                                    onDismiss: () {
                                      setState(() => _showFirstTimeTip = false);
                                      UserGuidanceService.instance
                                          .markTipSeen('play_page_tip');
                                    },
                                  ),
                                ),
                              // AI Suggestions for Control
                              if (FirebaseAuth.instance.currentUser !=
                                  null) ...[
                                AISuggestionsBox(
                                  page: 'control',
                                  title: LocalizationService.instance
                                      .tr('ai_sensor_tips'),
                                  showToggle: true,
                                  compact: true,
                                  onAction: (actionId) {
                                    if (actionId == 'connect_device') {
                                      showDevicePicker(context);
                                    }
                                  },
                                ),
                                const SizedBox(height: 16),
                              ],
                              // Tone player widget (replaces tone grid + audio engine)
                              Center(
                                child: TonePlayerWidget(
                                  isVisible: widget.isVisible,
                                  leftVolume: _leftVolume,
                                  rightVolume: _rightVolume,
                                  leftMuted: _leftMuted,
                                  rightMuted: _rightMuted,
                                  showLabels: true,
                                  showWaveform: _showWaveform,
                                  showLiveDistances: _showLiveDistances,
                                  leftInstrumentMode: _leftInstrument,
                                  rightInstrumentMode: _rightInstrument,
                                  enhancedMode:
                                      true, // Enhanced visuals for control page
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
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

class _NotConnectedView extends StatefulWidget {
  final VoidCallback onConnect;

  const _NotConnectedView({required this.onConnect});

  @override
  State<_NotConnectedView> createState() => _NotConnectedViewState();
}

class _NotConnectedViewState extends State<_NotConnectedView>
    with TickerProviderStateMixin {
  late AnimationController _staggerController;
  late AnimationController _pulseController;
  bool _isConnecting = false;

  late Animation<double> _iconFade;
  late Animation<double> _iconScale;
  late Animation<double> _titleFade;
  late Animation<Offset> _titleSlide;
  late Animation<double> _subtitleFade;
  late Animation<double> _buttonFade;
  late Animation<double> _buttonScale;
  late Animation<double> _cardFade;
  late Animation<Offset> _cardSlide;
  late Animation<double> _helpFade;

  static const _expOut = Cubic(0.16, 1, 0.3, 1);

  @override
  void initState() {
    super.initState();

    _staggerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();

    // Tight, overlapping intervals — everything blooms in together
    _iconFade = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOut),
    ));
    _iconScale = Tween(begin: 0.82, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.0, 0.5, curve: _expOut),
    ));

    _titleFade = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.06, 0.5, curve: Curves.easeOut),
    ));
    _titleSlide =
        Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(
      CurvedAnimation(
          parent: _staggerController,
          curve: const Interval(0.06, 0.5, curve: _expOut)),
    );

    _subtitleFade = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.1, 0.55, curve: Curves.easeOut),
    ));

    _buttonFade = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.15, 0.6, curve: Curves.easeOut),
    ));
    _buttonScale = Tween(begin: 0.92, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.15, 0.6, curve: _expOut),
    ));

    _cardFade = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.22, 0.7, curve: Curves.easeOut),
    ));
    _cardSlide =
        Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(
      CurvedAnimation(
          parent: _staggerController,
          curve: const Interval(0.22, 0.7, curve: _expOut)),
    );

    _helpFade = Tween(begin: 0.0, end: 1.0).animate(CurvedAnimation(
      parent: _staggerController,
      curve: const Interval(0.3, 0.8, curve: Curves.easeOut),
    ));

    _staggerController.forward();
  }

  @override
  void dispose() {
    _staggerController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  void _handleConnect() {
    setState(() => _isConnecting = true);
    widget.onConnect();
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) setState(() => _isConnecting = false);
    });
  }

  void _showTroubleshootingSheet() {
    final l10n = LocalizationService.instance;
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth > 700;
    // Add extra bottom margin on smaller screens to appear above navbar
    final bottomMargin = isWide ? 16.0 : 90.0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        margin:
            EdgeInsets.only(left: 16, right: 16, top: 16, bottom: bottomMargin),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A1A),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha:0.08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9F43).withValues(alpha:0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.build_rounded,
                          color: Color(0xFFFF9F43),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        l10n.tr('troubleshooting'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _TroubleshootingItem(
                    icon: Icons.refresh_rounded,
                    title: l10n.tr('restart_device'),
                    subtitle: l10n.tr('restart_device_desc'),
                  ),
                  const SizedBox(height: 16),
                  _TroubleshootingItem(
                    icon: Icons.bluetooth_searching_rounded,
                    title: l10n.tr('check_bluetooth'),
                    subtitle: l10n.tr('check_bluetooth_desc'),
                  ),
                  const SizedBox(height: 16),
                  _TroubleshootingItem(
                    icon: Icons.battery_charging_full_rounded,
                    title: l10n.tr('check_battery'),
                    subtitle: l10n.tr('check_battery_desc'),
                  ),
                  const SizedBox(height: 16),
                  _TroubleshootingItem(
                    icon: Icons.location_on_rounded,
                    title: l10n.tr('stay_close'),
                    subtitle: l10n.tr('stay_close_desc'),
                  ),
                  const SizedBox(height: 24),
                  // Try again button
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _handleConnect();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF4A90FF),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        l10n.tr('try_again'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth > 700;
    final bottomPadding = isWide ? 48.0 : 100.0;

    return Stack(
      children: [
        // Animated background radial glow
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([_staggerController, _pulseController]),
            builder: (context, _) => CustomPaint(
              painter: _BackgroundGlowPainter(
                pulse: _pulseController.value,
                opacity: _iconFade.value * 0.15,
              ),
            ),
          ),
        ),
        Center(
          child: AnimatedBuilder(
            animation: _staggerController,
            builder: (context, child) => SingleChildScrollView(
              padding: EdgeInsets.only(
                left: isWide ? 48 : 28,
                right: isWide ? 48 : 28,
                top: isWide ? 56 : 36,
                bottom: bottomPadding,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Bluetooth hero icon with breathing animation
                    FadeTransition(
                      opacity: _iconFade,
                      child: ScaleTransition(
                        scale: _iconScale,
                        child: _BluetoothHeroIcon(
                          isConnecting: _isConnecting,
                          pulseAnimation: _pulseController,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Main headline
                    FadeTransition(
                      opacity: _titleFade,
                      child: SlideTransition(
                        position: _titleSlide,
                        child: Text(
                          l10n.tr('ready_to_play'),
                          style: TextStyle(
                            fontSize: isWide ? 32 : 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.8,
                            height: 1.15,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Subtitle
                    FadeTransition(
                      opacity: _subtitleFade,
                      child: Text(
                        l10n.tr('connect_to_make_music'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: isWide ? 16 : 15,
                          color: Colors.white.withValues(alpha: 0.5),
                          height: 1.5,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),

                    // Premium connect button with scale entrance
                    FadeTransition(
                      opacity: _buttonFade,
                      child: ScaleTransition(
                        scale: _buttonScale,
                        child: _PremiumConnectButton(
                          onPressed: _handleConnect,
                          isConnecting: _isConnecting,
                        ),
                      ),
                    ),
                    const SizedBox(height: 36),

                    // Quick setup card with gradient tint
                    FadeTransition(
                      opacity: _cardFade,
                      child: SlideTransition(
                        position: _cardSlide,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.04),
                                Colors.white.withValues(alpha: 0.02),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.07),
                              width: 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF4A90FF)
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.checklist_rounded,
                                      size: 16,
                                      color: Color(0xFF4A90FF),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    l10n.tr('quick_setup'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              _ColoredSetupStep(
                                number: 1,
                                text: l10n.tr('step_turn_on_device'),
                                icon: Icons.power_settings_new_rounded,
                                color: const Color(0xFF52C980),
                              ),
                              const SizedBox(height: 14),
                              _ColoredSetupStep(
                                number: 2,
                                text: l10n.tr('step_enable_bluetooth'),
                                icon: Icons.bluetooth_rounded,
                                color: const Color(0xFF4A90FF),
                              ),
                              const SizedBox(height: 14),
                              _ColoredSetupStep(
                                number: 3,
                                text: l10n.tr('step_tap_connect'),
                                icon: Icons.touch_app_rounded,
                                color: const Color(0xFF9F6BFF),
                                isHighlighted: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Help link
                    FadeTransition(
                      opacity: _helpFade,
                      child: TextButton(
                        onPressed: _showTroubleshootingSheet,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.help_outline_rounded,
                              size: 16,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              l10n.tr('having_trouble'),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.3),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Bluetooth hero icon with breathing pulse, concentric rings, and glow
class _BluetoothHeroIcon extends StatelessWidget {
  final bool isConnecting;
  final Animation<double> pulseAnimation;

  const _BluetoothHeroIcon({
    required this.isConnecting,
    required this.pulseAnimation,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulseAnimation,
      builder: (context, child) {
        final t = pulseAnimation.value;
        final breath = (sin(t * 2 * pi) + 1) / 2;
        final breathScale = isConnecting ? 1.0 : 1.0 + breath * 0.035;

        return Transform.scale(
          scale: breathScale,
          child: SizedBox(
            width: 130,
            height: 130,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Breathing concentric rings (idle state)
                if (!isConnecting) ...[
                  Container(
                    width: 130,
                    height: 130,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF4A90FF)
                            .withValues(alpha: 0.03 + breath * 0.06),
                        width: 1,
                      ),
                    ),
                  ),
                  Container(
                    width: 104,
                    height: 104,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF4A90FF)
                            .withValues(alpha: 0.05 + breath * 0.08),
                        width: 1.5,
                      ),
                    ),
                  ),
                ],
                // Expanding rings (connecting state)
                if (isConnecting) ...[
                  _buildExpandingRing(t, 0.0),
                  _buildExpandingRing(t, 0.5),
                ],
                // Soft glow behind main circle
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF4A90FF).withValues(
                          alpha: isConnecting ? 0.2 : 0.06 + breath * 0.1,
                        ),
                        blurRadius: 32,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
                // Main circle with gradient fill
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1C2536), Color(0xFF141A24)],
                    ),
                    border: Border.all(
                      color: const Color(0xFF4A90FF).withValues(
                        alpha: isConnecting ? 0.5 : 0.18 + breath * 0.18,
                      ),
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: isConnecting
                        ? const SizedBox(
                            width: 30,
                            height: 30,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Color(0xFF4A90FF),
                            ),
                          )
                        : ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF7EB5FF), Color(0xFF4A90FF)],
                            ).createShader(bounds),
                            child: const Icon(
                              Icons.bluetooth_rounded,
                              size: 34,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildExpandingRing(double t, double offset) {
    final phase = (t + offset) % 1.0;
    final size = 76.0 + phase * 54.0;
    final ringOpacity = (1.0 - phase) * 0.35;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: const Color(0xFF4A90FF).withValues(alpha: ringOpacity),
          width: 2.0 * (1.0 - phase),
        ),
      ),
    );
  }
}

/// Premium connect button with gradient, glow, and smooth interactions
class _PremiumConnectButton extends StatefulWidget {
  final VoidCallback onPressed;
  final bool isConnecting;

  const _PremiumConnectButton({
    required this.onPressed,
    required this.isConnecting,
  });

  @override
  State<_PremiumConnectButton> createState() => _PremiumConnectButtonState();
}

class _PremiumConnectButtonState extends State<_PremiumConnectButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        child: AnimatedScale(
          scale: _isPressed
              ? 0.97
              : (_isHovered && !widget.isConnecting ? 1.02 : 1.0),
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: widget.isConnecting
                    ? [const Color(0xFF3A6BC9), const Color(0xFF3560B8)]
                    : _isHovered
                        ? [const Color(0xFF5A9AFF), const Color(0xFF7B6BFF)]
                        : [const Color(0xFF4A90FF), const Color(0xFF6A6BFF)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4A90FF).withValues(
                    alpha: widget.isConnecting
                        ? 0.15
                        : (_isHovered ? 0.35 : 0.25),
                  ),
                  blurRadius:
                      widget.isConnecting ? 12 : (_isHovered ? 28 : 20),
                  offset: const Offset(0, 6),
                  spreadRadius: -2,
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.isConnecting ? null : widget.onPressed,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 18, horizontal: 28),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.isConnecting) ...[
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          l10n.tr('connecting'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ] else ...[
                        const Icon(
                          Icons.bluetooth_rounded,
                          size: 22,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          l10n.tr('connect_my_device'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Setup step with colored icon
class _ColoredSetupStep extends StatelessWidget {
  final int number;
  final String text;
  final IconData icon;
  final Color color;
  final bool isHighlighted;

  const _ColoredSetupStep({
    required this.number,
    required this.text,
    required this.icon,
    required this.color,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Number badge
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: color.withValues(alpha:0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '$number',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Icon
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.04),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Icon(
              icon,
              size: 18,
              color: color.withValues(alpha:0.85),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Text
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color:
                  isHighlighted ? Colors.white : Colors.white.withValues(alpha:0.7),
              fontSize: 14,
              fontWeight: isHighlighted ? FontWeight.w500 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}

/// Radial background glow that pulses subtly behind the connection view
class _BackgroundGlowPainter extends CustomPainter {
  final double pulse;
  final double opacity;

  _BackgroundGlowPainter({required this.pulse, required this.opacity});

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final center = Offset(size.width / 2, size.height * 0.28);
    final radius = size.width * 0.7;
    final breath = (sin(pulse * 2 * pi) + 1) / 2;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF4A90FF)
              .withValues(alpha: opacity * (0.7 + breath * 0.3)),
          const Color(0xFF4A90FF).withValues(alpha: opacity * 0.25),
          Colors.transparent,
        ],
        stops: const [0.0, 0.35, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(_BackgroundGlowPainter old) =>
      old.pulse != pulse || old.opacity != opacity;
}

/// Troubleshooting item for the bottom sheet
class _TroubleshootingItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _TroubleshootingItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha:0.05),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 20,
            color: Colors.white.withValues(alpha:0.6),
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
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha:0.5),
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// Top bar with instrument selector, volume controls, and record button
class _TopBar extends StatefulWidget {
  final String leftInstrument;
  final String rightInstrument;
  final ValueChanged<String> onLeftInstrumentChanged;
  final ValueChanged<String> onRightInstrumentChanged;
  final bool isRecording;
  final Duration recordingDuration;
  final VoidCallback? onRecordToggle;
  final double leftVolume;
  final double rightVolume;
  final bool leftMuted;
  final bool rightMuted;
  final ValueChanged<double> onLeftVolumeChanged;
  final ValueChanged<double> onRightVolumeChanged;
  final VoidCallback onLeftMuteToggle;
  final VoidCallback onRightMuteToggle;
  final bool showLiveDistances;
  final VoidCallback onToggleLiveDistances;
  final bool showWaveform;
  final VoidCallback onToggleWaveform;

  const _TopBar({
    required this.leftInstrument,
    required this.rightInstrument,
    required this.onLeftInstrumentChanged,
    required this.onRightInstrumentChanged,
    required this.isRecording,
    required this.recordingDuration,
    this.onRecordToggle,
    required this.leftVolume,
    required this.rightVolume,
    required this.leftMuted,
    required this.rightMuted,
    required this.onLeftVolumeChanged,
    required this.onRightVolumeChanged,
    required this.onLeftMuteToggle,
    required this.onRightMuteToggle,
    required this.showLiveDistances,
    required this.onToggleLiveDistances,
    required this.showWaveform,
    required this.onToggleWaveform,
  });

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  final ScrollController _scrollController = ScrollController();
  bool _showLeftIndicator = false;
  bool _showRightIndicator = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateIndicators);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateIndicators();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateIndicators);
    _scrollController.dispose();
    super.dispose();
  }

  void _updateIndicators() {
    if (!mounted || !_scrollController.hasClients) return;

    final maxScroll = _scrollController.position.maxScrollExtent;
    final hasScrollableContent = maxScroll > 0;

    setState(() {
      _showLeftIndicator =
          hasScrollableContent && _scrollController.offset > 10;
      _showRightIndicator =
          hasScrollableContent && _scrollController.offset < maxScroll - 10;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isNarrow = screenWidth < 600;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        border: Border(
          bottom: BorderSide(
            color: Colors.white.withValues(alpha:0.1),
            width: 1,
          ),
        ),
      ),
      child: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              return Listener(
                onPointerSignal: (pointerSignal) {
                  if (pointerSignal is PointerScrollEvent) {
                    final newOffset =
                        _scrollController.offset + pointerSignal.scrollDelta.dy;
                    _scrollController.jumpTo(newOffset.clamp(
                      0.0,
                      _scrollController.position.maxScrollExtent,
                    ));
                  }
                },
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                    },
                  ),
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: constraints.maxWidth,
                      ),
                      child: IntrinsicHeight(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isNarrow ? 12 : 20,
                            vertical: isNarrow ? 28 : 24,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Dual instrument selector
                              _DualInstrumentSelector(
                                leftInstrument: widget.leftInstrument,
                                rightInstrument: widget.rightInstrument,
                                onLeftInstrumentChanged:
                                    widget.onLeftInstrumentChanged,
                                onRightInstrumentChanged:
                                    widget.onRightInstrumentChanged,
                                isCompact: isNarrow,
                              ),
                              SizedBox(width: isNarrow ? 6 : 12),
                              // Volume controls with max width
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 500,
                                  minWidth: 280,
                                ),
                                child: _CompactVolumeControls(
                                  leftVolume: widget.leftVolume,
                                  rightVolume: widget.rightVolume,
                                  leftMuted: widget.leftMuted,
                                  rightMuted: widget.rightMuted,
                                  onLeftVolumeChanged:
                                      widget.onLeftVolumeChanged,
                                  onRightVolumeChanged:
                                      widget.onRightVolumeChanged,
                                  onLeftMuteToggle: widget.onLeftMuteToggle,
                                  onRightMuteToggle: widget.onRightMuteToggle,
                                  isCompact: isNarrow,
                                ),
                              ),
                              SizedBox(width: isNarrow ? 6 : 12),
                              // Record button (compact version for top bar)
                              if (widget.onRecordToggle != null)
                                _CompactRecordButton(
                                  isRecording: widget.isRecording,
                                  duration: widget.recordingDuration,
                                  onToggle: widget.onRecordToggle!,
                                  isCompact: isNarrow,
                                ),
                              SizedBox(width: isNarrow ? 6 : 12),
                              // Live distances toggle button
                              _LiveDistancesToggle(
                                isEnabled: widget.showLiveDistances,
                                onToggle: widget.onToggleLiveDistances,
                                isCompact: isNarrow,
                              ),
                              SizedBox(width: isNarrow ? 6 : 12),
                              // Waveform display toggle button
                              _WaveformToggle(
                                isEnabled: widget.showWaveform,
                                onToggle: widget.onToggleWaveform,
                                isCompact: isNarrow,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          // Left scroll indicator
          if (_showLeftIndicator)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Container(
                  width: 60,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha:0.8),
                        Colors.black.withValues(alpha:0.6),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.chevron_left,
                      color: Colors.white.withValues(alpha:0.9),
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          // Right scroll indicator
          if (_showRightIndicator)
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Container(
                  width: 60,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [
                        Colors.black.withValues(alpha:0.8),
                        Colors.black.withValues(alpha:0.6),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.chevron_right,
                      color: Colors.white.withValues(alpha:0.9),
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// Dual instrument selector with dialog
class _DualInstrumentSelector extends StatelessWidget {
  final String leftInstrument;
  final String rightInstrument;
  final ValueChanged<String> onLeftInstrumentChanged;
  final ValueChanged<String> onRightInstrumentChanged;
  final bool isCompact;

  const _DualInstrumentSelector({
    required this.leftInstrument,
    required this.rightInstrument,
    required this.onLeftInstrumentChanged,
    required this.onRightInstrumentChanged,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    String getInstrumentName(String instrument) {
      if (instrument == 'Piano') {
        return l10n.tr('instrument_piano');
      } else if (instrument == 'Flute') {
        return l10n.tr('instrument_flute');
      } else if (instrument == 'Simple') {
        return l10n.tr('instrument_simple');
      } else if (instrument.startsWith('preset:')) {
        // Custom preset - extract name from presets list
        final presetId = instrument.substring(7);
        final presets = SoundPresetService.instance.presets;
        final preset = presets.where((p) => p.id == presetId).firstOrNull;
        return preset?.name ?? l10n.tr('instrument_simple');
      } else {
        return l10n.tr('instrument_simple');
      }
    }

    return GestureDetector(
      onTap: () => _showInstrumentDialog(context),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 12 : 16,
          vertical: isCompact ? 10 : 10,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha:0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha:0.15),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _getInstrumentIcon(leftInstrument),
              size: isCompact ? 20 : 20,
              color: Colors.white.withValues(alpha:0.8),
            ),
            SizedBox(width: isCompact ? 6 : 6),
            Flexible(
              child: Text(
                '${l10n.tr('left_short')}: ${getInstrumentName(leftInstrument)}',
                style: TextStyle(
                  fontSize: isCompact ? 14 : 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: isCompact ? 10 : 12),
            Container(
              width: 1,
              height: isCompact ? 20 : 20,
              color: Colors.white.withValues(alpha:0.2),
            ),
            SizedBox(width: isCompact ? 10 : 12),
            Icon(
              _getInstrumentIcon(rightInstrument),
              size: isCompact ? 20 : 20,
              color: Colors.white.withValues(alpha:0.8),
            ),
            SizedBox(width: isCompact ? 6 : 6),
            Flexible(
              child: Text(
                '${l10n.tr('right_short')}: ${getInstrumentName(rightInstrument)}',
                style: TextStyle(
                  fontSize: isCompact ? 14 : 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: isCompact ? 8 : 8),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: isCompact ? 20 : 20,
              color: Colors.white.withValues(alpha:0.5),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getInstrumentIcon(String instrument) {
    // Handle custom presets
    if (instrument.startsWith('preset:')) {
      return Icons.tune_rounded;
    }
    switch (instrument) {
      case 'Piano':
        return Icons.piano_rounded;
      case 'Flute':
        return Icons.music_note_rounded;
      case 'Simple':
      default:
        return Icons.audiotrack_rounded;
    }
  }

  void _showInstrumentDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => _InstrumentSelectionDialog(
        leftInstrument: leftInstrument,
        rightInstrument: rightInstrument,
        onLeftInstrumentChanged: onLeftInstrumentChanged,
        onRightInstrumentChanged: onRightInstrumentChanged,
      ),
    );
  }
}

// Dialog for selecting left and right instruments
class _InstrumentSelectionDialog extends StatefulWidget {
  final String leftInstrument;
  final String rightInstrument;
  final ValueChanged<String> onLeftInstrumentChanged;
  final ValueChanged<String> onRightInstrumentChanged;

  const _InstrumentSelectionDialog({
    required this.leftInstrument,
    required this.rightInstrument,
    required this.onLeftInstrumentChanged,
    required this.onRightInstrumentChanged,
  });

  @override
  State<_InstrumentSelectionDialog> createState() =>
      _InstrumentSelectionDialogState();
}

class _InstrumentSelectionDialogState
    extends State<_InstrumentSelectionDialog> {
  late String _leftInstrument;
  late String _rightInstrument;
  List<SoundPreset> _presets = [];
  StreamSubscription<List<SoundPreset>>? _presetsSub;
  final ScrollController _leftPresetsScrollController = ScrollController();
  final ScrollController _rightPresetsScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _leftInstrument = widget.leftInstrument;
    _rightInstrument = widget.rightInstrument;
    _presets = SoundPresetService.instance.presets;
    _presetsSub = SoundPresetService.instance.presetsStream.listen((presets) {
      if (mounted) {
        setState(() => _presets = presets);
      }
    });
  }

  @override
  void dispose() {
    _presetsSub?.cancel();
    _leftPresetsScrollController.dispose();
    _rightPresetsScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final screenHeight = MediaQuery.of(context).size.height;
    final isCompact = screenHeight < 700;

    return Dialog(
      backgroundColor: const Color(0xFF1A1A1A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: 16,
        vertical: isCompact ? 24 : 40,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: screenHeight * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: Colors.white.withValues(alpha:0.1)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4A90FF).withValues(alpha:0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      color: Color(0xFF4A90FF),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    l10n.tr('select_instruments'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: Icon(Icons.close, color: Colors.white.withValues(alpha:0.5)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Content
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left side selector
                    _buildEnhancedSideSelector(
                      l10n.tr('left_side'),
                      _leftInstrument,
                      (value) {
                        setState(() => _leftInstrument = value);
                        if (RecordingService.instance.isRecording) {
                          RecordingService.instance
                              .updateInstruments(leftInstrument: value);
                        }
                      },
                      const Color(0xFF4A90FF),
                      _leftPresetsScrollController,
                    ),
                    const SizedBox(height: 24),
                    // Right side selector
                    _buildEnhancedSideSelector(
                      l10n.tr('right_side'),
                      _rightInstrument,
                      (value) {
                        setState(() => _rightInstrument = value);
                        if (RecordingService.instance.isRecording) {
                          RecordingService.instance
                              .updateInstruments(rightInstrument: value);
                        }
                      },
                      const Color(0xFF52C980),
                      _rightPresetsScrollController,
                    ),
                  ],
                ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha:0.1)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        l10n.tr('cancel'),
                        style: TextStyle(color: Colors.white.withValues(alpha:0.6)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        widget.onLeftInstrumentChanged(_leftInstrument);
                        widget.onRightInstrumentChanged(_rightInstrument);
                        Navigator.of(context).pop();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF4A90FF),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        l10n.tr('apply'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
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

  Widget _buildEnhancedSideSelector(
    String label,
    String selectedInstrument,
    ValueChanged<String> onChanged,
    Color accentColor,
    ScrollController presetsScrollController,
  ) {
    final l10n = LocalizationService.instance;
    final builtInInstruments = ['Piano', 'Flute', 'Simple'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha:0.9),
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Built-in instruments section
        Text(
          l10n.tr('built_in_sounds'),
          style: TextStyle(
            color: Colors.white.withValues(alpha:0.5),
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: builtInInstruments.map((instrument) {
            final isSelected = selectedInstrument == instrument;
            return _InstrumentChip(
              name: _getInstrumentName(instrument),
              icon: _getInstrumentIcon(instrument),
              isSelected: isSelected,
              accentColor: accentColor,
              onTap: () => onChanged(instrument),
            );
          }).toList(),
        ),

        // My Modes section (custom presets)
        if (_presets.isNotEmpty || FirebaseAuth.instance.currentUser != null) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                l10n.tr('my_sound_modes'),
                style: TextStyle(
                  color: Colors.white.withValues(alpha:0.5),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (FirebaseAuth.instance.currentUser != null)
                TextButton.icon(
                  onPressed: () => _showCreatePresetDialog(),
                  icon: Icon(Icons.add_rounded, size: 16, color: accentColor),
                  label: Text(
                    l10n.tr('create_new'),
                    style: TextStyle(fontSize: 12, color: accentColor),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_presets.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha:0.08),
                  style: BorderStyle.solid,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 20,
                    color: Colors.white.withValues(alpha:0.4),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.tr('no_custom_presets_hint'),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha:0.5),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 90,
              child: ShaderMask(
                shaderCallback: (Rect bounds) {
                  return LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Colors.transparent,
                      Colors.white,
                      Colors.white,
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.03, 0.97, 1.0],
                  ).createShader(bounds);
                },
                blendMode: BlendMode.dstIn,
                child: Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent) {
                      final offset = presetsScrollController.offset + event.scrollDelta.dy;
                      presetsScrollController.jumpTo(
                        offset.clamp(
                          0.0,
                          presetsScrollController.position.maxScrollExtent,
                        ),
                      );
                    }
                  },
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: ListView.separated(
                      controller: presetsScrollController,
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      itemCount: _presets.length,
                      separatorBuilder: (context, index) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final preset = _presets[index];
                        final presetInstrumentId = 'preset:${preset.id}';
                        final isSelected = selectedInstrument == presetInstrumentId;
                        return _HorizontalPresetChip(
                          preset: preset,
                          isSelected: isSelected,
                          accentColor: accentColor,
                          onTap: () => onChanged(presetInstrumentId),
                          onEdit: () => _showEditPresetDialog(preset),
                          onRename: () => _showRenamePresetDialog(preset),
                          onDelete: () => _showDeletePresetDialog(preset),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  String _getInstrumentName(String instrument) {
    final l10n = LocalizationService.instance;
    switch (instrument) {
      case 'Piano':
        return l10n.tr('instrument_piano');
      case 'Flute':
        return l10n.tr('instrument_flute');
      case 'Simple':
        return l10n.tr('instrument_simple');
      default:
        // Check if it's a custom preset
        if (instrument.startsWith('preset:')) {
          final presetId = instrument.substring(7);
          final presets = SoundPresetService.instance.presets;
          final preset = presets.where((p) => p.id == presetId).firstOrNull;
          return preset?.name ?? l10n.tr('instrument_simple');
        }
        return l10n.tr('instrument_simple');
    }
  }

  IconData _getInstrumentIcon(String instrument) {
    switch (instrument) {
      case 'Piano':
        return Icons.piano_rounded;
      case 'Flute':
        return Icons.music_note_rounded;
      case 'Simple':
        return Icons.audiotrack_rounded;
      default:
        // Custom presets use tune icon
        if (instrument.startsWith('preset:')) {
          return Icons.tune_rounded;
        }
        return Icons.audiotrack_rounded;
    }
  }

  Future<void> _showCreatePresetDialog() async {
    final result = await showDialog<SoundPreset>(
      context: context,
      builder: (context) => const PresetEditorDialog(),
    );
    if (result != null && mounted) {
      // Optionally select the newly created preset
    }
  }

  Future<void> _showEditPresetDialog(SoundPreset preset) async {
    await showDialog<SoundPreset>(
      context: context,
      builder: (context) => PresetEditorDialog(preset: preset),
    );
  }

  Future<void> _showRenamePresetDialog(SoundPreset preset) async {
    await showDialog<bool>(
      context: context,
      builder: (context) => PresetRenameDialog(preset: preset),
    );
  }

  Future<void> _showDeletePresetDialog(SoundPreset preset) async {
    final deleted = await showDialog<bool>(
      context: context,
      builder: (context) => PresetDeleteDialog(preset: preset),
    );
    if (deleted == true && mounted) {
      // If the deleted preset was selected, reset to Piano
      final presetInstrumentId = 'preset:${preset.id}';
      if (_leftInstrument == presetInstrumentId) {
        setState(() => _leftInstrument = 'Piano');
        // Also update the actual widget state
        widget.onLeftInstrumentChanged('Piano');
      }
      if (_rightInstrument == presetInstrumentId) {
        setState(() => _rightInstrument = 'Piano');
        // Also update the actual widget state
        widget.onRightInstrumentChanged('Piano');
      }
    }
  }
}

/// Chip for built-in instruments
class _InstrumentChip extends StatelessWidget {
  final String name;
  final IconData icon;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  const _InstrumentChip({
    required this.name,
    required this.icon,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha:0.15)
                : Colors.white.withValues(alpha:0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? accentColor.withValues(alpha:0.5)
                  : Colors.white.withValues(alpha:0.1),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected ? accentColor : Colors.white.withValues(alpha:0.7),
              ),
              const SizedBox(width: 8),
              Text(
                name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? accentColor : Colors.white.withValues(alpha:0.8),
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_circle_rounded, size: 16, color: accentColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Chip for custom preset with management options
// ignore: unused_element
class _CustomPresetChip extends StatelessWidget {
  final SoundPreset preset;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _CustomPresetChip({
    required this.preset,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
    required this.onEdit,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha:0.15)
                : Colors.white.withValues(alpha:0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? accentColor.withValues(alpha:0.5)
                  : Colors.white.withValues(alpha:0.08),
            ),
          ),
          child: Row(
            children: [
              // Mini harmonic preview
              _MiniPresetPreview(levels: preset.harmonicLevels),
              const SizedBox(width: 12),
              // Name
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: isSelected ? accentColor : Colors.white,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _getEffectsSummary(),
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.white.withValues(alpha:0.4),
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(Icons.check_circle_rounded, size: 18, color: accentColor),
              // Options menu
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: Colors.white.withValues(alpha:0.4),
                ),
                padding: EdgeInsets.zero,
                color: const Color(0xFF2A2A2A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'edit':
                      onEdit();
                      break;
                    case 'rename':
                      onRename();
                      break;
                    case 'delete':
                      onDelete();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 18, color: Colors.white.withValues(alpha:0.7)),
                        const SizedBox(width: 10),
                        Text(l10n.tr('modify'), style: const TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: [
                        Icon(Icons.edit_rounded, size: 18, color: Colors.white.withValues(alpha:0.7)),
                        const SizedBox(width: 10),
                        Text(l10n.tr('rename'), style: const TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        const Icon(Icons.delete_rounded, size: 18, color: Color(0xFFFF5252)),
                        const SizedBox(width: 10),
                        Text(l10n.tr('delete'), style: const TextStyle(color: Color(0xFFFF5252))),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getEffectsSummary() {
    final effects = <String>[];
    if (preset.effects.beating) effects.add('Beat');
    if (preset.effects.inharmonicity) effects.add('Inh');
    if (preset.effects.attackSweep) effects.add('Atk');
    if (preset.effects.breathNoise) effects.add('Breath');
    if (effects.isEmpty) return 'No effects';
    return effects.join(' • ');
  }
}

/// Mini harmonic preview for preset chips
class _MiniPresetPreview extends StatelessWidget {
  final List<double> levels;

  const _MiniPresetPreview({required this.levels});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 24,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.06),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(8.clamp(0, levels.length), (index) {
          final level = index < levels.length ? levels[index] : 0.0;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0.3),
              child: FractionallySizedBox(
                heightFactor: level.clamp(0.1, 1.0),
                alignment: Alignment.bottomCenter,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(1),
                    color: _getBarColor(index),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Color _getBarColor(int index) {
    final colors = [
      const Color(0xFF4A90FF),
      const Color(0xFF52C980),
      const Color(0xFF9F6BFF),
      const Color(0xFFFF9F43),
      const Color(0xFFFF6B9D),
      const Color(0xFF00BCD4),
      const Color(0xFFE91E63),
      const Color(0xFF8BC34A),
    ];
    return colors[index % colors.length].withValues(alpha:0.8);
  }
}

/// Horizontal preset chip for scrollable list
class _HorizontalPresetChip extends StatelessWidget {
  final SoundPreset preset;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _HorizontalPresetChip({
    required this.preset,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
    required this.onEdit,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 120,
          padding: const EdgeInsets.only(left: 10, right: 4, top: 6, bottom: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? accentColor.withValues(alpha:0.15)
                : Colors.white.withValues(alpha:0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? accentColor.withValues(alpha:0.5)
                  : Colors.white.withValues(alpha:0.08),
            ),
          ),
          child: Row(
            children: [
              // Left side: preview + name
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Mini harmonic preview
                        _MiniPresetPreview(levels: preset.harmonicLevels),
                        const SizedBox(width: 6),
                        if (isSelected)
                          Icon(Icons.check_circle_rounded, size: 14, color: accentColor),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Name
                    Text(
                      preset.name,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: isSelected ? accentColor : Colors.white,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // 3-dot menu
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: Colors.white.withValues(alpha:0.5),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                iconSize: 18,
                color: const Color(0xFF2A2A2A),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'edit':
                      onEdit();
                      break;
                    case 'rename':
                      onRename();
                      break;
                    case 'delete':
                      onDelete();
                      break;
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 18, color: Colors.white.withValues(alpha:0.7)),
                        const SizedBox(width: 10),
                        Text(l10n.tr('modify'), style: const TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: [
                        Icon(Icons.edit_rounded, size: 18, color: Colors.white.withValues(alpha:0.7)),
                        const SizedBox(width: 10),
                        Text(l10n.tr('rename'), style: const TextStyle(color: Colors.white)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        const Icon(Icons.delete_rounded, size: 18, color: Color(0xFFFF5252)),
                        const SizedBox(width: 10),
                        Text(l10n.tr('delete'), style: const TextStyle(color: Color(0xFFFF5252))),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Compact record button for top bar
class _CompactRecordButton extends StatelessWidget {
  final bool isRecording;
  final Duration duration;
  final VoidCallback onToggle;
  final bool isCompact;

  const _CompactRecordButton({
    required this.isRecording,
    required this.duration,
    required this.onToggle,
    this.isCompact = false,
  });

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: isCompact ? 14 : 20,
            vertical: isCompact ? 12 : 14,
          ),
          decoration: BoxDecoration(
            color: isRecording
                ? const Color(0xFFFF5252).withValues(alpha:0.15)
                : const Color(0xFF4CAF50).withValues(alpha:0.15),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isRecording
                  ? const Color(0xFFFF5252).withValues(alpha:0.4)
                  : const Color(0xFF4CAF50).withValues(alpha:0.4),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isRecording
                    ? Icons.stop_rounded
                    : Icons.fiber_manual_record_rounded,
                size: isCompact ? 20 : 22,
                color: isRecording
                    ? const Color(0xFFFF5252)
                    : const Color(0xFF4CAF50),
              ),
              SizedBox(width: isCompact ? 8 : 10),
              Text(
                isRecording ? _formatDuration(duration) : l10n.tr('record'),
                style: TextStyle(
                  fontSize: isCompact ? 14 : 15,
                  fontWeight: FontWeight.w600,
                  color: isRecording
                      ? const Color(0xFFFF5252)
                      : const Color(0xFF4CAF50),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Compact volume controls for top bar
class _CompactVolumeControls extends StatelessWidget {
  final double leftVolume;
  final double rightVolume;
  final bool leftMuted;
  final bool rightMuted;
  final ValueChanged<double> onLeftVolumeChanged;
  final ValueChanged<double> onRightVolumeChanged;
  final VoidCallback onLeftMuteToggle;
  final VoidCallback onRightMuteToggle;
  final bool isCompact;

  const _CompactVolumeControls({
    required this.leftVolume,
    required this.rightVolume,
    required this.leftMuted,
    required this.rightMuted,
    required this.onLeftVolumeChanged,
    required this.onRightVolumeChanged,
    required this.onLeftMuteToggle,
    required this.onRightMuteToggle,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Row(
      children: [
        // Left volume control
        Expanded(
          child: _CompactVolumeSlider(
            label: l10n.tr('left_short'),
            volume: leftVolume,
            isMuted: leftMuted,
            onVolumeChanged: onLeftVolumeChanged,
            onMuteToggle: onLeftMuteToggle,
            accentColor: const Color(0xFF4A90FF), // Blue for left
            isCompact: isCompact,
          ),
        ),
        SizedBox(width: isCompact ? 8 : 12),
        // Right volume control
        Expanded(
          child: _CompactVolumeSlider(
            label: l10n.tr('right_short'),
            volume: rightVolume,
            isMuted: rightMuted,
            onVolumeChanged: onRightVolumeChanged,
            onMuteToggle: onRightMuteToggle,
            accentColor: const Color(0xFF9F6BFF), // Purple for right
            isCompact: isCompact,
          ),
        ),
      ],
    );
  }
}

// Compact volume slider for top bar
class _CompactVolumeSlider extends StatelessWidget {
  final String label;
  final double volume;
  final bool isMuted;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onMuteToggle;
  final Color accentColor;
  final bool isCompact;

  const _CompactVolumeSlider({
    required this.label,
    required this.volume,
    required this.isMuted,
    required this.onVolumeChanged,
    required this.onMuteToggle,
    required this.accentColor,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 12,
        vertical: isCompact ? 8 : 8,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Colors.white.withValues(alpha:0.10),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // Mute button
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onMuteToggle,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: EdgeInsets.all(isCompact ? 6 : 6),
                decoration: BoxDecoration(
                  color: isMuted
                      ? accentColor.withValues(alpha:0.15)
                      : Colors.white.withValues(alpha:0.06),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isMuted
                        ? accentColor.withValues(alpha:0.4)
                        : Colors.white.withValues(alpha:0.10),
                    width: 1,
                  ),
                ),
                child: Icon(
                  isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  size: isCompact ? 16 : 16,
                  color: isMuted ? accentColor : Colors.white.withValues(alpha:0.8),
                ),
              ),
            ),
          ),
          SizedBox(width: isCompact ? 8 : 8),
          // Label
          Text(
            label,
            style: TextStyle(
              fontSize: isCompact ? 12 : 12,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha:0.7),
            ),
          ),
          SizedBox(width: isCompact ? 8 : 8),
          // Slider
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: isCompact ? 4 : 4,
                thumbShape: RoundSliderThumbShape(
                  enabledThumbRadius: isCompact ? 7 : 7,
                ),
                overlayShape: RoundSliderOverlayShape(
                  overlayRadius: isCompact ? 14 : 14,
                ),
                activeTrackColor:
                    isMuted ? Colors.grey.withValues(alpha:0.3) : accentColor,
                inactiveTrackColor: Colors.white.withValues(alpha:0.1),
                thumbColor: isMuted ? Colors.grey : accentColor,
                overlayColor: isMuted
                    ? Colors.grey.withValues(alpha:0.1)
                    : accentColor.withValues(alpha:0.2),
              ),
              child: Slider(
                value: volume,
                min: 0.0,
                max: 1.0,
                onChanged: isMuted ? null : onVolumeChanged,
                onChangeEnd: (_) => AppHaptics.light(),
              ),
            ),
          ),
          SizedBox(width: isCompact ? 6 : 6),
          // Percentage
          SizedBox(
            width: isCompact ? 36 : 36,
            child: Text(
              '${(volume * 100).round()}%',
              style: TextStyle(
                fontSize: isCompact ? 11 : 11,
                fontWeight: FontWeight.w600,
                color: isMuted
                    ? Colors.white.withValues(alpha:0.3)
                    : Colors.white.withValues(alpha:0.7),
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

// Toggle button for live distances display
class _LiveDistancesToggle extends StatelessWidget {
  final bool isEnabled;
  final VoidCallback onToggle;
  final bool isCompact;

  const _LiveDistancesToggle({
    required this.isEnabled,
    required this.onToggle,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Tooltip(
      message: l10n.tr('show_live_distances'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 14 : 18,
              vertical: isCompact ? 12 : 14,
            ),
            decoration: BoxDecoration(
              color: isEnabled
                  ? const Color(0xFF00BCD4).withValues(alpha:0.15)
                  : Colors.white.withValues(alpha:0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isEnabled
                    ? const Color(0xFF00BCD4).withValues(alpha:0.4)
                    : Colors.white.withValues(alpha:0.15),
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isEnabled
                      ? Icons.straighten_rounded
                      : Icons.straighten_outlined,
                  size: isCompact ? 20 : 22,
                  color: isEnabled
                      ? const Color(0xFF00BCD4)
                      : Colors.white.withValues(alpha:0.7),
                ),
                if (!isCompact) ...[
                  const SizedBox(width: 8),
                  Text(
                    l10n.tr('mm'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isEnabled
                          ? const Color(0xFF00BCD4)
                          : Colors.white.withValues(alpha:0.7),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Toggle button for waveform display
class _WaveformToggle extends StatelessWidget {
  final bool isEnabled;
  final VoidCallback onToggle;
  final bool isCompact;

  const _WaveformToggle({
    required this.isEnabled,
    required this.onToggle,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Tooltip(
      message: l10n.tr('show_waveform'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 14 : 18,
              vertical: isCompact ? 12 : 14,
            ),
            decoration: BoxDecoration(
              color: isEnabled
                  ? const Color(0xFF9D7BF2).withValues(alpha:0.15)
                  : Colors.white.withValues(alpha:0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isEnabled
                    ? const Color(0xFF9D7BF2).withValues(alpha:0.4)
                    : Colors.white.withValues(alpha:0.15),
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isEnabled ? Icons.waves_rounded : Icons.waves_outlined,
                  size: isCompact ? 20 : 22,
                  color: isEnabled
                      ? const Color(0xFF9D7BF2)
                      : Colors.white.withValues(alpha:0.7),
                ),
                if (!isCompact) ...[
                  const SizedBox(width: 8),
                  Text(
                    l10n.tr('waves'),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isEnabled
                          ? const Color(0xFF9D7BF2)
                          : Colors.white.withValues(alpha:0.7),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
