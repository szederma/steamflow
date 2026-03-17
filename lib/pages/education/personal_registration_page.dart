import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../models/education/user_role.dart';
import '../../services/auth_service.dart';
import '../../services/class_service.dart';
import '../../services/education_auth_service.dart';
import '../../services/localization_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/haptics.dart';

/// Personal account registration - step-by-step flow.
/// Steps: Email → Password → Display Name → Username → Language → Optional Class Code → Complete
/// When [isUpgrade] is true, links the current anonymous account instead of creating a new one.
class PersonalRegistrationPage extends StatefulWidget {
  final String? returnTo;
  final bool isUpgrade;

  const PersonalRegistrationPage({
    super.key,
    this.returnTo,
    this.isUpgrade = false,
  });

  @override
  State<PersonalRegistrationPage> createState() =>
      _PersonalRegistrationPageState();
}

class _PersonalRegistrationPageState extends State<PersonalRegistrationPage>
    with TickerProviderStateMixin {
  final auth = AuthService();
  final PageController _pageController = PageController();

  // Steps: Email(0), Password(1), Name(2), Username(3), Language(4), ClassCode(5), Registering(6)
  int _currentStep = 0;
  static const int _totalSteps = 7;

  // Form data
  String _email = '';
  String _password = '';
  String _confirmPassword = '';
  String _firstName = '';
  String _lastName = '';
  String _username = '';
  String _classCode = '';
  AppLanguage _selectedLanguage = LocalizationService.instance.currentLanguage;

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

  // Focus nodes
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();
  final _firstNameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _usernameFocus = FocusNode();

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

    // Focus email field on start
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _emailFocus.requestFocus();
    });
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
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmPasswordFocus.dispose();
    _firstNameFocus.dispose();
    _lastNameFocus.dispose();
    _usernameFocus.dispose();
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
    switch (_currentStep) {
      case 0: // Email
        return _email.isNotEmpty &&
            _isValidEmail(_email) &&
            _isEmailAvailable &&
            _emailError == null;
      case 1: // Password
        final hasMinLength = _password.length >= 8;
        final hasUppercase = _password.contains(RegExp(r'[A-Z]'));
        final hasNumber = _password.contains(RegExp(r'[0-9]'));
        final passwordsMatch =
            _password == _confirmPassword && _confirmPassword.isNotEmpty;
        return hasMinLength && hasUppercase && hasNumber && passwordsMatch;
      case 2: // Name (First + Last)
        return _firstName.isNotEmpty &&
            _firstName.length >= 2 &&
            _lastName.isNotEmpty &&
            _lastName.length >= 2;
      case 3: // Username
        return _username.length >= 3 &&
            _username.length <= 20 &&
            _isUsernameAvailable &&
            _usernameError == null;
      case 4: // Language
        return true;
      case 5: // Class Code (optional)
        return true;
      default:
        return false;
    }
  }

  void _nextStep() {
    if (!_canProceed()) return;

    AppHaptics.medium();

    // If on the class code step (5), complete registration
    if (_currentStep == 5) {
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
            _passwordFocus.requestFocus();
            break;
          case 2:
            _firstNameFocus.requestFocus();
            break;
          case 3:
            _usernameFocus.requestFocus();
            break;
        }
      });
    }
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
      _currentStep = 6; // Registering step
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
        await auth.linkAnonymousAccount(
          email: _email,
          password: _password,
          username: _username,
          firstName: _firstName,
          lastName: _lastName,
          grade: null,
        );
      } else {
        final educationAuthService = EducationAuthService();
        await educationAuthService.registerWithRole(
          email: _email,
          password: _password,
          username: _username,
          role: UserRole.personal,
          firstName: _firstName,
          lastName: _lastName,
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
        _currentStep = 5; // Go back to class code step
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
                  if (_currentStep < _totalSteps - 1) _buildProgressIndicator(),

                  // Content
                  Expanded(
                    child: _currentStep == _totalSteps - 1
                        ? _buildRegisteringView(l10n)
                        : PageView(
                            controller: _pageController,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              _buildEmailStep(l10n),
                              _buildPasswordStep(l10n),
                              _buildNameStep(l10n),
                              _buildUsernameStep(l10n),
                              _buildLanguageStep(l10n),
                              _buildClassCodeStep(l10n),
                              _buildRegisteringView(l10n),
                            ],
                          ),
                  ),

                  // Navigation buttons
                  if (_currentStep < _totalSteps - 1)
                    _buildNavigationButtons(l10n),
                ],
              ),
            ),
          ),
        ),
      ),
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
                        color: AppTheme.primaryColor.withValues(alpha:0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.person_outline,
                        color: AppTheme.primaryColor,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.tr('personal_account'),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Row(
            children: List.generate(6, (index) {
              final isCompleted = index < _currentStep;
              final isCurrent = index == _currentStep;
              return Expanded(
                child: Container(
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? AppTheme.primaryColor
                        : isCurrent
                            ? AppTheme.primaryColor.withValues(alpha:0.5)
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
                .replaceAll('{current}', '${_currentStep + 1}')
                .replaceAll('{total}', '6'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey,
                ),
          ),
        ],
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
              l10n.tr('we_will_send_verification'),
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
              // Password requirements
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
              l10n.tr('display_name_hint'),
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
                hintText: 'John',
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
                hintText: 'Doe',
                prefixIcon: const Icon(Icons.badge_outlined),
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
                hintText: 'your_username',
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
                  ? AppTheme.primaryColor.withValues(alpha:0.1)
                  : Colors.grey.withValues(alpha:0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? AppTheme.primaryColor : Colors.transparent,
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
                        color: isSelected ? AppTheme.primaryColor : null,
                      ),
                ),
                const Spacer(),
                if (isSelected)
                  Icon(Icons.check_circle, color: AppTheme.primaryColor),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClassCodeStep(LocalizationService l10n) {
    return SlideTransition(
      position: _slideAnimation,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 32),
            Text(
              l10n.tr('have_class_code'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.tr('class_code_hint'),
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
              onSubmitted: (_) => _nextStep(),
              decoration: InputDecoration(
                labelText: l10n.tr('class_code_optional'),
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
        ),
      ),
    );
  }

  Widget _buildRegisteringView(LocalizationService l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 24),
          Text(
            l10n.tr('creating_account'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('please_wait'),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationButtons(LocalizationService l10n) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _canProceed() ? _nextStep : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(
                _currentStep == 5
                    ? l10n.tr('create_account')
                    : l10n.tr('continue'),
              ),
            ),
          ),
          if (_currentStep == 0) ...[
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => _tryWithoutAccount(),
              child: Text(l10n.tr('try_without_account')),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _tryWithoutAccount() async {
    try {
      await auth.signInAnonymously();
      if (mounted) {
        context.go('/home');
      }
    } catch (e) {
      if (mounted) {
        final l10n = LocalizationService.instance;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l10n.tr('could_not_continue')}: $e')),
        );
      }
    }
  }
}
