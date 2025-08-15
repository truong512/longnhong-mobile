import 'package:flutter/material.dart';
import '../services/challenge_service.dart';
import '../models/challenge_model.dart';
import '../models/user_model.dart';

class ChallengeProvider extends ChangeNotifier {
  final ChallengeService _challengeService = ChallengeService();

  List<ChallengeModel> _allChallenges = [];
  List<ChallengeModel> _userChallenges = [];
  List<UserModel> _leaderboard = [];
  bool _isLoading = false;
  String? _selectedChallengeId;

  List<ChallengeModel> get allChallenges => _allChallenges;
  List<ChallengeModel> get userChallenges => _userChallenges;
  List<UserModel> get leaderboard => _leaderboard;
  bool get isLoading => _isLoading;
  String? get selectedChallengeId => _selectedChallengeId;

  ChallengeProvider() {
    _loadAllChallenges();
  }

  void setSelectedChallenge(String? challengeId) {
    _selectedChallengeId = challengeId;
    if (challengeId != null) {
      _loadLeaderboard(challengeId);
    } else {
      _leaderboard = [];
      notifyListeners();
    }
  }

  Future<void> _loadAllChallenges() async {
    _isLoading = true;
    notifyListeners();

    try {
      _challengeService.getAllChallenges().listen(
        (challenges) {
          _allChallenges = [...challenges]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          notifyListeners();
        },
        onError: (error) {
          print('Error in allChallenges stream: $error');
        },
      );
    } catch (e) {
      print('Error loading challenges: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  // Explicit refresh for All Challenges (pull-to-refresh)
  Future<void> refreshAllChallenges() async {
    try {
      final fresh = await _challengeService.fetchAllChallengesOnce();
      _allChallenges = [...fresh]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (e) {
      print('Error refreshing all challenges: $e');
    }
    notifyListeners();
  }

  Future<void> loadUserChallenges(String userId) async {
    try {
      _challengeService
          .getChallengesByUser(userId)
          .listen(
            (challenges) {
              _userChallenges = [...challenges]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              notifyListeners();
            },
            onError: (error) {
              print('Error in userChallenges stream: $error');
            },
          );
    } catch (e) {
      print('Error loading user challenges: $e');
    }
  }

  // Explicit refresh for User Challenges (pull-to-refresh)
  Future<void> refreshUserChallenges(String userId) async {
    try {
      final fresh = await _challengeService.fetchChallengesByUserOnce(userId);
      _userChallenges = [...fresh]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (e) {
      print('Error refreshing user challenges: $e');
    }
    notifyListeners();
  }

  Future<void> _loadLeaderboard(String challengeId) async {
    _isLoading = true;
    notifyListeners();

    try {
      _leaderboard = await _challengeService.getChallengeLeaderboard(challengeId);
    } catch (e) {
      print('Error loading leaderboard: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> createChallenge({
    required String title,
    required String description,
    required DateTime startDate,
    required DateTime endDate,
    required int targetSteps,
    required String createdBy,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final challengeId = await _challengeService.createChallenge(
        title: title,
        description: description,
        startDate: startDate,
        endDate: endDate,
        targetSteps: targetSteps,
        createdBy: createdBy,
      );
      if (challengeId == null) return false;

      // Creation succeeded; try to refresh lists but don't fail overall if refresh throws
      try {
        final allFresh = await _challengeService.fetchAllChallengesOnce();
        final userFresh = await _challengeService.fetchChallengesByUserOnce(createdBy);
        _allChallenges = [...allFresh]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        _userChallenges = [...userFresh]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      } catch (e) {
        // Log and continue; UI will still get stream update shortly
        print('Post-create refresh failed: $e');
      }
      notifyListeners();
      return true;
    } catch (e) {
      print('Error creating challenge: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> joinChallenge(String challengeId, String userId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final success = await _challengeService.joinChallenge(challengeId, userId);
      if (success) {
        // Optimistically update local state for immediate UI feedback
        final allIndex = _allChallenges.indexWhere((c) => c.id == challengeId);
        if (allIndex != -1) {
          final existing = _allChallenges[allIndex];
          if (!existing.participants.contains(userId)) {
            final updated = existing.copyWith(
              participants: [...existing.participants, userId],
              stepsByUser: {...existing.stepsByUser, if (!existing.stepsByUser.containsKey(userId)) userId: 0},
            );
            _allChallenges[allIndex] = updated;
          }
        }

        // Ensure userChallenges reflects the join immediately
        if (_userChallenges.indexWhere((c) => c.id == challengeId) == -1) {
          ChallengeModel? source;
          for (final c in _allChallenges) {
            if (c.id == challengeId) {
              source = c;
              break;
            }
          }
          if (source != null) {
            _userChallenges = [..._userChallenges, source]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
          }
        }

        notifyListeners();
        // Stream will also deliver the authoritative update shortly
      }
      return success;
    } catch (e) {
      print('Error joining challenge: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> leaveChallenge(String challengeId, String userId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final success = await _challengeService.leaveChallenge(challengeId, userId);
      if (success) {
        // Optimistically update local state for immediate UI feedback
        final allIndex = _allChallenges.indexWhere((c) => c.id == challengeId);
        if (allIndex != -1) {
          final existing = _allChallenges[allIndex];
          if (existing.participants.contains(userId)) {
            final updatedParticipants = List<String>.from(existing.participants)..remove(userId);
            final updatedSteps = Map<String, int>.from(existing.stepsByUser)..remove(userId);
            final updated = existing.copyWith(participants: updatedParticipants, stepsByUser: updatedSteps);
            _allChallenges[allIndex] = updated;
          }
        }

        // Remove from userChallenges immediately
        _userChallenges = _userChallenges.where((c) => c.id != challengeId).toList();
        notifyListeners();
        // Stream will also deliver the authoritative update shortly
      }
      return success;
    } catch (e) {
      print('Error leaving challenge: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> deleteChallenge(String challengeId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final success = await _challengeService.deleteChallenge(challengeId);
      return success;
    } catch (e) {
      print('Error deleting challenge: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<ChallengeModel?> getChallengeById(String challengeId) async {
    try {
      return await _challengeService.getChallengeById(challengeId);
    } catch (e) {
      print('Error getting challenge: $e');
      return null;
    }
  }

  void refreshLeaderboard() {
    if (_selectedChallengeId != null) {
      _loadLeaderboard(_selectedChallengeId!);
    }
  }

  Future<void> addStepsToChallenge({required String challengeId, required String userId, required int steps}) async {
    _isLoading = true;
    notifyListeners();

    try {
      await _challengeService.addStepsToChallenge(challengeId: challengeId, userId: userId, steps: steps);
      if (_selectedChallengeId == challengeId) {
        await _loadLeaderboard(challengeId);
      }
    } catch (e) {
      print('Error adding steps to challenge: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setStepsForChallengeUser({required String challengeId, required String userId, required int steps}) async {
    _isLoading = true;
    notifyListeners();

    try {
      await _challengeService.setStepsForChallengeUser(challengeId: challengeId, userId: userId, steps: steps);
      if (_selectedChallengeId == challengeId) {
        await _loadLeaderboard(challengeId);
      }
    } catch (e) {
      print('Error setting steps for challenge: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
