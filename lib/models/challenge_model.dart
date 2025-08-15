import 'package:cloud_firestore/cloud_firestore.dart';

class ChallengeModel {
  final String id;
  final String title;
  final String description;
  final DateTime startDate;
  final DateTime endDate;
  final int targetSteps;
  final String createdBy;
  final DateTime createdAt;
  final List<String> participants;
  final bool isActive;
  final Map<String, int> stepsByUser;

  ChallengeModel({
    required this.id,
    required this.title,
    required this.description,
    required this.startDate,
    required this.endDate,
    required this.targetSteps,
    required this.createdBy,
    required this.createdAt,
    this.participants = const [],
    this.isActive = true,
    this.stepsByUser = const {},
  });

  factory ChallengeModel.fromMap(Map<String, dynamic> map, String id) {
    return ChallengeModel(
      id: id,
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      startDate: (map['startDate'] as Timestamp).toDate(),
      endDate: (map['endDate'] as Timestamp).toDate(),
      targetSteps: map['targetSteps'] ?? 0,
      createdBy: map['createdBy'] ?? '',
      createdAt: (map['createdAt'] as Timestamp).toDate(),
      participants: List<String>.from(map['participants'] ?? []),
      isActive: map['isActive'] ?? true,
      stepsByUser: Map<String, int>.from((map['stepsByUser'] ?? {}).map((k, v) => MapEntry(k as String, (v ?? 0) as int))),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'description': description,
      'startDate': startDate,
      'endDate': endDate,
      'targetSteps': targetSteps,
      'createdBy': createdBy,
      'createdAt': createdAt,
      'participants': participants,
      'isActive': isActive,
      'stepsByUser': stepsByUser,
    };
  }

  ChallengeModel copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? startDate,
    DateTime? endDate,
    int? targetSteps,
    String? createdBy,
    DateTime? createdAt,
    List<String>? participants,
    bool? isActive,
    Map<String, int>? stepsByUser,
  }) {
    return ChallengeModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      targetSteps: targetSteps ?? this.targetSteps,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      participants: participants ?? this.participants,
      isActive: isActive ?? this.isActive,
      stepsByUser: stepsByUser ?? this.stepsByUser,
    );
  }

  bool get isOngoing {
    final now = DateTime.now();
    return now.isAfter(startDate) && now.isBefore(endDate);
  }

  bool get hasEnded {
    return DateTime.now().isAfter(endDate);
  }

  bool get hasStarted {
    return DateTime.now().isAfter(startDate);
  }
}
