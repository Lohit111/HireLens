import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/models/index.dart';
import 'candidate_job_details_screen.dart';
import 'candidate_interview_details_screen.dart';

class CandidateHomeScreen extends StatefulWidget {
  const CandidateHomeScreen({super.key});

  @override
  State<CandidateHomeScreen> createState() => _CandidateHomeScreenState();
}

class _CandidateHomeScreenState extends State<CandidateHomeScreen> {
  late PageController _pageController;
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    // Load data after frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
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
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Opportunities'),
        bottom: TabBar(
          controller: _pageController,
          onTap: (index) {
            setState(() => _currentTabIndex = index);
          },
          tabs: const [
            Tab(text: 'Available Jobs'),
            Tab(text: 'My Interviews'),
          ],
        ),
      ),
      body: PageView(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() => _currentTabIndex = index);
        },
        children: [
          _buildJobsTab(context),
          _buildInterviewsTab(context),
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
}
