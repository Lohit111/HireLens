import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';

class CreateJobScreen extends StatefulWidget {
  final String employerId;

  const CreateJobScreen({
    required this.employerId,
    super.key,
  });

  @override
  State<CreateJobScreen> createState() => _CreateJobScreenState();
}

class _CreateJobScreenState extends State<CreateJobScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _topicsController = TextEditingController();

  late List<Map<String, dynamic>> _criteria;
  late int _maxQuestions;
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _resetRubric();
  }

  void _resetRubric() {
    _criteria = [
      {
        'name': 'Technical Skills',
        'weight': 0.4,
        'max_score': 100.0,
      },
      {
        'name': 'Problem Solving',
        'weight': 0.3,
        'max_score': 100.0,
      },
      {
        'name': 'Communication',
        'weight': 0.2,
        'max_score': 100.0,
      },
      {
        'name': 'Team Collaboration',
        'weight': 0.1,
        'max_score': 100.0,
      },
    ];
    _maxQuestions = 5;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _topicsController.dispose();
    super.dispose();
  }

  Future<void> _createJob() async {
    if (_titleController.text.isEmpty || _descriptionController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all required fields')),
      );
      return;
    }

    setState(() => _isCreating = true);

    try {
      final jobProvider = context.read<JobProvider>();

      // Parse required topics
      List<String> requiredTopics = _topicsController.text.isEmpty
          ? []
          : _topicsController.text
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();

      // Build rubric
      final rubric = {
        'criteria': _criteria,
        'required_topics': requiredTopics,
        'max_questions': _maxQuestions,
      };

      print('[JOB_CREATION] Creating job with rubric: $rubric');

      final newJob = await jobProvider.createJob(
        employerId: widget.employerId,
        title: _titleController.text,
        description: _descriptionController.text,
        rubric: rubric,
      );

      if (mounted) {
        // Refresh employer jobs
        await jobProvider.fetchEmployerJobs(widget.employerId);

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job created successfully')),
        );

        // Pop back to previous screen
        Navigator.pop(context);
      }
    } catch (e) {
      print('[JOB_CREATION] Error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error creating job: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isCreating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create New Job'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ============ REQUIRED FIELDS ============
            Text(
              'Job Details (Required)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            // Job Title
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Job Title',
                hintText: 'e.g., Senior Python Developer',
                prefixIcon: Icon(Icons.work),
                border: OutlineInputBorder(),
              ),
              enabled: !_isCreating,
            ),
            const SizedBox(height: 12),
            // Job Description
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Job Description',
                hintText: 'Describe the role, responsibilities, and requirements',
                prefixIcon: Icon(Icons.description),
                border: OutlineInputBorder(),
              ),
              maxLines: 4,
              enabled: !_isCreating,
            ),
            const SizedBox(height: 20),
            // ============ RUBRIC SECTION ============
            Text(
              'Evaluation Rubric',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            // Max Questions
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Max Questions',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove),
                          onPressed: _maxQuestions > 1
                              ? () => setState(() => _maxQuestions--)
                              : null,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                        Expanded(
                          child: TextField(
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: InputDecoration(
                              border: OutlineInputBorder(),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                            ),
                            onChanged: (value) {
                              final num = int.tryParse(value);
                              if (num != null && num > 0 && num <= 20) {
                                setState(() => _maxQuestions = num);
                              }
                            },
                            controller: TextEditingController(
                              text: _maxQuestions.toString(),
                            ),
                            enabled: !_isCreating,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add),
                          onPressed: _maxQuestions < 20
                              ? () => setState(() => _maxQuestions++)
                              : null,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Range: 1-20 questions',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Evaluation Criteria
            Text(
              'Evaluation Criteria',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            ..._criteria.map((criterion) {
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              criterion['name'],
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Chip(
                                  label: Text(
                                    'Weight: ${(criterion['weight'] * 100).toStringAsFixed(0)}%',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                const SizedBox(width: 8),
                                Chip(
                                  label: Text(
                                    'Max Score: ${criterion['max_score'].toStringAsFixed(0)}',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
            const SizedBox(height: 12),
            // ============ OPTIONAL FIELDS ============
            Text(
              'Required Topics/Skills (Optional)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _topicsController,
              decoration: const InputDecoration(
                labelText: 'Required Topics',
                hintText: 'e.g., Python, FastAPI, PostgreSQL, Docker',
                helperText:
                    'Separate topics with commas. Leave empty for no specific topics.',
                prefixIcon: Icon(Icons.list),
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
              enabled: !_isCreating,
            ),
            const SizedBox(height: 20),
            // ============ INFO BOX ============
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                border: Border.all(color: Colors.blue.shade200),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info, color: Colors.blue.shade700, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Job Setup',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• 4 evaluation criteria with pre-set weights\n'
                    '• Customizable max interview questions (1-20)\n'
                    '• Job will be active immediately\n'
                    '• Background matcher will scan candidates',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            // ============ ACTION BUTTONS ============
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey,
                    ),
                    onPressed: _isCreating
                        ? null
                        : () {
                      Navigator.pop(context);
                    },
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isCreating ? null : _createJob,
                    icon: _isCreating
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add),
                    label: Text(_isCreating ? 'Creating...' : 'Create Job'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
