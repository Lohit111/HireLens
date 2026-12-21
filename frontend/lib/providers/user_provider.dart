import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/models/user.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hirelens/services/firebase_service.dart';

import 'network_client_provider.dart';

final fcmTokenProvider =
    Provider<String? Function()>((ref) => () => FirebaseService().fcmToken);
final userProvider =
    NotifierProvider<UserNotifier, UserState>(UserNotifier.new);

class UserState {
  const UserState({
    this.currentUser,
    this.isLoading = false,
    this.error,
  });
  final User? currentUser;
  final bool isLoading;
  final String? error;
  bool get isLoggedIn => currentUser != null;
  UserState copyWith({
    User? currentUser,
    bool? isLoading,
    String? error,
  }) =>
      UserState(
        currentUser: currentUser ?? this.currentUser,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

class UserNotifier extends Notifier<UserState> {
  @override
  UserState build() => const UserState();
  static const _emailKey = 'user_email';
  late final _preferences = SharedPreferences.getInstance();

  Future<void> initPreferences() async {
    final prefs = await _preferences;

    // Check if user email is stored
    final storedEmail = prefs.getString(_emailKey);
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
    await (await _preferences).setString(_emailKey, email);
  }

  /// Clear stored email on logout
  Future<void> clearStoredEmail() async {
    await (await _preferences).remove(_emailKey);
  }

  Future<void> registerUser({
    required String name,
    required String email,
    required String role,
  }) async {
    state = state.copyWith(isLoading: true);

    try {
      final response =
          await ref.read(networkClientProvider).post('/users/register', {
        'name': name,
        'email': email,
        'role': role,
      });
      final user = User.fromJson(response);
      await _saveEmailToStorage(email);
      await _registerToken(user.id);
      state = UserState(currentUser: user);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> getUserByEmail(String email) async {
    state = state.copyWith(isLoading: true);

    try {
      final response =
          await ref.read(networkClientProvider).get('/users/$email');
      final user = User.fromJson(response);
      await _saveEmailToStorage(email);
      await _registerToken(user.id);
      state = UserState(currentUser: user);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<String> getAutofillDetails(String userId) async {
    final response = await ref
        .read(networkClientProvider)
        .get('/users/$userId/autofill-details');
    return response['additional_info'] as String? ?? '';
  }

  Future<void> saveAutofillDetails(String userId, String text) async {
    await ref
        .read(networkClientProvider)
        .patch('/users/$userId/autofill-details', {
      'additional_info': text.trim(),
    });
  }

  Future<void> uploadResume(String userId, String filePath) async {
    state = state.copyWith(isLoading: true);

    try {
      final response = await ref.read(networkClientProvider).uploadFile(
            '/users/$userId/resume',
            filePath,
            'file',
          );

      // Update resume path in current user
      final user = state.currentUser;
      if (user != null) {
        state = state.copyWith(
            currentUser: User(
          id: user.id,
          name: user.name,
          email: user.email,
          role: user.role,
          resume: response['resume_path'],
          fcmToken: user.fcmToken,
          createdAt: user.createdAt,
        ));
      }

      state = state.copyWith(isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      rethrow;
    }
  }

  Future<void> _registerToken(String userId) async {
    try {
      final token = ref.read(fcmTokenProvider)();
      if (token != null) {
        await ref
            .read(networkClientProvider)
            .post('/users/$userId/fcm-token', {'fcm_token': token});
      }
    } catch (_) {
      // Push notifications are optional and must not prevent login.
    }
  }

  Future<void> logout() async {
    state = const UserState();
    await clearStoredEmail();
  }

  void clearError() {
    state = state.copyWith();
  }
}
