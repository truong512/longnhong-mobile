import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../models/challenge_model.dart';
import '../services/challenge_service.dart';
import 'health_service.dart';
import 'user_service.dart';

/// Performs background sync from HealthKit to active challenges in Firestore.
class BackgroundSyncService {
  BackgroundSyncService({FirebaseAuth? auth, ChallengeService? challengeService, HealthService? healthService, UserService? userService})
    : _auth = auth ?? FirebaseAuth.instance,
      _challengeService = challengeService ?? ChallengeService(),
      _healthService = healthService ?? HealthService(),
      _userService = userService ?? UserService();

  final FirebaseAuth _auth;
  final ChallengeService _challengeService;
  final HealthService _healthService;
  final UserService _userService;

  /// Sync current user's steps into each joined challenge that is both active and ongoing.
  Future<void> syncNow() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final userId = user.uid;
    late final List<ChallengeModel> challenges;
    try {
      challenges = await _challengeService.fetchAllChallengesOnce();
    } catch (_) {
      return;
    }

    // Only sync for challenges the user joined that are Active and currently ongoing
    final joinedActiveOngoing = challenges.where((c) => c.isActive && c.participants.contains(userId) && c.isOngoing).toList(growable: false);
    if (joinedActiveOngoing.isEmpty) {
      // Fallback: still persist today's steps to users/{uid}/dailySteps so the per-day log stays updated
      final now = DateTime.now();
      try {
        final Map<DateTime, int> byDay = await _healthService.getDailyStepsMap(start: DateTime(now.year, now.month, now.day), end: now);
        if (byDay.isNotEmpty) {
          final Map<String, int> dateKeyToSteps = <String, int>{};
          for (final MapEntry<DateTime, int> entry in byDay.entries) {
            final String key = DateFormat('yyyy-MM-dd').format(entry.key);
            dateKeyToSteps[key] = entry.value;
          }
          await _userService.upsertDailyStepsBatch(userId: userId, stepsByDate: dateKeyToSteps);
        }
      } catch (e) {
        if (kDebugMode) {
          // ignore: avoid_print
          print('BackgroundSyncService: Fallback dailySteps sync failed error=$e');
        }
      }
      return;
    }

    final now = DateTime.now();
    for (final c in joinedActiveOngoing) {
      // Ongoing by definition: startDate < now < endDate
      // Use the exact challenge start to now as the sync window
      final start = c.startDate.isAfter(now) ? now : c.startDate;
      final end = now.isAfter(c.endDate) ? c.endDate : now;
      if (!end.isAfter(start)) continue;

      try {
        // 1) Total steps in challenge window -> update per-challenge tally
        final steps = await _healthService.getStepsForRange(start: start, end: end);
        await _challengeService.setStepsForChallengeUser(challengeId: c.id, userId: userId, steps: steps);

        // 2) Also upsert per-day steps for the overlapping date range into users/{uid}/dailySteps
        final Map<DateTime, int> byDay = await _healthService.getDailyStepsMap(start: start, end: end);
        if (byDay.isNotEmpty) {
          final Map<String, int> dateKeyToSteps = <String, int>{};
          for (final MapEntry<DateTime, int> entry in byDay.entries) {
            final String key = DateFormat('yyyy-MM-dd').format(entry.key);
            dateKeyToSteps[key] = entry.value;
          }
          await _userService.upsertDailyStepsBatch(userId: userId, stepsByDate: dateKeyToSteps);
        }
      } catch (e) {
        if (kDebugMode) {
          final range = '${DateFormat('y-MM-dd').format(start)}..${DateFormat('y-MM-dd HH:mm').format(end)}';
          // ignore: avoid_print
          print('BackgroundSyncService: Failed sync for ${c.id} range=$range error=$e');
        }
      }
    }
  }
}
