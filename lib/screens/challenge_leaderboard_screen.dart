import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/challenge_model.dart';
import '../models/user_model.dart';
import '../providers/challenge_provider.dart';

class ChallengeLeaderboardScreen extends StatefulWidget {
  final ChallengeModel challenge;

  const ChallengeLeaderboardScreen({super.key, required this.challenge});

  @override
  State<ChallengeLeaderboardScreen> createState() => _ChallengeLeaderboardScreenState();
}

class _ChallengeLeaderboardScreenState extends State<ChallengeLeaderboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final challengeProvider = Provider.of<ChallengeProvider>(context, listen: false);
      challengeProvider.setSelectedChallenge(widget.challenge.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.challenge.title), backgroundColor: const Color(0xFF667eea), foregroundColor: Colors.white, elevation: 0),
      body: Column(
        children: [
          // Challenge Info Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(color: Color(0xFF667eea)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.challenge.title,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(widget.challenge.description, style: const TextStyle(color: Colors.white70, fontSize: 14)),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: _buildInfoItem('Target', '${NumberFormat('#,###').format(widget.challenge.targetSteps)} steps', Icons.flag)),
                    Expanded(child: _buildInfoItem('Participants', '${widget.challenge.participants.length}', Icons.people)),
                    Expanded(
                      child: _buildInfoItem(
                        'Status',
                        widget.challenge.isOngoing
                            ? 'Active'
                            : widget.challenge.hasEnded
                            ? 'Ended'
                            : 'Upcoming',
                        Icons.circle,
                        color: widget.challenge.isOngoing
                            ? Colors.green
                            : widget.challenge.hasEnded
                            ? Colors.red
                            : Colors.orange,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.calendar_today, size: 16, color: Colors.white70),
                    const SizedBox(width: 4),
                    Text(
                      '${DateFormat('MMM dd, yyyy').format(widget.challenge.startDate)} - ${DateFormat('MMM dd, yyyy').format(widget.challenge.endDate)}',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Leaderboard
          Expanded(
            child: Consumer<ChallengeProvider>(
              builder: (context, challengeProvider, child) {
                if (challengeProvider.isLoading) {
                  return const Center(child: CircularProgressIndicator());
                }

                final leaderboard = challengeProvider.leaderboard;
                if (leaderboard.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.emoji_events_outlined, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text('No participants yet', style: TextStyle(fontSize: 18, color: Colors.grey)),
                        SizedBox(height: 8),
                        Text('Be the first to join!', style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(10),
                  itemCount: leaderboard.length,
                  itemBuilder: (context, index) {
                    final user = leaderboard[index];
                    final rank = index + 1;
                    return _buildLeaderboardItem(user, rank);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value, IconData icon, {Color? color}) {
    return Column(
      children: [
        Icon(icon, color: color ?? Colors.white70, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ],
    );
  }

  Widget _buildLeaderboardItem(UserModel user, int rank) {
    final isTopThree = rank <= 3;
    final rankColors = [
      const Color(0xFFFFD700), // Gold
      const Color(0xFFC0C0C0), // Silver
      const Color(0xFFCD7F32), // Bronze
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Container(
        color: isTopThree ? rankColors[rank - 1].withOpacity(0.05) : null,
        child: ListTile(
          contentPadding: const EdgeInsets.all(10),
          leading: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: isTopThree ? rankColors[rank - 1] : Colors.grey[300], borderRadius: BorderRadius.circular(8)),
            child: Center(
              child: Text(
                '#$rank',
                style: TextStyle(color: isTopThree ? Colors.white : Colors.grey[700], fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ),
          title: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundImage: user.photoURL != null ? NetworkImage(user.photoURL!) : null,
                child: user.photoURL == null ? const Icon(Icons.person, size: 20) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.displayName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    Text(user.email, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${NumberFormat('#,###').format(user.totalSteps)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const Text('steps', style: TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
