import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/models/user.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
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
    final userData = ref.read(userProvider.notifier);

    if (_isRegistering) {
      // Register mode
      if (_nameController.text.isEmpty || _emailController.text.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('All fields required')));
        return;
      }

      try {
        await userData.registerUser(
          name: _nameController.text,
          email: _emailController.text,
          role: _selectedRole,
        );

        if (mounted) {
          _navigateByRole(ref.read(userProvider).currentUser!);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${ref.read(userProvider).error}')),
          );
        }
      }
    } else {
      // Login mode
      if (_emailController.text.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Email required')));
        return;
      }

      try {
        await userData.getUserByEmail(_emailController.text);

        if (mounted) {
          _navigateByRole(ref.read(userProvider).currentUser!);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${ref.read(userProvider).error}')),
          );
        }
      }
    }
  }

  void _navigateByRole(User user) {
    // Navigate to home screen based on role
    Navigator.of(
      context,
    ).pushReplacementNamed('/home', arguments: {'role': user.role});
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
                      value: 'candidate',
                      child: Text('Candidate'),
                    ),
                    DropdownMenuItem(
                      value: 'employer',
                      child: Text('Employer'),
                    ),
                  ],
                  onChanged: (value) {
                    setState(() => _selectedRole = value ?? 'candidate');
                  },
                ),
                const SizedBox(height: 24.0),
              ],
              Consumer(
                builder: (context, ref, _) {
                  final loading = ref.watch(
                    userProvider.select((user) => user.isLoading),
                  );
                  return SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: loading ? null : _handleSubmit,
                      child:
                          loading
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
