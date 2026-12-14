import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/services/firebase_service.dart';
import 'package:hirelens/models/user.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  String _selectedRole = 'candidate';
  bool _isRegistering = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _handleSubmit() async {
    final userProvider = context.read<UserProvider>();
    final firebaseService = FirebaseService();

    if (_isRegistering) {
      // Register mode
      if (_nameController.text.isEmpty || _emailController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All fields required')),
        );
        return;
      }

      try {
        await userProvider.registerUser(
          name: _nameController.text,
          email: _emailController.text,
          role: _selectedRole,
        );

        if (mounted) {
          // Register FCM token with backend
          final userId = userProvider.currentUser?.id;
          if (userId != null) {
            print('[LOGIN] Registering FCM token for user: $userId');
            await firebaseService.registerTokenWithBackend(userId.toString());
          }

          // Navigate based on role
          _navigateByRole(userProvider.currentUser!);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${userProvider.error}')),
          );
        }
      }
    } else {
      // Login mode
      if (_emailController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Email required')),
        );
        return;
      }

      try {
        await userProvider.getUserByEmail(_emailController.text);

        if (mounted) {
          // Register FCM token with backend after login
          final userId = userProvider.currentUser?.id;
          if (userId != null) {
            print('[LOGIN] Registering FCM token for user: $userId');
            await firebaseService.registerTokenWithBackend(userId.toString());
          }

          // Navigate based on role
          _navigateByRole(userProvider.currentUser!);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${userProvider.error}')),
          );
        }
      }
    }
  }

  void _navigateByRole(User user) {
    // Navigate to home screen based on role
    Navigator.of(context).pushReplacementNamed(
      '/home',
      arguments: {'role': user.role},
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('HireLens')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _isRegistering ? 'Register' : 'Login',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 32.0),
              if (_isRegistering) ...[
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    hintText: 'Full Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16.0),
              ],
              TextField(
                controller: _emailController,
                decoration: const InputDecoration(
                  hintText: 'Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16.0),
              if (_isRegistering) ...[
                DropdownButtonFormField<String>(
                  initialValue: _selectedRole,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Role',
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'candidate', child: Text('Candidate')),
                    DropdownMenuItem(
                        value: 'employer', child: Text('Employer')),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedRole = value ?? 'candidate');
                  },
                ),
                const SizedBox(height: 24.0),
              ],
              Consumer<UserProvider>(
                builder: (context, userProvider, _) {
                  return SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: userProvider.isLoading ? null : _handleSubmit,
                      child: userProvider.isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : Text(_isRegistering ? 'Register' : 'Login'),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16.0),
              GestureDetector(
                onTap: () => setState(() => _isRegistering = !_isRegistering),
                child: Text(
                  _isRegistering
                      ? 'Already have account? Login'
                      : 'No account? Register',
                  style: TextStyle(
                    color: Theme.of(context).primaryColor,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
