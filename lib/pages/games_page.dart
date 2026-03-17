// lib/pages/games_page.dart
import 'package:flutter/material.dart';
import '../ble/ble_controller.dart';
import '../models/game_progress.dart';
import '../services/game_service.dart';
import '../services/localization_service.dart';

class GamesPage extends StatefulWidget {
  final Function(GameType)? onGameSelected;
  final VoidCallback? onBack;

  const GamesPage({
    super.key,
    this.onGameSelected,
    this.onBack,
  });

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> with SingleTickerProviderStateMixin {
  GameProgress? _progress;
  bool _loading = true;
  GameType _leaderboardGameType = GameType.followPattern;
  int _leaderboardRefreshKey = 0; // Key to force leaderboard refresh
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    GameService.instance.registerOnReturnToGamesPage(_onReturnToGames);
    _loadProgress();
  }

  @override
  void dispose() {
    GameService.instance.registerOnReturnToGamesPage(null);
    _pulseController.dispose();
    super.dispose();
  }

  void _onReturnToGames() {
    if (mounted) _loadProgress();
  }

  Future<void> _loadProgress() async {
    setState(() => _loading = true);
    try {
      final progress = await GameService.instance.getGameProgress();
      if (mounted) {
        setState(() {
          _progress = progress;
          _loading = false;
          _leaderboardRefreshKey++; // Force leaderboard to refresh
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  /// Refresh the leaderboard data
  void refreshLeaderboard() {
    if (mounted) {
      setState(() => _leaderboardRefreshKey++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final isConnected = BleController.I.status == AppBleStatus.connected;

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0F),
      body: SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 900),
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Header
                                  _buildHeader(l10n, isConnected),
                                  const SizedBox(height: 32),

                                  // Game Cards
                                  _PremiumGameCard(
                                    title: l10n.tr('follow_pattern'),
                                    subtitle: l10n.tr('follow_pattern_desc'),
                                    icon: Icons.psychology_rounded,
                                    gradientColors: const [
                                      Color(0xFF4A90FF),
                                      Color(0xFF7B61FF),
                                    ],
                                    stats: _progress?.statsPerGame[
                                        GameType.followPattern.name],
                                    onTap: () => widget.onGameSelected
                                        ?.call(GameType.followPattern),
                                  ),
                                  const SizedBox(height: 16),

                                  _PremiumGameCard(
                                    title: l10n.tr('distance_challenge'),
                                    subtitle: l10n.tr('distance_challenge_desc'),
                                    icon: Icons.straighten_rounded,
                                    gradientColors: const [
                                      Color(0xFF00C9A7),
                                      Color(0xFF3A9FFF),
                                    ],
                                    stats: _progress?.statsPerGame[
                                        GameType.distanceChallenge.name],
                                    onTap: () => widget.onGameSelected
                                        ?.call(GameType.distanceChallenge),
                                  ),
                                  const SizedBox(height: 16),

                                  _PremiumGameCard(
                                    title: l10n.tr('speed_test'),
                                    subtitle: l10n.tr('speed_test_desc'),
                                    icon: Icons.speed_rounded,
                                    gradientColors: const [
                                      Color(0xFFFF6B6B),
                                      Color(0xFF9C27B0),
                                    ],
                                    stats: _progress
                                        ?.statsPerGame[GameType.speedTest.name],
                                    onTap: () => widget.onGameSelected
                                        ?.call(GameType.speedTest),
                                  ),
                                  const SizedBox(height: 32),

                                  // Overall Stats
                                  if (_progress != null)
                                    _PremiumStatsCard(
                                      progress: _progress!,
                                      pulseController: _pulseController,
                                    ),
                                  const SizedBox(height: 32),

                                  // Leaderboard
                                  _PremiumLeaderboard(
                                    key: ValueKey('leaderboard_$_leaderboardRefreshKey'),
                                    selectedGameType: _leaderboardGameType,
                                    onGameTypeChanged: (t) {
                                      setState(() => _leaderboardGameType = t);
                                    },
                                  ),
                                  const SizedBox(height: 40),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildHeader(LocalizationService l10n, bool isConnected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Back button row with connection status
        Row(
          children: [
            _GlassIconButton(
              icon: Icons.arrow_back_rounded,
              onTap: () {
                if (widget.onBack != null) {
                  widget.onBack!();
                } else {
                  Navigator.pop(context);
                }
              },
            ),
            const SizedBox(width: 12),
            Expanded(child: Container()),
            _ConnectionBadge(isConnected: isConnected),
          ],
        ),
        const SizedBox(height: 24),

        // Title
        Text(
          l10n.tr('choose_a_game'),
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            color: Colors.white,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.tr('practice_distance_skills'),
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 15,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

// Glass icon button
class _GlassIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _GlassIconButton({required this.icon, required this.onTap});

  @override
  State<_GlassIconButton> createState() => _GlassIconButtonState();
}

class _GlassIconButtonState extends State<_GlassIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _isHovered
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: _isHovered ? 0.2 : 0.1),
            ),
          ),
          child: Icon(
            widget.icon,
            size: 20,
            color: Colors.white.withValues(alpha: 0.9),
          ),
        ),
      ),
    );
  }
}

// Connection badge
class _ConnectionBadge extends StatelessWidget {
  final bool isConnected;

  const _ConnectionBadge({required this.isConnected});

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isConnected
            ? const Color(0xFF00C853).withValues(alpha: 0.15)
            : Colors.orange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isConnected
              ? const Color(0xFF00C853).withValues(alpha: 0.3)
              : Colors.orange.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isConnected ? const Color(0xFF00C853) : Colors.orange,
              boxShadow: [
                BoxShadow(
                  color: isConnected
                      ? const Color(0xFF00C853).withValues(alpha: 0.5)
                      : Colors.orange.withValues(alpha: 0.5),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            isConnected ? l10n.tr('connected') : l10n.tr('not_connected'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isConnected ? const Color(0xFF00C853) : Colors.orange,
            ),
          ),
        ],
      ),
    );
  }
}

// Premium game card with hover effects
class _PremiumGameCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> gradientColors;
  final GameStats? stats;
  final VoidCallback onTap;

  const _PremiumGameCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradientColors,
    required this.stats,
    required this.onTap,
  });

  @override
  State<_PremiumGameCard> createState() => _PremiumGameCardState();
}

class _PremiumGameCardState extends State<_PremiumGameCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final primaryColor = widget.gradientColors.first;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: Matrix4.identity()..scale(_isHovered ? 1.01 : 1.0),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1E),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isHovered
                  ? primaryColor.withValues(alpha: 0.3)
                  : Colors.white.withValues(alpha: 0.08),
              width: 1,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.15),
                      blurRadius: 20,
                      spreadRadius: -5,
                    ),
                  ]
                : null,
          ),
            child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Icon container
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          widget.icon,
                          color: primaryColor,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 16),

                      // Title and subtitle
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.subtitle,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.5),
                                height: 1.3,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),

                      // Arrow
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: Colors.white.withValues(alpha: 0.3),
                        size: 18,
                      ),
                    ],
                  ),

                  // Stats row
                  if (widget.stats != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          _MiniStat(
                            icon: Icons.star_rounded,
                            label: l10n.tr('best_label'),
                            value: '${widget.stats!.highScore}',
                            color: const Color(0xFFFFD700),
                          ),
                          _VerticalDivider(),
                          _MiniStat(
                            icon: Icons.flag_rounded,
                            label: l10n.tr('level_label'),
                            value: '${widget.stats!.highestLevel}',
                            color: primaryColor,
                          ),
                          _VerticalDivider(),
                          _MiniStat(
                            icon: Icons.videogame_asset_rounded,
                            label: l10n.tr('games'),
                            value: '${widget.stats!.gamesPlayed}',
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                          _VerticalDivider(),
                          _MiniStat(
                            icon: Icons.track_changes_rounded,
                            label: l10n.tr('accuracy'),
                            value:
                                '${widget.stats!.averageAccuracy.toStringAsFixed(0)}%',
                            color: const Color(0xFF00C853),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: 0.4),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 40,
      color: Colors.white.withValues(alpha: 0.08),
    );
  }
}

// Premium stats card
class _PremiumStatsCard extends StatelessWidget {
  final GameProgress progress;
  final AnimationController pulseController;

  const _PremiumStatsCard({
    required this.progress,
    required this.pulseController,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final totalGames = progress.statsPerGame.values
        .fold<int>(0, (sum, stats) => sum + stats.gamesPlayed);
    final totalScore = progress.statsPerGame.values
        .fold<int>(0, (sum, stats) => sum + stats.totalScore);
    final avgAccuracy = progress.statsPerGame.values.isEmpty
        ? 0.0
        : progress.statsPerGame.values
                .fold<double>(0, (sum, stats) => sum + stats.averageAccuracy) /
            progress.statsPerGame.values.length;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF1A1A1E),
            const Color(0xFF141416),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF4A90FF).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.analytics_rounded,
                  color: Color(0xFF4A90FF),
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                l10n.tr('overall_stats'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _AnimatedStatItem(
                  icon: Icons.videogame_asset_rounded,
                  label: l10n.tr('games'),
                  value: totalGames.toString(),
                  color: const Color(0xFF4A90FF),
                  controller: pulseController,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AnimatedStatItem(
                  icon: Icons.stars_rounded,
                  label: l10n.tr('total_score'),
                  value: totalScore.toString(),
                  color: const Color(0xFFFFD700),
                  controller: pulseController,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AnimatedStatItem(
                  icon: Icons.track_changes_rounded,
                  label: l10n.tr('accuracy'),
                  value: '${avgAccuracy.toStringAsFixed(0)}%',
                  color: const Color(0xFF00C853),
                  controller: pulseController,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnimatedStatItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final AnimationController controller;

  const _AnimatedStatItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final glow = 0.1 + (controller.value * 0.1);
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: color.withValues(alpha: glow),
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 12),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.5),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// Premium leaderboard
class _PremiumLeaderboard extends StatelessWidget {
  final GameType selectedGameType;
  final ValueChanged<GameType> onGameTypeChanged;

  const _PremiumLeaderboard({
    super.key,
    required this.selectedGameType,
    required this.onGameTypeChanged,
  });

  String _gameTypeLabel(GameType t) {
    final l10n = LocalizationService.instance;
    switch (t) {
      case GameType.followPattern:
        return l10n.tr('follow_pattern');
      case GameType.distanceChallenge:
        return l10n.tr('distance_challenge');
      case GameType.speedTest:
        return l10n.tr('speed_test');
    }
  }

  Color _gameTypeColor(GameType t) {
    switch (t) {
      case GameType.followPattern:
        return const Color(0xFF4A90FF);
      case GameType.distanceChallenge:
        return const Color(0xFF00C9A7);
      case GameType.speedTest:
        return const Color(0xFF9C27B0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final primaryColor = _gameTypeColor(selectedGameType);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.leaderboard_rounded,
                  color: primaryColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                l10n.tr('leaderboard'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Game type selector
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: GameType.values.map((type) {
                final isSelected = type == selectedGameType;
                final color = _gameTypeColor(type);
                return Expanded(
                  child: GestureDetector(
                    onTap: () => onGameTypeChanged(type),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? color.withValues(alpha: 0.2)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              isSelected ? color.withValues(alpha: 0.5) : Colors.transparent,
                        ),
                      ),
                      child: Text(
                        _gameTypeLabel(type),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? color
                              : Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),

          // Top players label
          Text(
            l10n.tr('top_players'),
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.5),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),

          // Leaderboard list
          FutureBuilder<List<GameSession>>(
            future: GameService.instance.getLeaderboard(
              selectedGameType,
              limit: 10,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: primaryColor,
                      ),
                    ),
                  ),
                );
              }

              final list = snapshot.data ?? [];
              if (list.isEmpty) {
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.emoji_events_outlined,
                          size: 48,
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l10n.tr('no_leaderboard_data'),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.4),
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final session = list[index];
                  final rank = index + 1;
                  return _LeaderboardItem(
                    rank: rank,
                    session: session,
                    primaryColor: primaryColor,
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _LeaderboardItem extends StatelessWidget {
  final int rank;
  final GameSession session;
  final Color primaryColor;

  const _LeaderboardItem({
    required this.rank,
    required this.session,
    required this.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = LocalizationService.instance;
    final isTopThree = rank <= 3;

    Color getRankColor() {
      switch (rank) {
        case 1:
          return const Color(0xFFFFD700);
        case 2:
          return const Color(0xFFC0C0C0);
        case 3:
          return const Color(0xFFCD7F32);
        default:
          return Colors.white.withValues(alpha: 0.5);
      }
    }

    IconData? getRankIcon() {
      if (rank == 1) return Icons.emoji_events_rounded;
      if (rank == 2) return Icons.workspace_premium_rounded;
      if (rank == 3) return Icons.military_tech_rounded;
      return null;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: isTopThree
            ? LinearGradient(
                colors: [
                  getRankColor().withValues(alpha: 0.1),
                  Colors.transparent,
                ],
              )
            : null,
        color: isTopThree ? null : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isTopThree
              ? getRankColor().withValues(alpha: 0.3)
              : Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        children: [
          // Rank
          SizedBox(
            width: 36,
            child: getRankIcon() != null
                ? Icon(getRankIcon(), color: getRankColor(), size: 22)
                : Text(
                    '#$rank',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: getRankColor(),
                    ),
                  ),
          ),

          // Name
          Expanded(
            child: Text(
              session.displayName ?? 'Player',
              style: TextStyle(
                fontSize: 14,
                fontWeight: isTopThree ? FontWeight.w700 : FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),

          // Score
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: primaryColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${session.score}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: primaryColor,
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Level
          Text(
            '${l10n.tr('level_label')} ${session.level}',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.4),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
