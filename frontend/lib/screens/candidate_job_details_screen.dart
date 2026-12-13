import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';
import 'interview_screen.dart';

class CandidateJobDetailsScreen extends StatefulWidget {
  final Job job;

  const CandidateJobDetailsScreen({
    super.key,
    required this.job,
  });

  @override
  State<CandidateJobDetailsScreen> createState() =>
      _CandidateJobDetailsScreenState();
}

class _CandidateJobDetailsScreenState extends State<CandidateJobDetailsScreen> {
  bool _isStarting = false;
  String? _error;

  Future<void> _startInterview() async {
    setState(() => _isStarting = true);

    try {
      final userProvider = context.read<UserProvider>();
      final candidateId = userProvider.currentUser?.id;

      if (candidateId == null) {
        setState(() => _error = 'User not logged in');
        return;
      }

      await context.read<InterviewProvider>().startInterview(
            candidateId: candidateId,
            jobId: widget.job.id,
          );

      if (mounted) {
        final interview = context.read<InterviewProvider>().currentInterview;
        if (interview != null) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (context) => InterviewScreen(
                interviewId: interview.id,
                jobId: widget.job.id,
              ),
            ),
          );
        }
      }
    } catch (e) {
      setState(() => _error = e.toString());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isStarting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rubric = widget.job.rubric as Map<String, dynamic>? ?? {};
    final criteria =
        (rubric['criteria'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final requiredTopics =
        (rubric['required_topics'] as List?)?.cast<String>() ?? [];
    final maxQuestions = (rubric['max_questions'] as int?) ?? 5;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Job Details'),
      ),
      body: SingleChildScrollView(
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
                    widget.job.title,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12.0),
                  Chip(
                    label: Text(widget.job.isActive ? 'Active' : 'Inactive'),
                    backgroundColor: widget.job.isActive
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
                    widget.job.description,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const Divider(),
            // Interview Details
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Interview Format',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12.0),
                  Card(
                    color: Colors.blue[50],
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Questions',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              Text(
                                '$maxQuestions',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8.0),
                          Text(
                            'You will be asked $maxQuestions adaptive questions about the required topics. The interview typically takes 20-30 minutes.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Required Topics
            if (requiredTopics.isNotEmpty) ...[
              const Divider(),
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Required Topics',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8.0),
                    Wrap(
                      spacing: 8.0,
                      runSpacing: 8.0,
                      children: requiredTopics
                          .map(
                            (topic) => Chip(
                              label: Text(topic),
                              backgroundColor: Colors.orange[100],
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ],
            // Evaluation Criteria
            if (criteria.isNotEmpty) ...[
              const Divider(),
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Evaluation Criteria',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8.0),
                    ...criteria.map((criterion) {
                      final name = criterion['name'] as String? ?? 'Unknown';
                      final maxScore =
                          (criterion['max_score'] as num?)?.toDouble() ?? 0.0;
                      final weight =
                          (criterion['weight'] as num?)?.toDouble() ?? 0.0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            Text(
                              'Max: $maxScore (${(weight * 100).toStringAsFixed(0)}%)',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: Colors.grey),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20.0),
          ],
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ElevatedButton(
          onPressed: _isStarting ? null : _startInterview,
          child: _isStarting
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12.0),
                  child: Text('Start Interview'),
                ),
        ),
      ),
    );
  }
}
