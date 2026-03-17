// lib/widgets/auth_required_wrapper.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import '../services/localization_service.dart';

/// A wrapper widget that requires authentication to view content.
/// Shows a locked state with login button if user is not logged in.
class AuthRequiredWrapper extends StatelessWidget {
  final Widget child;
  final String? returnToPath;
  final VoidCallback? onBack;

  const AuthRequiredWrapper({
    super.key,
    required this.child,
    this.returnToPath,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        // If not logged in, show locked state
        if (user == null) {
          return Scaffold(
            appBar: onBack != null
                ? AppBar(
                    leading: IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: onBack,
                    ),
                    title: Text(l10n.tr('login_required')),
                  )
                : null,
            body: _buildLockedState(context),
          );
        }

        // User is logged in, show the actual content
        return child;
      },
    );
  }

  Widget _buildLockedState(BuildContext context) {
    final l10n = LocalizationService.instance;
    // Determine the return path - use provided path or current route
    final currentPath = returnToPath ?? GoRouterState.of(context).uri.path;
    
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Lock icon
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha:0.05),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha:0.1),
                    width: 2,
                  ),
                ),
                child: Icon(
                  Icons.lock_rounded,
                  size: 48,
                  color: Colors.white.withValues(alpha:0.5),
                ),
              ),
              const SizedBox(height: 32),

              // Title
              Text(
                l10n.tr('login_required'),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),

              // Description
              Text(
                l10n.tr('login_required_desc'),
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.white.withValues(alpha:0.6),
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),

              // Login button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    // Pass full path as returnTo
                    final returnTo = Uri.encodeComponent(currentPath);
                    context.go('/login?returnTo=$returnTo');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF4A90FF),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.login_rounded, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        l10n.tr('go_to_login'),
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Info text
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha:0.03),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha:0.08),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: Colors.white.withValues(alpha:0.5),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.tr('create_account_benefits'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha:0.5),
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
