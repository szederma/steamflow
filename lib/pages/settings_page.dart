// lib/pages/settings_page.dart
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import '../services/auth_service.dart';
import '../services/education_auth_service.dart';
import '../services/user_data_service.dart';
import '../services/localization_service.dart';
import '../theme/app_theme.dart';
import '../utils/haptics.dart';
import '../widgets/staggered_item.dart';

/// Modern settings page with grouped lists and premium styling
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with AutomaticKeepAliveClientMixin {
  final auth = AuthService();

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = LocalizationService.instance;
    final screenWidth = MediaQuery.of(context).size.width;
    final hasSidebar = screenWidth > 800;

    return ListenableBuilder(
      listenable: l10n,
      builder: (context, _) => StreamBuilder<User?>(
        stream: auth.authState(),
        builder: (context, snap) {
          final user = snap.data;
          return ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              hasSidebar ? 24 : 16,
              20,
              100,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Page header (only on mobile without sidebar)
                      if (!hasSidebar) ...[
                        StaggeredItem(
                          index: 0,
                          child: _buildPageHeader(context),
                        ),
                        const SizedBox(height: 24),
                      ],
                      // Main content with smooth animation
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 400),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOut,
                            ),
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.02),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic,
                              )),
                              child: child,
                            ),
                          );
                        },
                        child: user == null
                            ? _LoggedOutPanel(
                                key: const ValueKey('loggedout'),
                                hasSidebar: hasSidebar)
                            : _AccountPanel(
                                key: const ValueKey('account'),
                                hasSidebar: hasSidebar),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPageHeader(BuildContext context) {
    final l10n = LocalizationService.instance;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 350;
        return Row(
          children: [
            Container(
              padding: EdgeInsets.all(isCompact ? 10 : 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppTheme.primaryColor.withValues(alpha: 0.15),
                    AppTheme.primaryColor.withValues(alpha: 0.05),
                  ],
                ),
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              ),
              child: Icon(
                Icons.settings_rounded,
                color: AppTheme.primaryColor,
                size: isCompact ? 22 : 26,
              ),
            ),
            SizedBox(width: isCompact ? 12 : 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr('settings'),
                    style: (isCompact
                            ? AppTheme.headlineSmall
                            : AppTheme.headlineMedium)
                        .copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.tr('manage_your_account'),
                    style: AppTheme.bodySmall.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Panel shown when user is not logged in
class _LoggedOutPanel extends StatefulWidget {
  final bool hasSidebar;

  const _LoggedOutPanel({super.key, required this.hasSidebar});

  @override
  State<_LoggedOutPanel> createState() => _LoggedOutPanelState();
}

class _LoggedOutPanelState extends State<_LoggedOutPanel>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  void _navigateToAuth() {
    context.go('/login?returnTo=settings');
  }

  void _showLanguageDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const _LanguageSelectionDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final staggerOffset = widget.hasSidebar ? 0 : 1;
    return FadeTransition(
      opacity: _fadeAnimation,
      child: LocalizedBuilder(
        builder: (context, l10n) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Sign in prompt card
            StaggeredItem(
              index: staggerOffset,
              child: _SignInPromptCard(onSignIn: _navigateToAuth),
            ),

            const SizedBox(height: AppTheme.spacing24),

            // Section header: Preferences
            StaggeredItem(
              index: staggerOffset + 1,
              child: _SectionHeader(
                icon: Icons.tune_rounded,
                title: l10n.tr('preferences'),
              ),
            ),
            const SizedBox(height: AppTheme.spacing12),

            // Preferences settings
            StaggeredItem(
              index: staggerOffset + 2,
              child: _SettingsCard(
                children: [
                  _SettingsTile(
                    icon: Icons.tune_rounded,
                    iconColor: AppTheme.accentPurple,
                    title: l10n.tr('configure_tones'),
                    subtitle: l10n.tr('configure_tones_desc'),
                    onTap: () {
                      AppHaptics.light();
                      context.go('/tone-configuration');
                    },
                  ),
                  const _Divider(),
                  _SettingsTile(
                    icon: Icons.language_rounded,
                    iconColor: AppTheme.accentGreen,
                    title: l10n.tr('language'),
                    subtitle: l10n.currentLanguage.displayName,
                    onTap: () {
                      AppHaptics.light();
                      _showLanguageDialog(context);
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppTheme.spacing24),

            // Section header: Explore
            StaggeredItem(
              index: staggerOffset + 3,
              child: _SectionHeader(
                icon: Icons.explore_rounded,
                title: l10n.tr('explore'),
              ),
            ),
            const SizedBox(height: AppTheme.spacing12),

            // Explore settings
            StaggeredItem(
              index: staggerOffset + 4,
              child: _SettingsCard(
                children: [
                  _SettingsTile(
                    icon: Icons.explore_rounded,
                    iconColor: AppTheme.primaryColor,
                    title: l10n.tr('discover_features'),
                    subtitle: l10n.tr('take_tour'),
                    onTap: () {
                      AppHaptics.light();
                      context.go('/onboarding?returnTo=settings');
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppTheme.spacing24),

            // Section header: About
            StaggeredItem(
              index: staggerOffset + 5,
              child: _SectionHeader(
                icon: Icons.info_outline_rounded,
                title: l10n.tr('about'),
              ),
            ),
            const SizedBox(height: AppTheme.spacing12),

            // About section
            StaggeredItem(
              index: staggerOffset + 6,
              child: _SettingsCard(
                children: [
                  _SettingsTile(
                    icon: Icons.info_rounded,
                    iconColor: AppTheme.infoColor,
                    title: l10n.tr('about_steamflow'),
                    subtitle: '${l10n.tr('version')} 1.0.0',
                    onTap: () {
                      AppHaptics.light();
                      _showAboutDialog(context);
                    },
                  ),
                  const _Divider(),
                  _SettingsTile(
                    icon: Icons.public_rounded,
                    iconColor: Colors.blue,
                    title: l10n.tr('visit_website'),
                    subtitle: 'steamflow.hu',
                    onTap: () async {
                      AppHaptics.light();
                      final uri = Uri.parse('https://steamflow.hu');
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      }
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppTheme.spacing32),
          ],
        ),
      ),
    );
  }
}

/// Panel shown when user is logged in
class _AccountPanel extends StatefulWidget {
  final bool hasSidebar;

  const _AccountPanel({super.key, required this.hasSidebar});

  @override
  State<_AccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends State<_AccountPanel>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  /// Format grade value for display
  /// Grade can be stored as int or String in Firestore
  String? _formatGradeDisplay(dynamic gradeValue) {
    if (gradeValue == null) return null;
    if (gradeValue is int) {
      if (gradeValue == 0) {
        return LocalizationService.instance.tr('not_in_school');
      }
      return '${LocalizationService.instance.tr('grade')} $gradeValue';
    }
    if (gradeValue is String && gradeValue.isNotEmpty) {
      return gradeValue;
    }
    return null;
  }

  // ignore: unused_element
  Future<void> _handleSignOut() async {
    AppHaptics.medium();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _SignOutDialog(),
    );

    if (confirmed == true && mounted) {
      await AuthService().signOut();
    }
  }

  void _showLanguageDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => const _LanguageSelectionDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final staggerOffset = widget.hasSidebar ? 0 : 1;
    final isAnonymous = FirebaseAuth.instance.currentUser?.isAnonymous ?? false;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: StreamBuilder<Map<String, dynamic>?>(
        stream: UserDataService.instance.profileStream,
        initialData: UserDataService.instance.profile,
        builder: (context, profileSnap) {
          final profile = profileSnap.data ?? {};
          final username = profile['username'] as String? ?? '';
          final email = FirebaseAuth.instance.currentUser?.email ?? '';
          final firstName = profile['firstName'] as String? ?? '';
          final lastName = profile['lastName'] as String? ?? '';
          final role = profile['role'] as String? ?? 'personal';
          final schoolName = profile['schoolName'] as String? ?? '';
          final gradeValue = profile['grade'];
          final grade =
              gradeValue != null ? _formatGradeDisplay(gradeValue) : null;

          return LocalizedBuilder(
            builder: (context, l10n) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Anonymous account upgrade card
                if (isAnonymous) ...[
                  StaggeredItem(
                    index: staggerOffset,
                    child: _AnonymousUpgradeCard(),
                  ),
                  const SizedBox(height: AppTheme.spacing24),
                ],

                // Profile card (only show for non-anonymous users)
                if (!isAnonymous)
                  StaggeredItem(
                    index: staggerOffset,
                    child: _ProfileCard(
                      username: username,
                      email: email,
                      firstName: firstName,
                      lastName: lastName,
                      grade: UserDataService.instance.grade,
                      role: role,
                      schoolName: schoolName,
                      gradeString: grade,
                    ),
                  ),

                const SizedBox(height: AppTheme.spacing24),

                // Section header: My Content
                StaggeredItem(
                  index: staggerOffset + 1,
                  child: _SectionHeader(
                    icon: Icons.folder_rounded,
                    title: l10n.tr('my_content'),
                  ),
                ),
                const SizedBox(height: AppTheme.spacing12),

                // My content settings
                StaggeredItem(
                  index: staggerOffset + 2,
                  child: _SettingsCard(
                    children: [
                      _SettingsTile(
                        icon: Icons.library_music_rounded,
                        iconColor: AppTheme.primaryColor,
                        title: l10n.tr('my_recordings'),
                        subtitle: l10n.tr('view_your_recordings'),
                        onTap: () {
                          AppHaptics.light();
                          context.go('/recordings');
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppTheme.spacing24),

                // Section header: Preferences
                StaggeredItem(
                  index: staggerOffset + 3,
                  child: _SectionHeader(
                    icon: Icons.tune_rounded,
                    title: l10n.tr('preferences'),
                  ),
                ),
                const SizedBox(height: AppTheme.spacing12),

                // Preferences settings
                StaggeredItem(
                  index: staggerOffset + 4,
                  child: _SettingsCard(
                    children: [
                      _SettingsTile(
                        icon: Icons.tune_rounded,
                        iconColor: AppTheme.accentPurple,
                        title: l10n.tr('configure_tones'),
                        subtitle: l10n.tr('configure_tones_desc'),
                        onTap: () {
                          AppHaptics.light();
                          context.go('/tone-configuration');
                        },
                      ),
                      const _Divider(),
                      _SettingsTile(
                        icon: Icons.language_rounded,
                        iconColor: AppTheme.accentGreen,
                        title: l10n.tr('language'),
                        subtitle: l10n.currentLanguage.displayName,
                        onTap: () {
                          AppHaptics.light();
                          _showLanguageDialog(context);
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppTheme.spacing24),

                // Section header: Explore
                StaggeredItem(
                  index: staggerOffset + 5,
                  child: _SectionHeader(
                    icon: Icons.explore_rounded,
                    title: l10n.tr('explore'),
                  ),
                ),
                const SizedBox(height: AppTheme.spacing12),

                // Explore settings
                StaggeredItem(
                  index: staggerOffset + 6,
                  child: _SettingsCard(
                    children: [
                      _SettingsTile(
                        icon: Icons.explore_rounded,
                        iconColor: AppTheme.infoColor,
                        title: l10n.tr('discover_features'),
                        subtitle: l10n.tr('take_tour'),
                        onTap: () {
                          AppHaptics.light();
                          context.go('/onboarding?returnTo=settings');
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppTheme.spacing24),

                // Section header: About
                StaggeredItem(
                  index: staggerOffset + 7,
                  child: _SectionHeader(
                    icon: Icons.info_outline_rounded,
                    title: l10n.tr('about'),
                  ),
                ),
                const SizedBox(height: AppTheme.spacing12),

                // About section
                StaggeredItem(
                  index: staggerOffset + 8,
                  child: _SettingsCard(
                    children: [
                      _SettingsTile(
                        icon: Icons.info_rounded,
                        iconColor: Colors.purple,
                        title: l10n.tr('about_steamflow'),
                        subtitle: '${l10n.tr('version')} 1.0.0',
                        onTap: () {
                          AppHaptics.light();
                          _showAboutDialog(context);
                        },
                      ),
                      const _Divider(),
                      _SettingsTile(
                        icon: Icons.public_rounded,
                        iconColor: Colors.blue,
                        title: l10n.tr('visit_website'),
                        subtitle: 'steamflow.hu',
                        onTap: () async {
                          AppHaptics.light();
                          final uri = Uri.parse('https://steamflow.hu');
                          if (await canLaunchUrl(uri)) {
                            await launchUrl(uri,
                                mode: LaunchMode.externalApplication);
                          }
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppTheme.spacing32),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Sign in prompt card for logged out users
class _SignInPromptCard extends StatefulWidget {
  final VoidCallback onSignIn;

  const _SignInPromptCard({required this.onSignIn});

  @override
  State<_SignInPromptCard> createState() => _SignInPromptCardState();
}

class _SignInPromptCardState extends State<_SignInPromptCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 350;
        final iconSize = isCompact ? 56.0 : 72.0;
        final iconInnerSize = isCompact ? 28.0 : 36.0;
        final padding = isCompact ? 20.0 : 28.0;

        return MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          cursor: SystemMouseCursors.click,
          child: AnimatedScale(
            scale: _isHovered ? 1.01 : 1.0,
            duration: AppTheme.normalAnimation,
            curve: AppTheme.smoothCurve,
            child: AnimatedContainer(
              duration: AppTheme.normalAnimation,
              curve: AppTheme.smoothCurve,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.primaryColor.withValues(alpha: 0.1),
                    AppTheme.primaryColor.withValues(alpha: 0.04),
                  ],
                ),
                borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
                border: Border.all(
                  color: _isHovered
                      ? AppTheme.primaryColor.withValues(alpha: 0.35)
                      : AppTheme.primaryColor.withValues(alpha: 0.2),
                  width: 1,
                ),
                boxShadow: AppTheme.cardShadow(tint: AppTheme.primaryColor),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onSignIn,
                  borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
                  child: Padding(
                    padding: EdgeInsets.all(padding),
                    child: Column(
                      children: [
                        Container(
                          width: iconSize,
                          height: iconSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                AppTheme.primaryColor.withValues(alpha: 0.15),
                          ),
                          child: Icon(
                            Icons.person_rounded,
                            size: iconInnerSize,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        SizedBox(
                            height: isCompact
                                ? AppTheme.spacing16
                                : AppTheme.spacing20),
                        Text(
                          l10n.tr('sign_in_to_save'),
                          style: (isCompact
                                  ? AppTheme.headlineSmall
                                  : AppTheme.headlineMedium)
                              .copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 2,
                        ),
                        const SizedBox(height: AppTheme.spacing8),
                        Text(
                          l10n.tr('sign_in_prompt'),
                          style: AppTheme.bodyMedium.copyWith(
                            color: AppTheme.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(
                            height: isCompact
                                ? AppTheme.spacing16
                                : AppTheme.spacing24),
                        // Clean button
                        Container(
                          width: double.infinity,
                          height: isCompact ? 44 : 50,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor,
                            borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: widget.onSignIn,
                              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    l10n.tr('sign_in'),
                                    style: (isCompact
                                            ? AppTheme.bodyMedium
                                            : AppTheme.bodyLarge)
                                        .copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  if (!isCompact) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 22,
                                      color: Colors.white,
                                    ),
                                  ],
                                ],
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
          ),
        );
      },
    );
  }
}

/// Card shown to anonymous users to upgrade to full account
class _AnonymousUpgradeCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 350;
        final iconSize = isCompact ? 56.0 : 72.0;
        final iconInnerSize = isCompact ? 28.0 : 36.0;
        final padding = isCompact ? 20.0 : 28.0;

        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppTheme.accentOrange.withValues(alpha: 0.12),
                AppTheme.accentYellow.withValues(alpha: 0.06),
              ],
            ),
            borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
            border: Border.all(
              color: AppTheme.accentOrange.withValues(alpha: 0.3),
              width: 1,
            ),
            boxShadow: AppTheme.cardShadow(tint: AppTheme.accentOrange),
          ),
          child: Material(
            color: Colors.transparent,
            child: Padding(
              padding: EdgeInsets.all(padding),
              child: Column(
                children: [
                  // Icon
                  Container(
                    width: iconSize,
                    height: iconSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.accentOrange.withValues(alpha: 0.2),
                    ),
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: iconInnerSize,
                      color: AppTheme.accentOrange,
                    ),
                  ),
                  SizedBox(
                      height:
                          isCompact ? AppTheme.spacing16 : AppTheme.spacing20),

                  // Label: Temporary Account
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.accentOrange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(AppTheme.radiusFull),
                    ),
                    child: Text(
                      l10n.tr('temporary_account'),
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.accentOrange,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacing12),

                  // Description
                  Text(
                    l10n.tr('temporary_account_desc'),
                    style: AppTheme.bodyMedium.copyWith(
                      color: AppTheme.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(
                      height:
                          isCompact ? AppTheme.spacing16 : AppTheme.spacing24),

                  // Upgrade button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        AppHaptics.medium();
                        context.go('/upgrade-account');
                      },
                      icon: const Icon(Icons.upgrade_rounded, size: 20),
                      label: Text(l10n.tr('upgrade_account_button')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusMedium),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: AppTheme.spacing12),

                  // Sign out option
                  TextButton.icon(
                    onPressed: () async {
                      AppHaptics.light();
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(l10n.tr('sign_out')),
                          content: Text(l10n.tr('temporary_account_desc')),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: Text(l10n.tr('cancel')),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.errorColor,
                              ),
                              child: Text(l10n.tr('sign_out')),
                            ),
                          ],
                        ),
                      );

                      if (confirmed == true && context.mounted) {
                        await AuthService().signOut();
                        if (context.mounted) {
                          context.go('/login');
                        }
                      }
                    },
                    icon: Icon(
                      Icons.logout_rounded,
                      size: 18,
                      color: AppTheme.textSecondary,
                    ),
                    label: Text(
                      l10n.tr('sign_out'),
                      style: AppTheme.bodySmall.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Profile card for logged in users (expandable with account actions)
class _ProfileCard extends StatefulWidget {
  final String username;
  final String email;
  final String firstName;
  final String lastName;
  final int? grade;
  final String role;
  final String schoolName;
  final String? gradeString;

  const _ProfileCard({
    required this.username,
    required this.email,
    this.firstName = '',
    this.lastName = '',
    this.grade,
    this.role = 'personal',
    this.schoolName = '',
    this.gradeString,
  });

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  late AnimationController _expandController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  void _toggleExpand() {
    setState(() {
      _isExpanded = !_isExpanded;
      if (_isExpanded) {
        _expandController.forward();
      } else {
        _expandController.reverse();
      }
    });
    AppHaptics.light();
  }

  Future<void> _changeUsername() async {
    final controller = TextEditingController(text: widget.username);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => _ChangeUsernameDialog(
        controller: controller,
        currentUsername: widget.username,
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      try {
        await AuthService().changeUsername(result);
        if (mounted) {
          _showSuccessSnackBar(
              LocalizationService.instance.tr('username_updated'));
        }
      } on AuthException catch (e) {
        if (mounted) {
          _showErrorSnackBar(e.message);
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
              LocalizationService.instance.tr('failed_update_username'));
        }
      }
    }
  }

  Future<void> _changeName() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => _ChangeNameDialog(
        currentFirstName: widget.firstName,
        currentLastName: widget.lastName,
      ),
    );

    if (result != null && mounted) {
      try {
        await AuthService().changeName(
          firstName: result['firstName']!,
          lastName: result['lastName']!,
        );
        if (mounted) {
          _showSuccessSnackBar(LocalizationService.instance.tr('name_updated'));
        }
      } on AuthException catch (e) {
        if (mounted) {
          _showErrorSnackBar(e.message);
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
              LocalizationService.instance.tr('failed_update_name'));
        }
      }
    }
  }

  Future<void> _changePassword() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const _ChangePasswordDialog(),
    );

    if (result != null && mounted) {
      try {
        await AuthService().changePassword(
          currentPassword: result['current']!,
          newPassword: result['new']!,
        );
        if (mounted) {
          _showSuccessSnackBar(
              LocalizationService.instance.tr('password_changed'));
        }
      } on AuthException catch (e) {
        if (mounted) {
          _showErrorSnackBar(e.message);
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
              LocalizationService.instance.tr('failed_change_password'));
        }
      }
    }
  }

  Future<void> _changeGrade() async {
    final result = await showDialog<int>(
      context: context,
      builder: (context) => const _ChangeGradeDialog(),
    );

    if (result != null && mounted) {
      try {
        await UserDataService.instance.setGrade(result);
        if (mounted) {
          _showSuccessSnackBar(
              LocalizationService.instance.tr('grade_updated'));
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
              LocalizationService.instance.tr('failed_update_grade'));
        }
      }
    }
  }

  Future<void> _changeSchoolName() async {
    final controller = TextEditingController(text: widget.schoolName);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => _ChangeSchoolNameDialog(
        controller: controller,
        currentSchoolName: widget.schoolName,
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      try {
        await UserDataService.instance.updateProfile({'schoolName': result});
        if (mounted) {
          _showSuccessSnackBar(
              LocalizationService.instance.tr('school_updated'));
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
              LocalizationService.instance.tr('failed_update_school'));
        }
      }
    }
  }

  Future<void> _changeStudentGrade() async {
    final result = await showDialog<int>(
      context: context,
      builder: (context) => const _ChangeGradeDialog(),
    );

    if (result != null && mounted) {
      try {
        await UserDataService.instance.setGrade(result);
        if (mounted) {
          _showSuccessSnackBar(
              LocalizationService.instance.tr('grade_updated'));
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
              LocalizationService.instance.tr('failed_update_grade'));
        }
      }
    }
  }

  Future<void> _deleteAccount() async {
    final passwordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _DeleteAccountDialog(passwordController: passwordController),
    );

    if (confirmed == true && mounted) {
      try {
        await AuthService().deleteAccount(
          currentPassword: passwordController.text,
        );
        if (mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      } on AuthException catch (e) {
        if (mounted) {
          _showErrorSnackBar(e.message);
        }
      } catch (e) {
        if (mounted) {
          _showErrorSnackBar(
              LocalizationService.instance.tr('failed_delete_account'));
        }
      }
    }
  }

  bool _isPseudoEmail(String email) {
    return email.endsWith('@studentemail.steamflow.hu');
  }

  Future<void> _linkEmail() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const _LinkEmailDialog(),
    );

    if (result != null && mounted) {
      try {
        final authService = EducationAuthService();
        await authService.linkEmailToAccount(
          email: result['email']!,
          password: result['password']!,
        );
        if (mounted) {
          _showSuccessSnackBar(
              LocalizationService.instance.tr('email_linked_success'));
        }
      } catch (e) {
        if (mounted) {
          String errorMessage = e.toString();
          if (errorMessage.contains('email-already-in-use')) {
            errorMessage =
                LocalizationService.instance.tr('email_already_in_use');
          } else if (errorMessage.contains('invalid-email')) {
            errorMessage = LocalizationService.instance.tr('invalid_email');
          } else if (errorMessage.contains('weak-password')) {
            errorMessage = LocalizationService.instance.tr('weak_password');
          }
          _showErrorSnackBar(errorMessage);
        }
      }
    }
  }

  Future<void> _handleSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _SignOutDialog(),
    );
    if (confirmed == true && mounted) {
      await AuthService().signOut();
      if (mounted) {
        context.go('/login');
      }
    }
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
      ),
    );
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 350;
        final avatarSize = isCompact ? 56.0 : 72.0;
        final avatarIconSize = isCompact ? 28.0 : 36.0;
        final padding = isCompact ? 16.0 : 24.0;

        return Container(
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            boxShadow: AppTheme.cardShadow(),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
            child: Column(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _toggleExpand,
                    borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
                    child: Padding(
                      padding: EdgeInsets.all(padding),
                      child: Row(
                        children: [
                          Container(
                            width: avatarSize,
                            height: avatarSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.primaryColor.withValues(alpha: 0.12),
                            ),
                            child: Icon(
                              Icons.person_rounded,
                              color: AppTheme.primaryColor,
                              size: avatarIconSize,
                            ),
                          ),
                          SizedBox(
                              width: isCompact
                                  ? AppTheme.spacing12
                                  : AppTheme.spacing16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Full name
                                Text(
                                  widget.firstName.isNotEmpty ||
                                          widget.lastName.isNotEmpty
                                      ? '${widget.firstName} ${widget.lastName}'
                                          .trim()
                                      : widget.username,
                                  style: isCompact
                                      ? AppTheme.bodyLarge
                                          .copyWith(fontWeight: FontWeight.w600)
                                      : AppTheme.headlineSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                // Username with @ prefix
                                if (widget.username.isNotEmpty)
                                  Text(
                                    '@${widget.username}',
                                    style: TextStyle(
                                      fontSize: isCompact ? 12 : 14,
                                      color: AppTheme.primaryColor
                                          .withValues(alpha: 0.8),
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                // Only show email if it's not a pseudo-email (teacher-created account)
                                if (!_isPseudoEmail(widget.email)) ...[
                                  const SizedBox(height: 2),
                                  // Email
                                  Text(
                                    widget.email,
                                    style: AppTheme.bodySmall.copyWith(
                                      fontSize: isCompact ? 11 : 13,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          // Logout button
                          Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _handleSignOut,
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: EdgeInsets.all(isCompact ? 8 : 10),
                                decoration: BoxDecoration(
                                  color: AppTheme.errorColor
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.logout_rounded,
                                  color: AppTheme.errorColor,
                                  size: isCompact ? 18 : 20,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: isCompact ? 8 : 12),
                          // Expand indicator
                          AnimatedRotation(
                            turns: _isExpanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOutCubic,
                            child: Container(
                              padding: EdgeInsets.all(isCompact ? 6 : 8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: AppTheme.textSecondary,
                                size: isCompact ? 20 : 24,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SizeTransition(
                  sizeFactor: _expandAnimation,
                  axisAlignment: -1,
                  child: Builder(
                    builder: (context) {
                      final l10n = LocalizationService.instance;
                      final fullName = [widget.firstName, widget.lastName]
                          .where((s) => s.isNotEmpty)
                          .join(' ');
                      final gradeDisplay = widget.grade != null
                          ? '${l10n.tr('grade')} ${widget.grade}'
                          : '';
                      return Column(
                        children: [
                          Divider(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.05)),
                          _EditableProfileTile(
                            icon: Icons.person_rounded,
                            iconColor: AppTheme.accentGreen,
                            label: l10n.tr('name'),
                            value: fullName,
                            onTap: _changeName,
                          ),
                          Divider(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.05),
                              indent: 72),
                          _EditableProfileTile(
                            icon: Icons.alternate_email_rounded,
                            iconColor: AppTheme.infoColor,
                            label: l10n.tr('username'),
                            value: widget.username,
                            onTap: _changeUsername,
                          ),
                          Divider(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.05),
                              indent: 72),
                          // Role-specific fields
                          if (widget.role == 'teacher') ...[
                            _EditableProfileTile(
                              icon: Icons.business_rounded,
                              iconColor: AppTheme.accentBlue,
                              label: l10n.tr('school_organization'),
                              value: widget.schoolName.isNotEmpty
                                  ? widget.schoolName
                                  : l10n.tr('not_set'),
                              onTap: _changeSchoolName,
                            ),
                            Divider(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.05),
                                indent: 72),
                          ],
                          if (widget.role == 'student') ...[
                            _EditableProfileTile(
                              icon: Icons.school_rounded,
                              iconColor: AppTheme.accentBlue,
                              label: l10n.tr('grade'),
                              value: widget.gradeString?.isNotEmpty == true
                                  ? widget.gradeString!
                                  : l10n.tr('not_set'),
                              onTap: _changeStudentGrade,
                            ),
                            Divider(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.05),
                                indent: 72),
                            if (widget.schoolName.isNotEmpty) ...[
                              _ProfileInfoTile(
                                icon: Icons.business_rounded,
                                iconColor: AppTheme.accentGreen,
                                label: l10n.tr('school'),
                                value: widget.schoolName,
                              ),
                              Divider(
                                  height: 1,
                                  color: Colors.white.withValues(alpha: 0.05),
                                  indent: 72),
                            ],
                          ],
                          if (widget.role == 'personal') ...[
                            _EditableProfileTile(
                              icon: Icons.school_rounded,
                              iconColor: AppTheme.accentBlue,
                              label: l10n.tr('class'),
                              value: gradeDisplay,
                              onTap: _changeGrade,
                            ),
                            Divider(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.05),
                                indent: 72),
                          ],
                          // Show "Link Email" option for teacher-created accounts (pseudo-email)
                          if (_isPseudoEmail(widget.email)) ...[
                            _AccountActionTile(
                              icon: Icons.email_rounded,
                              iconColor: AppTheme.accentGreen,
                              title: l10n.tr('link_email'),
                              subtitle: l10n.tr('link_email_desc'),
                              onTap: _linkEmail,
                            ),
                            Divider(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.05),
                                indent: 72),
                          ],
                          _AccountActionTile(
                            icon: Icons.lock_rounded,
                            iconColor: Colors.orange,
                            title: l10n.tr('change_password'),
                            onTap: _changePassword,
                          ),
                          Divider(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.05),
                              indent: 72),
                          _AccountActionTile(
                            icon: Icons.delete_forever_rounded,
                            iconColor: AppTheme.errorColor,
                            title: l10n.tr('delete_account'),
                            onTap: _deleteAccount,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Section header for settings — modern icon + title, matches home/learn
class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionHeader({
    required this.icon,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 350;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: EdgeInsets.all(isCompact ? 10 : 11),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              ),
              child: Icon(
                icon,
                size: isCompact ? 18 : 22,
                color: AppTheme.primaryColor,
              ),
            ),
            SizedBox(width: isCompact ? 12 : 16),
            Expanded(
              child: Text(
                title,
                style: (isCompact ? AppTheme.bodyMedium : AppTheme.bodyLarge)
                    .copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                  letterSpacing: -0.2,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Card container for settings groups — shadow, radius, overflow clip
class _SettingsCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
        boxShadow: AppTheme.cardShadow(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// Individual settings tile
class _SettingsTile extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  @override
  State<_SettingsTile> createState() => _SettingsTileState();
}

class _SettingsTileState extends State<_SettingsTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 350;
        final iconContainerSize = isCompact ? 36.0 : 40.0;
        final iconSize = isCompact ? 18.0 : 20.0;
        final padding = isCompact ? 12.0 : 16.0;

        return MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          cursor: widget.onTap != null
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          child: AnimatedContainer(
            duration: AppTheme.normalAnimation,
            curve: AppTheme.smoothCurve,
            decoration: BoxDecoration(
              color: _isHovered
                  ? widget.iconColor.withValues(alpha: 0.06)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              border: _isHovered
                  ? Border.all(
                      color: widget.iconColor.withValues(alpha: 0.15),
                      width: 1,
                    )
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                splashColor: widget.iconColor.withValues(alpha: 0.08),
                highlightColor: widget.iconColor.withValues(alpha: 0.05),
                child: Padding(
                  padding: EdgeInsets.all(padding),
                  child: Row(
                    children: [
                      // Icon container
                      AnimatedContainer(
                        duration: AppTheme.normalAnimation,
                        width: iconContainerSize,
                        height: iconContainerSize,
                        decoration: BoxDecoration(
                          color: _isHovered
                              ? widget.iconColor.withValues(alpha: 0.2)
                              : widget.iconColor.withValues(alpha: 0.15),
                          borderRadius:
                              BorderRadius.circular(AppTheme.radiusSmall),
                        ),
                        child: Icon(
                          widget.icon,
                          size: iconSize,
                          color: widget.iconColor,
                        ),
                      ),
                      SizedBox(
                          width: isCompact
                              ? AppTheme.spacing12
                              : AppTheme.spacing16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: (isCompact
                                      ? AppTheme.bodySmall
                                      : AppTheme.bodyMedium)
                                  .copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            if (widget.subtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                widget.subtitle!,
                                style: AppTheme.bodySmall.copyWith(
                                  fontSize: isCompact ? 11 : 13,
                                  color: AppTheme.textSecondary,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: isCompact ? 1 : 2,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (widget.onTap != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white.withValues(alpha: 0.3),
                          size: isCompact ? 18 : 20,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Divider between settings tiles
class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 72),
      child: Container(
        height: 1,
        color: Colors.white.withValues(alpha: 0.05),
      ),
    );
  }
}

/// Sign out button
class _SignOutButton extends StatefulWidget {
  final VoidCallback onSignOut;

  const _SignOutButton({required this.onSignOut});

  @override
  State<_SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends State<_SignOutButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: _isHovered
              ? AppTheme.errorColor.withValues(alpha: 0.05)
              : Colors.transparent,
          border: Border.all(
            color: _isHovered
                ? AppTheme.errorColor.withValues(alpha: 0.4)
                : AppTheme.errorColor.withValues(alpha: 0.3),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onSignOut,
            borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
            child: Center(
              child: Text(
                l10n.tr('sign_out'),
                style: AppTheme.bodyMedium.copyWith(
                  color: AppTheme.errorColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sign out confirmation dialog
class _SignOutDialog extends StatelessWidget {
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

void _showAboutDialog(BuildContext context) {
  final l10n = LocalizationService.instance;
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppTheme.cardElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
      ),
      title: Text(
        l10n.tr('about_steamflow'),
        style: AppTheme.headlineSmall,
      ),
      content: Text(
        '${l10n.tr('about_steamflow_description')}\n\n'
        '${l10n.tr('version')} 1.0.0',
        style: AppTheme.bodyMedium.copyWith(
          color: AppTheme.textSecondary,
          height: 1.6,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            AppHaptics.light();
            Navigator.of(context).pop();
          },
          child: Text(
            l10n.tr('close'),
            style: TextStyle(color: AppTheme.primaryColor),
          ),
        ),
      ],
    ),
  );
}

/// Editable profile field tile (shows value with pencil icon to edit)
class _EditableProfileTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _EditableProfileTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0D0D0D),
      child: InkWell(
        onTap: () {
          AppHaptics.light();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha:0.15),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: AppTheme.spacing16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppTheme.bodySmall.copyWith(
                        color: AppTheme.textTertiary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value.isNotEmpty ? value : '—',
                      style: AppTheme.bodyMedium.copyWith(
                        fontWeight: FontWeight.w500,
                        color: value.isNotEmpty
                            ? AppTheme.textPrimary
                            : AppTheme.textTertiary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha:0.05),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.edit_rounded,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Account action tile (for expandable profile card actions)
class _AccountActionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _AccountActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0D0D0D),
      child: InkWell(
        onTap: () {
          AppHaptics.light();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha:0.15),
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: iconColor,
                ),
              ),
              const SizedBox(width: AppTheme.spacing16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTheme.bodyMedium.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: AppTheme.bodySmall.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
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

/// Change username dialog
class _ChangeUsernameDialog extends StatefulWidget {
  final TextEditingController controller;
  final String currentUsername;

  const _ChangeUsernameDialog({
    required this.controller,
    required this.currentUsername,
  });

  @override
  State<_ChangeUsernameDialog> createState() => _ChangeUsernameDialogState();
}

class _ChangeUsernameDialogState extends State<_ChangeUsernameDialog> {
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

/// Change name dialog
class _ChangeNameDialog extends StatefulWidget {
  final String currentFirstName;
  final String currentLastName;

  const _ChangeNameDialog({
    this.currentFirstName = '',
    this.currentLastName = '',
  });

  @override
  State<_ChangeNameDialog> createState() => _ChangeNameDialogState();
}

class _ChangeNameDialogState extends State<_ChangeNameDialog> {
  late TextEditingController _firstNameController;
  late TextEditingController _lastNameController;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _firstNameController = TextEditingController(text: widget.currentFirstName);
    _lastNameController = TextEditingController(text: widget.currentLastName);
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = LocalizationService.instance;
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();

    if (firstName.isEmpty) {
      setState(() => _errorMessage = l10n.tr('first_name_required'));
      return;
    }

    if (lastName.isEmpty) {
      setState(() => _errorMessage = l10n.tr('last_name_required'));
      return;
    }

    AppHaptics.medium();
    Navigator.of(context).pop({
      'firstName': firstName,
      'lastName': lastName,
    });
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
        l10n.tr('change_name'),
        style: AppTheme.headlineSmall,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.tr('enter_your_name'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: AppTheme.spacing20),
          TextField(
            controller: _firstNameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_errorMessage != null) {
                setState(() => _errorMessage = null);
              }
            },
            decoration: InputDecoration(
              hintText: l10n.tr('first_name'),
              filled: true,
              fillColor: AppTheme.surfaceColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacing12),
          TextField(
            controller: _lastNameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_errorMessage != null) {
                setState(() => _errorMessage = null);
              }
            },
            decoration: InputDecoration(
              hintText: l10n.tr('last_name'),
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
          onPressed: () {
            AppHaptics.light();
            Navigator.of(context).pop();
          },
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            l10n.tr('save'),
            style: TextStyle(color: AppTheme.primaryColor),
          ),
        ),
      ],
    );
  }
}

/// Change password dialog
class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = LocalizationService.instance;
    if (_currentController.text.isEmpty) {
      _showError(l10n.tr('enter_current_password'));
      return;
    }
    if (_newController.text.isEmpty) {
      _showError(l10n.tr('enter_new_password'));
      return;
    }
    if (_newController.text.length < 6) {
      _showError(l10n.tr('password_min_length'));
      return;
    }
    if (_newController.text != _confirmController.text) {
      _showError(l10n.tr('passwords_not_match'));
      return;
    }

    Navigator.of(context).pop({
      'current': _currentController.text,
      'new': _newController.text,
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
      ),
    );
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
        l10n.tr('change_password'),
        style: AppTheme.headlineSmall,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _currentController,
            obscureText: _obscureCurrent,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: l10n.tr('current_password'),
              filled: true,
              fillColor: AppTheme.surfaceColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureCurrent
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppTheme.textTertiary,
                ),
                onPressed: () =>
                    setState(() => _obscureCurrent = !_obscureCurrent),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacing12),
          TextField(
            controller: _newController,
            obscureText: _obscureNew,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: l10n.tr('new_password'),
              filled: true,
              fillColor: AppTheme.surfaceColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureNew
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppTheme.textTertiary,
                ),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
            ),
          ),
          const SizedBox(height: AppTheme.spacing12),
          TextField(
            controller: _confirmController,
            obscureText: _obscureConfirm,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: l10n.tr('confirm_new_password'),
              filled: true,
              fillColor: AppTheme.surfaceColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirm
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppTheme.textTertiary,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
              ),
            ),
          ),
        ],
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
        TextButton(
          onPressed: () {
            AppHaptics.medium();
            _submit();
          },
          child: Text(
            l10n.tr('change'),
            style: TextStyle(color: AppTheme.primaryColor),
          ),
        ),
      ],
    );
  }
}

/// Link email dialog for teacher-created accounts
class _LinkEmailDialog extends StatefulWidget {
  const _LinkEmailDialog();

  @override
  State<_LinkEmailDialog> createState() => _LinkEmailDialogState();
}

class _LinkEmailDialogState extends State<_LinkEmailDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = LocalizationService.instance;

    // Validate email
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showError(l10n.tr('enter_email'));
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      _showError(l10n.tr('invalid_email'));
      return;
    }
    if (email.endsWith('@studentemail.steamflow.hu')) {
      _showError(l10n.tr('use_real_email'));
      return;
    }

    // Validate password
    if (_passwordController.text.isEmpty) {
      _showError(l10n.tr('enter_password'));
      return;
    }
    if (_passwordController.text.length < 8) {
      _showError(l10n.tr('password_min_8_chars'));
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      _showError(l10n.tr('passwords_not_match'));
      return;
    }

    Navigator.of(context).pop({
      'email': email,
      'password': _passwordController.text,
    });
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.errorColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
        ),
      ),
    );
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
        l10n.tr('link_email'),
        style: AppTheme.headlineSmall,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.tr('link_email_explanation'),
              style: AppTheme.bodySmall.copyWith(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: AppTheme.spacing16),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                hintText: l10n.tr('your_email'),
                prefixIcon: const Icon(Icons.email_outlined),
                filled: true,
                fillColor: AppTheme.surfaceColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: AppTheme.spacing12),
            TextField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                hintText: l10n.tr('choose_password'),
                prefixIcon: const Icon(Icons.lock_outlined),
                filled: true,
                fillColor: AppTheme.surfaceColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppTheme.textTertiary,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ),
            const SizedBox(height: AppTheme.spacing12),
            TextField(
              controller: _confirmPasswordController,
              obscureText: _obscureConfirm,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: l10n.tr('confirm_password'),
                prefixIcon: const Icon(Icons.lock_outlined),
                filled: true,
                fillColor: AppTheme.surfaceColor,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: AppTheme.textTertiary,
                  ),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
            ),
            const SizedBox(height: AppTheme.spacing12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.infoColor.withValues(alpha:0.1),
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 20, color: AppTheme.infoColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tr('email_verification_required'),
                      style: AppTheme.bodySmall.copyWith(
                        color: AppTheme.infoColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            l10n.tr('cancel'),
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.accentGreen,
          ),
          child: Text(l10n.tr('link_email')),
        ),
      ],
    );
  }
}

/// Delete account confirmation dialog
class _DeleteAccountDialog extends StatefulWidget {
  final TextEditingController passwordController;

  const _DeleteAccountDialog({required this.passwordController});

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _obscurePassword = true;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return AlertDialog(
      backgroundColor: AppTheme.cardElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusXLarge),
      ),
      title: Text(
        l10n.tr('delete_account'),
        style: AppTheme.headlineSmall.copyWith(
          color: AppTheme.errorColor,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.tr('delete_account_confirm'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: AppTheme.spacing20),
          TextField(
            controller: widget.passwordController,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (widget.passwordController.text.isNotEmpty) {
                AppHaptics.medium();
                Navigator.of(context).pop(true);
              }
            },
            decoration: InputDecoration(
              hintText: l10n.tr('password'),
              filled: true,
              fillColor: AppTheme.surfaceColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                borderSide: BorderSide.none,
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppTheme.textTertiary,
                  size: 20,
                ),
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
              ),
            ),
          ),
        ],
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
            if (widget.passwordController.text.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(l10n.tr('password_required')),
                  backgroundColor: AppTheme.errorColor,
                  behavior: SnackBarBehavior.floating,
                ),
              );
              return;
            }
            AppHaptics.medium();
            Navigator.of(context).pop(true);
          },
          child: Text(
            l10n.tr('delete'),
            style: TextStyle(
                color: AppTheme.errorColor, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// Language selection dialog
class _LanguageSelectionDialog extends StatelessWidget {
  const _LanguageSelectionDialog();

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
                  Navigator.of(context).pop();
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
                      ? AppTheme.primaryColor.withValues(alpha:0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMedium),
                  border: isSelected
                      ? Border.all(
                          color: AppTheme.primaryColor.withValues(alpha:0.3),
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

/// Change grade dialog
class _ChangeGradeDialog extends StatefulWidget {
  const _ChangeGradeDialog();

  @override
  State<_ChangeGradeDialog> createState() => _ChangeGradeDialogState();
}

class _ChangeGradeDialogState extends State<_ChangeGradeDialog> {
  int? _selectedGrade;

  @override
  void initState() {
    super.initState();
    _selectedGrade = UserDataService.instance.grade;
  }

  Color _getLevelColor(int grade) {
    if (grade == 0) return AppTheme.accentGreen;
    if (grade <= 4) return AppTheme.primaryColor;
    if (grade <= 10) return AppTheme.accentPurple;
    return AppTheme.accentPink;
  }

  // ignore: unused_element
  String _getLevelName(int grade, LocalizationService l10n) {
    if (grade <= 4) return l10n.tr('grundschule');
    if (grade <= 10) return l10n.tr('mittelstufe');
    return l10n.tr('oberstufe');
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
        l10n.tr('change_grade'),
        style: AppTheme.headlineSmall,
      ),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.tr('grade_explanation'),
              style: AppTheme.bodySmall.copyWith(
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),

            // Grundschule section (Grades 1-4)
            _buildGradeSection(
              l10n.tr('grundschule'),
              '${l10n.tr('grades')} 1-4',
              AppTheme.primaryColor,
              [1, 2, 3, 4],
              l10n,
            ),
            const SizedBox(height: 12),

            // Mittelstufe section (Grades 5-10)
            _buildGradeSection(
              l10n.tr('mittelstufe'),
              '${l10n.tr('grades')} 5-10',
              AppTheme.accentPurple,
              [5, 6, 7, 8, 9, 10],
              l10n,
            ),
            const SizedBox(height: 12),

            // Oberstufe section (Grades 11-12)
            _buildGradeSection(
              l10n.tr('oberstufe'),
              '${l10n.tr('grades')} 11-12',
              AppTheme.accentPink,
              [11, 12],
              l10n,
            ),
            const SizedBox(height: 12),

            // Not in school option
            _buildNotInSchoolOption(l10n),
          ],
        ),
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
        TextButton(
          onPressed: _selectedGrade != null
              ? () {
                  AppHaptics.medium();
                  Navigator.of(context).pop(_selectedGrade);
                }
              : null,
          child: Text(
            l10n.tr('save'),
            style: TextStyle(
              color: _selectedGrade != null
                  ? AppTheme.primaryColor
                  : AppTheme.textTertiary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGradeSection(
    String title,
    String subtitle,
    Color color,
    List<int> grades,
    LocalizationService l10n,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha:0.2),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha:0.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: grades.map((grade) {
              final isSelected = _selectedGrade == grade;
              return GestureDetector(
                onTap: () {
                  AppHaptics.light();
                  setState(() => _selectedGrade = grade);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _getLevelColor(grade).withValues(alpha:0.2)
                        : AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(10),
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
                        fontSize: 15,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? _getLevelColor(grade)
                            : Colors.white.withValues(alpha:0.6),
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
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.accentGreen.withValues(alpha:0.1)
              : AppTheme.cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? AppTheme.accentGreen
                : AppTheme.accentGreen.withValues(alpha:0.2),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.accentGreen.withValues(alpha:0.2)
                    : AppTheme.surfaceColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.all_inclusive_rounded,
                color: isSelected
                    ? AppTheme.accentGreen
                    : Colors.white.withValues(alpha:0.5),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr('not_in_school'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w600,
                      color: isSelected
                          ? AppTheme.accentGreen
                          : Colors.white.withValues(alpha:0.9),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.tr('not_in_school_desc'),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha:0.4),
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(
                Icons.check_circle,
                color: AppTheme.accentGreen,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

/// Change school name dialog for teachers
class _ChangeSchoolNameDialog extends StatefulWidget {
  final TextEditingController controller;
  final String currentSchoolName;

  const _ChangeSchoolNameDialog({
    required this.controller,
    required this.currentSchoolName,
  });

  @override
  State<_ChangeSchoolNameDialog> createState() =>
      _ChangeSchoolNameDialogState();
}

class _ChangeSchoolNameDialogState extends State<_ChangeSchoolNameDialog> {
  String? _errorMessage;

  void _submit() {
    final l10n = LocalizationService.instance;
    final schoolName = widget.controller.text.trim();

    if (schoolName.isEmpty) {
      setState(() => _errorMessage = l10n.tr('school_name_required'));
      return;
    }

    if (schoolName.length < 2) {
      setState(() => _errorMessage = l10n.tr('school_name_too_short'));
      return;
    }

    AppHaptics.medium();
    Navigator.of(context).pop(schoolName);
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
        l10n.tr('change_school'),
        style: AppTheme.headlineSmall,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.tr('enter_school_name'),
            style: AppTheme.bodyMedium.copyWith(
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: AppTheme.spacing20),
          TextField(
            controller: widget.controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_errorMessage != null) {
                setState(() => _errorMessage = null);
              }
            },
            decoration: InputDecoration(
              hintText: l10n.tr('school_organization'),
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
          onPressed: () {
            AppHaptics.light();
            Navigator.of(context).pop();
          },
          child: Text(
            l10n.tr('cancel'),
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            l10n.tr('save'),
            style: TextStyle(
              color: AppTheme.primaryColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Non-editable profile info tile (for displaying info only)
class _ProfileInfoTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _ProfileInfoTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: iconColor,
              size: 22,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTheme.bodySmall.copyWith(
                    color: AppTheme.textTertiary,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value.isNotEmpty ? value : '-',
                  style: AppTheme.bodyMedium.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
