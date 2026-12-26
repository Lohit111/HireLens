import 'package:hirelens/models/interview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/models/job.dart';
import 'package:hirelens/providers/interview_provider.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/screens/candidate/interview_screen.dart';

extension InterviewJobStatus on Interview {
  String get jobStatusLabel => switch (status) {
    'started' => 'Interview Started',
    'processing' => 'Interview Processing',
    'processed' => 'Interview Completed',
    _ => status,
  };
}

class CandidateJobDetailsScreen extends ConsumerStatefulWidget {
  final Job job;
  final Interview? interview;
  final String candidateId;

  const CandidateJobDetailsScreen({
    required this.job,
    required this.interview,
    required this.candidateId,
    super.key,
  });

  @override
  ConsumerState<CandidateJobDetailsScreen> createState() =>
      _CandidateJobDetailsScreenState();
}

class _CandidateJobDetailsScreenState
    extends ConsumerState<CandidateJobDetailsScreen> {
  bool _starting = false;
  Future<void> _startInterview() async {
    final userData = ref.read(userProvider);
    final user = userData.currentUser;

    if (user?.resume == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please upload your resume first in the Profile tab'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Ready to start?'),
            content: const Text(
              'If you leave before finishing, the interview will end and you will not be able to resume it.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Start now'),
              ),
            ],
          ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _starting = true);
    try {
      final interviewData = ref.read(interviewProvider);
      final interview = await interviewData.startInterview(
        candidateId: widget.candidateId,
        jobId: widget.job.id,
      );

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => InterviewScreen(interviewId: interview.id),
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _starting = false);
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
    final hasInterview = widget.interview != null;
    final job = widget.job;
    final rubric = job.rubric as Map<String, dynamic>? ?? {};

    return Scaffold(
      appBar: AppBar(title: const Text('Job Details'), elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Job Title
            Text(
              job.title,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            // Job ID
            Text(
              'Job ID: ${job.id.toString().substring(0, 8)}...',
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 24),

            // Description Section
            Text(
              'Description',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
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
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              ..._buildRubricInfo(context, rubric),
              const SizedBox(height: 24),
            ],

            // Interview Status Section
            _buildInterviewStatusCard(context, hasInterview, _starting),
            const SizedBox(height: 24),

            // Start Interview Button
            if (!hasInterview)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _starting ? null : _startInterview,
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
                  label: Text(widget.interview!.jobStatusLabel),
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
    if (rubric['required_topics'] != null &&
        (rubric['required_topics'] as List).isNotEmpty) {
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
                }),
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
                            style: Theme.of(
                              context,
                            ).textTheme.labelSmall?.copyWith(
                              color: Colors.blue.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      );
    }

    // Max Questions
    final count = rubric['max_questions'] ?? 5;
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
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.shade100,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  count == 1 ? '1 question' : '$count questions',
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

    return widgets;
  }

  Widget _buildInterviewStatusCard(
    BuildContext context,
    bool hasInterview,
    bool loading,
  ) {
    if (loading) {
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
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }

    if (hasInterview) {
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
                      widget.interview!.jobStatusLabel,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Colors.green.shade700,
                      ),
                    ),
                    Text(
                      'See the Interviews tab for details.',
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
