import 'package:hirelens/main.dart';
import 'package:hirelens/screens/candidate/candidate_job_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hirelens/providers/interview_provider.dart';
import 'package:hirelens/providers/job_provider.dart';
import 'package:hirelens/providers/network_client_provider.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/screens/candidate/external_jobs.dart';
import 'package:hirelens/screens/candidate/candidate_interviews_screen.dart';
import 'package:hirelens/services/network_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _Client extends Fake implements NetworkClient {
  int refreshes = 0;
  bool multiplePages = false;
  String? token;
  bool offline = false;
  String role = 'candidate';

  @override
  Future<dynamic> get(String endpoint) async {
    if (offline) throw Exception('Offline');
    const created = '2026-01-01T00:00:00Z';
    if (endpoint == '/users/me@example.com') {
      return {
        'id': 'u',
        'email': 'me@example.com',
        'name': 'Me',
        'role': role,
        'created_at': created,
      };
    }
    if (endpoint.startsWith('/jobs/employer/u?')) return [];
    if (endpoint == '/users/count/role/candidate') return {'count': 2};
    if (endpoint.startsWith('/jobs?')) {
      final rows = [
        {
          'id': 'j',
          'employer_id': 'e',
          'title': 'Engineer',
          'description': 'Example',
          'rubric': <String, dynamic>{},
          'is_active': true,
          'created_at': created,
        },
      ];
      if (multiplePages && endpoint.endsWith('&offset=0')) {
        return List.generate(
          100,
          (i) => <String, dynamic>{...rows.single, 'id': 'job-$i'},
        );
      }
      return rows;
    }
    if (endpoint.startsWith('/interviews?candidate_id=u&')) {
      return [
        {
          'id': 'i',
          'candidate_id': 'u',
          'job_id': 'j',
          'status': 'processed',
          'created_at': created,
        },
      ];
    }
    if (endpoint == '/background/external-jobs?details=true') {
      refreshes++;
      return [
        {
          'id': 'job-$refreshes',
          'link': 'https://example.com/$refreshes',
          'description': 'Build apps',
          'posted_on': created,
          'other_blob': {
            'title': 'Intern $refreshes',
            'company': 'Example',
            'enrichment': {
              'skills': ['Flutter', 'Dart'],
            },
          },
        },
      ];
    }
    throw StateError(endpoint);
  }

  bool missingResume = true;
  String? agentAnswer;

  @override
  Future<Map<String, dynamic>> postAtRoot(
    String path,
    Map<String, dynamic> body,
  ) async {
    expect(path, '/apply/job-1');
    if (body['token'] == 'session') {
      if (body['action'] == 'cancel') return {'status': 'cancelled'};
      if (body['action'] == 'answer') {
        agentAnswer = body['answer'];
        return {'status': 'running'};
      }
      if (agentAnswer == 'Submit application') return {'status': 'submitted'};
      return {
        'status': 'waiting',
        'prompt': {
          'key': agentAnswer ?? 'first',
          'kind': agentAnswer == null ? 'verify' : 'review',
          'host': 'example.com',
          'label':
              agentAnswer == null
                  ? 'Explain your skills'
                  : 'Check your application',
          'draft': agentAnswer == null ? 'My draft' : '',
          'options': agentAnswer == null ? [] : ['Submit application'],
        },
      };
    }
    expect(body, {'uid': 'u'});
    if (missingResume) {
      throw const ApiException(
        'Upload your resume in Profile before applying.',
      );
    }
    return {'id': 'application-1', 'status': 'started', 'token': 'session'};
  }

  @override
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    if (endpoint == '/users/u/fcm-token') token = body['fcm_token'] as String;
    return {};
  }
}

void main() {
  setUpAll(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  setUp(() async {
    await SharedPreferencesAsync().clear();
  });

  testWidgets('candidate tabs open jobs, interviews, explore and profile', (
    tester,
  ) async {
    await SharedPreferencesAsync().setBool('notifications_enabled', false);
    SharedPreferences.setMockInitialValues({'user_email': 'me@example.com'});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkClientProvider.overrideWithValue(_Client()),
          fcmTokenProvider.overrideWithValue(() => null),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.widget<BottomNavigationBar>(
      find.byType(BottomNavigationBar),
    );
    expect(bar.items.map((item) => item.label), [
      'Jobs',
      'Interviews',
      'Explore',
      'Profile',
    ]);
    expect(find.text('Engineer'), findsOneWidget);
    await tester.tap(find.text('Interviews'));
    await tester.pumpAndSettle();
    expect(find.byType(CandidateInterviewsScreen), findsOneWidget);
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.byType(ExternalJobs), findsOneWidget);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Upload Resume'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(
      await SharedPreferencesAsync().getBool('notifications_enabled'),
      isTrue,
    );
  });

  testWidgets('employer jobs, stats and profile actions have separate tabs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'user_email': 'me@example.com'});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkClientProvider.overrideWithValue(_Client()..role = 'employer'),
          fcmTokenProvider.overrideWithValue(() => null),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.widget<BottomNavigationBar>(
      find.byType(BottomNavigationBar),
    );
    expect(bar.items.map((item) => item.label), [
      'Jobs',
      'Dashboard',
      'Profile',
    ]);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byTooltip('Create New Job'), findsOneWidget);
    expect(find.text('Recent Jobs'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.dashboard));
    await tester.pumpAndSettle();
    expect(find.text('Total Jobs'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Recent Jobs'), findsNothing);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('me@example.com'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(
      await SharedPreferencesAsync().getBool('notifications_enabled'),
      isFalse,
    );
    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomNavigationBar), findsNothing);
  });

  test(
    'restores login, registers token and clears saved email on logout',
    () async {
      SharedPreferences.setMockInitialValues({'user_email': 'me@example.com'});
      final client = _Client();
      final container = ProviderContainer.test(
        overrides: [
          networkClientProvider.overrideWithValue(client),
          fcmTokenProvider.overrideWithValue(() => 'device'),
        ],
      );
      final auth = container.read(userProvider.notifier);
      await auth.initPreferences();
      expect(container.read(userProvider).currentUser?.id, 'u');
      expect(client.token, 'device');
      await auth.logout();
      expect(container.read(userProvider).isLoggedIn, isFalse);
      expect(
        (await SharedPreferences.getInstance()).getString('user_email'),
        isNull,
      );
    },
  );

  test(
    'job loading recovers from errors and matches candidate interviews',
    () async {
      final client = _Client()..offline = true;
      final container = ProviderContainer.test(
        overrides: [networkClientProvider.overrideWithValue(client)],
      );
      final jobs = container.read(jobProvider);
      await expectLater(
        jobs.fetchActiveJobs(),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Offline'),
          ),
        ),
      );
      client.offline = false;
      final job = (await jobs.fetchActiveJobs()).single;
      final interviews = await container
          .read(interviewProvider)
          .fetchCandidateInterviews('u');
      expect(interviews.single.jobId, job.id);
      expect(interviews.single.jobStatusLabel, 'Interview Completed');
    },
  );

  test('loads jobs past the first API page', () async {
    final client = _Client()..multiplePages = true;
    final jobs = await JobProvider(client).fetchActiveJobs();
    expect(jobs, hasLength(101));
    expect(jobs.last.id, 'j');
  });
  testWidgets('interviews can retry after an API failure', (tester) async {
    final client = _Client()..offline = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [networkClientProvider.overrideWithValue(client)],
        child: const MaterialApp(
          home: Scaffold(body: CandidateInterviewsScreen(userId: 'u')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No interviews yet'), findsNothing);
    client.offline = false;
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsOneWidget);
  });

  testWidgets('agent application requires a resume before opening a session', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'user_email': 'me@example.com'});
    final client = _Client();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          networkClientProvider.overrideWithValue(client),
          fcmTokenProvider.overrideWithValue(() => null),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intern 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply using in-app agent'));
    await tester.pumpAndSettle();
    expect(
      find.text('Upload your resume in Profile before applying.'),
      findsOneWidget,
    );
    expect(find.text('Application assistant'), findsNothing);
    client.missingResume = false;
    await tester.tap(find.text('Apply using in-app agent'));
    await tester.pumpAndSettle();
    expect(find.text('Application waiting'), findsOneWidget);
    expect(find.text('My draft'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'My edited answer');
    await tester.tap(find.text('Confirm answer'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(client.agentAnswer, 'My edited answer');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit application'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Application submitted'), findsOneWidget);
    expect(find.text('application-1'), findsOneWidget);
  });

  testWidgets('external jobs refresh through the shared client', (
    tester,
  ) async {
    Uri? opened;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [networkClientProvider.overrideWithValue(_Client())],
        child: MaterialApp(
          home: Scaffold(
            body: ExternalJobs(
              launch: (uri, {required mode}) async {
                opened = uri;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Intern 1'), findsOneWidget);
    expect(find.text('Build apps'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh applications'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intern 2'));
    await tester.pumpAndSettle();
    expect(find.text('Job details'), findsOneWidget);
    expect(find.text('Flutter, Dart'), findsOneWidget);
    expect(opened, isNull);
    await tester.tap(find.text('Apply on external site'));
    await tester.pumpAndSettle();
    expect(opened.toString(), 'https://example.com/2');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Intern 2'), findsOneWidget);
  });
}
