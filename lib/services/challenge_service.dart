import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/challenge_model.dart';
import '../models/user_model.dart';

class ChallengeService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Create a new challenge
  Future<String?> createChallenge({
    required String title,
    required String description,
    required DateTime startDate,
    required DateTime endDate,
    required int targetSteps,
    required String createdBy,
  }) async {
    try {
      final challenge = ChallengeModel(
        id: '',
        title: title,
        description: description,
        startDate: startDate,
        endDate: endDate,
        targetSteps: targetSteps,
        createdBy: createdBy,
        createdAt: DateTime.now(),
        stepsByUser: const {},
      );

      final docRef = await _firestore.collection('challenges').add(challenge.toMap());
      return docRef.id;
    } catch (e) {
      print('Error creating challenge: $e');
      return null;
    }
  }

  // Get all challenges
  Stream<List<ChallengeModel>> getAllChallenges() {
    return _firestore
        .collection('challenges')
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => ChallengeModel.fromMap(doc.data(), doc.id)).toList());
  }

  // Fetch all challenges once (for manual refresh)
  Future<List<ChallengeModel>> fetchAllChallengesOnce() async {
    try {
      final querySnapshot = await _firestore.collection('challenges').where('isActive', isEqualTo: true).get(const GetOptions(source: Source.server));
      return querySnapshot.docs.map((doc) => ChallengeModel.fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      // Fallback to default cache/server policy if strict server fetch fails (e.g., missing index, offline)
      final querySnapshot = await _firestore.collection('challenges').where('isActive', isEqualTo: true).get();
      return querySnapshot.docs.map((doc) => ChallengeModel.fromMap(doc.data(), doc.id)).toList();
    }
  }

  // Get challenges by user
  Stream<List<ChallengeModel>> getChallengesByUser(String userId) {
    return _firestore
        .collection('challenges')
        .where('participants', arrayContains: userId)
        .where('isActive', isEqualTo: true)
        // Note: Avoiding orderBy here to prevent requiring a composite index at app launch.
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => ChallengeModel.fromMap(doc.data(), doc.id)).toList());
  }

  // Fetch challenges by user once (for manual refresh)
  Future<List<ChallengeModel>> fetchChallengesByUserOnce(String userId) async {
    try {
      final querySnapshot = await _firestore
          .collection('challenges')
          .where('participants', arrayContains: userId)
          .where('isActive', isEqualTo: true)
          .get(const GetOptions(source: Source.server));
      return querySnapshot.docs.map((doc) => ChallengeModel.fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      final querySnapshot = await _firestore
          .collection('challenges')
          .where('participants', arrayContains: userId)
          .where('isActive', isEqualTo: true)
          .get();
      return querySnapshot.docs.map((doc) => ChallengeModel.fromMap(doc.data(), doc.id)).toList();
    }
  }

  // Get challenge by ID
  Future<ChallengeModel?> getChallengeById(String challengeId) async {
    try {
      final doc = await _firestore.collection('challenges').doc(challengeId).get();
      if (doc.exists) {
        return ChallengeModel.fromMap(doc.data()!, doc.id);
      }
      return null;
    } catch (e) {
      print('Error getting challenge: $e');
      return null;
    }
  }

  // Join a challenge
  Future<bool> joinChallenge(String challengeId, String userId) async {
    try {
      await _firestore.collection('challenges').doc(challengeId).update({
        'participants': FieldValue.arrayUnion([userId]),
        'stepsByUser.$userId': FieldValue.increment(0),
      });

      // Add challenge to user's joined challenges
      await _firestore.collection('users').doc(userId).update({
        'joinedChallenges': FieldValue.arrayUnion([challengeId]),
      });

      return true;
    } catch (e) {
      print('Error joining challenge: $e');
      return false;
    }
  }

  // Add steps for a user within a challenge
  Future<void> addStepsToChallenge({required String challengeId, required String userId, required int steps}) async {
    try {
      await _firestore.collection('challenges').doc(challengeId).update({'stepsByUser.$userId': FieldValue.increment(steps)});
    } catch (e) {
      print('Error adding steps to challenge: $e');
    }
  }

  // Set steps (overwrite) for a user within a challenge
  Future<void> setStepsForChallengeUser({required String challengeId, required String userId, required int steps}) async {
    try {
      await _firestore.collection('challenges').doc(challengeId).update({'stepsByUser.$userId': steps});
    } catch (e) {
      print('Error setting steps for challenge: $e');
    }
  }

  // Leave a challenge
  Future<bool> leaveChallenge(String challengeId, String userId) async {
    try {
      await _firestore.collection('challenges').doc(challengeId).update({
        'participants': FieldValue.arrayRemove([userId]),
        'stepsByUser.$userId': FieldValue.delete(),
      });

      // Remove challenge from user's joined challenges
      await _firestore.collection('users').doc(userId).update({
        'joinedChallenges': FieldValue.arrayRemove([challengeId]),
      });

      return true;
    } catch (e) {
      print('Error leaving challenge: $e');
      return false;
    }
  }

  // Get challenge leaderboard
  Future<List<UserModel>> getChallengeLeaderboard(String challengeId) async {
    try {
      final challenge = await getChallengeById(challengeId);
      if (challenge == null) return [];

      final participants = challenge.participants;
      if (participants.isEmpty) return [];

      final users = <UserModel>[];
      for (final userId in participants) {
        final user = await _getUserById(userId);
        if (user != null) {
          // Embed per-challenge steps into a copy of the user model's totalSteps for rendering.
          final perChallengeSteps = challenge.stepsByUser[userId] ?? 0;
          users.add(user.copyWith(totalSteps: perChallengeSteps));
        }
      }

      // Sort by per-challenge steps (descending)
      users.sort((a, b) => b.totalSteps.compareTo(a.totalSteps));
      return users;
    } catch (e) {
      print('Error getting leaderboard: $e');
      return [];
    }
  }

  // Get user by ID
  Future<UserModel?> _getUserById(String userId) async {
    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      if (doc.exists) {
        return UserModel.fromMap(doc.data()!, doc.id);
      }
      return null;
    } catch (e) {
      print('Error getting user: $e');
      return null;
    }
  }

  // Delete challenge (admin only)
  Future<bool> deleteChallenge(String challengeId) async {
    try {
      await _firestore.collection('challenges').doc(challengeId).update({'isActive': false});
      return true;
    } catch (e) {
      print('Error deleting challenge: $e');
      return false;
    }
  }

  // Update challenge
  Future<bool> updateChallenge(ChallengeModel challenge) async {
    try {
      await _firestore.collection('challenges').doc(challenge.id).update(challenge.toMap());
      return true;
    } catch (e) {
      print('Error updating challenge: $e');
      return false;
    }
  }
}
