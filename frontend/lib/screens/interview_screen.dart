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

      // Check if device has speech recognition available
      bool available = await _speechToText.initialize(
        onError: (error) {
          print('Speech-to-text error: $error');
        },
        onStatus: (status) {
          print('Speech-to-text status: $status');
        },
        debugLogging: true,
      );

      print('Speech recognition available: $available');

      if (!available) {
        print('WARNING: Speech recognition not available on this device');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speech recognition service not available. Please use the text field to enter your answer.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      print('Error initializing speech recognition: $e');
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

  Future<void> _toggleListening() async {
    if (!_isListening) {
      // Stop TTS if it's playing
      try {
        await _flutterTts.stop();
      } catch (e) {
        print('Error stopping TTS: $e');
      }

      _startListening();
    } else {
      _stopListening();
    }
  }

  Future<void> _startListening() async {
    try {
      print('Start listening button pressed');

      // Check if speech recognition is available
      if (!_speechToText.isAvailable) {
        print('Speech recognition not available');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speech recognition is not available on this device. Please type your answer or install a speech recognition app.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
        return;
      }

      setState(() => _isListening = true);
      print('Starting to listen...');

      _speechToText.listen(
        onResult: (result) {
          print(
              'Recognized: ${result.recognizedWords} (final: ${result.finalResult})');
          setState(() {
            if (result.recognizedWords.isNotEmpty) {
              _answerController.text = result.recognizedWords;
            }
            if (result.finalResult) {
              print('Final result received');
              _stopListening();
            }
          });
        },
        listenFor: const Duration(seconds: 180), // Max listen duration
        pauseFor: const Duration(
            seconds: 10), // Wait 10 seconds of silence before stopping
        partialResults: true,
        onSoundLevelChange: (level) {
          print('Sound level: $level dB');
        },
      );
    } catch (e) {
      print('Error starting listening: $e');
      setState(() => _isListening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Microphone error: $e')),
      );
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

        // Auto-play TTS for the new question
        final question = context.read<InterviewProvider>().currentQuestion;
        if (question != null) {
          await Future.delayed(const Duration(milliseconds: 500));
          _speakQuestion(question.question);
        }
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

    // Stop listening if active
    if (_isListening) {
      _stopListening();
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
    // Stop listening if active
    if (_isListening) {
      _stopListening();
    }

    // Stop TTS if playing
    try {
      await _flutterTts.stop();
    } catch (e) {
      print('Error stopping TTS: $e');
    }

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
                  if (!_isAnswered) ...[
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
                            FloatingActionButton(
                              backgroundColor:
                                  _isListening ? Colors.red : Colors.blue,
                              onPressed: _toggleListening,
                              tooltip: _isListening
                                  ? 'Tap to stop listening'
                                  : 'Tap to start listening',
                              child: Icon(
                                _isListening ? Icons.mic : Icons.mic_none,
                                color: Colors.white,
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
                  ],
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
