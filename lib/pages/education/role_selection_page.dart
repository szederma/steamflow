import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../models/education/user_role.dart';
import '../../theme/app_theme.dart';
import '../../widgets/animated_scale_tap.dart';

/// Page for new users to select their account type: Personal, Teacher, or Student.
/// This is the first step in the role-aware registration flow.
class RoleSelectionPage extends StatefulWidget {
  final String? returnTo;
  final bool isUpgrade;

  const RoleSelectionPage({super.key, this.returnTo, this.isUpgrade = false});

  @override
  State<RoleSelectionPage> createState() => _RoleSelectionPageState();
}

class _RoleSelectionPageState extends State<RoleSelectionPage>
    with TickerProviderStateMixin {
  UserRole? _selectedRole;
  bool _showExplanation = false;

  late AnimationController _entranceController;
  late Animation<double> _headerOpacity;
  late Animation<Offset> _headerSlide;
  late Animation<double> _card1Opacity;
  late Animation<Offset> _card1Slide;
  late Animation<double> _card2Opacity;
  late Animation<Offset> _card2Slide;
  late Animation<double> _card3Opacity;
  late Animation<Offset> _card3Slide;
  late Animation<double> _footerOpacity;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    );
    _headerOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.35, curve: Curves.easeOutCubic),
      ),
    );
    _headerSlide = Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
      ),
    );
    _card1Opacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.15, 0.5, curve: Curves.easeOutCubic),
      ),
    );
    _card1Slide = Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero)
        .animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.15, 0.52, curve: Curves.easeOutCubic),
      ),
    );
    _card2Opacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.28, 0.62, curve: Curves.easeOutCubic),
      ),
    );
    _card2Slide = Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero)
        .animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.28, 0.65, curve: Curves.easeOutCubic),
      ),
    );
    _card3Opacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.42, 0.75, curve: Curves.easeOutCubic),
      ),
    );
    _card3Slide = Tween<Offset>(begin: const Offset(0.04, 0), end: Offset.zero)
        .animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.42, 0.78, curve: Curves.easeOutCubic),
      ),
    );
    _footerOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.55, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isWide = size.width > 600;
    final isNarrow = size.width < 380;
    final isShort = size.height < 650;
    final padding = isWide ? 32.0 : (isNarrow ? 16.0 : 24.0);

    return Scaffold(
      backgroundColor: AppTheme.surfaceColor,
      appBar: AppBar(
        title: Text(
          'Choose Account Type',
          style: AppTheme.headlineSmall.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/login');
            }
          },
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: 0.06),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, minWidth: 280),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: padding,
                vertical: isShort ? 12 : padding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  FadeTransition(
                    opacity: _headerOpacity,
                    child: SlideTransition(
                      position: _headerSlide,
                      child: Column(
                        children: [
                          Text(
                            'How will you use STEAMflow?',
                            style: AppTheme.headlineSmall.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Choose the option that best describes you',
                            style: AppTheme.bodyMedium.copyWith(
                              color: AppTheme.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Role options
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          FadeTransition(
                            opacity: _card1Opacity,
                            child: SlideTransition(
                              position: _card1Slide,
                              child: _RoleCard(
                                role: UserRole.personal,
                                title: 'Personal',
                                subtitle: 'Learning on your own',
                                description:
                                    'Practice at your own pace, track your progress, and explore music theory independently.',
                                icon: Icons.person_outline_rounded,
                                color: AppTheme.primaryColor,
                                isSelected: _selectedRole == UserRole.personal,
                                onTap: () => _selectRole(UserRole.personal),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          FadeTransition(
                            opacity: _card2Opacity,
                            child: SlideTransition(
                              position: _card2Slide,
                              child: _RoleCard(
                                role: UserRole.teacher,
                                title: 'Teacher',
                                subtitle: 'Managing students & classes',
                                description:
                                    'Create classes, invite students, assign exercises, and track class progress.',
                                icon: Icons.school_outlined,
                                color: AppTheme.accentGreen,
                                isSelected: _selectedRole == UserRole.teacher,
                                onTap: () => _selectRole(UserRole.teacher),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          FadeTransition(
                            opacity: _card3Opacity,
                            child: SlideTransition(
                              position: _card3Slide,
                              child: _RoleCard(
                                role: UserRole.student,
                                title: 'Student',
                                subtitle: 'Part of a class',
                                description:
                                    'Join your teacher\'s class, complete assignments, and learn together.',
                                icon: Icons.menu_book_outlined,
                                color: AppTheme.accentOrange,
                                isSelected: _selectedRole == UserRole.student,
                                onTap: () => _selectRole(UserRole.student),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Info section (smooth expand/collapse)
                  AnimatedSize(
                    duration: AppTheme.normalAnimation,
                    curve: Curves.easeOutCubic,
                    child: _showExplanation
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.05),
                                  borderRadius:
                                      BorderRadius.circular(AppTheme.radiusMedium),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.info_outline_rounded,
                                          size: 20,
                                          color: AppTheme.primaryColor,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'What\'s the difference?',
                                          style: AppTheme.bodyMedium.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    _InfoItem(
                                      icon: Icons.person_outline_rounded,
                                      title: 'Personal',
                                      text:
                                          'Full access to all features. Your progress is private.',
                                    ),
                                    const SizedBox(height: 8),
                                    _InfoItem(
                                      icon: Icons.school_outlined,
                                      title: 'Teacher',
                                      text:
                                          'Same as Personal, plus tools to manage classes and view student progress.',
                                    ),
                                    const SizedBox(height: 8),
                                    _InfoItem(
                                      icon: Icons.menu_book_outlined,
                                      title: 'Student',
                                      text:
                                          'Your teacher can see your progress and give you assignments. You can also practice on your own.',
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'You can change this later in Settings.',
                                      style: AppTheme.bodySmall.copyWith(
                                        color: AppTheme.textSecondary,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),

                  // Toggle explanation
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _showExplanation = !_showExplanation;
                      });
                    },
                    child: Text(
                      _showExplanation ? 'Hide details' : 'What\'s the difference?',
                      style: TextStyle(
                        color: AppTheme.primaryColor.withValues(alpha: 0.9),
                        fontSize: 14,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Continue button (smooth scale on tap via AnimatedScaleTap)
                  FadeTransition(
                    opacity: _footerOpacity,
                    child: AnimatedScaleTap(
                      onTap: _selectedRole != null ? _continue : null,
                      scaleDown: 0.98,
                      child: IgnorePointer(
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _selectedRole != null ? _continue : null,
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              backgroundColor: AppTheme.primaryColor,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: Colors.white.withValues(alpha: 0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                              ),
                            ),
                            child: const Text('Continue'),
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Back to login
                  FadeTransition(
                    opacity: _footerOpacity,
                    child: TextButton(
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/login');
                        }
                      },
                      child: Text(
                        'Already have an account? Sign in',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 14,
                        ),
                      ),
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

  void _selectRole(UserRole role) {
    setState(() {
      _selectedRole = role;
    });
  }

  void _continue() {
    if (_selectedRole == null) return;

    final q = <String, String>{};
    if (widget.isUpgrade) q['upgrade'] = 'true';
    if (widget.returnTo != null && widget.returnTo!.isNotEmpty) {
      q['returnTo'] = widget.returnTo!;
    }
    final query = q.isEmpty ? '' : '?${q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';

    switch (_selectedRole!) {
      case UserRole.personal:
        context.go('/register/personal$query');
        break;
      case UserRole.teacher:
        context.go('/register/teacher$query');
        break;
      case UserRole.student:
        context.go('/register/student$query');
        break;
    }
  }
}

class _RoleCard extends StatelessWidget {
  final UserRole role;
  final String title;
  final String subtitle;
  final String description;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _RoleCard({
    required this.role,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        child: AnimatedContainer(
          duration: AppTheme.normalAnimation,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
            border: Border.all(
              color: isSelected ? color.withValues(alpha: 0.6) : Colors.white.withValues(alpha: 0.08),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: AppTheme.normalAnimation,
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: isSelected ? color : Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    size: 26,
                    color: isSelected ? Colors.white : color,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: AppTheme.bodyLarge.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isSelected ? color : AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTheme.bodySmall.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      if (isSelected) ...[
                        const SizedBox(height: 8),
                        Text(
                          description,
                          style: AppTheme.bodySmall.copyWith(
                            color: AppTheme.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // ignore: deprecated_member_use - RadioGroup not yet migrated
                Radio<UserRole>(
                  value: role,
                  groupValue: isSelected ? role : null,
                  onChanged: (_) => onTap(),
                  activeColor: color,
                  fillColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) return color;
                    return AppTheme.textTertiary;
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _InfoItem({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppTheme.textSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
              children: [
                TextSpan(
                  text: '$title: ',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                TextSpan(text: text),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
