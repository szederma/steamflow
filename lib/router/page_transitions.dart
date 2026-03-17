// lib/router/page_transitions.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Shared transition durations for auth/onboarding flow
const Duration _kAuthTransitionDuration = Duration(milliseconds: 320);
const Curve _kAuthTransitionCurve = Curves.easeOutCubic;

/// Builds a smooth fade + slide-up page for auth and onboarding screens.
/// Works on both mobile and desktop for a modern, professional feel.
CustomTransitionPage<void> fadeSlidePage({
  required LocalKey key,
  required Widget child,
  bool slideFromBottom = false,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionDuration: _kAuthTransitionDuration,
    reverseTransitionDuration: _kAuthTransitionDuration,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: _kAuthTransitionCurve,
        reverseCurve: Curves.easeInCubic,
      );
      final offset = slideFromBottom
          ? Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
          : Tween<Offset>(begin: const Offset(0.02, 0), end: Offset.zero);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: offset.animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Builds a slide-from-right page (e.g. for drill-down from onboarding → login).
CustomTransitionPage<void> slideFromRightPage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionDuration: _kAuthTransitionDuration,
    reverseTransitionDuration: _kAuthTransitionDuration,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: _kAuthTransitionCurve,
        reverseCurve: Curves.easeInCubic,
      );
      final slide = Tween<Offset>(
        begin: const Offset(0.06, 0),
        end: Offset.zero,
      ).animate(curved);
      final fade = Tween<double>(begin: 0.0, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
        ),
      );
      return SlideTransition(
        position: slide,
        child: FadeTransition(
          opacity: fade,
          child: child,
        ),
      );
    },
  );
}
