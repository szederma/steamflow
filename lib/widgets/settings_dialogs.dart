// lib/widgets/settings_dialogs.dart
// Shared settings dialogs that can be used from both settings page and AI chat

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';

/// Show the language selection dialog
/// Returns the selected language or null if cancelled
Future<AppLanguage?> showLanguageSelectionDialog(BuildContext context) {
  return showDialog<AppLanguage>(
    context: context,
    builder: (context) => const LanguageSelectionDialog(),
  );
}

/// Show the username change dialog
/// Returns the new username or null if cancelled
Future<String?> showUsernameChangeDialog(
  BuildContext context, {
  required String currentUsername,
}) {
  final controller = TextEditingController(text: currentUsername);
  return showDialog<String>(
    context: context,
    builder: (context) => ChangeUsernameDialog(
      controller: controller,
      currentUsername: currentUsername,
    ),
  ).then((value) {
    controller.dispose();
    return value;
  });
}

/// Show the sign out confirmation dialog
/// Returns true if user confirmed sign out
Future<bool> showSignOutDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => const SignOutDialog(),
  );
  return result ?? false;
}

/// Language selection dialog - same as in settings
class LanguageSelectionDialog extends StatelessWidget {
  const LanguageSelectionDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return AlertDialog(
      backgroundColor: AppTheme.cardElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
      ),
      title: Text(
        l10n.tr('language'),
        style: AppTheme.headlineSmall,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: AppLanguage.values.map((language) {
          final isSelected = language == l10n.currentLanguage;
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () async {
                AppHaptics.light();
                await l10n.setLanguage(language);
                if (context.mounted) {
                  Navigator.of(context).pop(language);
                }
              },
              borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.primaryColor.withValues(alpha: 0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  border: isSelected
                      ? Border.all(
                          color: AppTheme.primaryColor.withValues(alpha: 0.3),
                          width: 1,
                        )
                      : null,
                ),
                child: Row(
                  children: [
                    Text(
                      _getLanguageFlag(language),
                      style: const TextStyle(fontSize: 24),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        language.displayName,
                        style: AppTheme.bodyMedium.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected
                              ? AppTheme.primaryColor
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (isSelected)
                      Icon(
                        Icons.check_rounded,
                        color: AppTheme.primaryColor,
                        size: 22,
                      ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
      actions: [
        TextButton(
          onPressed: () {
            AppHaptics.light();
            Navigator.of(context).pop();
          },
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
      ],
    );
  }

  String _getLanguageFlag(AppLanguage language) {
    switch (language) {
      case AppLanguage.english:
        return '🇬🇧';
      case AppLanguage.german:
        return '🇩🇪';
      case AppLanguage.hungarian:
        return '🇭🇺';
    }
  }
}

/// Username change dialog - same as in settings
class ChangeUsernameDialog extends StatefulWidget {
  final TextEditingController controller;
  final String currentUsername;

  const ChangeUsernameDialog({
    super.key,
    required this.controller,
    required this.currentUsername,
  });

  @override
  State<ChangeUsernameDialog> createState() => _ChangeUsernameDialogState();
}

class _ChangeUsernameDialogState extends State<ChangeUsernameDialog> {
  String? _errorMessage;
  bool _isChecking = false;

  Future<void> _submit() async {
    final l10n = LocalizationService.instance;
    final username = widget.controller.text.trim();

    // Quick validation checks
    if (username.isEmpty) {
      setState(() => _errorMessage = l10n.tr('username_cannot_empty'));
      return;
    }

    if (username == widget.currentUsername) {
      setState(() => _errorMessage = l10n.tr('this_is_current_username'));
      return;
    }

    if (username.length < 3) {
      setState(() => _errorMessage = l10n.tr('username_at_least_3'));
      return;
    }

    // Check availability
    setState(() {
      _isChecking = true;
      _errorMessage = null;
    });

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('usernames')
          .doc(username.toLowerCase())
          .get();

      if (snapshot.exists) {
        setState(() {
          _errorMessage = l10n.tr('username_taken');
          _isChecking = false;
        });
        return;
      }

      // Username is available, proceed
      setState(() => _isChecking = false);
      if (mounted) {
        AppHaptics.medium();
        Navigator.of(context).pop(username);
      }
    } catch (e) {
      setState(() {
        _errorMessage = '${l10n.tr('error')}: $e';
        _isChecking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return AlertDialog(
      backgroundColor: AppTheme.cardElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
      ),
      title: Text(
        l10n.tr('change_username'),
        style: AppTheme.headlineSmall,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.tr('enter_new_username'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: AppTheme.spacing20),
          TextField(
            controller: widget.controller,
            autofocus: true,
            enabled: !_isChecking,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_errorMessage != null) {
                setState(() => _errorMessage = null);
              }
            },
            decoration: InputDecoration(
              hintText: l10n.tr('username'),
              filled: true,
              fillColor: AppTheme.surfaceColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                borderSide: BorderSide.none,
              ),
              errorText: _errorMessage,
              errorMaxLines: 2,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isChecking
              ? null
              : () {
                  AppHaptics.light();
                  Navigator.of(context).pop();
                },
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _isChecking ? null : _submit,
          child: _isChecking
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(Color(0xFF4A90FF)),
                  ),
                )
              : Text(
                  l10n.tr('save'),
                  style: TextStyle(color: AppTheme.primaryColor),
                ),
        ),
      ],
    );
  }
}

/// Sign out dialog - same as in settings
class SignOutDialog extends StatelessWidget {
  const SignOutDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return AlertDialog(
      backgroundColor: AppTheme.cardElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
      ),
      title: Text(
        '${l10n.tr('sign_out')}?',
        style: AppTheme.headlineSmall,
      ),
      content: Text(
        l10n.tr('sign_out_confirm'),
        style: AppTheme.bodyMedium.copyWith(
          color: AppTheme.textSecondary,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            AppHaptics.light();
            Navigator.of(context).pop(false);
          },
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () {
            AppHaptics.medium();
            Navigator.of(context).pop(true);
          },
          child: Text(
            l10n.tr('sign_out'),
            style: TextStyle(color: AppTheme.errorColor),
          ),
        ),
      ],
    );
  }
}

/// Perform sign out with the proper username cleanup
Future<void> performSignOut(BuildContext context) async {
  final shouldSignOut = await showSignOutDialog(context);
  if (shouldSignOut) {
    await AuthService().signOut();
  }
}

/// Update username in Firestore (with username collection update)
Future<bool> updateUsername(String newUsername) async {
  final user = FirebaseAuth.instance.currentUser;
  // Require email verification to change username
  if (user == null || !user.emailVerified) return false;

  try {
    final db = FirebaseFirestore.instance;
    final batch = db.batch();

    // Get current username
    final userDoc = await db.collection('users').doc(user.uid).get();
    final oldUsername = userDoc.data()?['username'] as String?;

    // Delete old username entry
    if (oldUsername != null && oldUsername.isNotEmpty) {
      batch.delete(db.collection('usernames').doc(oldUsername.toLowerCase()));
    }

    // Create new username entry
    batch.set(
      db.collection('usernames').doc(newUsername.toLowerCase()),
      {'uid': user.uid, 'createdAt': FieldValue.serverTimestamp()},
    );

    // Update user document
    batch.update(db.collection('users').doc(user.uid), {
      'username': newUsername,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    // Update Firebase Auth display name
    await user.updateDisplayName(newUsername);

    return true;
  } catch (e) {
    debugPrint('Error updating username: $e');
    return false;
  }
}
