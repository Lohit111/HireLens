import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/models/index.dart';
import 'candidate_job_details_screen.dart';
import 'candidate_interview_details_screen.dart';
import 'resume_upload_screen.dart';

class CandidateHomeScreen extends StatefulWidget {
  const CandidateHomeScreen({super.key});

  @override
  State<CandidateHomeScreen> createState() => _CandidateHomeScreenState();
}

class _CandidateHomeScreenState extends State<CandidateHomeScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      setState(() => _currentTabIndex = _tabController.index);
    });
    // Load data after frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _loadData() {
    final userProvider = context.read<UserProvider>();
    if (userProvider.isLoggedIn && userProvider.currentUser != null) {
      // Fetch available jobs
      context.read<JobProvider>().fetchActiveJobs();
      // Fetch candidate's interviews
      context
          .read<InterviewProvider>()
          .fetchCandidateInterviews(userProvider.currentUser!.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Opportunities'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Available Jobs'),
            Tab(text: 'My Interviews'),
            Tab(text: 'Profile'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildJobsTab(context),
          _buildInterviewsTab(context),
          _buildProfileTab(context),
        ],
      ),
    );
  }

  Widget _buildJobsTab(BuildContext context) {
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
          return const Center(
            child: Text('No jobs available at the moment'),
          );
        }

        return ListView.builder(
          itemCount: jobProvider.jobs.length,
          itemBuilder: (context, index) {
            final job = jobProvider.jobs[index];
            return Card(
              margin: const EdgeInsets.all(8.0),
              child: ListTile(
                title: Text(job.title),
                subtitle: Text(
                  job.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => CandidateJobDetailsScreen(job: job),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildInterviewsTab(BuildContext context) {
    return Consumer<InterviewProvider>(
      builder: (context, interviewProvider, _) {
        if (interviewProvider.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (interviewProvider.error != null) {
          return Center(
            child: Text('Error: ${interviewProvider.error}'),
          );
        }

        if (interviewProvider.candidateInterviews.isEmpty) {
          return const Center(
            child: Text('No interviews yet'),
          );
        }

        return ListView.builder(
          itemCount: interviewProvider.candidateInterviews.length,
          itemBuilder: (context, index) {
            final interview = interviewProvider.candidateInterviews[index];
            return Card(
              margin: const EdgeInsets.all(8.0),
              child: ListTile(
                title: Text('Interview #${index + 1}'),
                subtitle: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      interview.isProcessed
                          ? 'Score: ${interview.score?.toStringAsFixed(1) ?? "N/A"}/100'
                          : 'Status: ${interview.status}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => CandidateInterviewDetailsScreen(
                        interview: interview,
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildProfileTab(BuildContext context) {
    return Consumer<UserProvider>(
      builder: (context, userProvider, _) {
        final user = userProvider.currentUser;
        if (user == null) {
          return const Center(child: Text('No user data'));
        }

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile info card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Profile Information',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 16.0),
                      _buildInfoRow('Name', user.name),
                      const SizedBox(height: 12.0),
                      _buildInfoRow('Email', user.email),
                      const SizedBox(height: 12.0),
                      _buildInfoRow('Role', user.role.toUpperCase()),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20.0),
              // Resume section
              Text(
                'Resume',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8.0),
              if (user.resume != null && user.resume!.isNotEmpty)
                Card(
                  color: Colors.green[50],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.check_circle, color: Colors.green[600]),
                            const SizedBox(width: 12.0),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Resume uploaded',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall,
                                  ),
                                  const SizedBox(height: 4.0),
                                  Text(
                                    user.resume!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: Colors.grey[600]),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12.0),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () async {
                              final result =
                                  await Navigator.of(context).push<bool>(
                                MaterialPageRoute(
                                  builder: (context) => ResumeUploadScreen(
                                    userId: user.id,
                                    candidateName: user.name,
                                  ),
                                ),
                              );
                              if (result == true && mounted) {
                                // Refresh user data
                                await context
                                    .read<UserProvider>()
                                    .getUserByEmail(user.email);
                              }
                            },
                            child: const Text('Update Resume'),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Card(
                  color: Colors.orange[50],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.warning, color: Colors.orange[600]),
                            const SizedBox(width: 12.0),
                            Expanded(
                              child: Text(
                                'No resume uploaded',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12.0),
                        Text(
                          'Upload your resume to increase visibility to employers',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12.0),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              final result =
                                  await Navigator.of(context).push<bool>(
                                MaterialPageRoute(
                                  builder: (context) => ResumeUploadScreen(
                                    userId: user.id,
                                    candidateName: user.name,
                                  ),
                                ),
                              );
                              if (result == true && mounted) {
                                // Refresh user data
                                await context
                                    .read<UserProvider>()
                                    .getUserByEmail(user.email);
                              }
                            },
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Upload Resume'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.grey[600],
              ),
        ),
        Flexible(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    );
  }
}
