import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hirelens/providers/interview_provider.dart';
import 'package:hirelens/providers/job_provider.dart';
import 'package:hirelens/providers/network_client_provider.dart';
import 'package:hirelens/providers/user_provider.dart';
import 'package:hirelens/screens/candidate/external_jobs.dart';
import 'package:hirelens/services/network_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Fake implements NetworkClient {
  int refreshes = 0;
  String? token;
  bool offline = false;

  @override
  Future<dynamic> get(String endpoint) async {
    if (offline) throw Exception('Offline');
    const created = '2026-01-01T00:00:00Z';
    if (endpoint == '/users/me@example.com') {
      return {
        'id': 'u',
        'email': 'me@example.com',
        'name': 'Me',
        'role': 'candidate',
        'created_at': created,
      };
    }
    if (endpoint.startsWith('/jobs?')) {
      return [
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
    if (endpoint == '/background/external-jobs') {
      return ['https://example.com/${++refreshes}'];
    }
    throw StateError(endpoint);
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
      final jobs = container.read(jobProvider.notifier);
      final request = jobs.fetchActiveJobs();
      expect(container.read(jobProvider).isLoading, isTrue);
      await expectLater(request, throwsException);
      expect(container.read(jobProvider).error, contains('Offline'));
      client.offline = false;
      await jobs.fetchActiveJobs();
      expect(container.read(jobProvider).error, isNull);
      final job = container.read(jobProvider).jobs.single;
      await container
          .read(interviewProvider.notifier)
          .fetchCandidateInterviews('u');
      expect(
        container.read(interviewProvider).hasInterviewForJob(job.id),
        isTrue,
      );
    },
  );

  testWidgets('external jobs refresh through the shared client', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [networkClientProvider.overrideWithValue(_Client())],
        child: const MaterialApp(home: Scaffold(body: ExternalJobs())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('https://example.com/1'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh applications'));
    await tester.pumpAndSettle();
    expect(find.text('https://example.com/2'), findsOneWidget);
  });
}
