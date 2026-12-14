import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';

class InterviewScreen extends StatefulWidget {
  final String interviewId;
  final String jobId;

  const InterviewScreen({
    super.key,
    required this.interviewId,
    required this.jobId,
  });

  @override
  State<InterviewScreen> createState() => _InterviewScreenState();
}

class _InterviewScreenState extends State<InterviewScreen> {
  final _answerController = TextEditingController();
  bool _isAnswered = false;

  @override
  void initState() {
    super.initState();
    // Listen to text changes to trigger rebuild
    _answerController.addListener(() {
      setState(() {});
    });
    // Schedule question loading after frame is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadQuestion();
    });
  }

  void _loadQuestion() async {
    try {
      await context
          .read<InterviewProvider>()
          .getNextQuestion(widget.interviewId);
      if (mounted) {
        setState(() => _isAnswered = false);
        _answerController.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  void _submitAnswer() async {
    if (_answerController.text.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please provide an answer')),
        );
      }
      return;
    }

    final interviewProvider = context.read<InterviewProvider>();

    try {
      await interviewProvider.submitAnswer(
        widget.interviewId,
        _answerController.text,
      );

      await interviewProvider.getInterview(widget.interviewId);

      if (mounted) {
        setState(() => _isAnswered = true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  void _submitInterview() async {
    try {
      await context
          .read<InterviewProvider>()
          .submitInterview(widget.interviewId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Interview submitted for scoring')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Interview')),
      body: Consumer<InterviewProvider>(
        builder: (context, interviewProvider, _) {
          if (interviewProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          if (interviewProvider.currentQuestion == null) {
            return const Center(child: Text('Loading question...'));
          }

          final question = interviewProvider.currentQuestion!;

          return Padding(
            padding: const EdgeInsets.all(16.0),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Question ${question.questionNumber}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8.0),
                  Chip(
                    label: Text('${question.difficulty} - ${question.topic}'),
                  ),
                  const SizedBox(height: 8.0),
                  if (question.reasoning != null)
                    Text(
                      'Why: ${question.reasoning}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
                            color: Colors.grey[600],
                          ),
                    ),
                  const SizedBox(height: 16.0),
                  if (question.topicsCovered.isNotEmpty)
                    Wrap(
                      spacing: 8.0,
                      children: [
                        Text(
                          'Topics covered:',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        ...question.topicsCovered.map(
                          (topic) => Chip(
                            label: Text(topic),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 24.0),
                  Text(
                    question.question,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  if (question.feedback != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12.0),
                      child: Container(
                        padding: const EdgeInsets.all(12.0),
                        decoration: BoxDecoration(
                          color: Colors.blue[50],
                          borderRadius: BorderRadius.circular(8.0),
                          border: Border.all(color: Colors.blue[200]!),
                        ),
                        child: Text(
                          'Feedback: ${question.feedback}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                  const SizedBox(height: 32.0),
                  TextField(
                    controller: _answerController,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText: 'Your answer...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 24.0),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: !interviewProvider.isLoading
                              ? _isAnswered
                                  ? _submitInterview
                                  : _submitAnswer
                              : null,
                          child: Text(
                            _isAnswered ? 'Submit Interview' : 'Submit Answer',
                          ),
                        ),
                      ),
                      if (_isAnswered && !interviewProvider.isLoading) ...[
                        const SizedBox(width: 16.0),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              _loadQuestion();
                            },
                            child: const Text('Next Question'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
