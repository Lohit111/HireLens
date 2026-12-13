import 'package:flutter/material.dart';
import 'package:hirelens/models/index.dart';

class InterviewDetailsScreen extends StatefulWidget {
  final Interview interview;

  const InterviewDetailsScreen({
    super.key,
    required this.interview,
  });

  @override
  State<InterviewDetailsScreen> createState() => _InterviewDetailsScreenState();
}

class _InterviewDetailsScreenState extends State<InterviewDetailsScreen> {
  late PageController _pageController;
  int _currentQuestionIndex = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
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
        title: const Text('Interview Details'),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Evaluation Summary (if available)
            if (widget.interview.evaluation != null)
              _buildEvaluationSummary(context),
            const Divider(),
            // Conversation Section
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                'Conversation (${widget.interview.conversation.length} questions)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (widget.interview.conversation.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: const Center(
                  child: Text('No conversation data available'),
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

  Widget _buildEvaluationSummary(BuildContext context) {
    final evaluation = widget.interview.evaluation;
    if (evaluation == null) return const SizedBox.shrink();

    final score = (evaluation['weighted_total'] as num?)?.toDouble() ?? 0.0;
    final summary = evaluation['summary'] as String? ?? '';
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
            'Evaluation',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12.0),
          // Score Card
          Card(
            color: Colors.blue[50],
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Overall Score',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    '${score.toStringAsFixed(1)}/100',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: Colors.blue,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12.0),
          // Summary
          if (summary.isNotEmpty) ...[
            Text(
              'Summary',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 4.0),
            Container(
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8.0),
              ),
              child: Text(
                summary,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12.0),
          ],
          // Feedback
          if (feedback.isNotEmpty) ...[
            Text(
              'Candidate Feedback',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 4.0),
            Container(
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(
                color: Colors.amber[50],
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: Colors.amber[200]!),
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
              'Strengths',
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
              'Areas for Improvement',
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
    final reasoning = question['reasoning'] as String?;
    final topicsCovered =
        (question['topics_covered'] as List?)?.cast<String>() ?? [];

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
            // Reasoning (if available)
            if (reasoning != null && reasoning.isNotEmpty) ...[
              const SizedBox(height: 8.0),
              Container(
                padding: const EdgeInsets.all(8.0),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(4.0),
                ),
                child: Text(
                  'Why: $reasoning',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: Colors.blue[800],
                      ),
                ),
              ),
            ],
            // Topics Covered
            if (topicsCovered.isNotEmpty) ...[
              const SizedBox(height: 8.0),
              Wrap(
                spacing: 4.0,
                children: topicsCovered
                    .map((topic) => Chip(
                          label: Text(topic),
                          visualDensity: VisualDensity.compact,
                        ))
                    .toList(),
              ),
            ],
            // Answer
            const SizedBox(height: 12.0),
            Text(
              'Answer:',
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
