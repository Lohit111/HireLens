import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/screens/candidate/index.dart' as candidate_screens;

class CandidateJobDetailsScreen extends StatefulWidget {
  final Job job;
  final String candidateId;

  const CandidateJobDetailsScreen({
    required this.job,
    required this.candidateId,
    super.key,
  });

  @override
  State<CandidateJobDetailsScreen> createState() =>
      _CandidateJobDetailsScreenState();
}

class _CandidateJobDetailsScreenState extends State<CandidateJobDetailsScreen> {
  Interview? _existingInterview;
  bool _loadingInterview = false;

  @override
  void initState() {
    super.initState();
    _loadExistingInterview();
  }

  Future<void> _loadExistingInterview() async {
    final interviewProvider = context.read<InterviewProvider>();
    // Check if interview already exists in the loaded interviews list
    final hasInterview = interviewProvider.hasInterviewForJob(widget.job.id);
    setState(() {
      _existingInterview = hasInterview ? Interview(
        id: 'completed',
        candidateId: widget.candidateId,
        jobId: widget.job.id,
        conversation: [],
        status: 'completed',
        createdAt: DateTime.now(),
      ) : null;
      _loadingInterview = false;
    });
  }

  Future<void> _startInterview() async {
    final userProvider = context.read<UserProvider>();
    final user = userProvider.currentUser;

    if (user?.resume == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please upload your resume first in the Profile tab'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    try {
      final interviewProvider = context.read<InterviewProvider>();
      await interviewProvider.startInterview(
        candidateId: widget.candidateId,
        jobId: widget.job.id,
      );

      if (mounted) {
        // Navigate to interview screen
        final interviewId = interviewProvider.currentInterview?.id;
        if (interviewId != null) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (context) => candidate_screens.InterviewScreen(
                interviewId: interviewId.toString(),
              ),
            ),
          );
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error starting interview: $e'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final rubric = job.rubric as Map<String, dynamic>? ?? {};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Job Details'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Job Title
            Text(
              job.title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            
            // Job ID
            Text(
              'Job ID: ${job.id.toString().substring(0, 8)}...',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 24),

            // Description Section
            Text(
              'Description',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              job.description,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),

            // Requirements Section
            if (rubric.isNotEmpty) ...[
              Text(
                'Requirements',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ..._buildRubricInfo(context, rubric),
              const SizedBox(height: 24),
            ],

            // Interview Status Section
            _buildInterviewStatusCard(context),
            const SizedBox(height: 24),

            // Start Interview Button
            if (_existingInterview == null)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _loadingInterview ? null : _startInterview,
                  icon: const Icon(Icons.videocam),
                  label: const Text('Start Interview'),
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Interview Completed'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRubricInfo(
    BuildContext context,
    Map<String, dynamic> rubric,
  ) {
    final widgets = <Widget>[];

    // Required Topics
    if (rubric['required_topics'] != null && (rubric['required_topics'] as List).isNotEmpty) {
      widgets.add(
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Topics to Cover',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ...(rubric['required_topics'] as List).map((topic) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $topic',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  );
                }).toList(),
              ],
            ),
          ),
        ),
      );
    }

    // Evaluation Criteria
    if (rubric['criteria'] != null && (rubric['criteria'] as List).isNotEmpty) {
      widgets.add(
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Evaluation Criteria',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ...(rubric['criteria'] as List).map((criterion) {
                  final name = criterion['name'] ?? 'Criterion';
                  final weight = criterion['weight'] * 100 ?? 0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          name,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '$weight%',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Colors.blue.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ],
            ),
          ),
        ),
      );
    }

    // Max Questions
    if (rubric['max_questions'] != null) {
      widgets.add(
        Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Number of Questions',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade100,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${rubric['max_questions']} questions',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Colors.orange.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  Widget _buildInterviewStatusCard(BuildContext context) {
    if (_loadingInterview) {
      return Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Text(
                'Checking interview status...',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_existingInterview != null) {
      return Card(
        margin: const EdgeInsets.only(bottom: 16),
        color: Colors.green.shade50,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green.shade700),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Interview Completed',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Colors.green.shade700,
                      ),
                    ),
                    Text(
                      'You have already completed an interview for this job.',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.green.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
