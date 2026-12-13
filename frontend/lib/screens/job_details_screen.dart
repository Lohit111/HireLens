import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';
import 'interview_details_screen.dart';
import 'candidate_profile_screen.dart';

class JobDetailsScreen extends StatefulWidget {
  final String jobId;

  const JobDetailsScreen({
    super.key,
    required this.jobId,
  });

  @override
  State<JobDetailsScreen> createState() => _JobDetailsScreenState();
}

class _JobDetailsScreenState extends State<JobDetailsScreen> {
  late Job _job;
  List<Interview>? _rankedInterviews;
  Map<String, User> _candidateCache = {};
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Schedule data loading after the frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadJobDetails();
    });
  }

  Future<void> _loadJobDetails() async {
    try {
      setState(() => _isLoading = true);

      // Get ranked interviews for this job
      await context.read<InterviewProvider>().getRankedInterviews(widget.jobId);
      _rankedInterviews = context.read<InterviewProvider>().rankedInterviews;

      // Get the job details from the job list
      final jobProvider = context.read<JobProvider>();
      _job =
          jobProvider.employerJobs.firstWhere((job) => job.id == widget.jobId);

      setState(() => _isLoading = false);
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<User?> _fetchCandidate(String candidateId) async {
    if (_candidateCache.containsKey(candidateId)) {
      return _candidateCache[candidateId];
    }

    try {
      // This would require a getUserById endpoint
      // For now, we'll just use the interview data
      return null;
    } catch (e) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Job Details'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Text('Error: $_error'),
                )
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Job Header
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _job.title,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 12.0),
                            Chip(
                              label:
                                  Text(_job.isActive ? 'Active' : 'Inactive'),
                              backgroundColor: _job.isActive
                                  ? Colors.green[100]
                                  : Colors.grey[300],
                            ),
                            const SizedBox(height: 16.0),
                            Text(
                              'Job Description',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8.0),
                            Text(
                              _job.description,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      // Candidates Section
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          'Candidates (${_rankedInterviews?.length ?? 0})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      if (_rankedInterviews == null ||
                          _rankedInterviews!.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: const Center(
                            child: Text(
                                'No candidates have completed interviews yet'),
                          ),
                        )
                      else
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _rankedInterviews!.length,
                          itemBuilder: (context, index) {
                            final interview = _rankedInterviews![index];
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16.0,
                                vertical: 8.0,
                              ),
                              child: ListTile(
                                title: Text(
                                  'Candidate ${index + 1}',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                subtitle: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Score: ${interview.score?.toStringAsFixed(1) ?? "N/A"}/100',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                    Text(
                                      interview.isProcessed
                                          ? 'Completed'
                                          : 'Processing',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: interview.isProcessed
                                                ? Colors.green
                                                : Colors.orange,
                                          ),
                                    ),
                                  ],
                                ),
                                trailing: const Icon(Icons.arrow_forward),
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          InterviewDetailsScreen(
                                        interview: interview,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
    );
  }
}
