import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/widgets/index.dart';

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

  late List<Map<String, dynamic>> _criteria;
  late List<String> _requiredTopics;
  late int _maxQuestions;

  bool _isGenerating = false;
  bool _isCreating = false;
  bool _hasAIDraft = false;
  bool _showCustomizer = false;

  @override
  void initState() {
    super.initState();
    _resetRubric();
  }

  void _resetRubric() {
    _criteria = [
      {'name': 'Technical Skills', 'weight': 0.4, 'max_score': 100.0},
      {'name': 'Problem Solving', 'weight': 0.3, 'max_score': 100.0},
      {'name': 'Communication', 'weight': 0.2, 'max_score': 100.0},
      {'name': 'Team Collaboration', 'weight': 0.1, 'max_score': 100.0},
    ];
    _requiredTopics = [];
    _maxQuestions = 5;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _normalizedCriteria() {
    final copy = _criteria.map((c) => Map<String, dynamic>.from(c)).toList();
    final total = copy.fold<double>(
      0.0,
      (sum, c) => sum + ((c['weight'] as num?)?.toDouble() ?? 0.0),
    );
    if (copy.isEmpty) return copy;
    if (total <= 0) {
      final equal = double.parse((1.0 / copy.length).toStringAsFixed(4));
      for (final c in copy) {
        c['weight'] = equal;
      }
    } else if ((total - 1.0).abs() > 0.001) {
      for (final c in copy) {
        c['weight'] = double.parse(
          (((c['weight'] as num).toDouble()) / total).toStringAsFixed(4),
        );
      }
    }
    return copy;
  }

  Future<void> _generateWithAI() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a job title first')),
      );
      return;
    }

    setState(() => _isGenerating = true);

    try {
      final jobProvider = context.read<JobProvider>();
      final draft = await jobProvider.generateJobDraft(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
      );

      final rubric = draft['rubric'] as Map<String, dynamic>;
      final criteriaList = (rubric['criteria'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final topicsList = (rubric['required_topics'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList();
      final maxQ = (rubric['max_questions'] as num?)?.toInt() ?? 5;

      if (mounted) {
        setState(() {
          _titleController.text =
              draft['title']?.toString() ?? _titleController.text;
          _descriptionController.text =
              draft['description']?.toString() ?? _descriptionController.text;
          if (criteriaList.isNotEmpty) {
            _criteria = criteriaList;
          }
          _requiredTopics = topicsList;
          _maxQuestions = maxQ.clamp(1, 20);
          _hasAIDraft = true;
          _showCustomizer = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('AI generated job description & rubric!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI generation failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  Future<void> _createJob() async {
    if (_titleController.text.trim().isEmpty ||
        _descriptionController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in title and description')),
      );
      return;
    }

    setState(() => _isCreating = true);

    try {
      final jobProvider = context.read<JobProvider>();
      final rubric = {
        'criteria': _normalizedCriteria(),
        'required_topics': _requiredTopics,
        'max_questions': _maxQuestions,
      };

      await jobProvider.createJob(
        employerId: widget.employerId,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        rubric: rubric,
      );

      if (mounted) {
        await jobProvider.fetchEmployerJobs(widget.employerId);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job created successfully')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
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
    final busy = _isCreating || _isGenerating;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create New Job'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Step 1: Job Basics',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Job Title *',
                hintText: 'e.g., Senior Python Developer',
                prefixIcon: Icon(Icons.work),
                border: OutlineInputBorder(),
              ),
              enabled: !busy,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Job Description or Brief Notes *',
                hintText:
                    'Describe the role or paste quick notes — AI can expand this for you',
                prefixIcon: Icon(Icons.description),
                border: OutlineInputBorder(),
              ),
              maxLines: 5,
              enabled: !busy,
            ),
            const SizedBox(height: 16),

            // AI Generation & Skip Controls
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: busy ? null : _generateWithAI,
                    icon: _isGenerating
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome),
                    label: Text(
                      _isGenerating
                          ? 'Generating...'
                          : (_hasAIDraft
                              ? 'Regenerate with AI'
                              : 'Generate JD & Rubric'),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                if (!_showCustomizer) ...[
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => setState(() => _showCustomizer = true),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 14,
                      ),
                    ),
                    child: const Text('Customize'),
                  ),
                ],
              ],
            ),

            // AI Draft Banner (Optional / Skippable Step 2)
            if (_hasAIDraft) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  border: Border.all(color: Colors.green.shade200),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle,
                            color: Colors.green.shade700, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'AI Draft Ready (${_criteria.length} criteria, $_maxQuestions questions)',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  color: Colors.green.shade800,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'You can skip editing and publish now, or customize the rubric and job details below.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: busy ? null : _createJob,
                            icon: _isCreating
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.publish),
                            label: Text(_isCreating
                                ? 'Publishing...'
                                : 'Skip Editing & Publish'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: busy
                              ? null
                              : () => setState(
                                  () => _showCustomizer = !_showCustomizer),
                          icon: Icon(_showCustomizer
                              ? Icons.expand_less
                              : Icons.tune),
                          label: Text(_showCustomizer
                              ? 'Hide Builder'
                              : 'Edit Rubric'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            // Optional Custom Rubric Builder
            if (_showCustomizer) ...[
              const SizedBox(height: 24),
              Text(
                'Step 2: Custom Rubric Builder (Optional)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 12),
              RubricBuilderWidget(
                criteria: _criteria,
                requiredTopics: _requiredTopics,
                maxQuestions: _maxQuestions,
                enabled: !busy,
                onCriteriaChanged: (updated) =>
                    setState(() => _criteria = updated),
                onTopicsChanged: (updated) =>
                    setState(() => _requiredTopics = updated),
                onMaxQuestionsChanged: (val) =>
                    setState(() => _maxQuestions = val),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: busy ? null : _createJob,
                      icon: _isCreating
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(_isCreating ? 'Creating...' : 'Create Job'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
