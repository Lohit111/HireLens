import 'package:flutter/material.dart';
import 'package:hirelens/models/index.dart';

class CandidateComparisonScreen extends StatelessWidget {
  final Job job;
  final List<Interview> candidates;

  const CandidateComparisonScreen({
    required this.job,
    required this.candidates,
    super.key,
  });

  List<Map<String, dynamic>> _collectCriteria() {
    final criteriaList = (job.rubric['criteria'] as List<dynamic>? ?? [])
        .map((c) => Map<String, dynamic>.from(c as Map))
        .toList();

    final seenNames = criteriaList
        .map((c) => c['name'].toString().trim().toLowerCase())
        .toSet();

    for (final candidate in candidates) {
      final scores = candidate.evaluation?['scores'];
      if (scores is Map) {
        for (final key in scores.keys) {
          final name = key.toString().trim();
          if (name.isNotEmpty && !seenNames.contains(name.toLowerCase())) {
            seenNames.add(name.toLowerCase());
            criteriaList.add({
              'name': name,
              'weight': 0.0,
              'max_score': 100.0,
            });
          }
        }
      }
    }
    return criteriaList;
  }

  double _highestOverallScore() {
    double best = -1;
    for (final c in candidates) {
      if (c.score != null && c.score! > best) {
        best = c.score!;
      }
    }
    return best;
  }

  double _highestCriterionScore(String criterionName) {
    double best = -1;
    for (final c in candidates) {
      final val = c.scoreForCriterion(criterionName);
      if (val != null && val > best) {
        best = val;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final criteria = _collectCriteria();
    final bestOverall = _highestOverallScore();
    const double labelColWidth = 140;
    const double candidateColWidth = 210;

    return Scaffold(
      appBar: AppBar(
        title: Text('Compare Candidates (${candidates.length})'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              job.title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Side-by-side performance breakdown across ${criteria.length} rubric criteria',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey[600],
                  ),
            ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row
                  _buildMatrixRow(
                    context,
                    labelColWidth: labelColWidth,
                    candidateColWidth: candidateColWidth,
                    label: 'Candidate',
                    isHeader: true,
                    cells: candidates.map((c) {
                      final isTop =
                          c.score != null && c.score == bestOverall && bestOverall >= 0;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.displayName,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (c.candidateEmail != null &&
                              c.candidateEmail!.isNotEmpty)
                            Text(
                              c.candidateEmail!,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: Colors.grey[600]),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isTop
                                  ? Colors.green.shade100
                                  : Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isTop) ...[
                                  Icon(Icons.emoji_events,
                                      size: 14, color: Colors.green.shade800),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  c.score != null
                                      ? '${c.score!.toStringAsFixed(1)}%'
                                      : 'N/A',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: isTop
                                            ? Colors.green.shade800
                                            : Colors.blue.shade800,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),

                  // Per-Criterion Rows
                  ...criteria.map((criterion) {
                    final name = criterion['name'].toString();
                    final maxScore =
                        (criterion['max_score'] as num?)?.toDouble() ?? 100.0;
                    final weightPct =
                        ((criterion['weight'] as num?)?.toDouble() ?? 0.0) * 100;
                    final bestScore = _highestCriterionScore(name);

                    return _buildMatrixRow(
                      context,
                      labelColWidth: labelColWidth,
                      candidateColWidth: candidateColWidth,
                      label: name,
                      subLabel: weightPct > 0
                          ? 'Weight: ${weightPct.toStringAsFixed(0)}%'
                          : null,
                      cells: candidates.map((c) {
                        final score = c.scoreForCriterion(name);
                        final isTop = score != null &&
                            score == bestScore &&
                            bestScore >= 0;
                        final ratio = score != null && maxScore > 0
                            ? (score / maxScore).clamp(0.0, 1.0)
                            : 0.0;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  score != null
                                      ? '${score.toStringAsFixed(1)} / ${maxScore.toStringAsFixed(0)}'
                                      : 'N/A',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(
                                        fontWeight: isTop
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                        color: isTop
                                            ? Colors.green.shade700
                                            : null,
                                      ),
                                ),
                                if (isTop)
                                  Icon(Icons.star,
                                      size: 16, color: Colors.amber.shade700),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 6,
                                backgroundColor: Colors.grey.shade200,
                                color: isTop ? Colors.green : Colors.blue,
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    );
                  }),

                  // Summary Row
                  _buildMatrixRow(
                    context,
                    labelColWidth: labelColWidth,
                    candidateColWidth: candidateColWidth,
                    label: 'AI Summary',
                    cells: candidates.map((c) {
                      final summary =
                          c.evaluation?['summary']?.toString().trim() ?? '';
                      return Text(
                        summary.isNotEmpty ? summary : 'No summary available.',
                        style: Theme.of(context).textTheme.bodySmall,
                      );
                    }).toList(),
                  ),

                  // Strengths Row
                  _buildMatrixRow(
                    context,
                    labelColWidth: labelColWidth,
                    candidateColWidth: candidateColWidth,
                    label: 'Strengths',
                    cells: candidates.map((c) {
                      final strengths =
                          (c.evaluation?['strengths'] as List<dynamic>? ?? [])
                              .map((e) => e.toString())
                              .toList();
                      return _buildBulletList(
                        context,
                        strengths,
                        emptyText: 'None listed',
                        bulletColor: Colors.green.shade700,
                      );
                    }).toList(),
                  ),

                  // Weaknesses Row
                  _buildMatrixRow(
                    context,
                    labelColWidth: labelColWidth,
                    candidateColWidth: candidateColWidth,
                    label: 'Areas to Improve',
                    cells: candidates.map((c) {
                      final weaknesses =
                          (c.evaluation?['weaknesses'] as List<dynamic>? ?? [])
                              .map((e) => e.toString())
                              .toList();
                      return _buildBulletList(
                        context,
                        weaknesses,
                        emptyText: 'None listed',
                        bulletColor: Colors.orange.shade700,
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBulletList(
    BuildContext context,
    List<String> items, {
    required String emptyText,
    required Color bulletColor,
  }) {
    if (items.isEmpty) {
      return Text(
        emptyText,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.grey,
              fontStyle: FontStyle.italic,
            ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: items.map((item) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('• ',
                  style: TextStyle(
                      color: bulletColor, fontWeight: FontWeight.bold)),
              Expanded(
                child: Text(
                  item,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMatrixRow(
    BuildContext context, {
    required double labelColWidth,
    required double candidateColWidth,
    required String label,
    String? subLabel,
    required List<Widget> cells,
    bool isHeader = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isHeader ? Colors.grey.shade100 : Colors.white,
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade300),
          top: isHeader ? BorderSide(color: Colors.grey.shade300) : BorderSide.none,
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: labelColWidth,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                border: Border(right: BorderSide(color: Colors.grey.shade300)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if (subLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subLabel,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Colors.grey[600],
                          ),
                    ),
                  ],
                ],
              ),
            ),
            ...cells.map((cell) {
              return Container(
                width: candidateColWidth,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(color: Colors.grey.shade200),
                  ),
                ),
                child: cell,
              );
            }),
          ],
        ),
      ),
    );
  }
}
