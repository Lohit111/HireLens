import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';
import 'login_screen.dart';
import 'job_details_screen.dart';
import 'create_job_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // Schedule data loading after the frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  void _loadData() {
    final userProvider = context.read<UserProvider>();
    if (userProvider.isLoggedIn) {
      context.read<JobProvider>().fetchActiveJobs();

      // Fetch employer jobs if user is an employer
      if (userProvider.currentUser?.role == 'employer') {
        context
            .read<JobProvider>()
            .fetchEmployerJobs(userProvider.currentUser!.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HireLens'),
        actions: [
          Consumer<UserProvider>(
            builder: (context, userProvider, _) {
              return Padding(
                padding: const EdgeInsets.all(8.0),
                child: Center(
                  child: GestureDetector(
                    onTap: () {
                      userProvider.logout();
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (context) => const LoginScreen(),
                        ),
                      );
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.logout, color: Colors.white),
                        const SizedBox(width: 8.0),
                        Text(
                          userProvider.currentUser?.role.toUpperCase() ?? 'Guest',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Consumer2<UserProvider, JobProvider>(
        builder: (context, userProvider, jobProvider, _) {
          if (!userProvider.isLoggedIn) {
            return const LoginScreen();
          }

          if (userProvider.currentUser?.role == 'candidate') {
            return _buildCandidateView(context);
          } else {
            return _buildEmployerView(context);
          }
        },
      ),
    );
  }

  Widget _buildCandidateView(BuildContext context) {
    return Consumer<JobProvider>(
      builder: (context, jobProvider, _) {
        if (jobProvider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (jobProvider.error != null) {
          return Center(
            child: Text('Error: ${jobProvider.error}'),
          );
        }

        if (jobProvider.jobs.isEmpty) {
          return const Center(child: Text('No jobs available'));
        }

        return ListView.builder(
          itemCount: jobProvider.jobs.length,
          itemBuilder: (context, index) {
            final job = jobProvider.jobs[index];
            return Card(
              margin: const EdgeInsets.all(8.0),
              child: ListTile(
                title: Text(job.title),
                subtitle: Text(job.description),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () {
                  // Navigate to job details
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEmployerView(BuildContext context) {
    return Consumer<JobProvider>(
      builder: (context, jobProvider, _) {
        if (jobProvider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const CreateJobScreen(),
                    ),
                  );
                },
                child: const Text('Create Job'),
              ),
            ),
            Expanded(
              child: jobProvider.employerJobs.isEmpty
                  ? const Center(child: Text('No jobs created'))
                  : ListView.builder(
                      itemCount: jobProvider.employerJobs.length,
                      itemBuilder: (context, index) {
                        final job = jobProvider.employerJobs[index];
                        return Card(
                          margin: const EdgeInsets.all(8.0),
                          child: ListTile(
                            title: Text(job.title),
                            // subtitle: Text(job.description),
                            trailing: const Icon(Icons.arrow_forward),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) =>
                                      JobDetailsScreen(jobId: job.id),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
