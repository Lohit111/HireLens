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
    _loadQuestion();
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
                const SizedBox(height: 24.0),
                Text(
                  question.question,
                  style: Theme.of(context).textTheme.bodyLarge,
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
                        onPressed:
                            _isAnswered && !interviewProvider.isLoading
                                ? () {
                                    _loadQuestion();
                                  }
                                : null,
                        child: const Text('Next Question'),
                      ),
                    ),
                    const SizedBox(width: 16.0),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isAnswered && !interviewProvider.isLoading
                            ? _submitInterview
                            : _answerController.text.isNotEmpty &&
                                    !interviewProvider.isLoading
                                ? _submitAnswer
                                : null,
                        child: Text(_isAnswered ? 'Submit Interview' : 'Submit Answer'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
