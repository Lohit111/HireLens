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
        home: const HomeScreen(),
      ),
    );
  }
}
