import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hirelens/models/job.dart';
import 'package:hirelens/models/user.dart';
import 'package:hirelens/providers/network_client_provider.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/screens/candidate/candidate_job_details_screen.dart';
import 'package:hirelens/screens/candidate/interview_screen.dart';
import 'package:hirelens/services/network_client.dart';

class _Candidate extends UserNotifier {
  @override
  UserState build() => UserState(
    currentUser: User(
      id: 'c',
      name: 'Candidate',
      email: 'candidate@example.org',
      role: 'candidate',
      resume: 'resume.pdf',
      createdAt: DateTime(2026),
    ),
  );
}

class _InterviewClient extends Fake implements NetworkClient {
  final calls = <String>[];
  int number = 0;
  bool failOnce = true;
  @override
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final action = endpoint.split('/').last;
    calls.add(action);
    switch (action) {
      case 'interviews':
        return {
          'id': 'i',
          'candidate_id': 'c',
          'job_id': 'job-123456',
          'status': 'started',
          'created_at': '2026-01-01T00:00:00Z',
        };
      case 'next-question':
        return {
          'question_number': ++number,
          'max_questions': 2,
          'question': 'Question $number',
          'topic': 'SQL',
          'difficulty': 'easy',
          'feedback': 'Good example',
          'topics_covered': ['SQL'],
          'reasoning': 'Checks SQL skills',
        };
      case 'answer':
        return {'has_next_question': number < 2};
      case 'submit':
        if (failOnce) {
          failOnce = false;
          throw Exception('Offline');
        }
        return {
          'id': 'i',
          'candidate_id': 'c',
          'job_id': 'j',
          'status': 'processing',
          'created_at': '2026-01-01T00:00:00Z',
        };
      default:
        throw StateError(endpoint);
    }
  }
}

void main() {
  testWidgets('starting requires confirmation before creating an interview', (
    tester,
  ) async {
    final client = _InterviewClient();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkClientProvider.overrideWithValue(client),
          userProvider.overrideWith(_Candidate.new),
        ],
        child: MaterialApp(
          home: CandidateJobDetailsScreen(
            job: Job(
              id: 'job-123456',
              employerId: 'e',
              title: 'Developer',
              description: 'Build apps',
              rubric: {},
              isActive: true,
              createdAt: DateTime(2026),
            ),
            candidateId: 'c',
            interview: null,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start Interview'));
    await tester.pumpAndSettle();
    expect(find.textContaining('the interview will end'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(client.calls, isEmpty);
    await tester.tap(find.text('Start Interview'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start now'));
    await tester.pumpAndSettle();
    expect(client.calls, ['interviews', 'next-question']);
    expect(find.byType(InterviewScreen), findsOneWidget);
  });

  testWidgets('last answer is saved once and submission can be retried', (
    tester,
  ) async {
    final client = _InterviewClient();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [networkClientProvider.overrideWithValue(client)],
        child: const MaterialApp(home: InterviewScreen(interviewId: 'i')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Question 1 of 2'), findsOneWidget);
    expect(find.text('Good example'), findsOneWidget);
    await tester.tap(find.text('Question details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Checks SQL skills'), findsOneWidget);
    expect(find.textContaining('Topics covered: SQL'), findsOneWidget);
    Future<void> press(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tester.enterText(find.byType(TextField), 'First');
    await press('Answer');
    expect(find.text('Question 2 of 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Last');
    await press('Submit Interview');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await press('Retry Submission');
    expect(find.text('Interview Submitted'), findsOneWidget);
    expect(client.calls, [
      'next-question',
      'answer',
      'next-question',
      'answer',
      'submit',
      'submit',
    ]);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
