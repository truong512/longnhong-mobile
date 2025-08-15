import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();

  User? _firebaseUser;
  UserModel? _userModel;
  bool _isLoading = false;

  User? get firebaseUser => _firebaseUser;
  UserModel? get userModel => _userModel;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _firebaseUser != null;
  bool get isAdmin => _userModel?.isAdmin ?? false;

  AuthProvider() {
    _init();
  }

  void _init() {
    _authService.authStateChanges.listen((User? user) {
      _firebaseUser = user;
      if (user != null) {
        _loadUserData(user.uid);
      } else {
        _userModel = null;
      }
      notifyListeners();
    });
  }

  Future<void> _loadUserData(String userId) async {
    _isLoading = true;
    notifyListeners();

    try {
      _userModel = await _authService.getUserData(userId);
    } catch (e) {
      print('Error loading user data: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> signInWithGoogle() async {
    _isLoading = true;
    notifyListeners();

    try {
      print('AuthProvider: Starting Google Sign-In...');
      final result = await _authService.signInWithGoogle();
      final success = result != null;
      print('AuthProvider: Sign-In result: $success');

      // Ensure user document is loaded after first sign-in when it may have just been created
      if (success) {
        final uid = result.user?.uid ?? _authService.currentUser?.uid;
        if (uid != null) {
          await _loadUserData(uid);
        }
      }

      return success;
    } catch (e) {
      print('AuthProvider: Error signing in: $e');
      print('AuthProvider: Error type: ${e.runtimeType}');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();

    try {
      await _authService.signOut();
    } catch (e) {
      print('Error signing out: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Removed updateUserSteps and makeUserAdmin; steps handled per-challenge and admin feature removed

  Stream<UserModel?> getUserDataStream(String userId) {
    return _authService.getUserDataStream(userId);
  }
}
