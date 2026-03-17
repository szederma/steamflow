// lib/pages/onboarding/widgets/slide_contents.dart
import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';
import 'phone_frame_mock.dart';
import 'mock_waveform_view.dart';
import 'dori_narration_bubble.dart';

// ==================== SLIDE 1: Meet Dóri + What STEAMflow is ====================

class Slide1Content extends StatelessWidget {
  final double shimmerProgress;
  final double breathingScale;
  final GlobalKey<DoriNarrationBubbleState>? narrationKey;

  const Slide1Content({
    super.key,
    required this.shimmerProgress,
    required this.breathingScale,
    this.narrationKey,
  });

  @override
  Widget build(BuildContext context) {
    return PhoneFrameMock(
      child: Column(
        children: [
          const MockTopBar(title: 'STEAMflow'),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  // Two main tiles
                  Row(
                    children: [
                      Expanded(
                        child: MockCard(
                          title: 'Connect Device',
                          icon: Icons.bluetooth_rounded,
                          iconColor: AppTheme.primaryColor,
                          showShimmer: true,
                          shimmerProgress: shimmerProgress,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  MockCard(
                    title: 'Learn',
                    subtitle: 'Interactive lessons',
                    icon: Icons.school_rounded,
                    iconColor: AppTheme.accentPurple,
                  ),
                  const SizedBox(height: 8),
                  // Ask Dóri tile (smaller)
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppTheme.accentPurple.withValues(alpha:0.15),
                                AppTheme.primaryColor.withValues(alpha:0.1),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppTheme.accentPurple.withValues(alpha:0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const DoriAvatarSmall(size: 24),
                              const SizedBox(width: 8),
                              Text(
                                'Ask Dóri',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha:0.9),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
          const MockBottomNav(selectedIndex: 0),
        ],
      ),
    );
  }
}

// ==================== SLIDE 2: BLE Connection & Device Pairing ====================

class Slide2Content extends StatefulWidget {
  final double bleIconOpacity;
  final bool showConnected;
  final GlobalKey<DoriNarrationBubbleState>? narrationKey;

  const Slide2Content({
    super.key,
    required this.bleIconOpacity,
    required this.showConnected,
    this.narrationKey,
  });

  @override
  State<Slide2Content> createState() => _Slide2ContentState();
}

class _Slide2ContentState extends State<Slide2Content> {
  @override
  Widget build(BuildContext context) {
    return PhoneFrameMock(
      child: Column(
        children: [
          const MockTopBar(title: 'Connect'),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  // Status chip
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Opacity(
                        opacity: widget.bleIconOpacity,
                        child: Icon(
                          Icons.bluetooth_rounded,
                          size: 16,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const MockChip(
                        label: 'Bluetooth',
                        color: AppTheme.primaryColor,
                        icon: Icons.check_circle_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Device list
                  _DeviceCard(
                    name: 'STEAMflow-01',
                    isSelected: true,
                    isConnected: widget.showConnected,
                    isExpanded: widget.showConnected,
                  ),
                  const SizedBox(height: 8),
                  _DeviceCard(
                    name: 'STEAMflow-02',
                    isSelected: false,
                    isConnected: false,
                  ),
                  const SizedBox(height: 8),
                  if (!widget.showConnected)
                    _SearchingIndicator(),
                  const Spacer(),
                ],
              ),
            ),
          ),
          const MockBottomNav(selectedIndex: 1),
        ],
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final String name;
  final bool isSelected;
  final bool isConnected;
  final bool isExpanded;

  const _DeviceCard({
    required this.name,
    required this.isSelected,
    required this.isConnected,
    this.isExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: EdgeInsets.all(isExpanded ? 14 : 12),
      decoration: BoxDecoration(
        color: isSelected
            ? AppTheme.primaryColor.withValues(alpha:0.1)
            : Colors.white.withValues(alpha:0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected
              ? AppTheme.primaryColor.withValues(alpha:0.4)
              : Colors.white.withValues(alpha:0.05),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha:0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.sensors_rounded,
              size: 16,
              color: AppTheme.primaryColor,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha:0.9),
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    isConnected ? 'Connected' : 'Available',
                    key: ValueKey(isConnected),
                    style: TextStyle(
                      fontSize: 10,
                      color: isConnected
                          ? AppTheme.successColor
                          : Colors.white.withValues(alpha:0.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isSelected && !isConnected)
            const MockButton(label: 'Connect', isSmall: true),
          if (isConnected)
            Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: AppTheme.successColor,
            ),
        ],
      ),
    );
  }
}

class _SearchingIndicator extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: AppTheme.textSecondary.withValues(alpha:0.5),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Searching...',
            style: TextStyle(
              fontSize: 11,
              color: AppTheme.textSecondary.withValues(alpha:0.6),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== SLIDE 3: Instrument Control (Sound + Motion) ====================

class Slide3Content extends StatelessWidget {
  final int distanceCm;
  final double waveformProgress;
  final double waveformAmplitude;
  final double pitchValue;
  final double volumeValue;

  const Slide3Content({
    super.key,
    required this.distanceCm,
    required this.waveformProgress,
    required this.waveformAmplitude,
    required this.pitchValue,
    required this.volumeValue,
  });

  @override
  Widget build(BuildContext context) {
    return PhoneFrameMock(
      child: Column(
        children: [
          const MockTopBar(title: 'Control'),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  const SizedBox(height: 8),
                  // Distance and Live indicator
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(width: 10),
                      MockDistanceDisplay(distanceCm: distanceCm),
                      const MockLiveIndicator(),
                      const SizedBox(width: 10),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Waveform
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha:0.03),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha:0.05),
                      ),
                    ),
                    child: MockWaveformView(
                      progress: waveformProgress,
                      amplitude: waveformAmplitude,
                      height: 50,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Controls
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha:0.03),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha:0.05),
                      ),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: MockSlider(
                            label: 'Pitch',
                            value: pitchValue,
                            activeColor: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: MockSlider(
                            label: 'Volume',
                            value: volumeValue,
                            activeColor: AppTheme.accentPurple,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            MockSegmentedControl(
                              options: ['Tone', 'Scale', 'FX'],
                              selectedIndex: 0,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
          const MockBottomNav(selectedIndex: 1),
        ],
      ),
    );
  }
}

// ==================== SLIDE 4: Learn Section + Guided Tasks ====================

class Slide4Content extends StatelessWidget {
  final double progressRingValue;
  final double startButtonGlow;
  final GlobalKey<DoriNarrationBubbleState>? narrationKey;

  const Slide4Content({
    super.key,
    required this.progressRingValue,
    required this.startButtonGlow,
    this.narrationKey,
  });

  @override
  Widget build(BuildContext context) {
    return PhoneFrameMock(
      child: Stack(
        children: [
          Column(
            children: [
              const MockTopBar(title: 'Learn'),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    children: [
                      const SizedBox(height: 8),
                      // Lesson cards
                      _LessonCard(
                        title: 'Sound Waves: Basics',
                        duration: '5 min',
                        progressRingValue: progressRingValue,
                        startButtonGlow: startButtonGlow,
                        isFirst: true,
                      ),
                      const SizedBox(height: 8),
                      const _LessonCard(
                        title: 'Frequency & Pitch',
                        duration: '7 min',
                        progressRingValue: 0,
                        startButtonGlow: 0,
                      ),
                      const SizedBox(height: 8),
                      const _LessonCard(
                        title: 'Amplitude & Volume',
                        duration: '6 min',
                        progressRingValue: 0,
                        startButtonGlow: 0,
                      ),
                      const Spacer(),
                    ],
                  ),
                ),
              ),
              const MockBottomNav(selectedIndex: 2),
            ],
          ),
          // Floating "Ask Dóri" button
          Positioned(
            right: 16,
            bottom: 56,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.accentPurple.withValues(alpha:0.3),
                    AppTheme.primaryColor.withValues(alpha:0.3),
                  ],
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.accentPurple.withValues(alpha:0.5),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.accentPurple.withValues(alpha:0.3),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: const Text('🧑‍🏫', style: TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }
}

class _LessonCard extends StatelessWidget {
  final String title;
  final String duration;
  final double progressRingValue;
  final double startButtonGlow;
  final bool isFirst;

  const _LessonCard({
    required this.title,
    required this.duration,
    required this.progressRingValue,
    required this.startButtonGlow,
    this.isFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withValues(alpha:0.05),
        ),
      ),
      child: Row(
        children: [
          MockProgressRing(
            progress: progressRingValue,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha:0.9),
                  ),
                ),
                const SizedBox(height: 2),
                MockChip(
                  label: duration,
                  color: AppTheme.textSecondary,
                ),
              ],
            ),
          ),
          MockButton(
            label: 'Start',
            isSmall: true,
            glowIntensity: isFirst ? startButtonGlow : null,
          ),
        ],
      ),
    );
  }
}
