import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/services/network_client.dart';

class UserProvider extends ChangeNotifier {
  final NetworkClient _networkClient;
  late SharedPreferences _prefs;

  User? _currentUser;
  bool _isLoading = false;
  String? _error;
  static const String _emailKey = 'user_email';

  UserProvider({required NetworkClient networkClient})
      : _networkClient = networkClient;

  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isLoggedIn => _currentUser != null;

  /// Initialize SharedPreferences
  Future<void> initPreferences() async {
    _prefs = await SharedPreferences.getInstance();
    
    // Check if user email is stored
    final storedEmail = _prefs.getString(_emailKey);
    if (storedEmail != null) {
      // Auto-login with stored email
      try {
        await getUserByEmail(storedEmail);
      } catch (e) {
        // If login fails, clear stored email
        await clearStoredEmail();
      }
    }
  }

  /// Save email to local storage on login
  Future<void> _saveEmailToStorage(String email) async {
    await _prefs.setString(_emailKey, email);
  }

  /// Clear stored email on logout
  Future<void> clearStoredEmail() async {
    await _prefs.remove(_emailKey);
  }

  Future<void> registerUser({
    required String name,
    required String email,
    required String role,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.post('/users/register', {
        'name': name,
        'email': email,
        'role': role,
      });
      _currentUser = User.fromJson(response);
      
      // Save email to storage on successful registration
      await _saveEmailToStorage(email);
      
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> getUserByEmail(String email) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.get('/users/$email');
      _currentUser = User.fromJson(response);
      
      // Save email to storage on successful login
      await _saveEmailToStorage(email);
      
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> uploadResume(String userId, String filePath) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _networkClient.uploadFile(
        '/users/$userId/resume',
        filePath,
        'file',
      );

      // Update resume path in current user
      if (_currentUser != null) {
        _currentUser = User(
          id: _currentUser!.id,
          name: _currentUser!.name,
          email: _currentUser!.email,
          role: _currentUser!.role,
          resume: response['resume_path'],
          fcmToken: _currentUser!.fcmToken,
          createdAt: _currentUser!.createdAt,
        );
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  void logout() async {
    _currentUser = null;
    _error = null;
    // Clear stored email on logout
    await clearStoredEmail();
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
