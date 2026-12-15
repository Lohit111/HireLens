import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hirelens/models/index.dart';
import 'package:hirelens/providers/index.dart';
import 'package:hirelens/screens/employer/candidate_rankings.dart';
import 'package:hirelens/services/network_client.dart';
import 'package:provider/provider.dart';

class Employer extends Fake with ChangeNotifier implements UserProvider {
  @override
  User get currentUser => User(
        id: 'owner',
        name: 'Employer',
        role: 'employer',
        email: 'demo@example.org',
        createdAt: DateTime(2025),
      );
}

class ResultsClient extends Fake implements NetworkClient {
  int requests = 0;

  @override
  Future<dynamic> get(String endpoint) async {
    expect(endpoint, '/interviews/job/sample/results?employer_id=owner');
    requests++;
    return [
      for (final (name, total, coding, writing) in [
        ('Alex', 80, 9, 7),
        ('Bea', 90, 8, 10),
        ('Chris', 80, 7, 9),
        ('Dani', null, null, null),
      ])
        <String, dynamic>{
          'id': name,
          'candidate_id': name,
          'candidate_name': name,
          'status': total == null ? 'processing' : 'processed',
          'score': total,
          'scores': {'Coding': coding, 'Writing': writing},
          'conversation': [
            {'question': 'First question', 'answer': 'Answer from $name'},
            {'question': 'Second question', 'answer': null},
          ],
        }
    ];
  }
}

void main() {
  testWidgets('rank, filter and review a specific interview locally',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = ResultsClient();
    final job = Job(
        id: 'sample',
        employerId: 'owner',
        title: 'Developer',
        description: '',
        isActive: true,
        createdAt: DateTime(2025),
        rubric: {
          'criteria': [
            {'name': 'Coding', 'max_score': 10},
            {'name': 'Writing', 'max_score': 10},
          ]
        });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<UserProvider>(create: (_) => Employer()),
        ChangeNotifierProvider(
            create: (_) => InterviewProvider(networkClient: client)),
      ],
      child: MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(child: CandidateRankings(job: job)))),
    ));
    await tester.pumpAndSettle();
    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('Bea'), lessThan(y('Alex')));
    expect(find.text('#2'), findsNWidgets(2));
    expect(find.text('Scoring in progress'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Coding').last);
    await tester.pumpAndSettle();
    expect(y('Alex'), lessThan(y('Bea')));
    await tester.tap(find.text('Alex'));
    await tester.pumpAndSettle();
    expect(find.text('Answer from Alex'), findsOneWidget);
    expect(find.text('Answer from Bea'), findsNothing);
    expect(find.text('No answer recorded'), findsOneWidget);
    expect(find.text('9 / 10'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minimum scores'));
    await tester.pumpAndSettle();
    tester.widget<Slider>(find.byType(Slider).at(1)).onChanged!(8);
    await tester.pumpAndSettle();
    expect(find.text('Chris'), findsNothing);
    expect(find.text('Alex'), findsOneWidget);
    tester.widget<Slider>(find.byType(Slider).at(2)).onChanged!(9);
    await tester.pumpAndSettle();
    expect(find.text('Alex'), findsNothing);
    expect(find.text('Bea'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Chris'), findsOneWidget);
    expect(client.requests, 1);
  });
}
