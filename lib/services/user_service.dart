import 'package:cloud_firestore/cloud_firestore.dart';

class UserService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Upserts a daily steps document for the given user and local date string (yyyy-MM-dd).
  /// Schema: users/{userId}/dailySteps/{yyyy-MM-dd} => { steps: int, updatedAt: Timestamp }
  Future<void> upsertDailySteps({required String userId, required String dateKey, required int steps}) async {
    final DocumentReference<Map<String, dynamic>> doc = _firestore.collection('users').doc(userId).collection('dailySteps').doc(dateKey);

    await doc.set({'steps': steps, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
  }

  /// Batch upsert a map of dateKey -> steps for a user.
  Future<void> upsertDailyStepsBatch({required String userId, required Map<String, int> stepsByDate}) async {
    if (stepsByDate.isEmpty) return;
    final WriteBatch batch = _firestore.batch();
    final CollectionReference<Map<String, dynamic>> col = _firestore.collection('users').doc(userId).collection('dailySteps');

    for (final MapEntry<String, int> entry in stepsByDate.entries) {
      final DocumentReference<Map<String, dynamic>> doc = col.doc(entry.key);
      batch.set(doc, {'steps': entry.value, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
    }

    await batch.commit();
  }
}
