import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/screens/employer/candidate_comparison_screen.dart';
import 'package:hirelens/widgets/index.dart';

class JobDetailsScreen extends StatefulWidget {
  final Job job;
  final bool initialEditMode;

  const JobDetailsScreen({
    required this.job,
    this.initialEditMode = false,
    super.key,
  });

  @override
  State<JobDetailsScreen> createState() => _JobDetailsScreenState();
}

class _JobDetailsScreenState extends State<JobDetailsScreen> {
  late Job _currentJob;
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;

  late List<Map<String, dynamic>> _editCriteria;
  late List<String> _editTopics;
  late int _editMaxQuestions;

  bool _isEditing = false;
  bool _isSaving = false;

  String? _selectedSortBy; // null => overall score
  String _sortOrder = 'desc';
  final Set<String> _selectedInterviewIds = {};

  @override
  void initState() {
    super.initState();
    _currentJob = widget.job;
    _isEditing = widget.initialEditMode;
    _titleController = TextEditingController(text: _currentJob.title);
    _descriptionController =
        TextEditingController(text: _currentJob.description);
    _syncRubricEditorsFromJob();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadRankedCandidates();
    });
  }

  void _syncRubricEditorsFromJob() {
    _editCriteria =
        (_currentJob.rubric['criteria'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
    if (_editCriteria.isEmpty) {
      _editCriteria = [
        {'name': 'Overall Performance', 'weight': 1.0, 'max_score': 100.0},
      ];
    }
    _editTopics =
        (_currentJob.rubric['required_topics'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();
    _editMaxQuestions =
        ((_currentJob.rubric['max_questions'] as num?)?.toInt() ?? 5)
            .clamp(1, 20);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadRankedCandidates() async {
    try {
      await context.read<InterviewProvider>().getRankedInterviews(
            _currentJob.id,
            sortBy: _selectedSortBy,
            order: _sortOrder,
          );
    } catch (_) {
      // Error state is handled in InterviewProvider
    }
  }

  List<Map<String, dynamic>> _normalizedEditCriteria() {
    final copy =
        _editCriteria.map((c) => Map<String, dynamic>.from(c)).toList();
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

  Future<void> _saveChanges() async {
    if (_titleController.text.trim().isEmpty ||
        _descriptionController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Title and description are required')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final jobProvider = context.read<JobProvider>();
      final updatedRubric = {
        'criteria': _normalizedEditCriteria(),
        'required_topics': _editTopics,
        'max_questions': _editMaxQuestions,
      };

      final updatedJob = await jobProvider.updateJob(
        jobId: _currentJob.id,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        rubric: updatedRubric,
      );

      setState(() {
        _currentJob = updatedJob;
        _syncRubricEditorsFromJob();
        _isEditing = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job & rubric updated successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating job: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _toggleCandidateSelection(String interviewId) {
    setState(() {
      if (_selectedInterviewIds.contains(interviewId)) {
        _selectedInterviewIds.remove(interviewId);
      } else {
        if (_selectedInterviewIds.length >= 4) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('You can compare up to 4 candidates at a time'),
            ),
          );
          return;
        }
        _selectedInterviewIds.add(interviewId);
      }
    });
  }

  void _openComparison(List<Interview> rankedInterviews) {
    final selected = rankedInterviews
        .where((i) => _selectedInterviewIds.contains(i.id))
        .toList();
    if (selected.length < 2 || selected.length > 4) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CandidateComparisonScreen(
          job: _currentJob,
          candidates: selected,
        ),
      ),
    );
  }

  void _showCandidateEvaluationModal(Interview interview) {
    final scores = interview.evaluation?['scores'] as Map<String, dynamic>?;
    final summary = interview.evaluation?['summary']?.toString() ?? '';
    final strengths =
        (interview.evaluation?['strengths'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();
    final weaknesses =
        (interview.evaluation?['weaknesses'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          interview.displayName,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (interview.candidateEmail != null)
                          Text(
                            interview.candidateEmail!,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: Colors.grey[600]),
                          ),
                      ],
                    ),
                  ),
                  Chip(
                    label: Text(
                      interview.score != null
                          ? 'Overall: ${interview.score!.toStringAsFixed(1)}%'
                          : 'N/A',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    backgroundColor: Colors.green.shade100,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (scores != null && scores.isNotEmpty) ...[
                Text(
                  'Rubric Breakdown',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ...scores.entries.map((entry) {
                  final val = (entry.value as num?)?.toDouble() ?? 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(entry.key),
                            Text(
                              val.toStringAsFixed(1),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: (val / 100.0).clamp(0.0, 1.0),
                          minHeight: 6,
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 12),
              ],
              if (summary.isNotEmpty) ...[
                Text(
                  'Summary',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(summary),
                const SizedBox(height: 12),
              ],
              if (strengths.isNotEmpty) ...[
                Text(
                  'Strengths',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                ...strengths.map((s) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $s'),
                    )),
                const SizedBox(height: 12),
              ],
              if (weaknesses.isNotEmpty) ...[
                Text(
                  'Areas to Improve',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                ...weaknesses.map((w) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $w'),
                    )),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final jobProvider = context.watch<JobProvider>();
    final interviewProvider = context.watch<InterviewProvider>();
    final rankedInterviews = interviewProvider.rankedInterviews;
    final candidateCount = rankedInterviews.isNotEmpty
        ? rankedInterviews.length
        : (jobProvider.candidateCountByJob[_currentJob.id] ?? 0);
    final criteriaList =
        (_currentJob.rubric['criteria'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();

    return WillPopScope(
      onWillPop: () async {
        if (_isEditing) {
          return await showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Discard changes?'),
                  content: const Text('You have unsaved changes.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep editing'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Discard'),
                    ),
                  ],
                ),
              ) ??
              false;
        }
        return true;
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Job Details'),
          actions: [
            if (!_isEditing)
              IconButton(
                icon: const Icon(Icons.edit),
                tooltip: 'Edit Job & Rubric',
                onPressed: () {
                  _syncRubricEditorsFromJob();
                  setState(() => _isEditing = true);
                },
              )
            else ...[
              TextButton(
                onPressed: _isSaving
                    ? null
                    : () {
                        _titleController.text = _currentJob.title;
                        _descriptionController.text = _currentJob.description;
                        _syncRubricEditorsFromJob();
                        setState(() => _isEditing = false);
                      },
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: _isSaving ? null : _saveChanges,
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ],
          ],
        ),
        bottomNavigationBar:
            (!_isEditing && _selectedInterviewIds.isNotEmpty)
                ? SafeArea(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 8,
                            offset: const Offset(0, -2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${_selectedInterviewIds.length}/4 candidates selected',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => _selectedInterviewIds.clear()),
                            child: const Text('Clear'),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed: _selectedInterviewIds.length >= 2 &&
                                    _selectedInterviewIds.length <= 4
                                ? () => _openComparison(rankedInterviews)
                                : null,
                            icon: const Icon(Icons.compare_arrows),
                            label: Text(
                              'Compare (${_selectedInterviewIds.length})',
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : null,
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Job Header
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_isEditing)
                        TextField(
                          controller: _titleController,
                          decoration: const InputDecoration(
                            labelText: 'Job Title',
                            border: OutlineInputBorder(),
                          ),
                          enabled: !_isSaving,
                        )
                      else
                        Text(
                          _currentJob.title,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Chip(
                            label: Text(
                              _currentJob.isActive ? 'Active' : 'Inactive',
                            ),
                            backgroundColor: _currentJob.isActive
                                ? Colors.green.shade100
                                : Colors.grey.shade200,
                          ),
                          Text(
                            'Created: ${_currentJob.createdAt.toString().split(' ')[0]}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Description
              Text(
                'Description',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (_isEditing)
                TextField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Job Description',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 5,
                  enabled: !_isSaving,
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_currentJob.description),
                  ),
                ),
              const SizedBox(height: 20),

              // Evaluation Rubric (Editable or Read-only)
              if (_isEditing) ...[
                Text(
                  'Edit Evaluation Rubric',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                RubricBuilderWidget(
                  criteria: _editCriteria,
                  requiredTopics: _editTopics,
                  maxQuestions: _editMaxQuestions,
                  enabled: !_isSaving,
                  onCriteriaChanged: (updated) =>
                      setState(() => _editCriteria = updated),
                  onTopicsChanged: (updated) =>
                      setState(() => _editTopics = updated),
                  onMaxQuestionsChanged: (val) =>
                      setState(() => _editMaxQuestions = val),
                ),
              ] else ...[
                Text(
                  'Evaluation Rubric',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Max Questions',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        Text(
                          _currentJob.rubric['max_questions'].toString(),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ...criteriaList.map((c) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c['name'].toString(),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Chip(
                                label: Text(
                                  'Weight: ${(((c['weight'] as num?) ?? 0) * 100).toStringAsFixed(0)}%',
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              const SizedBox(width: 8),
                              Chip(
                                label: Text(
                                  'Max: ${((c['max_score'] as num?) ?? 100).toStringAsFixed(0)}',
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                if ((_currentJob.rubric['required_topics'] as List<dynamic>?)
                        ?.isNotEmpty ??
                    false) ...[
                  Text(
                    'Required Topics',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ((_currentJob.rubric['required_topics']
                                as List<dynamic>?) ??
                            [])
                        .map((topic) => Chip(label: Text(topic.toString())))
                        .toList(),
                  ),
                  const SizedBox(height: 20),
                ],

                // ============ CANDIDATE RANKINGS & COMPARISON ============
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Candidate Rankings ($candidateCount)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    IconButton(
                      icon: Icon(
                        _sortOrder == 'desc'
                            ? Icons.arrow_downward
                            : Icons.arrow_upward,
                        size: 20,
                      ),
                      tooltip: _sortOrder == 'desc'
                          ? 'Highest first (tap to reverse)'
                          : 'Lowest first (tap to reverse)',
                      onPressed: () {
                        setState(() {
                          _sortOrder = _sortOrder == 'desc' ? 'asc' : 'desc';
                        });
                        _loadRankedCandidates();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Rank by rubric criterion or select 2–4 candidates to compare side-by-side.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.grey[600],
                      ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Overall Score'),
                        selected: _selectedSortBy == null,
                        onSelected: (selected) {
                          if (!selected) return;
                          setState(() => _selectedSortBy = null);
                          _loadRankedCandidates();
                        },
                      ),
                      ...criteriaList.map((c) {
                        final name = c['name'].toString();
                        final isSelected = _selectedSortBy == name;
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: ChoiceChip(
                            label: Text(name),
                            selected: isSelected,
                            onSelected: (selected) {
                              setState(() {
                                _selectedSortBy = selected ? name : null;
                              });
                              _loadRankedCandidates();
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (interviewProvider.isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (rankedInterviews.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          'No completed interviews yet for this job.',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Colors.grey[600],
                                  ),
                        ),
                      ),
                    ),
                  )
                else
                  ...List.generate(rankedInterviews.length, (index) {
                    final interview = rankedInterviews[index];
                    final isChecked =
                        _selectedInterviewIds.contains(interview.id);
                    final activeCriterionScore = _selectedSortBy != null
                        ? interview.scoreForCriterion(_selectedSortBy!)
                        : null;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isChecked
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey.shade200,
                          width: isChecked ? 1.5 : 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _showCandidateEvaluationModal(interview),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Checkbox(
                                value: isChecked,
                                onChanged: (_) =>
                                    _toggleCandidateSelection(interview.id),
                              ),
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: index == 0
                                    ? Colors.amber.shade100
                                    : Colors.blue.shade50,
                                child: Text(
                                  '#${index + 1}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: index == 0
                                        ? Colors.amber.shade900
                                        : Colors.blue.shade800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            interview.displayName,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.green.shade50,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            activeCriterionScore != null
                                                ? '${_selectedSortBy!}: ${activeCriterionScore.toStringAsFixed(1)}'
                                                : (interview.score != null
                                                    ? '${interview.score!.toStringAsFixed(1)}%'
                                                    : 'N/A'),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: Colors.green.shade800,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (activeCriterionScore != null &&
                                        interview.score != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          'Overall: ${interview.score!.toStringAsFixed(1)}%',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: Colors.grey[600],
                                              ),
                                        ),
                                      ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: criteriaList.map((c) {
                                        final cName = c['name'].toString();
                                        final cScore =
                                            interview.scoreForCriterion(cName);
                                        return Chip(
                                          label: Text(
                                            '$cName: ${cScore != null ? cScore.toStringAsFixed(0) : '-'}',
                                            style:
                                                const TextStyle(fontSize: 11),
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),

                const SizedBox(height: 20),
                // Status Toggle
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          _currentJob.isActive ? Colors.red : Colors.green,
                    ),
                    onPressed: () async {
                      try {
                        final updated = await jobProvider.setJobStatus(
                          jobId: _currentJob.id,
                          isActive: !_currentJob.isActive,
                        );
                        setState(() => _currentJob = updated);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _currentJob.isActive
                                    ? 'Job activated'
                                    : 'Job deactivated',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: $e')),
                          );
                        }
                      }
                    },
                    child: Text(
                      _currentJob.isActive ? 'Deactivate Job' : 'Activate Job',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
