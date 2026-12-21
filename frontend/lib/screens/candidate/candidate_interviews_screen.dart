import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hirelens/providers/interview_provider.dart';
import 'package:hirelens/screens/candidate/interview_details_screen.dart';

class CandidateInterviewsScreen extends ConsumerStatefulWidget {
  final String userId;

  const CandidateInterviewsScreen({required this.userId, super.key});

  @override
  ConsumerState<CandidateInterviewsScreen> createState() =>
      _CandidateInterviewsScreenState();
}

class _CandidateInterviewsScreenState
    extends ConsumerState<CandidateInterviewsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInterviews();
    });
  }

  Future<void> _loadInterviews() async {
    final interviewData = ref.read(interviewProvider.notifier);
    await interviewData.fetchCandidateInterviews(widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    final interviewData = ref.watch(interviewProvider);

    if (interviewData.candidateInterviews.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.assignment_turned_in, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'No interviews yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Complete interviews to see them here',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: interviewData.candidateInterviews.length,
      itemBuilder: (context, index) {
        final interview = interviewData.candidateInterviews[index];
        final isCompleted = interview.isProcessed;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.grey.shade200, width: 1),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
              leading: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color:
                      isCompleted
                          ? Colors.green.shade100
                          : Colors.orange.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Icon(
                    isCompleted ? Icons.check_circle : Icons.pending,
                    color:
                        isCompleted
                            ? Colors.green.shade700
                            : Colors.orange.shade700,
                    size: 24,
                  ),
                ),
              ),
              title: Text(
                'Interview #${index + 1}',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color:
                            isCompleted
                                ? Colors.green.shade100
                                : Colors.orange.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        interview.status.toUpperCase(),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color:
                              isCompleted
                                  ? Colors.green.shade700
                                  : Colors.orange.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Questions: ${interview.conversation.length}',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: Colors.grey[600]),
                    ),
                    if (interview.score != null)
                      Text(
                        'Score: ${(interview.score! * 100).toStringAsFixed(1)}%',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Colors.blue.shade600,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              trailing: const Icon(Icons.arrow_forward),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder:
                        (context) =>
                            InterviewDetailsScreen(interview: interview),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
