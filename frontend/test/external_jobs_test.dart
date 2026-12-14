import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hirelens/providers/external_jobs_provider.dart';
import 'package:hirelens/screens/candidate/external_jobs.dart';
import 'package:hirelens/services/network_client.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

class DemoClient extends Fake implements NetworkClient {
  final requests = <String>[];
  List<String> links = [];

  @override
  Future<dynamic> get(String endpoint) async {
    requests.add(endpoint);
    return links;
  }
}

void main() {
  testWidgets('opens the selected URL externally and handles errors',
      (tester) async {
    const link = 'https://jobs.lever.co/demo/abc/apply?source=test';
    final client = DemoClient()..links = ['file:///private', link];
    final provider = ExternalJobsProvider(networkClient: client);
    addTearDown(provider.dispose);
    final opened = <Uri>[];
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(
        home: Scaffold(
          body: ExternalJobs(launch: (uri, {required mode}) async {
            expect(mode, LaunchMode.externalApplication);
            opened.add(uri);
            return opened.length == 1;
          }),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text(link));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(link)]);
    await tester.tap(find.text('file:///private'));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));
    expect(find.text('Invalid application link.'), findsOneWidget);
    await tester.tap(find.text(link));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not open the link'), findsOneWidget);
    expect(client.requests, ['/background/external-jobs']);
  });

  testWidgets('refresh reads saved links through the provider', (tester) async {
    final client = DemoClient();
    final provider = ExternalJobsProvider(networkClient: client);
    addTearDown(provider.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: provider,
      child: const MaterialApp(home: Scaffold(body: ExternalJobs())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('External jobs'), findsOneWidget);
    expect(find.text('No external applications yet.'), findsOneWidget);
    const link = 'https://jobs.lever.co/demo/abc/apply';
    client.links = [link];
    await tester.tap(find.byTooltip('Refresh applications'));
    await tester.pumpAndSettle();
    expect(find.text(link), findsOneWidget);
    expect(client.requests, List.filled(2, '/background/external-jobs'));
  });
}
