import 'package:flutter/material.dart';
import 'package:hirelens/models/index.dart';

class CandidateInterviewDetailsScreen extends StatefulWidget {
  final Interview interview;

  const CandidateInterviewDetailsScreen({
    super.key,
    required this.interview,
  });

  @override
  State<CandidateInterviewDetailsScreen> createState() =>
      _CandidateInterviewDetailsScreenState();
}

class _CandidateInterviewDetailsScreenState
    extends State<CandidateInterviewDetailsScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Interview Results'),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Badge
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Chip(
                label: Text(widget.interview.status.toUpperCase()),
                backgroundColor: _getStatusColor(widget.interview.status),
              ),
            ),
            // Evaluation (if completed)
            if (widget.interview.isProcessed &&
                widget.interview.evaluation != null)
              _buildEvaluationSection(context)
            else if (widget.interview.isProcessing)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Card(
                  color: Colors.orange[50],
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      children: [
                        Icon(Icons.info, color: Colors.orange[700]),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Text(
                            'Your interview is being scored. Check back soon for results.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            // Conversation
            const Divider(),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                'Your Answers (${widget.interview.conversation.length} questions)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (widget.interview.conversation.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: const Center(
                  child: Text('No questions answered yet'),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: widget.interview.conversation.length,
                itemBuilder: (context, index) {
                  final question = widget.interview.conversation[index];
                  return _buildQuestionCard(context, question, index);
                },
              ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'processed':
        return Colors.green[100]!;
      case 'processing':
        return Colors.orange[100]!;
      case 'started':
        return Colors.blue[100]!;
      default:
        return Colors.grey[100]!;
    }
  }

  Widget _buildEvaluationSection(BuildContext context) {
    final evaluation = widget.interview.evaluation;
    if (evaluation == null) return const SizedBox.shrink();

    final score = (evaluation['weighted_total'] as num?)?.toDouble() ?? 0.0;
    final feedback = evaluation['feedback'] as String? ?? '';
    final strengths = (evaluation['strengths'] as List?)?.cast<String>() ?? [];
    final weaknesses =
        (evaluation['weaknesses'] as List?)?.cast<String>() ?? [];

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your Results',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12.0),
          // Score Card
          Card(
            color: Colors.green[50],
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Your Score',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    '${score.toStringAsFixed(1)}/100',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12.0),
          // Feedback
          if (feedback.isNotEmpty) ...[
            Text(
              'Feedback',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 4.0),
            Container(
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: Colors.blue[200]!),
              ),
              child: Text(
                feedback,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12.0),
          ],
          // Strengths
          if (strengths.isNotEmpty) ...[
            Text(
              'Your Strengths',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8.0),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: strengths
                  .map(
                    (strength) => Chip(
                      label: Text(strength),
                      backgroundColor: Colors.green[100],
                      labelStyle: const TextStyle(fontSize: 12),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 12.0),
          ],
          // Weaknesses
          if (weaknesses.isNotEmpty) ...[
            Text(
              'Areas to Improve',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8.0),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: weaknesses
                  .map(
                    (weakness) => Chip(
                      label: Text(weakness),
                      backgroundColor: Colors.red[100],
                      labelStyle: const TextStyle(fontSize: 12),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuestionCard(
    BuildContext context,
    Map<String, dynamic> question,
    int index,
  ) {
    final questionNumber = question['question_number'] as int?;
    final questionText = question['question'] as String?;
    final topic = question['topic'] as String?;
    final difficulty = question['difficulty'] as String?;
    final answer = question['answer'] as String?;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Question Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Q$questionNumber',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Chip(
                  label: Text('$difficulty - $topic'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8.0),
            // Question Text
            Text(
              questionText ?? '',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12.0),
            // Answer
            Text(
              'Your Answer:',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 4.0),
            Container(
              padding: const EdgeInsets.all(10.0),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Text(
                answer ?? 'No answer provided',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
