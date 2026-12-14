import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';

class InterviewScreen extends StatefulWidget {
  final String interviewId;

  const InterviewScreen({
    required this.interviewId,
    super.key,
  });

  @override
  State<InterviewScreen> createState() => _InterviewScreenState();
}

class _InterviewScreenState extends State<InterviewScreen> {
  late TextEditingController _answerController;
  Map<String, dynamic>? _currentQuestion;
  bool _loadingQuestion = false;
  int _questionNumber = 0;
  int _totalQuestions = 5;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _answerController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadNextQuestion();
    });
  }

  @override
  void dispose() {
    _answerController.dispose();
    super.dispose();
  }

  Future<void> _loadNextQuestion() async {
    setState(() => _loadingQuestion = true);

    try {
      final interviewProvider = context.read<InterviewProvider>();
      await interviewProvider.getNextQuestion(widget.interviewId);

      if (mounted && interviewProvider.currentQuestion != null) {
        setState(() {
          _currentQuestion = {
            'question_number': interviewProvider.currentQuestion!.questionNumber,
            'question': interviewProvider.currentQuestion!.question,
            'topic': interviewProvider.currentQuestion!.topic,
            'difficulty': interviewProvider.currentQuestion!.difficulty,
          };
          _questionNumber = _currentQuestion!['question_number'] ?? 0;
          _answerController.clear();
          _loadingQuestion = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingQuestion = false);
        
        // Check if interview is completed
        if (e.toString().contains('Maximum number of questions')) {
          _showCompleteDialog();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error loading question: $e')),
          );
        }
      }
    }
  }

  Future<void> _submitAnswer() async {
    if (_answerController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please provide an answer')),
      );
      return;
    }

    setState(() => _loadingQuestion = true);

    try {
      final interviewProvider = context.read<InterviewProvider>();
      await interviewProvider.submitAnswer(
        widget.interviewId,
        _answerController.text,
      );

      if (mounted) {
        setState(() => _loadingQuestion = false);
        
        // Load next question
        await _loadNextQuestion();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingQuestion = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting answer: $e')),
        );
      }
    }
  }

  void _showCompleteDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Interview Complete'),
        content: const Text(
          'You have answered all questions. Submit your interview to finish.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _submitInterview();
            },
            child: const Text('Submit Interview'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitInterview() async {
    setState(() => _loadingQuestion = true);

    try {
      final interviewProvider = context.read<InterviewProvider>();
      await interviewProvider.submitInterview(widget.interviewId);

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
              Icon(
                Icons.check_circle,
                size: 80,
                color: Colors.green.shade600,
              ),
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
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_currentQuestion == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Interview')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error,
                size: 64,
                color: Colors.red.shade300,
              ),
              const SizedBox(height: 16),
              Text(
                'Error Loading Question',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Go Back'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Interview'),
        elevation: 0,
      ),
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
                      'Question $_questionNumber of $_totalQuestions',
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
                        _currentQuestion!['difficulty'] ?? 'Medium',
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
                    value: _questionNumber / _totalQuestions,
                    minHeight: 6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Topic badge
            if (_currentQuestion!['topic'] != null)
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
                    'Topic: ${_currentQuestion!['topic']}',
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
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _currentQuestion!['question'] ?? '',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    height: 1.6,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Answer input
            Text(
              'Your Answer',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _answerController,
              minLines: 5,
              maxLines: 10,
              enabled: !_loadingQuestion,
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
                onPressed: _loadingQuestion ? null : _submitAnswer,
                icon: _loadingQuestion
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                label: Text(
                  _loadingQuestion ? 'Submitting...' : 'Submit Answer',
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
