import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/interview_provider.dart';
import 'package:hirelens/providers/job_provider.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/screens/candidate/candidate_job_details_screen.dart';

class CandidateJobsScreen extends ConsumerStatefulWidget {
  const CandidateJobsScreen({super.key});

  @override
  ConsumerState<CandidateJobsScreen> createState() =>
      _CandidateJobsScreenState();
}

class _CandidateJobsScreenState extends ConsumerState<CandidateJobsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  Future<void> _loadData() async {
    final userData = ref.read(userProvider);
    final user = userData.currentUser;

    if (user != null) {
      final interviewData = ref.read(interviewProvider.notifier);
      // Load candidate interviews to populate the list
      await interviewData.fetchCandidateInterviews(user.id.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final jobData = ref.watch(jobProvider);
    final interviewData = ref.watch(interviewProvider);
    final userData = ref.watch(userProvider);
    final user = userData.currentUser;

    if (jobData.jobs.isEmpty) {
      return const Center(child: Text('No jobs available\n\nCheck back soon'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: jobData.jobs.length,
      itemBuilder: (context, index) {
        final job = jobData.jobs[index];
        // Check if candidate has an interview for this job
        final hasInterview = interviewData.hasInterviewForJob(job.id);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade200, width: 1),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              title: Text(
                job.title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
                    ),
                    const SizedBox(height: 8),
                    if (hasInterview)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle,
                              size: 16,
                              color: Colors.green.shade700,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Interview Completed',
                              style: Theme.of(
                                context,
                              ).textTheme.labelSmall?.copyWith(
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.videocam,
                              size: 16,
                              color: Colors.blue.shade700,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Ready to Interview',
                              style: Theme.of(
                                context,
                              ).textTheme.labelSmall?.copyWith(
                                color: Colors.blue.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              trailing: const Icon(Icons.arrow_forward),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder:
                        (context) => CandidateJobDetailsScreen(
                          job: job,
                          candidateId: user!.id.toString(),
                        ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
