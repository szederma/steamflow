// lib/pages/education/student_onboarding_page.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:go_router/go_router.dart';

import '../../services/localization_service.dart';
import '../../services/class_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/haptics.dart';

/// Onboarding flow for students with teacher-created accounts
/// Steps:
/// 1. Welcome & confirm/edit display name
/// 2. Set new password (replace temporary)
/// 3. Choose language
/// 4. Confirm/edit username
/// 5. Show class info and complete
class StudentOnboardingPage extends StatefulWidget {
  const StudentOnboardingPage({super.key});

  @override
  State<StudentOnboardingPage> createState() => _StudentOnboardingPageState();
}

class _StudentOnboardingPageState extends State<StudentOnboardingPage> {
  final _pageController = PageController();

  // Controllers
  final _displayNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // State
  int _currentStep = 0;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  bool _showPassword = false;

  // User data
  String? _originalUsername;
  String? _classId;
  String? _className;
  String? _teacherName;
  AppLanguage _selectedLanguage = AppLanguage.english;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _displayNameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _loadUserData() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) context.go('/login');
        return;
      }

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!userDoc.exists) {
        if (mounted) context.go('/login');
        return;
      }

      final userData = userDoc.data()!;

      // Check if this user actually needs onboarding
      if (userData['needsPasswordChange'] != true) {
        if (mounted) context.go('/');
        return;
      }

      _displayNameController.text = userData['displayName'] ?? '';
      _usernameController.text = userData['username'] ?? '';
      _originalUsername = userData['username'];
      _classId = userData['initialClassId'];

      // Load class info if available
      if (_classId != null) {
        final classDoc = await FirebaseFirestore.instance
            .collection('classes')
            .doc(_classId)
            .get();

        if (classDoc.exists) {
          final classData = classDoc.data()!;
          _className = classData['name'];

          // Get teacher name
          final teacherId = classData['teacherId'] as String?;
          if (teacherId != null) {
            final teacherDoc = await FirebaseFirestore.instance
                .collection('users')
                .doc(teacherId)
                .get();
            if (teacherDoc.exists) {
              _teacherName = teacherDoc.data()?['displayName'];
            }
          }
        }
      }

      // Set current language
      _selectedLanguage = LocalizationService.instance.currentLanguage;

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('StudentOnboarding: Error loading data - $e');
      if (mounted) {
        setState(() {
          _error = 'Failed to load account data';
          _isLoading = false;
        });
      }
    }
  }

  void _nextStep() {
    if (_currentStep < 4) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() {
        _currentStep++;
        _error = null;
      });
    }
  }

  void _previousStep() {
    if (_currentStep > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() {
        _currentStep--;
        _error = null;
      });
    }
  }

  Future<void> _completeOnboarding() async {
    final l10n = LocalizationService.instance;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('Not logged in');

      final newPassword = _passwordController.text;
      final newDisplayName = _displayNameController.text.trim();
      final newUsername = _usernameController.text.trim().toLowerCase();

      // Validate password
      if (newPassword.length < 6) {
        throw Exception(l10n.tr('password_min_length'));
      }

      if (newPassword != _confirmPasswordController.text) {
        throw Exception(l10n.tr('passwords_dont_match'));
      }

      // Check if username changed and is available
      if (newUsername != _originalUsername) {
        final classService = ClassService();
        final existingUser =
            await classService.searchUserByUsername(newUsername);
        if (existingUser != null) {
          throw Exception(l10n.tr('username_already_taken'));
        }
      }

      // Update password
      await user.updatePassword(newPassword);

      // Update display name in Firebase Auth
      if (newDisplayName != user.displayName) {
        await user.updateDisplayName(newDisplayName);
      }

      // Update Firestore
      final batch = FirebaseFirestore.instance.batch();
      final userRef =
          FirebaseFirestore.instance.collection('users').doc(user.uid);

      final updates = <String, dynamic>{
        'displayName': newDisplayName,
        'needsPasswordChange': false,
        'passwordChangedAt': FieldValue.serverTimestamp(),
        'onboardingCompletedAt': FieldValue.serverTimestamp(),
      };

      // Handle username change
      if (newUsername != _originalUsername && _originalUsername != null) {
        // Delete old username reservation
        batch.delete(FirebaseFirestore.instance
            .collection('usernames')
            .doc(_originalUsername));

        // Create new username reservation
        batch.set(
          FirebaseFirestore.instance.collection('usernames').doc(newUsername),
          {
            'ownerUid': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          },
        );

        updates['username'] = newUsername;
      }

      batch.update(userRef, updates);

      // Update student handle in class membership
      if (_classId != null) {
        batch.update(
          FirebaseFirestore.instance
              .collection('classes')
              .doc(_classId)
              .collection('members')
              .doc(user.uid),
          {'studentHandle': newDisplayName},
        );
      }

      await batch.commit();

      // Mark the created student account as activated (removes temp password from view)
      final classService = ClassService();
      await classService.activateCreatedStudentAccount(user.uid);

      // Set language preference
      await LocalizationService.instance.setLanguage(_selectedLanguage);

      AppHaptics.success();

      if (mounted) {
        context.go('/');
      }
    } catch (e) {
      debugPrint('StudentOnboarding: Error completing - $e');
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = LocalizationService.instance;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppTheme.surfaceColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                l10n.tr('loading'),
                style:
                    AppTheme.bodyMedium.copyWith(color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      body: SafeArea(
        child: Column(
          children: [
            // Progress indicator
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Row(
                    children: [
                      if (_currentStep > 0)
                        IconButton(
                          icon: const Icon(Icons.arrow_back),
                          onPressed: _previousStep,
                          color: AppTheme.textSecondary,
                        )
                      else
                        const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          l10n.tr('onboarding_welcome_setup'),
                          style: AppTheme.headlineSmall.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Step indicators
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      final isActive = index == _currentStep;
                      final isCompleted = index < _currentStep;
                      return Container(
                        width: isActive ? 32 : 8,
                        height: 8,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: isCompleted
                              ? AppTheme.accentGreen
                              : isActive
                                  ? AppTheme.primaryColor
                                  : AppTheme.cardBorder,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),

            // Error message
            if (_error != null)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.errorColor.withValues(alpha:0.1),
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: AppTheme.errorColor.withValues(alpha:0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline,
                        color: AppTheme.errorColor, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: AppTheme.bodySmall
                            .copyWith(color: AppTheme.errorColor),
                      ),
                    ),
                  ],
                ),
              ),

            // Page content
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildWelcomeStep(theme, l10n),
                  _buildPasswordStep(theme, l10n),
                  _buildLanguageStep(theme, l10n),
                  _buildUsernameStep(theme, l10n),
                  _buildCompleteStep(theme, l10n),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeStep(ThemeData theme, LocalizationService l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Welcome illustration
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha:0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.waving_hand_rounded,
              size: 64,
              color: AppTheme.primaryColor,
            ),
          ),
          const SizedBox(height: 24),

          Text(
            l10n.tr('onboarding_welcome'),
            style: AppTheme.headlineMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_teacher_created_account'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // Display name field
          Text(
            l10n.tr('onboarding_confirm_name'),
            style: AppTheme.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _displayNameController,
            decoration: InputDecoration(
              labelText: l10n.tr('onboarding_display_name'),
              hintText: l10n.tr('onboarding_your_full_name'),
              prefixIcon: const Icon(Icons.person),
              filled: true,
              fillColor: AppTheme.cardColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_name_visible'),
            style: AppTheme.bodySmall.copyWith(
              color: AppTheme.textTertiary,
            ),
          ),

          const SizedBox(height: 32),

          FilledButton(
            onPressed: () {
              if (_displayNameController.text.trim().isEmpty) {
                setState(() => _error = l10n.tr('onboarding_name_required'));
                return;
              }
              _nextStep();
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(l10n.tr('continue')),
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordStep(ThemeData theme, LocalizationService l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.accentYellow.withValues(alpha:0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.lock_rounded,
              size: 64,
              color: AppTheme.accentYellow,
            ),
          ),
          const SizedBox(height: 24),

          Text(
            l10n.tr('onboarding_create_password'),
            style: AppTheme.headlineMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_replace_temp_password'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // New password
          TextFormField(
            controller: _passwordController,
            obscureText: !_showPassword,
            decoration: InputDecoration(
              labelText: l10n.tr('onboarding_new_password'),
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(
                    _showPassword ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
              filled: true,
              fillColor: AppTheme.cardColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Confirm password
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: !_showPassword,
            decoration: InputDecoration(
              labelText: l10n.tr('onboarding_confirm_password'),
              prefixIcon: const Icon(Icons.lock_outline),
              filled: true,
              fillColor: AppTheme.cardColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_password_requirements'),
            style: AppTheme.bodySmall.copyWith(
              color: AppTheme.textTertiary,
            ),
          ),

          const SizedBox(height: 32),

          FilledButton(
            onPressed: () {
              if (_passwordController.text.length < 6) {
                setState(() => _error = l10n.tr('password_min_length'));
                return;
              }
              if (_passwordController.text != _confirmPasswordController.text) {
                setState(() => _error = l10n.tr('passwords_dont_match'));
                return;
              }
              _nextStep();
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(l10n.tr('continue')),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageStep(ThemeData theme, LocalizationService l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.accentPurple.withValues(alpha:0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.language_rounded,
              size: 64,
              color: AppTheme.accentPurple,
            ),
          ),
          const SizedBox(height: 24),

          Text(
            l10n.tr('onboarding_choose_language'),
            style: AppTheme.headlineMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_language_change_later'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // Language options
          ...AppLanguage.values.map((lang) => _buildLanguageOption(lang)),

          const SizedBox(height: 32),

          FilledButton(
            onPressed: _nextStep,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(l10n.tr('continue')),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageOption(AppLanguage language) {
    final isSelected = _selectedLanguage == language;
    final flag = switch (language) {
      AppLanguage.english => '🇬🇧',
      AppLanguage.german => '🇩🇪',
      AppLanguage.hungarian => '🇭🇺',
    };

    return GestureDetector(
      onTap: () {
        AppHaptics.light();
        setState(() => _selectedLanguage = language);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor.withValues(alpha:0.1)
              : AppTheme.cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppTheme.primaryColor : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Text(flag, style: const TextStyle(fontSize: 28)),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                language.displayName,
                style: AppTheme.bodyLarge.copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle, color: AppTheme.primaryColor),
          ],
        ),
      ),
    );
  }

  Widget _buildUsernameStep(ThemeData theme, LocalizationService l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.accentGreen.withValues(alpha:0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.alternate_email_rounded,
              size: 64,
              color: AppTheme.accentGreen,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.tr('onboarding_confirm_username'),
            style: AppTheme.headlineMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_username_for_login'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          TextFormField(
            controller: _usernameController,
            decoration: InputDecoration(
              labelText: l10n.tr('username'),
              prefixIcon: const Icon(Icons.badge_outlined),
              prefixText: '@',
              filled: true,
              fillColor: AppTheme.cardColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            inputFormatters: [
              // Only allow lowercase letters, numbers, dots, and underscores
            ],
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_username_requirements'),
            style: AppTheme.bodySmall.copyWith(
              color: AppTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 32),
          FilledButton(
            onPressed: () {
              final username = _usernameController.text.trim();
              if (username.isEmpty) {
                setState(() => _error = l10n.tr('username_required'));
                return;
              }
              if (username.length < 3) {
                setState(
                    () => _error = l10n.tr('onboarding_username_too_short'));
                return;
              }
              _nextStep();
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(l10n.tr('continue')),
          ),
        ],
      ),
    );
  }

  Widget _buildCompleteStep(ThemeData theme, LocalizationService l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.accentGreen.withValues(alpha:0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.celebration_rounded,
              size: 64,
              color: AppTheme.accentGreen,
            ),
          ),
          const SizedBox(height: 24),

          Text(
            l10n.tr('onboarding_almost_done'),
            style: AppTheme.headlineMedium.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('onboarding_review_complete'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // Summary card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.cardBorder),
            ),
            child: Column(
              children: [
                _buildSummaryRow(
                  icon: Icons.person,
                  label: l10n.tr('onboarding_name'),
                  value: _displayNameController.text,
                ),
                const Divider(height: 24),
                _buildSummaryRow(
                  icon: Icons.alternate_email,
                  label: l10n.tr('username'),
                  value: '@${_usernameController.text}',
                ),
                const Divider(height: 24),
                _buildSummaryRow(
                  icon: Icons.language,
                  label: l10n.tr('language'),
                  value: _selectedLanguage.displayName,
                ),
                if (_className != null) ...[
                  const Divider(height: 24),
                  _buildSummaryRow(
                    icon: Icons.school,
                    label: l10n.tr('onboarding_joining_class'),
                    value: _className!,
                    subtitle: _teacherName != null
                        ? '${l10n.tr('onboarding_teacher')}: $_teacherName'
                        : null,
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 32),

          FilledButton(
            onPressed: _isSaving ? null : _completeOnboarding,
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.accentGreen,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(l10n.tr('onboarding_complete_setup')),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow({
    required IconData icon,
    required String label,
    required String value,
    String? subtitle,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha:0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: AppTheme.primaryColor, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTheme.bodySmall.copyWith(
                  color: AppTheme.textTertiary,
                ),
              ),
              Text(
                value,
                style: AppTheme.bodyMedium.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: AppTheme.bodySmall.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
