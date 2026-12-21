import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hirelens/models/job.dart';
import 'package:hirelens/screens/employer/job_details_screen.dart';

void main() {
  testWidgets('back lets the employer keep or discard job edits', (
    tester,
  ) async {
    final job = Job(
      id: 'job',
      employerId: 'employer',
      title: 'Engineer',
      description: 'Example',
      rubric: const {'criteria': [], 'required_topics': [], 'max_questions': 5},
      isActive: true,
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: const Scaffold(body: Text('Dashboard')),
          routes: {'/job': (_) => JobDetailsScreen(job: job)},
          initialRoute: '/job',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Updated title');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Updated title'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard'), findsOneWidget);
  });
}
