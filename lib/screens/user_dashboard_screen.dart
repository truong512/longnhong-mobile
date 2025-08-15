import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/auth_provider.dart';
import '../providers/challenge_provider.dart';
import '../models/user_model.dart';
import '../models/challenge_model.dart';
import 'challenge_leaderboard_screen.dart';
import 'create_challenge_screen.dart';
import '../services/health_service.dart';
import '../services/user_service.dart';

class UserDashboardScreen extends StatefulWidget {
  const UserDashboardScreen({super.key});

  @override
  State<UserDashboardScreen> createState() => _UserDashboardScreenState();
}

class _UserDashboardScreenState extends State<UserDashboardScreen> {
  int _selectedIndex = 0;
  final HealthService _healthService = HealthService();
  final UserService _userService = UserService();
  bool _isSyncingAll = false;
  // _didInitialSync removed; no more sync on launch
  Future<Map<DateTime, int>>? _weeklyStepsFuture;

  Future<void> _loadWeeklySteps() async {
    final DateTime now = DateTime.now();
    final DateTime weekStart = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1)); // Monday start
    setState(() {
      _weeklyStepsFuture = _healthService.getDailyStepsMap(start: weekStart, end: now);
    });
  }

  Future<int> _syncAllOngoingJoinedChallenges() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final challengeProvider = Provider.of<ChallengeProvider>(context, listen: false);
    final uid = authProvider.firebaseUser?.uid;
    if (uid == null) return 0;

    final now = DateTime.now();
    // Merge from both views to be safe
    final List<ChallengeModel> candidates = [
      ...challengeProvider.userChallenges,
      ...challengeProvider.allChallenges.where((c) => c.participants.contains(uid)),
    ];

    final Map<String, ChallengeModel> byId = {
      for (final c in candidates)
        if (c.isActive && c.isOngoing) c.id: c,
    };

    int totalSynced = 0;
    if (byId.isEmpty) {
      // No active joined challenges, but still write today's steps to daily log
      final byDay = await _healthService.getDailyStepsMap(start: DateTime(now.year, now.month, now.day), end: now);
      if (byDay.isNotEmpty) {
        final Map<String, int> dateKeyToSteps = <String, int>{};
        byDay.forEach((date, value) {
          dateKeyToSteps[DateFormat('yyyy-MM-dd').format(date)] = value;
        });
        await _userService.upsertDailyStepsBatch(userId: uid, stepsByDate: dateKeyToSteps);
      }
      return totalSynced; // 0 challenges updated, but daily log was written
    }

    for (final c in byId.values) {
      final start = c.startDate.isAfter(now) ? now : c.startDate;
      final end = c.endDate.isBefore(now) ? c.endDate : now;
      final steps = await _healthService.getStepsForRange(start: start, end: end);
      await challengeProvider.setStepsForChallengeUser(challengeId: c.id, userId: uid, steps: steps);

      // Also persist per-day steps for this overlapping window
      final byDay = await _healthService.getDailyStepsMap(start: start, end: end);
      if (byDay.isNotEmpty) {
        final Map<String, int> dateKeyToSteps = <String, int>{};
        byDay.forEach((date, value) {
          dateKeyToSteps[DateFormat('yyyy-MM-dd').format(date)] = value;
        });
        await _userService.upsertDailyStepsBatch(userId: uid, stepsByDate: dateKeyToSteps);
      }
      totalSynced++;
    }
    return totalSynced;
  }

  // Initial sync on launch disabled; background delivery handles updates

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final challengeProvider = Provider.of<ChallengeProvider>(context, listen: false);
      if (authProvider.firebaseUser != null) {
        challengeProvider.loadUserChallenges(authProvider.firebaseUser!.uid);
      }
    });
    _loadWeeklySteps();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Step Challenge'),
        backgroundColor: const Color(0xFF667eea),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          Consumer<AuthProvider>(
            builder: (context, authProvider, child) {
              final photoURL = authProvider.userModel?.photoURL;
              return PopupMenuButton<String>(
                tooltip: 'Account',
                offset: const Offset(0, 36),
                onSelected: (value) {
                  if (value == 'logout') {
                    authProvider.signOut();
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'logout',
                    child: Row(children: [Icon(Icons.logout), SizedBox(width: 8), Text('Logout')]),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundImage: photoURL != null ? NetworkImage(photoURL) : null,
                    child: photoURL == null ? const Icon(Icons.person, size: 18) : null,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          if (authProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final user = authProvider.userModel;
          if (user == null) {
            return const Center(child: Text('User data not available'));
          }

          return IndexedStack(index: _selectedIndex, children: [_buildDashboardTab(user), _buildChallengesTab(), _buildAllChallengesTab()]);
        },
      ),
      floatingActionButton: _selectedIndex == 2
          ? FloatingActionButton(
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateChallengeScreen()));
              },
              backgroundColor: const Color(0xFF667eea),
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        selectedItemColor: const Color(0xFF667eea),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.emoji_events), label: 'My Challenges'),
          BottomNavigationBarItem(icon: Icon(Icons.list), label: 'All Challenges'),
        ],
      ),
      // FAB restored for creating challenges
    );
  }

  Widget _buildDashboardTab(UserModel user) {
    return RefreshIndicator(
      onRefresh: () async {
        final challengeProvider = Provider.of<ChallengeProvider>(context, listen: false);
        await challengeProvider.refreshUserChallenges(user.id);
        await challengeProvider.refreshAllChallenges();
        final total = await _syncAllOngoingJoinedChallenges();
        await challengeProvider.refreshUserChallenges(user.id);
        await _loadWeeklySteps();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Synced steps to $total active challenge(s)')));
        }
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // User Profile Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundImage: user.photoURL != null ? NetworkImage(user.photoURL!) : null,
                      child: user.photoURL == null ? const Icon(Icons.person, size: 40) : null,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.displayName, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(user.email, style: const TextStyle(color: Colors.grey, fontSize: 16)),
                          // Admin badge removed
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Stats Cards
            Builder(
              builder: (context) {
                final challengeProvider = Provider.of<ChallengeProvider>(context);
                final myChallenges = challengeProvider.userChallenges;
                final active = myChallenges.where((c) => c.isOngoing).toList();
                int totalStepsToShow = 0;
                if (active.isNotEmpty) {
                  for (final c in active) {
                    final steps = c.stepsByUser[user.id] ?? 0; // treat null as 0
                    if (steps > totalStepsToShow) totalStepsToShow = steps;
                  }
                }
                return Row(
                  children: [
                    Expanded(
                      child: _buildStatCard(
                        'Total Steps',
                        '${NumberFormat('#,###').format(totalStepsToShow)}',
                        Icons.directions_walk,
                        const Color(0xFF667eea),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildStatCard(
                        'Joined Challenges',
                        '${myChallenges.length}',
                        Icons.emoji_events,
                        const Color(0xFF764ba2),
                        onTap: () => setState(() => _selectedIndex = 1),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            // Weekly steps chart
            _buildWeeklyStepsSection(),
            const SizedBox(height: 16),

            // Quick Actions
            const Text('Quick Actions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _buildActionCard('Sync', Icons.sync, const Color(0xFF4CAF50), _syncAllJoinedChallenges)),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildActionCard('Join Challenge', Icons.group_add, const Color(0xFF2196F3), () => setState(() => _selectedIndex = 2)),
                ),
              ],
            ),

            const SizedBox(height: 16),
            const Text('Your Steps by Challenge', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final challengeProvider = Provider.of<ChallengeProvider>(context);
                final myChallenges = challengeProvider.userChallenges;
                if (myChallenges.isEmpty) {
                  return const Text('You have not joined any challenges yet.', style: TextStyle(color: Colors.grey));
                }
                return Column(
                  children: myChallenges
                      .map(
                        (c) => Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(10),
                            title: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: c.isOngoing
                                        ? Colors.green
                                        : c.hasEnded
                                        ? Colors.red
                                        : Colors.orange,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    c.isOngoing
                                        ? 'Active'
                                        : c.hasEnded
                                        ? 'Ended'
                                        : 'Upcoming',
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                Text('Progress until ${DateFormat('MMM dd').format(c.endDate)}'),
                              ],
                            ),
                            trailing: SizedBox(
                              width: 160,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${NumberFormat('#,###').format(c.stepsByUser[user.id] ?? 0)}',
                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                      ),
                                      const Text('steps', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            onTap: () {
                              Navigator.push(context, MaterialPageRoute(builder: (context) => ChallengeLeaderboardScreen(challenge: c)));
                            },
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChallengesTab() {
    return Consumer2<ChallengeProvider, AuthProvider>(
      builder: (context, challengeProvider, authProvider, child) {
        final userId = authProvider.firebaseUser?.uid;
        return RefreshIndicator(
          onRefresh: () async {
            if (userId != null) {
              await challengeProvider.refreshUserChallenges(userId);
            }
          },
          child: Builder(
            builder: (context) {
              if (challengeProvider.isLoading) {
                return ListView(
                  children: const [
                    SizedBox(height: 300),
                    Center(child: CircularProgressIndicator()),
                  ],
                );
              }

              final challenges = challengeProvider.userChallenges;
              if (challenges.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: const [
                    SizedBox(height: 120),
                    Center(child: Icon(Icons.emoji_events_outlined, size: 64, color: Colors.grey)),
                    SizedBox(height: 16),
                    Center(
                      child: Text('No challenges joined yet', style: TextStyle(fontSize: 18, color: Colors.grey)),
                    ),
                    SizedBox(height: 8),
                    Center(
                      child: Text('Join a challenge to get started!', style: TextStyle(color: Colors.grey)),
                    ),
                  ],
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                itemCount: challenges.length,
                itemBuilder: (context, index) {
                  final challenge = challenges[index];
                  return _buildChallengeCard(challenge, true);
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildAllChallengesTab() {
    return Consumer2<ChallengeProvider, AuthProvider>(
      builder: (context, challengeProvider, authProvider, child) {
        return RefreshIndicator(
          onRefresh: () async {
            await challengeProvider.refreshAllChallenges();
            final uid = authProvider.firebaseUser?.uid;
            if (uid != null) {
              await challengeProvider.refreshUserChallenges(uid);
            }
          },
          child: Builder(
            builder: (context) {
              if (challengeProvider.isLoading) {
                return ListView(
                  children: const [
                    SizedBox(height: 300),
                    Center(child: CircularProgressIndicator()),
                  ],
                );
              }

              final challenges = challengeProvider.allChallenges;
              if (challenges.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: const [
                    SizedBox(height: 120),
                    Center(child: Icon(Icons.list_outlined, size: 64, color: Colors.grey)),
                    SizedBox(height: 16),
                    Center(
                      child: Text('No challenges available', style: TextStyle(fontSize: 18, color: Colors.grey)),
                    ),
                  ],
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                itemCount: challenges.length,
                itemBuilder: (context, index) {
                  final challenge = challenges[index];
                  final isJoined = challenge.participants.contains(authProvider.firebaseUser?.uid);
                  return _buildChallengeCard(challenge, isJoined);
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon, Color color, {VoidCallback? onTap}) {
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              Text(title, style: const TextStyle(color: Colors.grey, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard(String title, IconData icon, Color color, VoidCallback onTap) {
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Icon(icon, size: 28, color: color),
              const SizedBox(height: 6),
              Text(
                title,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWeeklyStepsSection() {
    return FutureBuilder<Map<DateTime, int>>(
      future: _weeklyStepsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
        }
        final Map<DateTime, int> stepsByDay = snapshot.data ?? {};
        final DateTime now = DateTime.now();
        final DateTime weekStart = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1)); // Monday
        // Build ordered list for Mon..Sun
        final List<DateTime> days = List<DateTime>.generate(7, (i) => weekStart.add(Duration(days: i)));
        final List<int> values = days.map((d) => stepsByDay[DateTime(d.year, d.month, d.day)] ?? 0).toList();
        final int maxValue = values.isEmpty ? 0 : values.reduce((a, b) => a > b ? a : b);
        final int effectiveMax = maxValue == 0 ? 1000 : maxValue; // avoid div by zero

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('This Week', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (int i = 0; i < days.length; i++)
                        Expanded(
                          child: _BarColumn(
                            label: DateFormat('E').format(days[i]),
                            value: values[i],
                            max: effectiveMax,
                            color: const Color(0xFF667eea),
                            highlight: DateTime(now.year, now.month, now.day) == DateTime(days[i].year, days[i].month, days[i].day),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // Lightweight bar for the simple weekly chart, avoids extra deps
  // Not extracted to a separate file to keep changes minimal.
  static const double _barRadius = 6;
  static const double _barSpacing = 8;

  Widget _buildBar({required double fraction, required Color color}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final double height = constraints.maxHeight;
        final double barHeight = (height * fraction).clamp(0.0, height);
        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: barHeight,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(_barRadius)),
          ),
        );
      },
    );
  }

  Widget _buildBarWithLabel({required String label, required int value, required int max, required Color color, bool highlight = false}) {
    final double fraction = max == 0 ? 0 : value / max;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _barSpacing / 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(value > 0 ? NumberFormat.compact().format(value) : '', style: TextStyle(fontSize: 11, color: Colors.grey[700])),
          const SizedBox(height: 4),
          Expanded(
            child: _buildBar(fraction: fraction, color: color.withOpacity(highlight ? 1.0 : 0.8)),
          ),
          const SizedBox(height: 6),
          Text(label.substring(0, 1), style: TextStyle(fontSize: 12, fontWeight: highlight ? FontWeight.bold : FontWeight.w400)),
        ],
      ),
    );
  }

  // Small private widget for each column to keep tree simple
  // ignore: unused_element
  Widget _BarColumn({required String label, required int value, required int max, required Color color, bool highlight = false}) {
    return _buildBarWithLabel(label: label, value: value, max: max, color: color, highlight: highlight);
  }

  Widget _buildChallengeCard(ChallengeModel challenge, bool isJoined) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () {
          Navigator.push(context, MaterialPageRoute(builder: (context) => ChallengeLeaderboardScreen(challenge: challenge)));
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(challenge.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: challenge.isOngoing
                          ? Colors.green
                          : challenge.hasEnded
                          ? Colors.red
                          : Colors.orange,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      challenge.isOngoing
                          ? 'Active'
                          : challenge.hasEnded
                          ? 'Ended'
                          : 'Upcoming',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(challenge.description, style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.calendar_today, size: 16, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text(
                    '${DateFormat('MMM dd').format(challenge.startDate)} - ${DateFormat('MMM dd').format(challenge.endDate)}',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  const Spacer(),
                  Icon(Icons.directions_walk, size: 16, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text('${NumberFormat('#,###').format(challenge.targetSteps)} steps', style: TextStyle(color: Colors.grey[600])),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.people, size: 16, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Text('${challenge.participants.length} participants', style: TextStyle(color: Colors.grey[600])),
                  if (!challenge.hasEnded) const Spacer(),
                  if (!challenge.hasEnded)
                    (!isJoined
                        ? OutlinedButton(
                            onPressed: () => _joinChallenge(challenge.id),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: const Color(0xFF667eea),
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFF667eea)),
                            ),
                            child: const Text('Join'),
                          )
                        : OutlinedButton(
                            onPressed: () => _leaveChallenge(challenge.id),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              side: const BorderSide(color: Colors.red),
                            ),
                            child: const Text('Leave'),
                          )),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Removed Add Steps dialog as per requirements

  void _joinChallenge(String challengeId) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final challengeProvider = Provider.of<ChallengeProvider>(context, listen: false);

    if (authProvider.firebaseUser != null) {
      challengeProvider.joinChallenge(challengeId, authProvider.firebaseUser!.uid);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Joined challenge!'), backgroundColor: Colors.green));
    }
  }

  void _leaveChallenge(String challengeId) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final challengeProvider = Provider.of<ChallengeProvider>(context, listen: false);

    if (authProvider.firebaseUser != null) {
      challengeProvider.leaveChallenge(challengeId, authProvider.firebaseUser!.uid);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Left challenge'), backgroundColor: Colors.orange));
    }
  }

  Future<void> _syncAllJoinedChallenges() async {
    if (_isSyncingAll) return;
    setState(() {
      _isSyncingAll = true;
    });

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final challengeProvider = Provider.of<ChallengeProvider>(context, listen: false);
      final uid = authProvider.firebaseUser?.uid;
      if (uid == null) return;

      final now = DateTime.now();
      final joined = List<ChallengeModel>.from(challengeProvider.userChallenges).where((c) => c.isActive && c.isOngoing).toList();

      int totalSynced = 0;
      for (final c in joined) {
        final start = c.startDate.isAfter(now) ? now : c.startDate;
        final end = c.endDate.isBefore(now) ? c.endDate : now;
        final steps = await _healthService.getStepsForRange(start: start, end: end);
        await challengeProvider.setStepsForChallengeUser(challengeId: c.id, userId: uid, steps: steps);

        // Also persist per-day steps for this overlapping window
        final byDay = await _healthService.getDailyStepsMap(start: start, end: end);
        if (byDay.isNotEmpty) {
          final Map<String, int> dateKeyToSteps = <String, int>{};
          byDay.forEach((date, value) {
            dateKeyToSteps[DateFormat('yyyy-MM-dd').format(date)] = value;
          });
          await _userService.upsertDailyStepsBatch(userId: uid, stepsByDate: dateKeyToSteps);
        }
        totalSynced++;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Synced steps to $totalSynced active challenge(s)')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sync failed: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSyncingAll = false;
        });
      }
    }
  }
}
