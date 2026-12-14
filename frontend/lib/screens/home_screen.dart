import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/screens/candidate/index.dart' as candidate_screens;
import 'package:hirelens/screens/employer/index.dart' as employer_screens;
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  final String? role;

  const HomeScreen({super.key, this.role});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedTab = 0;
  bool _pushNotificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    // Schedule data loading after the frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInitialData();
    });
  }

  void _loadInitialData() {
    final userProvider = context.read<UserProvider>();
    final user = userProvider.currentUser;
    
    if (user != null) {
      final role = user.role;
      
      if (role == 'candidate') {
        // Load candidate data
        final jobProvider = context.read<JobProvider>();
        final interviewProvider = context.read<InterviewProvider>();
        
        jobProvider.fetchActiveJobs();
        interviewProvider.fetchCandidateInterviews(user.id.toString());
      } else {
        // Load employer data - removed employer jobs screen
        // Jobs are accessed from dashboard now
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.currentUser;

    if (user == null) {
      return const LoginScreen();
    }

    final role = user.role;

    return WillPopScope(
      onWillPop: () async => false, // Prevent going back to login
      child: Scaffold(
        appBar: AppBar(
          title: const Text('HireLens'),
          centerTitle: true,
          elevation: 0,
          automaticallyImplyLeading: false, // Hide back button
        ),
        body: _buildContent(user, role),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _selectedTab,
          onTap: (index) => setState(() => _selectedTab = index),
          type: BottomNavigationBarType.fixed,
          items: role == 'candidate'
              ? [
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.person),
                    label: 'Profile',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.work),
                    label: 'Jobs',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.public),
                    label: 'External',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.assignment),
                    label: 'Interviews',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.settings),
                    label: 'Settings',
                  ),
                ]
              : [
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.person),
                    label: 'Profile',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.dashboard),
                    label: 'Dashboard',
                  ),
                  const BottomNavigationBarItem(
                    icon: Icon(Icons.settings),
                    label: 'Settings',
                  ),
                ],
        ),
      ),
    );
  }

  Widget _buildContent(dynamic user, String role) {
    if (role == 'candidate') {
      return [
        const candidate_screens.CandidateProfileScreen(),
        const candidate_screens.CandidateJobsScreen(),
        const candidate_screens.ExternalJobs(),
        candidate_screens.CandidateInterviewsScreen(userId: user.id.toString()),
        _buildSettingsTab(),
      ][_selectedTab];
    } else {
      return [
        const employer_screens.EmployerProfileScreen(),
        employer_screens.EmployerDashboardScreen(employerId: user.id.toString()),
        _buildSettingsTab(),
      ][_selectedTab];
    }
  }

  Widget _buildSettingsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Settings',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 24),
          Text(
            'Notifications',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              title: const Text('Push Notifications'),
              subtitle: const Text('Receive job alerts and interview updates'),
              trailing: Switch(
                value: _pushNotificationsEnabled,
                onChanged: (value) {
                  setState(() => _pushNotificationsEnabled = value);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        value
                            ? 'Push notifications enabled'
                            : 'Push notifications disabled',
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 8),
          ListTile(
            title: const Text('Logout'),
            leading: const Icon(Icons.logout),
            textColor: Colors.red,
            iconColor: Colors.red,
            onTap: () {
              context.read<UserProvider>().logout();
              Navigator.of(context).pushReplacementNamed('/login');
            },
          ),
        ],
      ),
    );
  }
}
