import 'package:hirelens/models/interview.dart';
import 'package:hirelens/models/job.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/interview_provider.dart';
import 'package:hirelens/providers/job_provider.dart';
import 'package:hirelens/screens/candidate/candidate_job_details_screen.dart';

class CandidateJobsScreen extends ConsumerStatefulWidget {
  final String userId;
  const CandidateJobsScreen({required this.userId, super.key});
  @override
  ConsumerState<CandidateJobsScreen> createState() =>
      _CandidateJobsScreenState();
}

class _CandidateJobsScreenState extends ConsumerState<CandidateJobsScreen> {
  late Future<(List<Job>, List<Interview>)> _request = _load();

  Future<(List<Job>, List<Interview>)> _load() =>
      (
        ref.read(jobProvider).fetchActiveJobs(),
        ref.read(interviewProvider).fetchCandidateInterviews(widget.userId),
      ).wait;

  void _reload() {
    if (!mounted) return;
    setState(() {
      _request = _load();
    });
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(List<Job>, List<Interview>)>(
        future: _request,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Could not load data. Retry'),
              ),
            );
          }

          final data = snapshot.requireData;

          final (jobs, interviews) = data;
          // Candidate interviews are returned newest first.
          final latestByJob = <String, Interview>{};
          for (final interview in interviews) {
            latestByJob.putIfAbsent(interview.jobId, () => interview);
          }
          if (jobs.isEmpty) {
            return const Center(
              child: Text('No jobs available\n\nCheck back soon'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: jobs.length,
            itemBuilder: (context, index) {
              final job = jobs[index];
              // Check if candidate has an interview for this job
              final interview = latestByJob[job.id];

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
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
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
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: Colors.grey[600]),
                          ),
                          const SizedBox(height: 8),
                          if (interview != null)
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
                                    interview.jobStatusLabel,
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
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (context) => CandidateJobDetailsScreen(
                                job: job,
                                candidateId: widget.userId,
                                interview: interview,
                              ),
                        ),
                      );
                      _reload();
                    },
                  ),
                ),
              );
            },
          );
        },
      );
}
