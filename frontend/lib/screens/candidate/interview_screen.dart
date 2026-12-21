import 'package:hirelens/models/interview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/interview_provider.dart';

class InterviewScreen extends ConsumerStatefulWidget {
  final String interviewId;

  const InterviewScreen({required this.interviewId, super.key});

  @override
  ConsumerState<InterviewScreen> createState() => _InterviewScreenState();
}

class _InterviewScreenState extends ConsumerState<InterviewScreen> {
  late TextEditingController _answerController;
  Question? _currentQuestion;
  bool _loadingQuestion = false;

  bool _finalAnswerSaved = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _answerController = TextEditingController();
    _loadNextQuestion();
  }

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _loadNextQuestion() async {
    setState(() => _loadingQuestion = true);

    try {
      final interviewData = ref.read(interviewProvider);
      final question = await interviewData.getNextQuestion(widget.interviewId);
      if (!mounted) return;
      setState(() {
        _currentQuestion = question;
        _answerController.clear();
        _loadingQuestion = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _currentQuestion = null;
        _loadingQuestion = false;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error loading question: $e')));
    }
  }

  Future<void> _submitAnswer() async {
    if (_answerController.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please provide an answer')));
      return;
    }

    setState(() => _loadingQuestion = true);

    try {
      final interviewData = ref.read(interviewProvider);
      final hasNext = await interviewData.submitAnswer(
        widget.interviewId,
        _answerController.text.trim(),
      );
      if (!mounted) return;
      if (hasNext) {
        await _loadNextQuestion();
      } else {
        _finalAnswerSaved = true;
        await _submitInterview();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingQuestion = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error submitting answer: $e')));
      }
    }
  }

  Future<void> _submitInterview() async {
    setState(() => _loadingQuestion = true);

    try {
      final interviewData = ref.read(interviewProvider);
      await interviewData.submitInterview(widget.interviewId);

      if (mounted) {
        setState(() {
          _submitted = true;
          _loadingQuestion = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Interview submitted successfully!'),
            duration: Duration(seconds: 2),
          ),
        );

        // Navigate back after a brief delay
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingQuestion = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting interview: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_submitted) {
      return Scaffold(
        appBar: AppBar(title: const Text('Interview')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.check_circle, size: 80, color: Colors.green.shade600),
              const SizedBox(height: 16),
              Text(
                'Interview Submitted',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Thank you for completing the interview!',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_loadingQuestion && _currentQuestion == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Interview')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_currentQuestion == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Interview')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error, size: 64, color: Colors.red.shade300),
              const SizedBox(height: 16),
              Text(
                'Error Loading Question',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _loadNextQuestion,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final question = _currentQuestion!;
    final isLast = question.questionNumber == question.maxQuestions;
    return Scaffold(
      appBar: AppBar(title: const Text('Interview'), elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Progress indicator
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Question ${question.questionNumber} of ${question.maxQuestions}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Colors.grey[600],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        question.difficulty,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Colors.blue.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: question.questionNumber / question.maxQuestions,
                    minHeight: 6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Topic badge
            if (question.topic.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Topic: ${question.topic}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Colors.purple.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),

            // Question
            Text(
              'Question',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  question.question,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(height: 1.6),
                ),
              ),
            ),
            const SizedBox(height: 24),

            if (question.feedback?.trim().isNotEmpty == true) ...[
              Text('Feedback', style: Theme.of(context).textTheme.titleSmall),
              Text(question.feedback!),
              const SizedBox(height: 16),
            ],
            if (question.topicsCovered.isNotEmpty ||
                question.reasoning?.trim().isNotEmpty == true)
              ExpansionTile(
                key: ValueKey(question.questionNumber),
                title: const Text('Question details'),
                tilePadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (question.topicsCovered.isNotEmpty)
                    Text(
                      'Topics covered: ${question.topicsCovered.join(', ')}',
                    ),
                  if (question.reasoning?.trim().isNotEmpty == true)
                    Text('Why this question: ${question.reasoning}'),
                ],
              ),
            const SizedBox(height: 12),
            // Answer input
            Text(
              'Your Answer',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _answerController,
              minLines: 5,
              maxLines: 10,
              enabled: !_loadingQuestion && !_finalAnswerSaved,
              decoration: InputDecoration(
                hintText: 'Type your answer here...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                filled: true,
                fillColor: Colors.grey.shade50,
              ),
            ),
            const SizedBox(height: 24),

            // Submit button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed:
                    _loadingQuestion
                        ? null
                        : _finalAnswerSaved
                        ? _submitInterview
                        : _submitAnswer,
                icon:
                    _loadingQuestion
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.send),
                label: Text(
                  _loadingQuestion
                      ? 'Submitting...'
                      : _finalAnswerSaved
                      ? 'Retry Submission'
                      : isLast
                      ? 'Submit Interview'
                      : 'Answer',
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Info message
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                border: Border.all(color: Colors.blue.shade200),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info, color: Colors.blue.shade700, size: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Answer thoughtfully. Your response will be evaluated.',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.blue.shade700,
                      ),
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
}
