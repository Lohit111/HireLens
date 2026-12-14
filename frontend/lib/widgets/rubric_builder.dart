import 'package:flutter/material.dart';

class RubricBuilderWidget extends StatefulWidget {
  final List<Map<String, dynamic>> criteria;
  final List<String> requiredTopics;
  final int maxQuestions;
  final bool enabled;
  final ValueChanged<List<Map<String, dynamic>>> onCriteriaChanged;
  final ValueChanged<List<String>> onTopicsChanged;
  final ValueChanged<int> onMaxQuestionsChanged;

  const RubricBuilderWidget({
    required this.criteria,
    required this.requiredTopics,
    required this.maxQuestions,
    required this.onCriteriaChanged,
    required this.onTopicsChanged,
    required this.onMaxQuestionsChanged,
    this.enabled = true,
    super.key,
  });

  @override
  State<RubricBuilderWidget> createState() => _RubricBuilderWidgetState();
}

class _RubricBuilderWidgetState extends State<RubricBuilderWidget> {
  final _topicController = TextEditingController();

  @override
  void dispose() {
    _topicController.dispose();
    super.dispose();
  }

  double get _totalWeight => widget.criteria.fold<double>(
        0.0,
        (sum, item) => sum + ((item['weight'] as num?)?.toDouble() ?? 0.0),
      );

  void _normalizeWeights() {
    if (widget.criteria.isEmpty) return;
    final updated = widget.criteria
        .map((c) => Map<String, dynamic>.from(c))
        .toList();
    final total = _totalWeight;

    if (total <= 0) {
      final equal = double.parse((1.0 / updated.length).toStringAsFixed(4));
      for (final c in updated) {
        c['weight'] = equal;
      }
    } else {
      for (final c in updated) {
        final w = (c['weight'] as num).toDouble();
        c['weight'] = double.parse((w / total).toStringAsFixed(4));
      }
    }

    final sumAfter = updated.fold<double>(
      0.0,
      (s, c) => s + (c['weight'] as num).toDouble(),
    );
    final diff = double.parse((1.0 - sumAfter).toStringAsFixed(4));
    if (diff != 0) {
      updated[0]['weight'] = double.parse(
        (((updated[0]['weight'] as num).toDouble() + diff).clamp(0.0, 1.0))
            .toStringAsFixed(4),
      );
    }

    widget.onCriteriaChanged(updated);
  }

  void _updateCriterionWeight(int index, double newWeight) {
    final updated = widget.criteria
        .map((c) => Map<String, dynamic>.from(c))
        .toList();
    updated[index]['weight'] = double.parse(newWeight.toStringAsFixed(2));
    widget.onCriteriaChanged(updated);
  }

  void _removeCriterion(int index) {
    if (widget.criteria.length <= 1) return;
    final updated = widget.criteria
        .map((c) => Map<String, dynamic>.from(c))
        .toList()
      ..removeAt(index);
    widget.onCriteriaChanged(updated);
  }

  Future<void> _showCriterionDialog({int? editIndex}) async {
    final isEdit = editIndex != null;
    final existing = isEdit ? widget.criteria[editIndex] : null;
    final nameController = TextEditingController(
      text: existing != null ? existing['name'].toString() : '',
    );
    final weightPct = existing != null
        ? (((existing['weight'] as num?)?.toDouble() ?? 0.25) * 100)
            .toStringAsFixed(0)
        : '20';
    final weightController = TextEditingController(text: weightPct);
    final maxScoreController = TextEditingController(
      text: existing != null
          ? ((existing['max_score'] as num?)?.toDouble() ?? 100.0)
              .toStringAsFixed(0)
          : '100',
    );

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEdit ? 'Edit Criterion' : 'Add Evaluation Criterion'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Criterion Name',
                hintText: 'e.g., System Design',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: weightController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Weight (%)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: maxScoreController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Max Score',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final name = nameController.text.trim();
              if (name.isEmpty) return;
              final weightVal =
                  (double.tryParse(weightController.text.trim()) ?? 20.0)
                          .clamp(0.0, 100.0) /
                      100.0;
              final maxScoreVal =
                  (double.tryParse(maxScoreController.text.trim()) ?? 100.0)
                      .clamp(1.0, 1000.0);
              Navigator.pop(context, {
                'name': name,
                'weight': double.parse(weightVal.toStringAsFixed(2)),
                'max_score': maxScoreVal,
              });
            },
            child: Text(isEdit ? 'Save' : 'Add'),
          ),
        ],
      ),
    );

    if (result != null) {
      final updated = widget.criteria
          .map((c) => Map<String, dynamic>.from(c))
          .toList();
      if (isEdit) {
        updated[editIndex] = result;
      } else {
        updated.add(result);
      }
      widget.onCriteriaChanged(updated);
    }
  }

  void _addTopicsFromInput() {
    final raw = _topicController.text.trim();
    if (raw.isEmpty) return;
    final newTopics = raw
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (newTopics.isEmpty) return;

    final updated = List<String>.from(widget.requiredTopics);
    for (final topic in newTopics) {
      if (!updated.any((t) => t.toLowerCase() == topic.toLowerCase())) {
        updated.add(topic);
      }
    }
    _topicController.clear();
    widget.onTopicsChanged(updated);
  }

  @override
  Widget build(BuildContext context) {
    final totalPct = (_totalWeight * 100).round();
    final isBalanced = (totalPct - 100).abs() <= 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Max Questions Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Max Interview Questions',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      'Range: 1–20 questions',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Colors.grey[600],
                          ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: widget.enabled && widget.maxQuestions > 1
                          ? () => widget
                              .onMaxQuestionsChanged(widget.maxQuestions - 1)
                          : null,
                    ),
                    Text(
                      '${widget.maxQuestions}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: widget.enabled && widget.maxQuestions < 20
                          ? () => widget
                              .onMaxQuestionsChanged(widget.maxQuestions + 1)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Criteria Header + Normalize + Add
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Evaluation Criteria',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isBalanced
                        ? Colors.green.shade50
                        : Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isBalanced
                          ? Colors.green.shade300
                          : Colors.orange.shade300,
                    ),
                  ),
                  child: Text(
                    'Total: $totalPct%',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: isBalanced
                              ? Colors.green.shade800
                              : Colors.orange.shade800,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                if (!isBalanced && widget.enabled) ...[
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: _normalizeWeights,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                    ),
                    child: const Text('Normalize'),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Criteria List
        ...List.generate(widget.criteria.length, (index) {
          final criterion = widget.criteria[index];
          final name = criterion['name'].toString();
          final weight =
              ((criterion['weight'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0);
          final maxScore =
              ((criterion['max_score'] as num?)?.toDouble() ?? 100.0);

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ),
                      Chip(
                        label: Text('Max: ${maxScore.toStringAsFixed(0)}'),
                        visualDensity: VisualDensity.compact,
                      ),
                      if (widget.enabled) ...[
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          tooltip: 'Edit criterion',
                          onPressed: () =>
                              _showCriterionDialog(editIndex: index),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: widget.criteria.length > 1
                                ? Colors.red.shade400
                                : Colors.grey,
                          ),
                          tooltip: 'Remove criterion',
                          onPressed: widget.criteria.length > 1
                              ? () => _removeCriterion(index)
                              : null,
                        ),
                      ],
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        'Weight: ${(weight * 100).toStringAsFixed(0)}%',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      Expanded(
                        child: Slider(
                          value: weight,
                          min: 0.0,
                          max: 1.0,
                          divisions: 20,
                          label: '${(weight * 100).toStringAsFixed(0)}%',
                          onChanged: widget.enabled
                              ? (val) => _updateCriterionWeight(index, val)
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),

        if (widget.enabled)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => _showCriterionDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Add Criterion'),
            ),
          ),

        const SizedBox(height: 16),

        // Required Topics
        Text(
          'Required Topics / Skills',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (widget.enabled)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _topicController,
                  decoration: const InputDecoration(
                    labelText: 'Add Topic',
                    hintText: 'e.g., Python, FastAPI, Docker',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (_) => _addTopicsFromInput(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _addTopicsFromInput,
                child: const Text('Add'),
              ),
            ],
          ),
        const SizedBox(height: 8),
        if (widget.requiredTopics.isEmpty)
          Text(
            'No specific topics required.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.grey[600],
                  fontStyle: FontStyle.italic,
                ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: widget.requiredTopics.map((topic) {
              return InputChip(
                label: Text(topic),
                onDeleted: widget.enabled
                    ? () {
                        final updated = List<String>.from(widget.requiredTopics)
                          ..remove(topic);
                        widget.onTopicsChanged(updated);
                      }
                    : null,
              );
            }).toList(),
          ),
      ],
    );
  }
}
