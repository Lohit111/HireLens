import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/screens/candidate/candidate_interviews_screen.dart';
import 'package:hirelens/screens/candidate/candidate_jobs_screen.dart';
import 'package:hirelens/screens/candidate/candidate_profile_screen.dart';
import 'package:hirelens/screens/candidate/external_jobs.dart';
import 'package:hirelens/screens/employer/employer_dashboard_screen.dart';
import 'package:hirelens/screens/employer/employer_profile_screen.dart';
import 'package:hirelens/services/firebase_service.dart';
import 'employer/employer_jobs_screen.dart';
import 'login_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final String? role;

  const HomeScreen({super.key, this.role});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _selectedTab = 0;
  bool? _pushNotificationsEnabled;

  @override
  void initState() {
    super.initState();
    _loadNotificationPreference();
  }

  Future<void> _loadNotificationPreference() async {
    final enabled = await FirebaseService().notificationsEnabled;
    if (mounted) setState(() => _pushNotificationsEnabled = enabled);
  }

  @override
  Widget build(BuildContext context) {
    final userData = ref.watch(userProvider);
    final user = userData.currentUser;

    if (user == null) {
      return const LoginScreen();
    }

    final actions = Column(
      children: [
        Card(
          child: SwitchListTile(
            title: const Text('Push Notifications'),
            subtitle: const Text('Receive job alerts and interview updates'),
            value: _pushNotificationsEnabled ?? true,
            onChanged:
                _pushNotificationsEnabled == null
                    ? null
                    : (value) async {
                      await FirebaseService().setNotificationsEnabled(value);
                      if (!mounted) return;
                      setState(() => _pushNotificationsEnabled = value);
                    },
          ),
        ),
        ListTile(
          title: const Text('Logout'),
          leading: const Icon(Icons.logout),
          textColor: Colors.red,
          iconColor: Colors.red,
          onTap: () {
            ref.read(userProvider.notifier).logout();
            Navigator.of(context).pushReplacementNamed('/login');
          },
        ),
      ],
    );

    final tabs =
        user.role == 'candidate'
            ? <(String, IconData, Widget)>[
              ('Jobs', Icons.work, CandidateJobsScreen(userId: user.id)),
              (
                'Interviews',
                Icons.assignment,
                CandidateInterviewsScreen(userId: user.id),
              ),
              ('Explore', Icons.public, const ExternalJobs()),
              (
                'Profile',
                Icons.person,
                CandidateProfileScreen(actions: actions),
              ),
            ]
            : <(String, IconData, Widget)>[
              ('Jobs', Icons.work, EmployerJobsScreen(employerId: user.id)),
              (
                'Dashboard',
                Icons.dashboard,
                EmployerDashboardScreen(employerId: user.id),
              ),
              (
                'Profile',
                Icons.person,
                EmployerProfileScreen(actions: actions),
              ),
            ];
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: KeyedSubtree(
          key: ValueKey(user.id),
          child: tabs[_selectedTab].$3,
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _selectedTab,
          onTap: (index) => setState(() => _selectedTab = index),
          type: BottomNavigationBarType.fixed,
          items: [
            for (final (label, icon, _) in tabs)
              BottomNavigationBarItem(icon: Icon(icon), label: label),
          ],
        ),
      ),
    );
  }
}
