import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/services/network_client.dart';
import 'package:hirelens/services/firebase_service.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/screens/index.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase
  try {
    await Firebase.initializeApp();
    print('[APP] Firebase initialized successfully');
  } catch (e) {
    print('[APP] Firebase initialization error: $e');
  }

  // Initialize Firebase Cloud Messaging
  try {
    await FirebaseService().initialize();
    print('[APP] Firebase Cloud Messaging initialized');
  } catch (e) {
    print('[APP] FCM initialization error: $e');
  }

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // Set app context for Firebase notifications
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && navigatorKey.currentContext != null) {
        FirebaseService().setAppContext(navigatorKey.currentContext!);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final networkClient = NetworkClient();

    return MultiProvider(
      providers: [
        Provider<NetworkClient>(create: (_) => networkClient),
        ChangeNotifierProvider(
          create: (_) => UserProvider(networkClient: networkClient),
        ),
        ChangeNotifierProvider(
          create: (_) => JobProvider(networkClient: networkClient),
        ),
        ChangeNotifierProvider(
          create: (_) => ExternalJobsProvider(networkClient: networkClient),
        ),
        ChangeNotifierProvider(
          create: (_) => InterviewProvider(networkClient: networkClient),
        ),
      ],
      child: MaterialApp(
        title: 'HireLens',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
          useMaterial3: true,
        ),
        navigatorKey: navigatorKey,
        home: const AuthChecker(),
        routes: {
          '/login': (context) => const LoginScreen(),
          '/home': (context) => const HomeScreen(),
        },
      ),
    );
  }
}

/// Checks if user is logged in on app start
class AuthChecker extends StatefulWidget {
  const AuthChecker({super.key});

  @override
  State<AuthChecker> createState() => _AuthCheckerState();
}

class _AuthCheckerState extends State<AuthChecker> {
  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    final userProvider = context.read<UserProvider>();
    
    // Initialize preferences and check for stored user
    await userProvider.initPreferences();
    
    // If user is logged in, navigate to home, otherwise stay at login
    if (mounted) {
      if (userProvider.isLoggedIn) {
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

