import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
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
  late stt.SpeechToText _speechToText;
  late FlutterTts _flutterTts;
  bool _isListening = false;
  bool _isSpeaking = false;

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

    _initializeSpeech();
    _initializeTts();
  }

  Future<void> _initializeSpeech() async {
    try {
      _speechToText = stt.SpeechToText();
      await _speechToText.initialize(
        onError: (error) => print('Error: $error'),
        onStatus: (status) => print('Status: $status'),
      );
    } catch (e) {
      print('Error initializing speech: $e');
    }
  }

  Future<void> _initializeTts() async {
    try {
      _flutterTts = FlutterTts();
      await _flutterTts.setLanguage('en-US');
      await _flutterTts.setPitch(1.0);
      await _flutterTts.setSpeechRate(0.5);

      _flutterTts.setCompletionHandler(() {
        setState(() => _isSpeaking = false);
      });
    } catch (e) {
      print('Warning: TTS initialization failed: $e');
      // TTS is optional, app continues without it
    }
  }

  Future<void> _startListening() async {
    if (!_isListening) {
      try {
        bool available = await _speechToText.initialize();
        if (available) {
          setState(() => _isListening = true);
          _speechToText.listen(
            onResult: (result) {
              setState(() {
                _answerController.text = result.recognizedWords;
              });
            },
            listenFor: const Duration(seconds: 60),
            pauseFor: const Duration(seconds: 3),
          );
        }
      } catch (e) {
        print('Error starting listening: $e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } else {
      _stopListening();
    }
  }

  void _stopListening() {
    if (_isListening) {
      _speechToText.stop();
      setState(() => _isListening = false);
    }
  }

  Future<void> _speakQuestion(String question) async {
    try {
      if (_flutterTts == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Text-to-speech not available')),
        );
        return;
      }
      setState(() => _isSpeaking = true);
      await _flutterTts.speak(question);
    } catch (e) {
      print('Error speaking: $e');
      setState(() => _isSpeaking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('TTS Error: $e')),
      );
    }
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
    _speechToText.stop();
    _flutterTts.stop();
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          question.question,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _isSpeaking ? Icons.volume_up : Icons.volume_down,
                          color: _isSpeaking ? Colors.blue : Colors.grey,
                        ),
                        onPressed: () => _speakQuestion(question.question),
                        tooltip: 'Read question aloud',
                      ),
                    ],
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
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _answerController,
                          maxLines: 5,
                          decoration: const InputDecoration(
                            hintText: 'Your answer... (or use microphone)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12.0),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTapDown: (_) => _startListening(),
                            onTapUp: (_) => _stopListening(),
                            onTapCancel: _stopListening,
                            child: FloatingActionButton(
                              backgroundColor:
                                  _isListening ? Colors.red : Colors.blue,
                              onPressed: null,
                              tooltip: _isListening
                                  ? 'Listening...'
                                  : 'Press and speak',
                              child: Icon(
                                _isListening ? Icons.mic : Icons.mic_none,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (_isListening)
                            Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                'Listening...',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: Colors.red),
                                textAlign: TextAlign.center,
                              ),
                            ),
                        ],
                      ),
                    ],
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
