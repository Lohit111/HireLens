import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/services/network_client.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/screens/index.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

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
        home: const HomeScreen(),
      ),
    );
  }
}
