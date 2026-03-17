// Global guard so the unsaved-changes dialog shows when leaving the exercise builder
// by any means: back, navbar tap, redirect, or (on web) refresh/close tab.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:steamflow/utils/beforeunload_guard_stub.dart'
    if (dart.library.html) 'package:steamflow/utils/beforeunload_guard_web.dart' as beforeunload;

/// When the user tries to leave the builder with unsaved changes, we show the dialog
/// and call [onConfirmed] only after they choose a leave option (save draft and leave,
/// publish and leave, or leave without saving).
typedef ShowLeaveDialogThen = void Function(void Function() onConfirmed);

/// Global guard for the exercise builder. The builder page registers when mounted
/// and unregisters when disposed. Shell (and any other navigation) checks this
/// before calling context.go so we can show the dialog first.
class ExerciseBuilderGuard {
  ExerciseBuilderGuard._();
  static final ExerciseBuilderGuard instance = ExerciseBuilderGuard._();

  bool Function()? _hasUnsaved;
  ShowLeaveDialogThen? _showLeaveDialogThen;
  String? _registeredPath;
  void Function(String path)? _onNavigate;

  /// Whether the builder is currently mounted (so we're on exercise-builder/new or exercise-builder/:id).
  bool get isActive =>
      _hasUnsaved != null && _showLeaveDialogThen != null;

  /// Current builder path (e.g. /learn/exercise-builder/123). Used by router redirect to stay when unsaved.
  String? get registeredPath => _registeredPath;

  /// Whether there are unsaved changes (only valid when [isActive]).
  bool get hasUnsaved => _hasUnsaved?.call() ?? false;

  /// Register the builder page. Call from initState.
  /// [currentPath] should be GoRouterState.of(context).matchedLocation when on the builder.
  /// [onNavigate] is called when user confirms leave (e.g. (path) => context.go(path)).
  void register({
    required String currentPath,
    required bool Function() hasUnsaved,
    required ShowLeaveDialogThen showLeaveDialogThen,
    required void Function(String path) onNavigate,
  }) {
    _registeredPath = currentPath;
    _hasUnsaved = hasUnsaved;
    _showLeaveDialogThen = showLeaveDialogThen;
    _onNavigate = onNavigate;
    beforeunload.setBeforeUnloadGuard(hasUnsaved);
  }

  /// Unregister the builder page. Call from dispose.
  void unregister() {
    _hasUnsaved = null;
    _showLeaveDialogThen = null;
    _registeredPath = null;
    _onNavigate = null;
    beforeunload.setBeforeUnloadGuard(null);
  }

  /// Called by router redirect when a navigation would leave the builder with unsaved changes.
  /// Shows the dialog and navigates only if user confirms. Defers to next frame so we're not in redirect.
  void requestShowDialogForPendingNavigation(String targetPath) {
    if (_showLeaveDialogThen == null || _onNavigate == null) return;
    final navigate = _onNavigate!;
    final showDialog = _showLeaveDialogThen!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      showDialog(() => navigate(targetPath));
    });
  }

  /// Call this before navigating away (e.g. from shell nav tap). If the builder
  /// is active and has unsaved changes, shows the leave dialog and only calls
  /// [doNavigate] when the user confirms leave. Otherwise calls [doNavigate] immediately.
  void requestLeaveAndNavigate(void Function() doNavigate) {
    if (isActive && hasUnsaved) {
      _showLeaveDialogThen!(doNavigate);
    } else {
      doNavigate();
    }
  }

  /// Use instead of context.go(location) when navigating from anywhere (e.g. AI, links).
  /// If the user is on the exercise builder with unsaved changes, shows the dialog first.
  static void safeGo(BuildContext context, String location) {
    instance.requestLeaveAndNavigate(() => context.go(location));
  }
}
