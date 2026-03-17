// lib/pages/onboarding/widgets/phone_frame_mock.dart
import 'package:flutter/material.dart';
import '../../../theme/app_theme.dart';

/// Phone frame container that looks like a device screenshot
/// Rounded rectangle, 18-24px radius, 1px border (white at 8-12% opacity)
/// Slight shadow/inner glow
class PhoneFrameMock extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final double borderRadius;

  const PhoneFrameMock({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.borderRadius = 20,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D0D),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: Colors.white.withValues(alpha:0.1),
          width: 1,
        ),
        boxShadow: [
          // Outer shadow
          BoxShadow(
            color: Colors.black.withValues(alpha:0.3),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
          // Subtle inner glow
          BoxShadow(
            color: AppTheme.primaryColor.withValues(alpha:0.05),
            blurRadius: 20,
            spreadRadius: -5,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        child: child,
      ),
    );
  }
}

/// Mock top bar for the phone frame (simulates status bar + app bar)
class MockTopBar extends StatelessWidget {
  final String title;
  final IconData? leadingIcon;
  final bool showStatusBar;

  const MockTopBar({
    super.key,
    required this.title,
    this.leadingIcon,
    this.showStatusBar = true,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showStatusBar) ...[
          // Status bar mock
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '9:41',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha:0.8),
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      Icons.signal_cellular_4_bar_rounded,
                      size: 12,
                      color: Colors.white.withValues(alpha:0.6),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.wifi_rounded,
                      size: 12,
                      color: Colors.white.withValues(alpha:0.6),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.battery_full_rounded,
                      size: 12,
                      color: Colors.white.withValues(alpha:0.6),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        // App bar mock
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              if (leadingIcon != null) ...[
                Icon(
                  leadingIcon,
                  size: 18,
                  color: Colors.white.withValues(alpha:0.8),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha:0.95),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Mock card for displaying items in the phone frame
class MockCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final Widget? trailing;
  final bool isHighlighted;
  final bool showShimmer;
  final double shimmerProgress;

  const MockCard({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.trailing,
    this.isHighlighted = false,
    this.showShimmer = false,
    this.shimmerProgress = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHighlighted
            ? AppTheme.primaryColor.withValues(alpha:0.1)
            : Colors.white.withValues(alpha:0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlighted
              ? AppTheme.primaryColor.withValues(alpha:0.3)
              : Colors.white.withValues(alpha:0.05),
        ),
      ),
      child: Stack(
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (iconColor ?? AppTheme.primaryColor).withValues(alpha:0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: iconColor ?? AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha:0.9),
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.white.withValues(alpha:0.5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          // Shimmer overlay
          if (showShimmer)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _ShimmerOverlay(progress: shimmerProgress),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShimmerOverlay extends StatelessWidget {
  final double progress;

  const _ShimmerOverlay({required this.progress});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ShaderMask(
        shaderCallback: (bounds) {
          return LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.transparent,
              Colors.white.withValues(alpha:0.15),
              Colors.transparent,
            ],
            stops: [
              (progress - 0.3).clamp(0.0, 1.0),
              progress.clamp(0.0, 1.0),
              (progress + 0.3).clamp(0.0, 1.0),
            ],
          ).createShader(bounds);
        },
        blendMode: BlendMode.srcOver,
        child: Container(
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Mock bottom navigation bar
class MockBottomNav extends StatelessWidget {
  final int selectedIndex;
  final List<IconData> icons;

  const MockBottomNav({
    super.key,
    this.selectedIndex = 0,
    this.icons = const [
      Icons.home_rounded,
      Icons.tune_rounded,
      Icons.school_rounded,
      Icons.settings_rounded,
    ],
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha:0.3),
        border: Border(
          top: BorderSide(
            color: Colors.white.withValues(alpha:0.05),
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(
          icons.length,
          (index) => Icon(
            icons[index],
            size: 20,
            color: index == selectedIndex
                ? AppTheme.primaryColor
                : Colors.white.withValues(alpha:0.4),
          ),
        ),
      ),
    );
  }
}

/// Mock chip/badge widget
class MockChip extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;

  const MockChip({
    super.key,
    required this.label,
    this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final chipColor = color ?? AppTheme.primaryColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: chipColor.withValues(alpha:0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: chipColor.withValues(alpha:0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: chipColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: chipColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Mock button widget
class MockButton extends StatelessWidget {
  final String label;
  final bool isPrimary;
  final bool isSmall;
  final double? glowIntensity;

  const MockButton({
    super.key,
    required this.label,
    this.isPrimary = true,
    this.isSmall = false,
    this.glowIntensity,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isSmall ? 10 : 14,
        vertical: isSmall ? 6 : 8,
      ),
      decoration: BoxDecoration(
        gradient: isPrimary ? AppTheme.primaryGradient : null,
        color: isPrimary ? null : Colors.white.withValues(alpha:0.08),
        borderRadius: BorderRadius.circular(8),
        border: isPrimary
            ? null
            : Border.all(color: Colors.white.withValues(alpha:0.1)),
        boxShadow: glowIntensity != null && glowIntensity! > 0
            ? [
                BoxShadow(
                  color: AppTheme.primaryColor.withValues(alpha:0.3 * glowIntensity!),
                  blurRadius: 12,
                  spreadRadius: 0,
                ),
              ]
            : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: isSmall ? 9 : 11,
          fontWeight: FontWeight.w600,
          color: Colors.white.withValues(alpha:isPrimary ? 1.0 : 0.8),
        ),
      ),
    );
  }
}

/// Mock slider widget
class MockSlider extends StatelessWidget {
  final String label;
  final double value; // 0.0 to 1.0
  final Color? activeColor;

  const MockSlider({
    super.key,
    required this.label,
    required this.value,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) {
    final color = activeColor ?? AppTheme.primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha:0.6),
          ),
        ),
        const SizedBox(height: 4),
        Stack(
          children: [
            // Track
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Active track
            FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color, color.withValues(alpha:0.7)],
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Thumb
            Positioned(
              left: (value.clamp(0.0, 1.0) * 100) - 5,
              top: -3,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha:0.4),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Mock toggle/segmented control
class MockSegmentedControl extends StatelessWidget {
  final List<String> options;
  final int selectedIndex;

  const MockSegmentedControl({
    super.key,
    required this.options,
    this.selectedIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha:0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          options.length,
          (index) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: index == selectedIndex
                  ? AppTheme.primaryColor.withValues(alpha:0.3)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              options[index],
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: index == selectedIndex
                    ? AppTheme.primaryColor
                    : Colors.white.withValues(alpha:0.5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mock progress ring
class MockProgressRing extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final double size;
  final Color? color;

  const MockProgressRing({
    super.key,
    required this.progress,
    this.size = 24,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final ringColor = color ?? AppTheme.primaryColor;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          // Background ring
          CircularProgressIndicator(
            value: 1.0,
            strokeWidth: 2,
            color: Colors.white.withValues(alpha:0.1),
          ),
          // Progress ring
          CircularProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            strokeWidth: 2,
            color: ringColor,
          ),
        ],
      ),
    );
  }
}
