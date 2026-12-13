import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';

class CreateJobScreen extends StatefulWidget {
  const CreateJobScreen({super.key});

  @override
  State<CreateJobScreen> createState() => _CreateJobScreenState();
}

class _CreateJobScreenState extends State<CreateJobScreen> {
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _maxQuestionsController;
  late TextEditingController _topicsController;
  late TextEditingController _criteriaController;

  List<String> _selectedTopics = [];
  List<Map<String, dynamic>> _criteria = [
    {
      'name': 'Technical Knowledge',
      'max_score': 25,
      'weight': 0.4,
    },
    {
      'name': 'Problem Solving',
      'max_score': 25,
      'weight': 0.3,
    },
    {
      'name': 'Communication',
      'max_score': 25,
      'weight': 0.2,
    },
    {
      'name': 'Experience',
      'max_score': 25,
      'weight': 0.1,
    },
  ];

  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _maxQuestionsController = TextEditingController(text: '5');
    _topicsController = TextEditingController();
    _criteriaController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _maxQuestionsController.dispose();
    _topicsController.dispose();
    _criteriaController.dispose();
    super.dispose();
  }

  void _addTopic() {
    if (_topicsController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a topic')),
      );
      return;
    }

    setState(() {
      _selectedTopics.add(_topicsController.text);
      _topicsController.clear();
    });
  }

  void _removeTopic(int index) {
    setState(() {
      _selectedTopics.removeAt(index);
    });
  }

  Future<void> _submitJob() async {
    if (_titleController.text.isEmpty) {
      _showError('Please enter a job title');
      return;
    }

    if (_descriptionController.text.isEmpty) {
      _showError('Please enter a job description');
      return;
    }

    if (_selectedTopics.isEmpty) {
      _showError('Please add at least one required topic');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userProvider = context.read<UserProvider>();
      final employerId = userProvider.currentUser?.id;

      if (employerId == null) {
        _showError('User not logged in');
        return;
      }

      final maxQuestions = int.tryParse(_maxQuestionsController.text) ?? 5;

      final rubric = {
        'criteria': _criteria.map((c) {
          return {
            'name': c['name'],
            'weight': (c['weight'] as num).toDouble(),
            'max_score': (c['max_score'] as num).toDouble(),
          };
        }).toList(),
        'required_topics': _selectedTopics,
        'max_questions': maxQuestions,
      };

      await context.read<JobProvider>().createJob(
            employerId: employerId,
            title: _titleController.text,
            description: _descriptionController.text,
            rubric: rubric,
          );

      // Refresh employer jobs list
      await context
          .read<JobProvider>()
          .fetchEmployerJobs(employerId);

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job created successfully')),
        );
      }
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showError(String message) {
    setState(() => _error = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Job'),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title
              Text(
                'Job Title',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8.0),
              TextField(
                controller: _titleController,
                decoration: InputDecoration(
                  hintText: 'e.g., Senior Flutter Developer',
                  border: const OutlineInputBorder(),
                  errorText: _titleController.text.isEmpty && _error != null
                      ? 'Title is required'
                      : null,
                ),
              ),
              const SizedBox(height: 20.0),
              // Description
              Text(
                'Job Description',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8.0),
              TextField(
                controller: _descriptionController,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText: 'Enter detailed job description...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20.0),
              // Max Questions
              Text(
                'Max Interview Questions',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8.0),
              TextField(
                controller: _maxQuestionsController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  hintText: '5',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20.0),
              // Required Topics
              Text(
                'Required Topics',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8.0),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _topicsController,
                      decoration: const InputDecoration(
                        hintText: 'Enter topic',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  ElevatedButton(
                    onPressed: _addTopic,
                    child: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: 8.0),
              if (_selectedTopics.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Text(
                    'No topics added yet',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey,
                          fontStyle: FontStyle.italic,
                        ),
                  ),
                )
              else
                Wrap(
                  spacing: 8.0,
                  runSpacing: 8.0,
                  children: _selectedTopics.asMap().entries.map((entry) {
                    final index = entry.key;
                    final topic = entry.value;
                    return Chip(
                      label: Text(topic),
                      onDeleted: () => _removeTopic(index),
                    );
                  }).toList(),
                ),
              const SizedBox(height: 20.0),
              // Evaluation Criteria (Info Section)
              Card(
                color: Colors.blue[50],
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Evaluation Criteria (Predefined)',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const SizedBox(height: 8.0),
                      ..._criteria.map((criterion) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                criterion['name'],
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              Text(
                                'Max: ${criterion['max_score']} (${(criterion['weight'] * 100).toStringAsFixed(0)}%)',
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
              ),
              const SizedBox(height: 20.0),
              // Note
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: Colors.orange[50],
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: Colors.orange[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info, color: Colors.orange[700]),
                    const SizedBox(width: 12.0),
                    Expanded(
                      child: Text(
                        'Candidates will be asked questions about the required topics. The scoring will be based on the predefined criteria.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20.0),
              // Create Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submitJob,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Create Job'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
