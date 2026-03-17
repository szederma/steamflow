// lib/widgets/app_design_system.dart
// Minimal, clean layout and components.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'staggered_item.dart';
import 'animated_scale_tap.dart';

/// Clear section title — visible, so users know where they are
class AppSectionTitle extends StatelessWidget {
  final String title;
  final int staggerIndex;
  final EdgeInsets? margin;

  const AppSectionTitle({
    super.key,
    required this.title,
    this.staggerIndex = 0,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final widget = Padding(
      padding: margin ?? const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 22,
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Expanded(
            child: Text(
              title,
              style: AppTheme.headlineMedium.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
    if (staggerIndex > 0) return StaggeredItem(index: staggerIndex, child: widget);
    return widget;
  }
}

/// Legacy label (uppercase) — use AppSectionTitle for new UI
class AppSectionLabel extends StatelessWidget {
  final String label;
  final int staggerIndex;
  final EdgeInsets? margin;

  const AppSectionLabel({
    super.key,
    required this.label,
    this.staggerIndex = 0,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final widget = Padding(
      padding: margin ?? const EdgeInsets.only(bottom: 14),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 1,
          color: AppTheme.textSecondary.withValues(alpha: 0.8),
          height: 1.2,
        ),
      ),
    );
    if (staggerIndex > 0) return StaggeredItem(index: staggerIndex, child: widget);
    return widget;
  }
}

/// Minimal nav tile — icon, title, optional subtitle; no border, soft shadow
class HubNavTile extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
  final int staggerIndex;

  const HubNavTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onTap,
    this.staggerIndex = 0,
  });

  @override
  State<HubNavTile> createState() => _HubNavTileState();
}

class _HubNavTileState extends State<HubNavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final content = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedScaleTap(
        scaleDown: AppTheme.pressedScale,
        duration: AppTheme.fastAnimation,
        curve: AppTheme.smoothCurve,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: AppTheme.smoothCurve,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
          constraints: const BoxConstraints(minHeight: 120),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: _hover
                ? AppTheme.cardShadow(tint: widget.accentColor)
                : AppTheme.cardShadow(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: widget.accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                    ),
                    child: Icon(
                      widget.icon,
                      color: widget.accentColor,
                      size: 28,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 22,
                    color: _hover ? widget.accentColor : AppTheme.textTertiary,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                widget.title,
                style: AppTheme.headlineSmall.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.subtitle,
                style: AppTheme.bodySmall.copyWith(
                  fontSize: 14,
                  color: AppTheme.textSecondary,
                  height: 1.35,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
    if (widget.staggerIndex > 0) return StaggeredItem(index: widget.staggerIndex, child: content);
    return content;
  }
}

/// Minimal content card — no border, soft shadow
class AppContentCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? accentColor;
  final int staggerIndex;

  const AppContentCard({
    super.key,
    required this.child,
    this.onTap,
    this.accentColor,
    this.staggerIndex = 0,
  });

  @override
  State<AppContentCard> createState() => _AppContentCardState();
}

class _AppContentCardState extends State<AppContentCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final isTappable = widget.onTap != null;
    final card = AnimatedContainer(
      duration: AppTheme.normalAnimation,
      curve: AppTheme.smoothCurve,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        boxShadow: _hover && widget.accentColor != null
            ? AppTheme.cardShadow(tint: widget.accentColor)
            : AppTheme.cardShadow(),
      ),
      child: widget.child,
    );
    final content = MouseRegion(
      onEnter: (_) => setState(() => _hover = isTappable),
      onExit: (_) => setState(() => _hover = false),
      cursor: isTappable ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: isTappable
          ? AnimatedScaleTap(
              scaleDown: AppTheme.pressedScale,
              duration: AppTheme.fastAnimation,
              curve: AppTheme.smoothCurve,
              onTap: widget.onTap,
              child: card,
            )
          : card,
    );
    if (widget.staggerIndex > 0) return StaggeredItem(index: widget.staggerIndex, child: content);
    return content;
  }
}

/// Page container — responsive max width and padding for all screen sizes.
/// Narrow: single column; tablet/desktop: wider content; large: capped for readability.
class AppPageContainer extends StatelessWidget {
  final Widget child;
  final bool isDesktop;
  final double bottomPadding;

  const AppPageContainer({
    super.key,
    required this.child,
    required this.isDesktop,
    this.bottomPadding = 100,
  });

  /// Max content width by breakpoint so layout looks good on any screen.
  static double _maxWidthFor(double screenWidth) {
    if (screenWidth >= 1400) return 1200;
    if (screenWidth >= 1100) return 1000;
    if (screenWidth >= 800) return 800;
    if (screenWidth >= 600) return 680;
    return double.infinity; // small: use full width with padding
  }

  static double _horizontalPaddingFor(double screenWidth) {
    if (screenWidth >= 1400) return 48;
    if (screenWidth >= 1100) return 40;
    if (screenWidth >= 800) return 32;
    if (screenWidth >= 600) return 24;
    return 20;
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxW = _maxWidthFor(screenWidth);
    final horizontal = _horizontalPaddingFor(screenWidth);
    final top = isDesktop ? 32.0 : 20.0;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            top,
            horizontal,
            bottomPadding,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Section spacing
class AppSectionSpacer extends StatelessWidget {
  final bool isDesktop;

  const AppSectionSpacer({super.key, required this.isDesktop});

  @override
  Widget build(BuildContext context) => SizedBox(height: isDesktop ? 44 : 36);
}
