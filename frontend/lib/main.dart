import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/services/firebase_service.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/screens/home_screen.dart';
import 'package:hirelens/screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  try {
    await Firebase.initializeApp();
    debugPrint('[APP] Firebase initialized successfully');
  } catch (e) {
    debugPrint('[APP] Firebase initialization error: $e');
  }

  // Initialize Firebase Cloud Messaging
  try {
    await FirebaseService().initialize();
    debugPrint('[APP] Firebase Cloud Messaging initialized');
  } catch (e) {
    debugPrint('[APP] FCM initialization error: $e');
  }

  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HireLens',
      debugShowCheckedModeBanner: false,
      builder:
          (context, child) =>
              ColoredBox(color: Colors.white, child: SafeArea(child: child!)),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const AuthChecker(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/home': (context) => const HomeScreen(),
      },
    );
  }
}

/// Checks if user is logged in on app start
class AuthChecker extends ConsumerStatefulWidget {
  const AuthChecker({super.key});

  @override
  ConsumerState<AuthChecker> createState() => _AuthCheckerState();
}

class _AuthCheckerState extends ConsumerState<AuthChecker> {
  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    final userData = ref.read(userProvider.notifier);

    // Initialize preferences and check for stored user
    await userData.initPreferences();

    // If user is logged in, navigate to home, otherwise stay at login
    if (mounted) {
      if (ref.read(userProvider).isLoggedIn) {
        Navigator.of(context).pushReplacementNamed('/home');
      } else {
        Navigator.of(context).pushReplacementNamed('/login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              'Loading HireLens...',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
