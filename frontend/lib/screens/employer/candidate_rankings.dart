import 'package:flutter/material.dart';
import 'package:hirelens/models/interview.dart';
import 'package:hirelens/models/job.dart';
import 'package:hirelens/providers/interview_provider.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _number(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

String _score(InterviewResult result, String criterion, double max) {
  final value = result.scoreFor(criterion);
  return value == null ? 'Unscored' : '${_number(value)} / ${_number(max)}';
}

class CandidateRankings extends ConsumerStatefulWidget {
  const CandidateRankings({required this.job, super.key});

  final Job job;

  @override
  ConsumerState<CandidateRankings> createState() => _CandidateRankingsState();
}

class _CandidateRankingsState extends ConsumerState<CandidateRankings> {
  late Future<List<InterviewResult>> _results;
  final _maximum = <String, double>{'': 100};
  final _minimum = <String, double>{};
  String _sort = '';

  @override
  void initState() {
    super.initState();
    for (final criterion in widget.job.rubric['criteria'] as List? ?? []) {
      final name = (criterion['name'] as String).trim();
      final max = (criterion['max_score'] as num?)?.toDouble() ?? 100;
      if (name.isNotEmpty) _maximum[name] = max > 0 ? max : 100;
    }
    _results = _load();
  }

  Future<List<InterviewResult>> _load() {
    final employer = ref.read(userProvider).currentUser;
    if (employer == null ||
        employer.role != 'employer' ||
        employer.id != widget.job.employerId) {
      return Future.error('Job owner required');
    }
    return ref
        .read(interviewProvider.notifier)
        .fetchJobResults(widget.job.id, employer.id);
  }

  String _label(String key) => key.isEmpty ? 'Overall score' : key;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<InterviewResult>>(
      future: _results,
      builder: (context, snapshot) {
        final loading = snapshot.connectionState == ConnectionState.waiting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Candidate rankings',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh interviews',
                  onPressed:
                      loading ? null : () => setState(() => _results = _load()),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (loading)
              const LinearProgressIndicator()
            else if (snapshot.hasError)
              const Text('Could not load interviews. Tap refresh to retry.')
            else if (snapshot.data!.isEmpty)
              const Text('No interviews yet.')
            else
              ..._buildResults(snapshot.data!),
          ],
        );
      },
    );
  }

  List<Widget> _buildResults(List<InterviewResult> results) {
    final ranked = <InterviewResult>[];
    final unranked = <InterviewResult>[];
    for (final result in results) {
      if (!_minimum.entries.every(
        (filter) => (result.scoreFor(filter.key) ?? -1) >= filter.value,
      )) {
        continue;
      }
      if (result.scoreFor(_sort) == null) {
        unranked.add(result);
      } else {
        ranked.add(result);
      }
    }
    ranked.sort((a, b) {
      final cmp = b.scoreFor(_sort)!.compareTo(a.scoreFor(_sort)!);
      if (cmp != 0) return cmp;
      final byName = a.name.compareTo(b.name);
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    final rows = <Widget>[];
    var rank = 0;
    for (var i = 0; i < ranked.length; i++) {
      if (i == 0 ||
          ranked[i].scoreFor(_sort) != ranked[i - 1].scoreFor(_sort)) {
        rank = i + 1;
      }
      rows.add(_row(ranked[i], rank));
    }

    return [
      Text('${results.length} interviews  •  ${ranked.length} ranked'),
      const SizedBox(height: 12),
      InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Rank by',
          border: OutlineInputBorder(),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _sort,
            isExpanded: true,
            isDense: true,
            items: [
              for (final key in _maximum.keys)
                DropdownMenuItem(
                  value: key,
                  child: Text(_label(key), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => setState(() => _sort = value ?? ''),
          ),
        ),
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(
          _minimum.isEmpty
              ? 'Minimum scores'
              : 'Minimum scores (${_minimum.length})',
        ),
        children: [
          for (final entry in _maximum.entries)
            _threshold(entry.key, entry.value),
          TextButton(
            onPressed: _minimum.isEmpty ? null : () => setState(_minimum.clear),
            child: const Text('Clear filters'),
          ),
        ],
      ),
      if (ranked.isEmpty && unranked.isEmpty)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('No candidates match these filters.'),
        ),
      ...rows,
      if (unranked.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          'Unranked (${unranked.length})',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final result in unranked) _row(result, null),
      ],
    ];
  }

  Widget _threshold(String key, double max) {
    final value = _minimum[key] ?? 0;
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(_label(key))),
            Text('${_number(value)} / ${_number(max)}'),
          ],
        ),
        Slider(
          value: value,
          max: max,
          divisions: 100,
          label: _number(value),
          onChanged:
              (next) => setState(() {
                if (next == 0) {
                  _minimum.remove(key);
                } else {
                  _minimum[key] = double.parse(next.toStringAsFixed(2));
                }
              }),
        ),
      ],
    );
  }

  Widget _row(InterviewResult result, int? rank) {
    final status = switch (result.status) {
      'started' => 'In progress',
      'processing' => 'Scoring in progress',
      _ => 'No score for ${_label(_sort)}',
    };
    return Card(
      key: ValueKey(result.id),
      child: ListTile(
        leading:
            rank == null
                ? const Icon(Icons.schedule)
                : CircleAvatar(child: Text('#$rank')),
        title: Text(result.name),
        subtitle: Text(rank == null ? status : _label(_sort)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (rank != null)
              Text(
                _score(result, _sort, _maximum[_sort]!),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap:
            () => Navigator.of(context).push(
              MaterialPageRoute(
                builder:
                    (_) => _InterviewReview(
                      result: result,
                      maximum: _maximum,
                      jobTitle: widget.job.title,
                    ),
              ),
            ),
      ),
    );
  }
}

class _InterviewReview extends StatelessWidget {
  const _InterviewReview({
    required this.result,
    required this.maximum,
    required this.jobTitle,
  });

  final InterviewResult result;
  final Map<String, double> maximum;
  final String jobTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Interview review')),
      body: SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(result.name, style: theme.headlineSmall),
            Text(jobTitle, style: theme.bodyLarge),
            const SizedBox(height: 16),
            Card(
              child: Column(
                children: [
                  for (final entry in maximum.entries)
                    ListTile(
                      dense: true,
                      title: Text(
                        entry.key.isEmpty ? 'Overall score' : entry.key,
                      ),
                      trailing: Text(
                        _score(result, entry.key, entry.value),
                        style: theme.titleSmall,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('Interview transcript', style: theme.titleLarge),
            if (result.conversation.isEmpty)
              const Text('No questions recorded yet.'),
            for (final (index, turn) in result.conversation.indexed)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Question ${index + 1}', style: theme.labelLarge),
                      const SizedBox(height: 4),
                      Text(turn['question'] ?? '', style: theme.titleMedium),
                      const Divider(height: 24),
                      Text('Answer', style: theme.labelLarge),
                      const SizedBox(height: 4),
                      Text(
                        (turn['answer'] as String?)?.trim().isNotEmpty == true
                            ? turn['answer']
                            : 'No answer recorded',
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
