// lib/router/shell_scaffold.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../ble/ble_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/device_picker.dart';
import '../widgets/ai_chat_widget.dart';
import '../widgets/app_avatar.dart';
import '../services/localization_service.dart';
import '../services/navigation_state_service.dart';
import '../services/ai_assistant_service.dart';
import '../services/exercise_builder_guard.dart';
import 'app_router.dart'; // For rootNavigatorKey

/// Helper function to build screen context based on current route
/// Delegates to AIAssistantService for consistent context building
Map<String, dynamic> _getScreenContextForRoute(String route) {
  return AIAssistantService.getScreenContextForRoute(route);
}

/// Shell scaffold that wraps all main pages with navigation bar and app bar
class ShellScaffold extends StatefulWidget {
  final int currentIndex;
  final Widget child;

  const ShellScaffold({
    super.key,
    required this.currentIndex,
    required this.child,
  });

  @override
  State<ShellScaffold> createState() => _ShellScaffoldState();
}

class _ShellScaffoldState extends State<ShellScaffold>
    with TickerProviderStateMixin {
  Future<void> _onToggleConnect() async {
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    final connected = BleController.I.status == AppBleStatus.connected;
    if (connected) {
      await BleController.I.disconnect();
    } else {
      if (!mounted) return;
      await showDevicePicker(context);
    }
  }

  void _onNavTap(int index) {
    HapticFeedback.selectionClick();

    void doNavigate(String route) {
      context.go(route);
    }

    // If we're already on this tab, go to the root of that section
    if (widget.currentIndex == index) {
      final rootRoute = NavigationStateService.instance.getRootRouteForTab(index);
      final currentRoute = NavigationStateService.instance.currentRoute;
      if (currentRoute != rootRoute) {
        ExerciseBuilderGuard.instance.requestLeaveAndNavigate(() => doNavigate(rootRoute));
      }
      return;
    }

    // Otherwise, go to the last remembered route for this tab
    final route = NavigationStateService.instance.getRouteForTab(index);
    ExerciseBuilderGuard.instance.requestLeaveAndNavigate(() => doNavigate(route));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppBleStatus>(
      stream: BleController.I.statusStream,
      initialData: BleController.I.status,
      builder: (context, snap) {
        final status = snap.data ?? AppBleStatus.idle;
        final connected = status == AppBleStatus.connected;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 800;

            return Scaffold(
              extendBody: !isWide,
              body: isWide
                  ? Row(
                      children: [
                        _SideNavigationBar(
                          selectedIndex: widget.currentIndex,
                          onDestinationSelected: _onNavTap,
                          status: status,
                          connected: connected,
                          onToggleConnect: _onToggleConnect,
                        ),
                        Expanded(child: widget.child),
                      ],
                    )
                  : Stack(
                      children: [
                        widget.child,
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: _AnimatedNavigationBar(
                            selectedIndex: widget.currentIndex,
                            onDestinationSelected: _onNavTap,
                            status: status,
                            connected: connected,
                            onToggleConnect: _onToggleConnect,
                          ),
                        ),
                      ],
                    ),
            );
          },
        );
      },
    );
  }
}

// ============================================================================
// App Bar Title (kept for potential reuse elsewhere)
// ============================================================================

class STEAMflowAppBarTitle extends StatelessWidget {
  const STEAMflowAppBarTitle({super.key});

  @override
  Widget build(BuildContext context) {
    return Hero(
      tag: 'app_logo',
        child: Image.asset(
          'assets/images/logo2.png',
          height: 32,
          errorBuilder: (_, __, ___) => Icon(
            Icons.bluetooth_audio_rounded,
            size: 32,
            color: AppTheme.primaryColor,
          ),
        ),
    );
  }
}

// ============================================================================
// Bottom Navigation Bar
// ============================================================================

class _AnimatedNavigationBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final AppBleStatus status;
  final bool connected;
  final VoidCallback onToggleConnect;

  const _AnimatedNavigationBar({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.status,
    required this.connected,
    required this.onToggleConnect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Container(
            height: AppTheme.bottomNavHeight,
            decoration: BoxDecoration(
              color: AppTheme.cardColor,
              borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
              boxShadow: AppTheme.cardShadow(),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _NavBarItem(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  label: LocalizationService.instance.tr('nav_home'),
                  isSelected: selectedIndex == 0,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onDestinationSelected(0);
                  },
                ),
                _NavBarItem(
                  icon: Icons.tune_outlined,
                  selectedIcon: Icons.tune_rounded,
                  label: LocalizationService.instance.tr('nav_control'),
                  isSelected: selectedIndex == 1,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onDestinationSelected(1);
                  },
                ),
                _NavBarItem(
                  icon: Icons.school_outlined,
                  selectedIcon: Icons.school_rounded,
                  label: LocalizationService.instance.tr('nav_learn'),
                  isSelected: selectedIndex == 2,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onDestinationSelected(2);
                  },
                ),
                _NavBarItem(
                  icon: Icons.class_outlined,
                  selectedIcon: Icons.class_rounded,
                  label: LocalizationService.instance.tr('nav_class'),
                  isSelected: selectedIndex == 3,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onDestinationSelected(3);
                  },
                ),
                _NavBarItem(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings_rounded,
                  label: LocalizationService.instance.tr('nav_settings'),
                  isSelected: selectedIndex == 4,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onDestinationSelected(4);
                  },
                ),
                // BLE Connection button as last element
                _BleNavBarItem(
                  status: status,
                  connected: connected,
                  onTap: () async {
                    await HapticFeedback.mediumImpact();
                    onToggleConnect();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Navigation Bar Item
// ============================================================================

class _NavBarItem extends StatefulWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavBarItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_NavBarItem> createState() => _NavBarItemState();
}

class _NavBarItemState extends State<_NavBarItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppTheme.normalAnimation,
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.12).animate(
      CurvedAnimation(parent: _controller, curve: AppTheme.bouncyCurve),
    );

    _fadeAnimation = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: AppTheme.smoothCurve),
    );

    if (widget.isSelected) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(_NavBarItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected != oldWidget.isSelected) {
      if (widget.isSelected) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                MouseRegion(
                  onEnter: (_) => setState(() => _isHovered = true),
                  onExit: (_) => setState(() => _isHovered = false),
                  child: AnimatedContainer(
                    duration: AppTheme.normalAnimation,
                    curve: AppTheme.smoothCurve,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: widget.isSelected
                          ? AppTheme.primaryColor.withValues(alpha: 0.18)
                          : (_isHovered && !widget.isSelected
                              ? AppTheme.primaryColor.withValues(alpha: 0.08)
                              : Colors.transparent),
                      shape: BoxShape.circle,
                    ),
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _scaleAnimation.value,
                          child: AnimatedSwitcher(
                            duration: AppTheme.normalAnimation,
                            switchInCurve: AppTheme.smoothCurve,
                            switchOutCurve: AppTheme.smoothCurve,
                            transitionBuilder: (child, animation) {
                              return ScaleTransition(
                                scale: animation,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              );
                            },
                            child: Icon(
                              widget.isSelected
                                  ? widget.selectedIcon
                                  : widget.icon,
                              key: ValueKey(widget.isSelected),
                              size: 24,
                              color: widget.isSelected
                                  ? AppTheme.primaryColor
                                  : AppTheme.textTertiary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedBuilder(
                  animation: _fadeAnimation,
                  builder: (context, child) {
                    return AnimatedDefaultTextStyle(
                      duration: AppTheme.normalAnimation,
                      curve: AppTheme.smoothCurve,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: widget.isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: widget.isSelected
                            ? AppTheme.textPrimary
                            : AppTheme.textTertiary,
                        letterSpacing: -0.2,
                        height: 1.0,
                      ),
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Side Navigation Bar (for wide screens)
// ============================================================================

class _SideNavigationBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final AppBleStatus status;
  final bool connected;
  final VoidCallback onToggleConnect;

  const _SideNavigationBar({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.status,
    required this.connected,
    required this.onToggleConnect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 260,
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        border: Border(
          right: BorderSide(
            color: Colors.white.withValues(alpha: 0.06),
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 20),
            // App Logo and Name at the top of sidebar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                height: 56,
                child: Center(
                  child: Hero(
                    tag: 'app_logo',
                    child: Image.asset(
                      'assets/images/logo2.png',
                      height: 56,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.bluetooth_audio_rounded,
                        size: 56,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: AppTheme.cardBorder,
            ),
            const SizedBox(height: 16),
            // BLE Connection button
            _BleSideNavItem(
              status: status,
              connected: connected,
              onTap: () async {
                await HapticFeedback.mediumImpact();
                onToggleConnect();
              },
            ),
            const SizedBox(height: 12),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: AppTheme.cardBorder,
            ),
            const SizedBox(height: 12),
            _SideNavItem(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: LocalizationService.instance.tr('nav_home'),
              isSelected: selectedIndex == 0,
              onTap: () => onDestinationSelected(0),
            ),
            _SideNavItem(
              icon: Icons.tune_outlined,
              selectedIcon: Icons.tune_rounded,
              label: LocalizationService.instance.tr('nav_control'),
              isSelected: selectedIndex == 1,
              onTap: () => onDestinationSelected(1),
            ),
            _SideNavItem(
              icon: Icons.school_outlined,
              selectedIcon: Icons.school_rounded,
              label: LocalizationService.instance.tr('nav_learn'),
              isSelected: selectedIndex == 2,
              onTap: () => onDestinationSelected(2),
            ),
            _SideNavItem(
              icon: Icons.class_outlined,
              selectedIcon: Icons.class_rounded,
              label: LocalizationService.instance.tr('nav_class'),
              isSelected: selectedIndex == 3,
              onTap: () => onDestinationSelected(3),
            ),
            const Spacer(),
            _SideNavItem(
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings_rounded,
              label: LocalizationService.instance.tr('nav_settings'),
              isSelected: selectedIndex == 4,
              onTap: () => onDestinationSelected(4),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _SideNavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _SideNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              color: isSelected
                  ? AppTheme.primaryColor.withValues(alpha: 0.15)
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  isSelected ? selectedIcon : icon,
                  color: isSelected
                      ? AppTheme.primaryColor
                      : AppTheme.textTertiary,
                  size: 24,
                ),
                const SizedBox(width: 16),
                Text(
                  label,
                  style: TextStyle(
                    color: isSelected
                        ? AppTheme.primaryColor
                        : AppTheme.textTertiary,
                    fontWeight:
                        isSelected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Floating Dóri Button (Always visible in bottom-right corner)
// ============================================================================

/// Check if a route has navbar (shell routes start with these paths)
bool _hasNavbar(String path) {
  if (path == '/' || path == '/home') return true;
  if (path.startsWith('/control')) return true;
  if (path.startsWith('/learn')) return true;
  if (path.startsWith('/settings')) return true;
  return false;
}

/// Global floating Dóri button overlay widget.
/// Wraps content and adds Dóri button in bottom-right corner.
/// Only visible when user is logged in.
class FloatingDoriOverlay extends StatefulWidget {
  final Widget child;

  const FloatingDoriOverlay({super.key, required this.child});

  @override
  State<FloatingDoriOverlay> createState() => _FloatingDoriOverlayState();
}

class _FloatingDoriOverlayState extends State<FloatingDoriOverlay> {
  String _currentPath = '/';
  bool _isLoggedIn = false;
  bool _isChatOpen = false;

  @override
  void initState() {
    super.initState();
    _isLoggedIn = FirebaseAuth.instance.currentUser != null;

    // Listen to auth changes
    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted) {
        setState(() {
          _isLoggedIn = user != null;
        });
      }
    });

    // Listen to route changes using the router
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _listenToRouteChanges();
    });
  }

  void _listenToRouteChanges() {
    try {
      final router = rootNavigatorKey.currentState;
      if (router == null) return;

      // Poll for route changes (more reliable than trying to listen)
      _checkRoute();
    } catch (_) {}
  }

  void _checkRoute() {
    if (!mounted) return;

    try {
      // Get current route from GoRouter
      final routerConfig = GoRouter.of(rootNavigatorKey.currentContext!);
      final newPath = routerConfig.routerDelegate.currentConfiguration.uri.path;

      if (newPath != _currentPath) {
        setState(() => _currentPath = newPath);
      }
    } catch (_) {}

    // Check again after a short delay
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted) _checkRoute();
    });
  }

  void _openChat() {
    final navigator = rootNavigatorKey.currentState;
    if (navigator == null) {
      debugPrint('ERROR: rootNavigatorKey.currentState is null!');
      return;
    }

    setState(() => _isChatOpen = true);

    navigator
        .push(
      PageRouteBuilder(
        opaque: false,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha:0.6),
        pageBuilder: (ctx, animation, secondaryAnimation) {
          return const AIChatModal();
        },
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (ctx, animation, secondaryAnimation, child) {
          final curvedAnimation = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(curvedAnimation),
            child: child,
          );
        },
      ),
    )
        .then((_) {
      // Chat was closed
      if (mounted) {
        setState(() => _isChatOpen = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Don't show button if not logged in or chat is open
    if (!_isLoggedIn || _isChatOpen) {
      return widget.child;
    }

    final hasNavbar = _hasNavbar(_currentPath);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 800;

        // Bottom offset:
        // - Wide screens: 24 (corner)
        // - Small with navbar: 92 (above navbar)
        // - Small without navbar: 24 (corner)
        final bottomOffset = (isWide || !hasNavbar) ? 24.0 : 92.0;

        return Stack(
          children: [
            widget.child,
            // Floating button in bottom-right - animated position
            AnimatedPositioned(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              right: 16,
              bottom: bottomOffset,
              child: SizedBox(
                width: 64,
                height: 64,
                child: Stack(
                  children: [
                    // Circle button with avatar
                    Positioned(
                      top: 4,
                      left: 4,
                      child: SizedBox(
                        width: 56,
                        height: 56,
                        child: Material(
                          color: AppTheme.cardColor,
                          shape: const CircleBorder(),
                          elevation: 0,
                          shadowColor: Colors.black26,
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              _openChat();
                            },
                            child: IgnorePointer(
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: SizedBox(
                                  width: 56,
                                  height: 56,
                                  child: AppAvatar(
                                    size: 40,
                                    mood: AvatarMood.happy,
                                    enableAIChat: false,
                                    enableEyeTracking: false,
                                    enableInteractions: false,
                                    showSpeechBubble: false,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // AI badge - outside the clipped circle
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppTheme.cardColor,
                            width: 1.5,
                          ),
                        ),
                        child: const Text(
                          'AI',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FloatingDoriButton extends StatefulWidget {
  final VoidCallback onTap;

  const _FloatingDoriButton({required this.onTap});

  @override
  State<_FloatingDoriButton> createState() => _FloatingDoriButtonState();
}

class _FloatingDoriButtonState extends State<_FloatingDoriButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: MouseRegion(
        onEnter: (_) {
          setState(() => _isHovered = true);
          _controller.forward();
        },
        onExit: (_) {
          setState(() => _isHovered = false);
          _controller.reverse();
        },
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) => Transform.scale(
            scale: _isPressed ? 0.95 : _scaleAnimation.value,
            child: child,
          ),
          child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.cardColor,
            border: Border.all(
              color: _isHovered
                  ? AppTheme.primaryColor.withValues(alpha: 0.6)
                  : AppTheme.primaryColor.withValues(alpha: 0.3),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 12,
                spreadRadius: 0,
                offset: const Offset(0, 4),
              ),
              if (_isHovered)
                BoxShadow(
                  color: AppTheme.primaryColor.withValues(alpha: 0.2),
                  blurRadius: 16,
                  spreadRadius: 0,
                ),
            ],
          ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Avatar - clipped to circle, no overflow
                ClipOval(
                  child: Container(
                    width: 40,
                    height: 40,
                    color: const Color(0xFF1E1E1E),
                    child: Center(
                      child: AppAvatar(
                        size: 36,
                        mood: AvatarMood.happy,
                        enableAIChat: false,
                        enableEyeTracking: false,
                        enableInteractions: false,
                        showSpeechBubble: false,
                      ),
                    ),
                  ),
                ),
                // AI badge
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppTheme.cardColor,
                        width: 1.5,
                      ),
                    ),
                    child: const Text(
                      'AI',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Dóri AI Assistant Side Navigation Item (for sidebar/drawer)
// ============================================================================

class _DoriSideNavItem extends StatefulWidget {
  const _DoriSideNavItem();

  @override
  State<_DoriSideNavItem> createState() => _DoriSideNavItemState();
}

class _DoriSideNavItemState extends State<_DoriSideNavItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.mediumImpact();
            final currentRoute = GoRouterState.of(context).uri.path;
            final screenContext = _getScreenContextForRoute(currentRoute);
            showAIChatModal(
              context,
              currentPage: currentRoute,
              currentExercise: screenContext['exerciseName'],
              screenContext: screenContext,
            );
          },
          borderRadius: BorderRadius.circular(12),
          onHover: (hovering) => setState(() => _isHovered = hovering),
          child: AnimatedContainer(
            duration: AppTheme.normalAnimation,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              color: _isHovered
                  ? AppTheme.primaryColor.withValues(alpha: 0.1)
                  : null,
              border: Border.all(
                color: _isHovered
                    ? AppTheme.primaryColor.withValues(alpha: 0.3)
                    : Colors.transparent,
                width: 1,
              ),
            ),
            child: Row(
              children: [
                // Dóri avatar
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.cardColor,
                    border: Border.all(
                      color: AppTheme.primaryColor.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: OverflowBox(
                    maxWidth: 28,
                    maxHeight: 28,
                    child: AppAvatar(
                      size: 20,
                      mood: AvatarMood.happy,
                      enableAIChat: false,
                      enableEyeTracking: false,
                      enableInteractions: false,
                      showSpeechBubble: false,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  'Dóri',
                  style: TextStyle(
                    color: _isHovered
                        ? AppTheme.primaryColor
                        : AppTheme.textTertiary,
                    fontWeight:
                        _isHovered ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
                const Spacer(),
                // AI badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'AI',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Dóri AI Assistant Navigation Bar Item
// ============================================================================

class _DoriNavBarItem extends StatefulWidget {
  final VoidCallback onTap;

  const _DoriNavBarItem({
    required this.onTap,
  });

  @override
  State<_DoriNavBarItem> createState() => _DoriNavBarItemState();
}

class _DoriNavBarItemState extends State<_DoriNavBarItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            widget.onTap();
            // Get current route for context
            final currentRoute = GoRouterState.of(context).uri.path;
            final screenContext = _getScreenContextForRoute(currentRoute);
            showAIChatModal(
              context,
              currentPage: currentRoute,
              currentExercise: screenContext['exerciseName'],
              screenContext: screenContext,
            );
          },
          borderRadius: BorderRadius.circular(16),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: MouseRegion(
            onEnter: (_) {
              setState(() => _isHovered = true);
              _controller.forward();
            },
            onExit: (_) {
              setState(() => _isHovered = false);
              _controller.reverse();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) => Transform.scale(
                      scale: _scaleAnimation.value,
                      child: child,
                    ),
                    child: AnimatedContainer(
                      duration: AppTheme.normalAnimation,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isHovered
                            ? AppTheme.primaryColor.withValues(alpha: 0.15)
                            : Colors.transparent,
                        border: Border.all(
                          color: AppTheme.primaryColor.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                        boxShadow: _isHovered
                            ? [
                                BoxShadow(
                                  color: AppTheme.primaryColor
                                      .withValues(alpha: 0.25),
                                  blurRadius: 8,
                                  spreadRadius: 0,
                                ),
                              ]
                            : [],
                      ),
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.cardColor,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: OverflowBox(
                          maxWidth: 28,
                          maxHeight: 28,
                          child: AppAvatar(
                            size: 20,
                            mood: AvatarMood.happy,
                            enableAIChat: false,
                            enableEyeTracking: false,
                            enableInteractions: false,
                            showSpeechBubble: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Dóri',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w500,
                      color: _isHovered
                          ? AppTheme.primaryColor
                          : AppTheme.textSecondary,
                      letterSpacing: -0.3,
                      height: 1.0,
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

// ============================================================================
// BLE Navigation Bar Item (Bottom Nav - With Temporary Text)
// ============================================================================

class _BleNavBarItem extends StatefulWidget {
  final AppBleStatus status;
  final bool connected;
  final VoidCallback onTap;

  const _BleNavBarItem({
    required this.status,
    required this.connected,
    required this.onTap,
  });

  @override
  State<_BleNavBarItem> createState() => _BleNavBarItemState();
}

class _BleNavBarItemState extends State<_BleNavBarItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  StreamSubscription<int>? _batterySub;
  int _batteryLevel = -1;

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.status == AppBleStatus.scanning ||
        widget.status == AppBleStatus.connecting) {
      _pulseController.repeat(reverse: true);
    }

    // Subscribe to battery stream
    _batteryLevel = BleController.I.batteryLevel;
    _batterySub = BleController.I.batteryStream.listen((level) {
      if (mounted) setState(() => _batteryLevel = level);
    });
  }

  @override
  void didUpdateWidget(_BleNavBarItem oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.status == AppBleStatus.scanning ||
        widget.status == AppBleStatus.connecting) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  @override
  void dispose() {
    _batterySub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  bool get _hasBattery =>
      widget.connected && _batteryLevel >= 0 && _batteryLevel <= 100;

  IconData get _batteryIcon {
    if (_batteryLevel <= 10) return Icons.battery_alert;
    if (_batteryLevel <= 20) return Icons.battery_1_bar;
    if (_batteryLevel <= 35) return Icons.battery_2_bar;
    if (_batteryLevel <= 50) return Icons.battery_3_bar;
    if (_batteryLevel <= 65) return Icons.battery_4_bar;
    if (_batteryLevel <= 80) return Icons.battery_5_bar;
    if (_batteryLevel <= 95) return Icons.battery_6_bar;
    return Icons.battery_full;
  }

  Color get _batteryColor {
    if (_batteryLevel <= 10) return Colors.red;
    if (_batteryLevel <= 25) return Colors.orange;
    return const Color(0xFF4ADE80);
  }

  IconData get _icon => switch (widget.status) {
        AppBleStatus.connected => Icons.bluetooth_connected_rounded,
        AppBleStatus.connecting => Icons.bluetooth_searching_rounded,
        AppBleStatus.scanning => Icons.sensors_rounded,
        AppBleStatus.poweredOff => Icons.bluetooth_disabled_rounded,
        AppBleStatus.error => Icons.error_outline_rounded,
        _ => Icons.bluetooth_rounded,
      };

  Color get _iconColor => switch (widget.status) {
        AppBleStatus.connected => AppTheme.primaryColor,
        AppBleStatus.error => AppTheme.errorColor,
        AppBleStatus.poweredOff => AppTheme.textTertiary,
        _ => AppTheme.textTertiary,
      };

  Color get _backgroundColor => switch (widget.status) {
        AppBleStatus.connected => AppTheme.primaryColor.withValues(alpha: 0.2),
        AppBleStatus.error => AppTheme.errorColor.withValues(alpha: 0.15),
        _ => Colors.transparent,
      };

  @override
  Widget build(BuildContext context) {
    // Show battery indicator when connected and battery info available
    if (_hasBattery) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(50),
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _batteryColor.withValues(alpha:0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _batteryColor.withValues(alpha:0.5),
                  width: 1.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _batteryIcon,
                    size: 20,
                    color: _batteryColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$_batteryLevel%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: _batteryColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Default bluetooth icon display
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(50),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
          child: ScaleTransition(
            scale: _pulseAnimation,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _backgroundColor,
                shape: BoxShape.circle,
                border: widget.connected
                    ? Border.all(
                        color: AppTheme.primaryColor,
                        width: 2,
                      )
                    : Border.all(
                        color: AppTheme.cardBorder,
                        width: 1.5,
                      ),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  _icon,
                  key: ValueKey(_icon),
                  size: 22,
                  color: _iconColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// BLE Side Navigation Item (Side Nav - Always Expanded)
// ============================================================================

class _BleSideNavItem extends StatefulWidget {
  final AppBleStatus status;
  final bool connected;
  final VoidCallback onTap;

  const _BleSideNavItem({
    required this.status,
    required this.connected,
    required this.onTap,
  });

  @override
  State<_BleSideNavItem> createState() => _BleSideNavItemState();
}

class _BleSideNavItemState extends State<_BleSideNavItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  StreamSubscription<int>? _batterySub;
  int _batteryLevel = -1;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.03).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    if (widget.status == AppBleStatus.scanning ||
        widget.status == AppBleStatus.connecting) {
      _pulseController.repeat(reverse: true);
    }

    // Subscribe to battery stream
    _batteryLevel = BleController.I.batteryLevel;
    _batterySub = BleController.I.batteryStream.listen((level) {
      if (mounted) setState(() => _batteryLevel = level);
    });
  }

  @override
  void didUpdateWidget(_BleSideNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.status == AppBleStatus.scanning ||
        widget.status == AppBleStatus.connecting) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      _pulseController.stop();
      _pulseController.value = 0;
    }
  }

  @override
  void dispose() {
    _batterySub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  bool get _hasBattery =>
      widget.connected && _batteryLevel >= 0 && _batteryLevel <= 100;

  Color get _batteryColor {
    if (_batteryLevel <= 10) return Colors.red;
    if (_batteryLevel <= 25) return Colors.orange;
    return const Color(0xFF4ADE80);
  }

  String get _label {
    final l10n = LocalizationService.instance;
    return switch (widget.status) {
      AppBleStatus.connected => l10n.tr('connected'),
      AppBleStatus.connecting => l10n.tr('connecting'),
      AppBleStatus.scanning => l10n.tr('scanning'),
      AppBleStatus.poweredOff => l10n.tr('bt_off'),
      AppBleStatus.error => l10n.tr('retry'),
      _ => l10n.tr('connect'),
    };
  }

  IconData get _icon => switch (widget.status) {
        AppBleStatus.connected => Icons.bluetooth_connected_rounded,
        AppBleStatus.connecting => Icons.bluetooth_searching_rounded,
        AppBleStatus.scanning => Icons.sensors_rounded,
        AppBleStatus.poweredOff => Icons.bluetooth_disabled_rounded,
        AppBleStatus.error => Icons.error_outline_rounded,
        _ => Icons.bluetooth_rounded,
      };

  Color get _backgroundColor => switch (widget.status) {
        AppBleStatus.connected => AppTheme.primaryColor,
        AppBleStatus.error => AppTheme.errorColor,
        AppBleStatus.poweredOff => AppTheme.cardElevated,
        _ => AppTheme.cardBorder,
      };

  Color get _borderColor => switch (widget.status) {
        AppBleStatus.connected => AppTheme.primaryColor,
        AppBleStatus.error => AppTheme.errorColor,
        _ => AppTheme.cardBorder,
      };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ScaleTransition(
        scale: _pulseAnimation,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color:
                    _backgroundColor.withValues(alpha:widget.connected ? 0.2 : 0.1),
                border: Border.all(
                  color: _borderColor,
                  width: widget.connected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: _backgroundColor.withValues(alpha:0.3),
                      shape: BoxShape.circle,
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        _icon,
                        key: ValueKey(_icon),
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.3),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: Text(
                        _label,
                        key: ValueKey(_label),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  if (widget.connected && _hasBattery)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: _batteryColor.withValues(alpha:0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$_batteryLevel%',
                        style: TextStyle(
                          color: _batteryColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    )
                  else                   if (widget.connected)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: AppTheme.successColor,
                        shape: BoxShape.circle,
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
