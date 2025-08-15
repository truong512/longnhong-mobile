import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String id;
  final String email;
  final String displayName;
  final String? photoURL;
  final bool isAdmin;
  final DateTime createdAt;
  final int totalSteps;
  final List<String> joinedChallenges;

  UserModel({
    required this.id,
    required this.email,
    required this.displayName,
    this.photoURL,
    this.isAdmin = false,
    required this.createdAt,
    this.totalSteps = 0,
    this.joinedChallenges = const [],
  });

  factory UserModel.fromMap(Map<String, dynamic> map, String id) {
    return UserModel(
      id: id,
      email: map['email'] ?? '',
      displayName: map['displayName'] ?? '',
      photoURL: map['photoURL'],
      isAdmin: map['isAdmin'] ?? false,
      createdAt: (map['createdAt'] as Timestamp).toDate(),
      totalSteps: map['totalSteps'] ?? 0,
      joinedChallenges: List<String>.from(map['joinedChallenges'] ?? []),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'displayName': displayName,
      'photoURL': photoURL,
      'isAdmin': isAdmin,
      'createdAt': createdAt,
      'totalSteps': totalSteps,
      'joinedChallenges': joinedChallenges,
    };
  }

  UserModel copyWith({
    String? id,
    String? email,
    String? displayName,
    String? photoURL,
    bool? isAdmin,
    DateTime? createdAt,
    int? totalSteps,
    List<String>? joinedChallenges,
  }) {
    return UserModel(
      id: id ?? this.id,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      photoURL: photoURL ?? this.photoURL,
      isAdmin: isAdmin ?? this.isAdmin,
      createdAt: createdAt ?? this.createdAt,
      totalSteps: totalSteps ?? this.totalSteps,
      joinedChallenges: joinedChallenges ?? this.joinedChallenges,
    );
  }
}
