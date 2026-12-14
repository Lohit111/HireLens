import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';

class InterviewDetailsScreen extends StatefulWidget {
  final Interview interview;

  const InterviewDetailsScreen({
    required this.interview,
    super.key,
  });

  @override
  State<InterviewDetailsScreen> createState() => _InterviewDetailsScreenState();
}

class _InterviewDetailsScreenState extends State<InterviewDetailsScreen> {
  Job? _job;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadJobDetails();
  }

  Future<void> _loadJobDetails() async {
    try {
      final jobProvider = context.read<JobProvider>();
      final job = await jobProvider.getJob(widget.interview.jobId);
      setState(() {
        _job = job;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading job details: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Interview Details'),
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status Card
                  _buildStatusCard(),
                  const SizedBox(height: 24),

                  // Job Details Section
                  if (_job != null) ...[
                    Text(
                      'Job Details',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildJobCard(),
                    const SizedBox(height: 24),
                  ],

                  // Interview Metadata
                  Text(
                    'Interview Information',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildInfoCard(),
                  const SizedBox(height: 24),

                  // Conversation/Questions
                  if (widget.interview.conversation.isNotEmpty) ...[
                    Text(
                      'Questions & Answers',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildConversationCards(),
                    const SizedBox(height: 24),
                  ],

                  // Evaluation/Score
                  if (widget.interview.evaluation != null ||
                      widget.interview.score != null) ...[
                    Text(
                      'Evaluation Results',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildEvaluationCard(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildStatusCard() {
    final isCompleted = widget.interview.isProcessed;
    final statusColor = isCompleted ? Colors.green : Colors.orange;
    final statusIcon = isCompleted ? Icons.check_circle : Icons.pending;

    return Card(
      color: statusColor.shade50,
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(statusIcon, color: statusColor.shade700, size: 32),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isCompleted ? 'Interview Completed' : 'Interview In Progress',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: statusColor.shade700,
                    ),
                  ),
                  Text(
                    widget.interview.status.toUpperCase(),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: statusColor.shade600,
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

  Widget _buildJobCard() {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _job?.title ?? 'Job Title',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _job?.description ?? 'No description',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.grey[600],
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            if (_job?.rubric != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: ((_job!.rubric as Map)['required_topics'] as List?)
                        ?.map<Widget>((topic) {
                      return Chip(
                        label: Text(topic.toString()),
                        visualDensity: VisualDensity.compact,
                      );
                    }).toList() ??
                    [],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoRow('Interview ID', widget.interview.id.substring(0, 12)),
            const Divider(height: 16),
            _buildInfoRow(
              'Created',
              widget.interview.createdAt.toString().split('.')[0],
            ),
            const Divider(height: 16),
            _buildInfoRow(
              'Questions Answered',
              '${widget.interview.conversation.length}',
            ),
            const Divider(height: 16),
            _buildInfoRow(
              'Status',
              widget.interview.status.toUpperCase(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Colors.grey[600],
          ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildConversationCards() {
    return Column(
      children: List.generate(
        widget.interview.conversation.length,
        (index) {
          final item = widget.interview.conversation[index];
          final question = item['question'] ?? '';
          final answer = item['answer'] ?? '';
          final topic = item['topic'] ?? '';

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Question Number and Topic
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Question ${index + 1}',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        if (topic.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.purple.shade100,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              topic,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: Colors.purple.shade700,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Question
                    Text(
                      'Question:',
                      style:
                          Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: Colors.grey[600],
                              ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      question,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),

                    // Answer
                    Text(
                      'Your Answer:',
                      style:
                          Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: Colors.grey[600],
                              ),
                    ),
                    const SizedBox(height: 4),
                    if (answer.isNotEmpty)
                      Text(
                        answer,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.blue.shade700,
                        ),
                      )
                    else
                      Text(
                        'No answer provided',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey[500],
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEvaluationCard() {
    return Card(
      elevation: 1,
      color: Colors.green.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.interview.score != null) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Overall Score',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${(widget.interview.score!).toStringAsFixed(1)}%',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Colors.green.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            if (widget.interview.evaluation != null) ...[
              Text(
                'Detailed Evaluation',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[700],
                ),
              ),
              const SizedBox(height: 12),
              ..._buildEvaluationItems(),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildEvaluationItems() {
    final eval = widget.interview.evaluation!;
    final items = <Widget>[];

    // Handle different evaluation structures
    eval.forEach((key, value) {
      // Skip if it's just the numeric score
      if (key == 'score' || key == 'weighted_total') {
        return;
      }

      // Format the key to be more readable
      final displayKey = key
          .replaceAll('_', ' ')
          .split(' ')
          .map((word) => word[0].toUpperCase() + word.substring(1))
          .join(' ');

      // Format the value
      String displayValue = '';
      if (value is num) {
        displayValue = value.toStringAsFixed(2);
      } else if (value is String) {
        displayValue = value;
      } else if (value is List) {
        displayValue = value.join(', ');
      } else {
        displayValue = value.toString();
      }

      // Only add if value is not empty
      if (displayValue.isNotEmpty && displayValue != 'null') {
        items.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayKey,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    displayValue,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        );
      }
    });

    return items.isNotEmpty
        ? items
        : [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No evaluation details available',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey[500],
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ];
  }
}
