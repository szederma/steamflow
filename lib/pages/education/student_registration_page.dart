import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../models/education/user_role.dart';
import '../../services/auth_service.dart';
import '../../services/class_service.dart';
import '../../services/education_auth_service.dart';
import '../../services/localization_service.dart';
import '../../services/onboarding_service.dart';
import '../../services/user_data_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/haptics.dart';

/// Join method for student registration
enum StudentJoinMethod { classCode, createAccount, teacherCreated }

/// Student account registration - step-by-step flow.
/// When [isUpgrade] is true, links the current anonymous account instead of creating a new one.
class StudentRegistrationPage extends StatefulWidget {
  final String? returnTo;
  final bool isUpgrade;

  const StudentRegistrationPage({
    super.key,
    this.returnTo,
    this.isUpgrade = false,
  });

  @override
  State<StudentRegistrationPage> createState() =>
      _StudentRegistrationPageState();
}

class _StudentRegistrationPageState extends State<StudentRegistrationPage>
    with TickerProviderStateMixin {
  final auth = AuthService();
  final PageController _pageController = PageController();

  // Steps: JoinMethod(0), Email(1), Password(2), Name(3), Grade(4), Username(5), Language(6), ClassCode(7), Registering(8)
  int _currentStep = 0;
  static const int _totalSteps = 9;

  // Join method
  StudentJoinMethod? _joinMethod;

  // Form data
  String _email = '';
  String _password = '';
  String _confirmPassword = '';
  String _firstName = '';
  String _lastName = '';
  String _username = '';
  String _classCode = '';
  int? _selectedGrade;
  AppLanguage _selectedLanguage = LocalizationService.instance.currentLanguage;

  // Teacher-created account data
  String _teacherUsername = '';
  String _teacherTempPassword = '';
  Map<String, dynamic>? _teacherCreatedAccountData;
  bool _isVerifyingTeacherAccount = false;
  String? _teacherAccountError;

  // Validation state
  bool _isValidating = false;
  bool _isEmailAvailable = false;
  bool _isUsernameAvailable = false;
  String? _emailError;
  String? _usernameError;

  // Controllers
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _classCodeController = TextEditingController();
  final _teacherUsernameController = TextEditingController();
  final _teacherTempPasswordController = TextEditingController();

  // Focus nodes
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();
  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _usernameFocus = FocusNode();
  final _teacherUsernameFocus = FocusNode();
  final _teacherTempPasswordFocus = FocusNode();

  // Debounce timers
  Timer? _emailDebounce;
  Timer? _usernameDebounce;

  // Animation
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  late AnimationController _slideController;
  late Animation<Offset> _slideAnimation;

  // Registration state
  // ignore: unused_field
  bool _isRegistering = false;
  String? _registrationError;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );

    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.05, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _slideController,
      curve: Curves.easeOutCubic,
    ));

    _fadeController.forward();
    _slideController.forward();

    // Listen to text changes for real-time validation
    _emailController.addListener(_onEmailChanged);
    _usernameController.addListener(_onUsernameChanged);
    
    // Check if user is already logged in with needsPasswordChange account
    _checkForExistingTeacherCreatedAccount();
  }
  
  /// Check if user is already logged in with a teacher-created account that needs activation
  Future<void> _checkForExistingTeacherCreatedAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      
      if (!userDoc.exists) return;
      
      final userData = userDoc.data()!;
      final needsPasswordChange = userData['needsPasswordChange'] as bool? ?? false;
      
      if (needsPasswordChange) {
        // User is logged in with a teacher-created account - start activation flow
        setState(() {
          _joinMethod = StudentJoinMethod.teacherCreated;
          _teacherCreatedAccountData = userData;
          _firstName = userData['firstName'] as String? ?? '';
          _lastName = userData['lastName'] as String? ?? '';
          _username = userData['username'] as String? ?? '';
          _teacherUsername = _username;
          _firstNameController.text = _firstName;
          _lastNameController.text = _lastName;
          _usernameController.text = _username;
          // Skip to password step (step 2 for teacher-created flow)
          _currentStep = 2;
        });
        
        // Navigate to password step
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pageController.hasClients) {
            _pageController.jumpToPage(2);
            _passwordFocus.requestFocus();
          }
        });
      }
    } catch (e) {
      debugPrint('Error checking for teacher-created account: $e');
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _usernameController.dispose();
    _classCodeController.dispose();
    _teacherUsernameController.dispose();
    _teacherTempPasswordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    _firstNameFocus.dispose();
    _lastNameFocus.dispose();
    _usernameFocus.dispose();
    _teacherUsernameFocus.dispose();
    _teacherTempPasswordFocus.dispose();
    _emailDebounce?.cancel();
    _usernameDebounce?.cancel();
    super.dispose();
  }

  void _onEmailChanged() {
    _emailDebounce?.cancel();
    final email = _emailController.text.trim();

    setState(() {
      _email = email;
      _emailError = null;
      _isEmailAvailable = false;
    });

    if (email.isEmpty || !_isValidEmail(email)) {
      return;
    }

    _emailDebounce = Timer(const Duration(milliseconds: 500), () {
      _checkEmailAvailability(email);
    });
  }

  void _onUsernameChanged() {
    _usernameDebounce?.cancel();
    final username = _sanitizeUsername(_usernameController.text);

    setState(() {
      _username = username;
      _usernameError = null;
      _isUsernameAvailable = false;
    });

    if (username.isEmpty || username.length < 3) {
      return;
    }

    _usernameDebounce = Timer(const Duration(milliseconds: 500), () {
      _checkUsernameAvailability(username);
    });
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email);
  }

  String _sanitizeUsername(String raw) =>
      raw.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9._-]'), '');

  Future<void> _checkEmailAvailability(String email) async {
    if (!mounted) return;

    setState(() => _isValidating = true);

    try {
      final isAvailable = await auth.isEmailAvailable(email);

      if (!mounted) return;
      setState(() {
        _isEmailAvailable = isAvailable;
        _emailError = isAvailable
            ? null
            : LocalizationService.instance.tr('email_already_in_use');
        _isValidating = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isValidating = false;
        _isEmailAvailable = false;
        _emailError = LocalizationService.instance.tr('email_check_failed');
      });
    }
  }

  Future<void> _checkUsernameAvailability(String username) async {
    if (!mounted) return;

    setState(() => _isValidating = true);

    try {
      final isAvailable = await auth.isUsernameAvailable(username);

      if (!mounted) return;
      setState(() {
        _isUsernameAvailable = isAvailable;
        _usernameError = isAvailable
            ? null
            : LocalizationService.instance.tr('username_taken');
        _isValidating = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isValidating = false;
        _usernameError = null;
      });
    }
  }

  bool _canProceed() {
    // For teacher-created accounts, use different logic
    if (_joinMethod == StudentJoinMethod.teacherCreated) {
      return _canProceedTeacherCreated();
    }

    switch (_currentStep) {
      case 0: // Join Method
        return _joinMethod != null;
      case 1: // Email
        return _email.isNotEmpty &&
            _isValidEmail(_email) &&
            _isEmailAvailable &&
            _emailError == null;
      case 2: // Password
        final hasMinLength = _password.length >= 8;
        final hasUppercase = _password.contains(RegExp(r'[A-Z]'));
        final hasNumber = _password.contains(RegExp(r'[0-9]'));
        final passwordsMatch =
            _password == _confirmPassword && _confirmPassword.isNotEmpty;
        return hasMinLength && hasUppercase && hasNumber && passwordsMatch;
      case 3: // Name
        return _firstName.isNotEmpty &&
            _firstName.length >= 2 &&
            _lastName.isNotEmpty &&
            _lastName.length >= 2;
      case 4: // Grade
        return _selectedGrade != null;
      case 5: // Username
        return _username.length >= 3 &&
            _username.length <= 20 &&
            _isUsernameAvailable &&
            _usernameError == null;
      case 6: // Language
        return true;
      case 7: // Class Code (optional unless joining with code)
        if (_joinMethod == StudentJoinMethod.classCode) {
          return _classCodeController.text.trim().length == 6;
        }
        return true;
      default:
        return false;
    }
  }

  /// Check if can proceed for teacher-created account flow
  /// Steps: JoinMethod(0), TeacherCredentials(1), NewPassword(2), ConfirmProfile(3), Language(4), Completing(5)
  bool _canProceedTeacherCreated() {
    switch (_currentStep) {
      case 0: // Join Method
        return _joinMethod != null;
      case 1: // Teacher credentials (username + temp password)
        // Allow proceeding if credentials are entered (will verify on Next click)
        return _teacherUsername.isNotEmpty &&
            _teacherTempPassword.isNotEmpty &&
            _teacherAccountError == null;
      case 2: // New password
        final hasMinLength = _password.length >= 8;
        final hasUppercase = _password.contains(RegExp(r'[A-Z]'));
        final hasNumber = _password.contains(RegExp(r'[0-9]'));
        final passwordsMatch =
            _password == _confirmPassword && _confirmPassword.isNotEmpty;
        return hasMinLength && hasUppercase && hasNumber && passwordsMatch;
      case 3: // Confirm profile (name & username)
        return _firstName.isNotEmpty &&
            _firstName.length >= 2 &&
            _lastName.isNotEmpty &&
            _lastName.length >= 2 &&
            _username.length >= 3;
      case 4: // Language
        return true;
      default:
        return false;
    }
  }

  void _nextStep() {
    if (!_canProceed()) return;

    AppHaptics.medium();

    // Handle teacher-created account flow separately
    if (_joinMethod == StudentJoinMethod.teacherCreated) {
      _nextStepTeacherCreated();
      return;
    }

    // If on the class code step (7), complete registration
    if (_currentStep == 7) {
      _completeRegistration();
      return;
    }

    if (_currentStep < _totalSteps - 1) {
      setState(() => _currentStep++);
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );

      // Animate content
      _slideController.reset();
      _slideController.forward();

      // Focus appropriate field
      WidgetsBinding.instance.addPostFrameCallback((_) {
        switch (_currentStep) {
          case 1:
            _emailFocus.requestFocus();
            break;
          case 2:
            _passwordFocus.requestFocus();
            break;
          case 3:
            _firstNameFocus.requestFocus();
            break;
          case 5:
            _usernameFocus.requestFocus();
            break;
        }
      });
    }
  }

  /// Handle next step for teacher-created account flow
  void _nextStepTeacherCreated() {
    // Steps: JoinMethod(0), TeacherCredentials(1), NewPassword(2), ConfirmProfile(3), Language(4), Complete
    if (_currentStep == 4) {
      // Complete registration for teacher-created account
      _completeTeacherCreatedRegistration();
      return;
    }

    // If on credentials step and not verified yet, verify first
    if (_currentStep == 1 && _teacherCreatedAccountData == null) {
      _verifyTeacherCreatedAccount();
      return;
    }

    setState(() => _currentStep++);
    _pageController.nextPage(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );

    _slideController.reset();
    _slideController.forward();

    // Focus appropriate field
    WidgetsBinding.instance.addPostFrameCallback((_) {
      switch (_currentStep) {
        case 1:
          _teacherUsernameFocus.requestFocus();
          break;
        case 2:
          _passwordFocus.requestFocus();
          break;
        case 3:
          _firstNameFocus.requestFocus();
          break;
      }
    });
  }

  void _previousStep() {
    if (_currentStep > 0) {
      AppHaptics.light();
      setState(() => _currentStep--);
      _pageController.previousPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );

      _slideController.reset();
      _slideController.forward();
    } else {
      context.go('/register/role');
    }
  }

  Future<void> _completeRegistration() async {
    setState(() {
      _currentStep = 8; // Registering step
      _isRegistering = true;
      _registrationError = null;
    });

    _pageController.nextPage(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );

    AppHaptics.medium();

    try {
      await LocalizationService.instance.setLanguage(_selectedLanguage);

      final user = FirebaseAuth.instance.currentUser;
      final isAnonymousUpgrade =
          widget.isUpgrade && user != null && user.isAnonymous;

      if (isAnonymousUpgrade) {
        final gradeInt = _selectedGrade == null || _selectedGrade == 0
            ? null
            : _selectedGrade!.clamp(1, 12);
        await auth.linkAnonymousAccount(
          email: _email,
          password: _password,
          username: _username,
          firstName: _firstName,
          lastName: _lastName,
          grade: gradeInt,
        );
        final eduAuth = EducationAuthService();
        await eduAuth.updateRole(user.uid, UserRole.student);
      } else {
        final educationAuthService = EducationAuthService();
        await educationAuthService.registerWithRole(
          email: _email,
          password: _password,
          username: _username,
          role: UserRole.student,
          firstName: _firstName,
          lastName: _lastName,
          grade: _selectedGrade == 0 ? 'Not in school' : 'Grade $_selectedGrade',
        );
      }

      _classCode = _classCodeController.text.trim().toUpperCase();
      if (_classCode.isNotEmpty && _classCode.length == 6) {
        try {
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser != null) {
            final classService = ClassService();
            await classService.joinClassByCode(
                code: _classCode, uid: currentUser.uid);
          }
        } catch (e) {
          debugPrint('Warning: Could not join class with code: $e');
        }
      }

      if (mounted) {
        final returnTo = widget.returnTo ?? '/';
        final path = returnTo == '/home' ? '/' : returnTo;
        context.go(
            '/verify-email?returnTo=${Uri.encodeComponent(path.startsWith('/') ? path : '/$path')}');
      }
    } catch (e) {
      setState(() {
        _isRegistering = false;
        _registrationError = _getErrorMessage(e);
        _currentStep = 7; // Go back to class code step
      });
      _pageController.previousPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  String _getErrorMessage(dynamic error) {
    final l10n = LocalizationService.instance;
    final errorString = error.toString().toLowerCase();

    if (errorString.contains('email-already-in-use')) {
      return l10n.tr('account_exists_error');
    } else if (errorString.contains('invalid-email')) {
      return l10n.tr('invalid_email_error');
    } else if (errorString.contains('weak-password')) {
      return l10n.tr('weak_password_error');
    } else if (errorString.contains('network')) {
      return l10n.tr('network_error');
    } else {
      return l10n.tr('something_went_wrong');
    }
  }

  /// Verify teacher-created account credentials
  Future<void> _verifyTeacherCreatedAccount() async {
    final l10n = LocalizationService.instance;

    setState(() {
      _isVerifyingTeacherAccount = true;
      _teacherAccountError = null;
    });

    try {
      _teacherUsername = _teacherUsernameController.text.trim().toLowerCase();
      _teacherTempPassword = _teacherTempPasswordController.text;

      if (_teacherUsername.isEmpty || _teacherTempPassword.isEmpty) {
        setState(() {
          _teacherAccountError = l10n.tr('enter_credentials');
          _isVerifyingTeacherAccount = false;
        });
        return;
      }

      // Convert username to pseudo-email and try to sign in
      final email = EducationAuthService.usernameToEmail(_teacherUsername);

      // Try to sign in with the credentials
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: _teacherTempPassword,
      );

      final user = credential.user;
      if (user == null) {
        throw Exception('Login failed');
      }

      // Fetch user data to check if needs password change
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!userDoc.exists) {
        await FirebaseAuth.instance.signOut();
        throw Exception('Account not found');
      }

      final userData = userDoc.data()!;
      final needsPasswordChange =
          userData['needsPasswordChange'] as bool? ?? false;

      if (!needsPasswordChange) {
        // Account already activated - sign out and tell user to use login
        await FirebaseAuth.instance.signOut();
        setState(() {
          _teacherAccountError = l10n.tr('account_already_activated_use_login');
          _isVerifyingTeacherAccount = false;
          _teacherCreatedAccountData = null;
        });
        return;
      }

      // Account is valid and needs activation - store data for next steps
      setState(() {
        _teacherCreatedAccountData = userData;
        _firstName = userData['firstName'] as String? ?? '';
        _lastName = userData['lastName'] as String? ?? '';
        _username = userData['username'] as String? ?? _teacherUsername;
        _firstNameController.text = _firstName;
        _lastNameController.text = _lastName;
        _usernameController.text = _username;
        _isVerifyingTeacherAccount = false;
        _teacherAccountError = null;
      });

      // Wait for UserDataService to load the profile (important for router checks)
      // This ensures needsPasswordChange is available before any navigation
      await UserDataService.instance.waitForProfileLoad();

      AppHaptics.success();

      // Automatically proceed to next step (password step) - stay on same page
      if (mounted) {
        _nextStepTeacherCreated();
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('Teacher account verification error: ${e.code}');
      setState(() {
        if (e.code == 'user-not-found' ||
            e.code == 'wrong-password' ||
            e.code == 'invalid-credential') {
          _teacherAccountError = l10n.tr('invalid_teacher_credentials');
        } else {
          _teacherAccountError = l10n.tr('verification_failed');
        }
        _isVerifyingTeacherAccount = false;
        _teacherCreatedAccountData = null;
      });
    } catch (e) {
      debugPrint('Teacher account verification error: $e');
      setState(() {
        _teacherAccountError = l10n.tr('verification_failed');
        _isVerifyingTeacherAccount = false;
        _teacherCreatedAccountData = null;
      });
    }
  }

  /// Complete registration for teacher-created account
  Future<void> _completeTeacherCreatedRegistration() async {
    setState(() {
      _currentStep = 5; // Show completing state
      _isRegistering = true;
      _registrationError = null;
    });

    _pageController.nextPage(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOutCubic,
    );

    AppHaptics.medium();

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw Exception('Not logged in');
      }
      
      debugPrint('=== TEACHER-CREATED ACCOUNT ACTIVATION START ===');
      debugPrint('User UID: ${user.uid}');
      debugPrint('New firstName: $_firstName, lastName: $_lastName');
      debugPrint('Username: $_username');

      // Step 1: Update password in Firebase Auth
      debugPrint('Step 1: Updating password...');
      try {
        await user.updatePassword(_password);
        debugPrint('Step 1: Password updated successfully');
      } catch (e) {
        debugPrint('Step 1 ERROR: Failed to update password: $e');
        throw Exception('Failed to update password: $e');
      }

      // Step 2: Update display name in Firebase Auth
      final newDisplayName = '$_firstName $_lastName'.trim();
      debugPrint('Step 2: Updating display name to: $newDisplayName');
      try {
        await user.updateDisplayName(newDisplayName);
        debugPrint('Step 2: Display name updated successfully');
      } catch (e) {
        debugPrint('Step 2 ERROR: Failed to update display name: $e');
        // Non-critical, continue
      }

      // Step 3: Update Firestore user document DIRECTLY (not in batch for better error visibility)
      debugPrint('Step 3: Updating Firestore user document...');
      final userRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
      
      final updates = <String, dynamic>{
        'displayName': newDisplayName,
        'firstName': _firstName,
        'lastName': _lastName,
        'needsPasswordChange': false,
        'passwordChangedAt': FieldValue.serverTimestamp(),
        'onboardingCompletedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'accountActivatedAt': FieldValue.serverTimestamp(),
      };

      // Handle username change if modified - do this BEFORE main update
      // Only add username to updates if reservation succeeds
      final originalUsername = _teacherCreatedAccountData?['username'] as String?;
      bool usernameChanged = false;
      if (_username.isNotEmpty && _username != originalUsername) {
        debugPrint('Step 3: Username change requested from $originalUsername to $_username');
        
        // Try to update username reservations FIRST
        try {
          // Reserve new username first
          await FirebaseFirestore.instance
              .collection('usernames')
              .doc(_username)
              .set({
            'ownerUid': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
          debugPrint('Step 3: New username reserved successfully');
          
          // Delete old username reservation
          if (originalUsername != null && originalUsername.isNotEmpty) {
            try {
              await FirebaseFirestore.instance
                  .collection('usernames')
                  .doc(originalUsername)
                  .delete();
              debugPrint('Step 3: Old username reservation deleted');
            } catch (e) {
              debugPrint('Step 3 WARNING: Failed to delete old username: $e');
              // Non-critical
            }
          }
          
          // Only add username to updates if reservation succeeded
          updates['username'] = _username;
          usernameChanged = true;
        } catch (e) {
          debugPrint('Step 3 WARNING: Username reservation failed: $e - keeping original username');
          // Don't add username to updates - keep the original
        }
      }

      debugPrint('Step 3: Applying updates: $updates');
      try {
        await userRef.update(updates);
        debugPrint('Step 3: Firestore user document updated successfully!');
      } catch (e) {
        debugPrint('Step 3 ERROR: Failed to update Firestore: $e');
        // If we reserved a new username but profile update failed, try to rollback
        if (usernameChanged) {
          try {
            await FirebaseFirestore.instance.collection('usernames').doc(_username).delete();
          } catch (_) {}
        }
        throw Exception('Failed to update profile: $e');
      }

      // Step 4: Verify the update was applied
      debugPrint('Step 4: Verifying update was applied...');
      final verifyDoc = await userRef.get();
      final verifyData = verifyDoc.data();
      final verifiedNeedsPasswordChange = verifyData?['needsPasswordChange'];
      debugPrint('Step 4: Verified needsPasswordChange = $verifiedNeedsPasswordChange');
      
      if (verifiedNeedsPasswordChange == true) {
        debugPrint('Step 4 ERROR: needsPasswordChange is still true after update!');
        throw Exception('Profile update was not applied correctly');
      }

      // Step 5: Mark the created student account as activated (in createdAccounts collection)
      debugPrint('Step 5: Marking account as activated in createdAccounts...');
      try {
        final classService = ClassService();
        await classService.activateCreatedStudentAccount(user.uid);
        debugPrint('Step 5: createdAccounts updated');
      } catch (e) {
        debugPrint('Step 5 WARNING: activateCreatedStudentAccount failed: $e');
        // Non-critical
      }

      // Step 6: Update studentHandle in all class memberships
      debugPrint('Step 6: Updating studentHandle in class memberships...');
      try {
        final classService = ClassService();
        await classService.updateStudentHandleInAllClasses(
          uid: user.uid,
          newDisplayName: newDisplayName,
        );
        debugPrint('Step 6: Class memberships updated');
      } catch (e) {
        debugPrint('Step 6 WARNING: updateStudentHandleInAllClasses failed: $e');
        // Non-critical
      }

      // Step 7: Set language preference
      debugPrint('Step 7: Setting language preference...');
      await LocalizationService.instance.setLanguage(_selectedLanguage);

      // Step 8: Mark onboarding as completed
      debugPrint('Step 8: Marking onboarding as completed...');
      await OnboardingService.markOnboardingCompleted();

      // Step 9: Force refresh UserDataService cache and ensure it's correct
      debugPrint('Step 9: Refreshing UserDataService cache...');
      
      // First, directly mark it locally since we VERIFIED the Firestore update worked
      UserDataService.instance.markAccountActivatedLocally();
      
      // Then refresh from Firestore to be sure
      await UserDataService.instance.refreshProfile();
      
      // Final verification
      final finalCheck = UserDataService.instance.needsPasswordChange;
      debugPrint('Step 9: Final needsPasswordChange = $finalCheck');
      
      if (finalCheck) {
        // This should never happen since we verified and locally updated
        debugPrint('Step 9 ERROR: Still showing needsPasswordChange=true - forcing local override');
        UserDataService.instance.markAccountActivatedLocally();
      }
      
      debugPrint('=== TEACHER-CREATED ACCOUNT ACTIVATION COMPLETE ===');
      debugPrint('Ready to navigate. needsPasswordChange = ${UserDataService.instance.needsPasswordChange}');
      debugPrint('Onboarding completed: ${OnboardingService.hasSeenOnboardingSync()}');

      AppHaptics.success();

      // Add small delay to ensure all state updates have propagated
      await Future.delayed(const Duration(milliseconds: 200));

      if (mounted) {
        debugPrint('>>> NAVIGATING TO HOME NOW <<<');
        // Use go() with replace to prevent back navigation to registration
        context.go('/');
      }
    } catch (e) {
      debugPrint('=== TEACHER-CREATED ACCOUNT ACTIVATION FAILED ===');
      debugPrint('Error: $e');
      setState(() {
        _isRegistering = false;
        _registrationError = e.toString().replaceAll('Exception: ', '');
        _currentStep = 4; // Go back to language step
      });
      _pageController.previousPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Column(
                children: [
                  // Header
                  _buildHeader(l10n),

                  // Progress indicator
                  if (_currentStep > 0 && !_isShowingCompletionStep())
                    _buildProgressIndicator(),

                  // Content
                  Expanded(
                    child: _isShowingCompletionStep()
                        ? _buildRegisteringView(l10n)
                        : _buildPageView(l10n),
                  ),

                  // Navigation buttons
                  if (!_isShowingCompletionStep())
                    _buildNavigationButtons(l10n),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Check if showing completion/registration step
  bool _isShowingCompletionStep() {
    if (_joinMethod == StudentJoinMethod.teacherCreated) {
      return _currentStep >= 5;
    }
    return _currentStep == _totalSteps - 1;
  }

  /// Build appropriate PageView based on join method
  Widget _buildPageView(LocalizationService l10n) {
    if (_joinMethod == StudentJoinMethod.teacherCreated) {
      // Teacher-created account flow: JoinMethod(0), Credentials(1), Password(2), Profile(3), Language(4)
      return PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _buildJoinMethodStep(l10n),
          _buildTeacherCredentialsStep(l10n),
          _buildPasswordStep(l10n),
          _buildTeacherCreatedProfileStep(l10n),
          _buildLanguageStep(l10n),
          _buildRegisteringView(l10n),
        ],
      );
    }

    // Normal flow
    return PageView(
      controller: _pageController,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        _buildJoinMethodStep(l10n),
        _buildEmailStep(l10n),
        _buildPasswordStep(l10n),
        _buildNameStep(l10n),
        _buildGradeStep(l10n),
        _buildUsernameStep(l10n),
        _buildLanguageStep(l10n),
        _buildClassCodeStep(l10n),
        _buildRegisteringView(l10n),
      ],
    );
  }

  Widget _buildHeader(LocalizationService l10n) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          IconButton(
            onPressed: _previousStep,
            icon: const Icon(Icons.arrow_back),
            tooltip: l10n.tr('back'),
          ),
          Expanded(
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha:0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.backpack_outlined,
                        color: Colors.green,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.tr('student_account'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 48), // Balance the back button
        ],
      ),
    );
  }

  Widget _buildProgressIndicator() {
    // Different total steps based on join method
    final int totalVisibleSteps;
    if (_joinMethod == StudentJoinMethod.teacherCreated) {
      totalVisibleSteps = 4; // Credentials, Password, Profile, Language
    } else {
      totalVisibleSteps =
          7; // Email, Password, Name, Grade, Username, Language, ClassCode
    }

    final visibleStep = _currentStep - 1;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Row(
            children: List.generate(totalVisibleSteps, (index) {
              final isCompleted = index < visibleStep;
              final isCurrent = index == visibleStep;
              return Expanded(
                child: Container(
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? Colors.green
                        : isCurrent
                            ? Colors.green.withValues(alpha:0.5)
                            : Colors.grey.withValues(alpha:0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Text(
            LocalizationService.instance
                .tr('step_x_of_y')
                .replaceAll('{current}', '${visibleStep + 1}')
                .replaceAll('{total}', '$totalVisibleSteps'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildJoinMethodStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              Text(
                l10n.tr('how_would_you_join'),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('choose_how_to_start'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey,
                    ),
              ),
              const SizedBox(height: 32),
              _buildJoinMethodOption(
                StudentJoinMethod.classCode,
                Icons.qr_code,
                l10n.tr('join_with_class_code'),
                l10n.tr('teacher_gave_code'),
              ),
              const SizedBox(height: 12),
              _buildJoinMethodOption(
                StudentJoinMethod.createAccount,
                Icons.person_add_outlined,
                l10n.tr('create_account_first'),
                l10n.tr('join_class_later'),
              ),
              const SizedBox(height: 12),
              _buildJoinMethodOption(
                StudentJoinMethod.teacherCreated,
                Icons.school_outlined,
                l10n.tr('teacher_created_account'),
                l10n.tr('have_username_and_password'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJoinMethodOption(
    StudentJoinMethod method,
    IconData icon,
    String title,
    String description,
  ) {
    final isSelected = _joinMethod == method;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _joinMethod = method),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isSelected
                ? Colors.green.withValues(alpha:0.1)
                : Colors.grey.withValues(alpha:0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? Colors.green : Colors.transparent,
              width: 2,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.green.withValues(alpha:0.2)
                      : Colors.grey.withValues(alpha:0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  icon,
                  color: isSelected ? Colors.green : Colors.grey,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.green : null,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.grey,
                          ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                const Icon(Icons.check_circle, color: Colors.green),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmailStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Text(
              l10n.tr('enter_your_email'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('use_accessible_email'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey,
                  ),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _emailController,
              focusNode: _emailFocus,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _canProceed() ? _nextStep() : null,
              decoration: InputDecoration(
                labelText: l10n.tr('email'),
                hintText: 'your@email.com',
                prefixIcon: const Icon(Icons.email_outlined),
                suffixIcon: _isValidating
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _isEmailAvailable && _email.isNotEmpty
                        ? Icon(Icons.check_circle, color: AppTheme.successColor)
                        : null,
                errorText: _emailError,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordStep(LocalizationService l10n) {
    final hasMinLength = _password.length >= 8;
    final hasUppercase = _password.contains(RegExp(r'[A-Z]'));
    final hasNumber = _password.contains(RegExp(r'[0-9]'));
    final passwordsMatch =
        _password == _confirmPassword && _confirmPassword.isNotEmpty;

    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              Text(
                l10n.tr('create_password'),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('password_requirements_hint'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey,
                    ),
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _passwordController,
                focusNode: _passwordFocus,
                obscureText: _obscurePassword,
                onChanged: (value) => setState(() => _password = value),
                decoration: InputDecoration(
                  labelText: l10n.tr('password'),
                  prefixIcon: const Icon(Icons.lock_outlined),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildRequirement(l10n.tr('min_8_characters'), hasMinLength),
              _buildRequirement(l10n.tr('one_uppercase'), hasUppercase),
              _buildRequirement(l10n.tr('one_number'), hasNumber),
              const SizedBox(height: 24),
              TextField(
                controller: _confirmPasswordController,
                focusNode: _confirmPasswordFocus,
                obscureText: _obscureConfirmPassword,
                onChanged: (value) => setState(() => _confirmPassword = value),
                onSubmitted: (_) => _canProceed() ? _nextStep() : null,
                decoration: InputDecoration(
                  labelText: l10n.tr('confirm_password'),
                  prefixIcon: const Icon(Icons.lock_outlined),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureConfirmPassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() =>
                        _obscureConfirmPassword = !_obscureConfirmPassword),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildRequirement(l10n.tr('passwords_match'), passwordsMatch),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRequirement(String text, bool isMet) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            isMet ? Icons.check_circle : Icons.circle_outlined,
            size: 18,
            color: isMet ? AppTheme.successColor : Colors.grey,
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(
              color: isMet ? AppTheme.successColor : Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNameStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Text(
              l10n.tr('whats_your_name'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('name_visible_to_teacher'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey,
                  ),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _firstNameController,
              focusNode: _firstNameFocus,
              textCapitalization: TextCapitalization.words,
              onChanged: (value) => setState(() => _firstName = value.trim()),
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _lastNameFocus.requestFocus(),
              decoration: InputDecoration(
                labelText: l10n.tr('first_name'),
                hintText: 'Emma',
                prefixIcon: const Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _lastNameController,
              focusNode: _lastNameFocus,
              textCapitalization: TextCapitalization.words,
              onChanged: (value) => setState(() => _lastName = value.trim()),
              onSubmitted: (_) => _canProceed() ? _nextStep() : null,
              decoration: InputDecoration(
                labelText: l10n.tr('last_name'),
                hintText: 'Johnson',
                prefixIcon: const Icon(Icons.badge_outlined),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getLevelColor(int grade) {
    if (grade == 0) return AppTheme.accentGreen;
    if (grade <= 4) return AppTheme.primaryColor;
    if (grade <= 10) return AppTheme.accentPurple;
    return AppTheme.accentPink;
  }

  Widget _buildGradeStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            const SizedBox(height: 32),
            Text(
              l10n.tr('what_grade'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('grade_helps_personalize'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey,
                  ),
            ),
            const SizedBox(height: 24),

            // Grundschule section (Grades 1-4)
            _buildGradeSection(
              l10n.tr('grundschule'),
              '${l10n.tr('grades')} 1-4',
              AppTheme.primaryColor,
              [1, 2, 3, 4],
            ),
            const SizedBox(height: 16),

            // Mittelstufe section (Grades 5-10)
            _buildGradeSection(
              l10n.tr('mittelstufe'),
              '${l10n.tr('grades')} 5-10',
              AppTheme.accentPurple,
              [5, 6, 7, 8, 9, 10],
            ),
            const SizedBox(height: 16),

            // Oberstufe section (Grades 11-12)
            _buildGradeSection(
              l10n.tr('oberstufe'),
              '${l10n.tr('grades')} 11-12',
              AppTheme.accentPink,
              [11, 12],
            ),
            const SizedBox(height: 16),

            // Not in school option
            _buildNotInSchoolOption(l10n),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildGradeSection(
    String title,
    String subtitle,
    Color color,
    List<int> grades,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withValues(alpha:0.3),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha:0.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: grades.map((grade) {
              final isSelected = _selectedGrade == grade;
              return GestureDetector(
                onTap: () {
                  AppHaptics.light();
                  setState(() => _selectedGrade = grade);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _getLevelColor(grade).withValues(alpha:0.2)
                        : AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? _getLevelColor(grade)
                          : Colors.white.withValues(alpha:0.1),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '$grade',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? _getLevelColor(grade)
                            : Colors.white.withValues(alpha:0.7),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildNotInSchoolOption(LocalizationService l10n) {
    final isSelected = _selectedGrade == 0;
    return GestureDetector(
      onTap: () {
        AppHaptics.light();
        setState(() => _selectedGrade = 0);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.accentGreen.withValues(alpha:0.15)
              : AppTheme.cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppTheme.accentGreen
                : AppTheme.accentGreen.withValues(alpha:0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.accentGreen.withValues(alpha:0.2)
                    : AppTheme.surfaceColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? AppTheme.accentGreen
                      : Colors.white.withValues(alpha:0.1),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Icon(
                Icons.all_inclusive_rounded,
                size: 24,
                color: isSelected
                    ? AppTheme.accentGreen
                    : Colors.white.withValues(alpha:0.7),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr('not_in_school'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: isSelected
                          ? AppTheme.accentGreen
                          : Colors.white.withValues(alpha:0.9),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.tr('not_in_school_desc'),
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha:0.5),
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppTheme.accentGreen,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check,
                  size: 16,
                  color: Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsernameStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Text(
              l10n.tr('choose_username'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('username_hint'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey,
                  ),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _usernameController,
              focusNode: _usernameFocus,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9._-]')),
                LengthLimitingTextInputFormatter(20),
              ],
              onSubmitted: (_) => _canProceed() ? _nextStep() : null,
              decoration: InputDecoration(
                labelText: l10n.tr('username'),
                hintText: 'cool_student',
                prefixIcon: const Icon(Icons.alternate_email),
                suffixIcon: _isValidating
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _isUsernameAvailable && _username.isNotEmpty
                        ? Icon(Icons.check_circle, color: AppTheme.successColor)
                        : null,
                errorText: _usernameError,
                helperText: l10n.tr('username_rules'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Step for teacher-created account: enter username and temp password
  Widget _buildTeacherCredentialsStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              Text(
                l10n.tr('enter_teacher_credentials'),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('teacher_credentials_description'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey,
                    ),
              ),
              const SizedBox(height: 32),

              // Username field
              TextField(
                controller: _teacherUsernameController,
                focusNode: _teacherUsernameFocus,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                onChanged: (value) {
                  setState(() {
                    _teacherUsername = value.trim().toLowerCase();
                    _teacherAccountError = null;
                    _teacherCreatedAccountData = null;
                  });
                },
                decoration: InputDecoration(
                  labelText: l10n.tr('username'),
                  hintText: l10n.tr('enter_username'),
                  prefixIcon: const Icon(Icons.person_outline),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Temporary password field
              TextField(
                controller: _teacherTempPasswordController,
                focusNode: _teacherTempPasswordFocus,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onChanged: (value) {
                  setState(() {
                    _teacherTempPassword = value;
                    _teacherAccountError = null;
                    _teacherCreatedAccountData = null;
                  });
                },
                onSubmitted: (_) => _verifyTeacherCreatedAccount(),
                decoration: InputDecoration(
                  labelText: l10n.tr('temporary_password'),
                  hintText: l10n.tr('enter_temp_password'),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePassword
                        ? Icons.visibility
                        : Icons.visibility_off),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Error message
              if (_teacherAccountError != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha:0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.withValues(alpha:0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          color: Colors.red, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _teacherAccountError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),

              // Loading state during verification
              if (_isVerifyingTeacherAccount)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha:0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.blue.withValues(alpha:0.3)),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.tr('verifying'),
                          style: const TextStyle(color: Colors.blue),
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

  /// Step for teacher-created account: confirm/edit profile (name & username)
  Widget _buildTeacherCreatedProfileStep(LocalizationService l10n) {
    // Get class info from user data
    final initialClassId = _teacherCreatedAccountData?['initialClassId'] as String?;
    
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              Text(
                l10n.tr('confirm_your_profile'),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('confirm_profile_description'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.grey,
                    ),
              ),
              const SizedBox(height: 24),
              
              // Class info box - show which class they are joining
              if (initialClassId != null)
                FutureBuilder<DocumentSnapshot>(
                  future: FirebaseFirestore.instance
                      .collection('classes')
                      .doc(initialClassId)
                      .get(),
                  builder: (context, snapshot) {
                    String className = '';
                    
                    if (snapshot.hasData && snapshot.data!.exists) {
                      final classData = snapshot.data!.data() as Map<String, dynamic>?;
                      className = classData?['name'] as String? ?? '';
                    }
                    
                    return Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 24),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha:0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.green.withValues(alpha:0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha:0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.school, color: Colors.green, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.tr('joining_class'),
                                      style: TextStyle(
                                        color: Colors.green.shade700,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      className.isNotEmpty ? className : l10n.tr('loading'),
                                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green.shade800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.check_circle, color: Colors.green),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),

              // First name
              TextField(
                controller: _firstNameController,
                focusNode: _firstNameFocus,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: (value) => setState(() => _firstName = value.trim()),
                decoration: InputDecoration(
                  labelText: l10n.tr('first_name'),
                  prefixIcon: const Icon(Icons.person_outline),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Last name
              TextField(
                controller: _lastNameController,
                focusNode: _lastNameFocus,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: (value) => setState(() => _lastName = value.trim()),
                decoration: InputDecoration(
                  labelText: l10n.tr('last_name'),
                  prefixIcon: const Icon(Icons.person_outline),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Username
              TextField(
                controller: _usernameController,
                textInputAction: TextInputAction.done,
                onChanged: (value) =>
                    setState(() => _username = value.trim().toLowerCase()),
                decoration: InputDecoration(
                  labelText: l10n.tr('username'),
                  prefixIcon: const Icon(Icons.alternate_email),
                  prefixText: '@',
                  helperText: l10n.tr('username_can_be_changed'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Note about what happens next
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha:0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.withValues(alpha:0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Colors.blue, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.tr('next_choose_language'),
                        style: const TextStyle(color: Colors.blue),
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

  Widget _buildLanguageStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Text(
              l10n.tr('choose_language'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('language_hint'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey,
                  ),
            ),
            const SizedBox(height: 32),
            ...AppLanguage.values.map((lang) => _buildLanguageOption(lang)),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageOption(AppLanguage language) {
    final isSelected = _selectedLanguage == language;
    final flags = {
      AppLanguage.english: '🇬🇧',
      AppLanguage.german: '🇩🇪',
      AppLanguage.hungarian: '🇭🇺',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() => _selectedLanguage = language),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected
                  ? Colors.green.withValues(alpha:0.1)
                  : Colors.grey.withValues(alpha:0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? Colors.green : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              children: [
                Text(
                  flags[language] ?? '🌐',
                  style: const TextStyle(fontSize: 24),
                ),
                const SizedBox(width: 16),
                Text(
                  language.displayName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Colors.green : null,
                      ),
                ),
                const Spacer(),
                if (isSelected)
                  const Icon(Icons.check_circle, color: Colors.green),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClassCodeStep(LocalizationService l10n) {
    final isCodeRequired = _joinMethod == StudentJoinMethod.classCode;

    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Text(
              isCodeRequired
                  ? l10n.tr('enter_class_code')
                  : l10n.tr('have_class_code'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              isCodeRequired
                  ? l10n.tr('enter_6_char_code')
                  : l10n.tr('class_code_hint'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.grey,
                  ),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _classCodeController,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    letterSpacing: 4,
                    fontWeight: FontWeight.bold,
                  ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _canProceed() ? _nextStep() : null,
              decoration: InputDecoration(
                labelText: isCodeRequired
                    ? l10n.tr('class_code_label')
                    : l10n.tr('class_code_optional'),
                hintText: 'ABCD12',
                prefixIcon: const Icon(Icons.qr_code),
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            if (_registrationError != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.errorColor.withValues(alpha:0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: AppTheme.errorColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _registrationError!,
                        style: TextStyle(color: AppTheme.errorColor),
                      ),
                    ),
                  ],
                ),
              ),
            if (!isCodeRequired) ...[
              const SizedBox(height: 16),
              Text(
                l10n.tr('join_classes_later'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.grey,
                      fontStyle: FontStyle.italic,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRegisteringView(LocalizationService l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: Colors.green),
          const SizedBox(height: 24),
          Text(
            l10n.tr('creating_account'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('setting_up_student'),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationButtons(LocalizationService l10n) {
    // Determine if we should show loading state
    final isLoading = _isVerifyingTeacherAccount;
    
    // Determine button text
    String buttonText;
    if (_currentStep == 7) {
      buttonText = l10n.tr('create_account');
    } else if (_joinMethod == StudentJoinMethod.teacherCreated && 
               _currentStep == 1 && 
               _teacherCreatedAccountData == null) {
      buttonText = l10n.tr('verify_and_continue');
    } else {
      buttonText = l10n.tr('continue');
    }
    
    return Padding(
      padding: const EdgeInsets.all(24),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: isLoading ? null : (_canProceed() ? _nextStep : null),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: Colors.green,
          ),
          child: isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(buttonText),
        ),
      ),
    );
  }
}
